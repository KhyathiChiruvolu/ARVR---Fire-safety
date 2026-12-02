extends "res://main.gd"

# Level 4: Chemical Warehouse. Reuses main.gd (HUD, scoring, spread, phone, trucks, breaker, medical)
# and adds:
#   - a flammable-liquid drum fire (class B) that spreads to pallets and the compressed-gas cylinders
#   - gas cylinders that EXPLODE if they burn too long: cool them (put the fire out) before the fuse ends
#   - a corrosive acid pool: fumes and contact drain oxygen, so walk around it
#   - a locked QA booth (crowbar [2]) with a chemist inside, and a pinned forklift operator
#   - a toxicity / cylinder-integrity panel on the HUD

const CYLINDER_FUSE: float = 40.0              # seconds the cylinders may burn before they burst
const TOXIC_LIMIT: float = 250.0               # ppm above which the air starts to hurt
const EXPLOSION_RADIUS: float = 7.0

var warehouse: WarehouseBuilder
var booth_door: JammedDoor
var barrel_hazard: FireHazard
var cylinder_hazard: FireHazard
var cylinder_burn: float = 0.0
var cylinders_burst: bool = false
var toxic_ppm: float = 8.0

func _init() -> void:
	level_id = 3
	auto_blackout = false
	truck_route = [Vector3(-45, 0, 100), Vector3(-45, 0, 25), Vector3(3.5, 0, 25), Vector3(3.5, 0, 14.5)]
	map_rect = Rect2(-10.0, -7.0, 20.0, 14.0)
	firefighter_entry_route = [Vector3(3.5, 0, 9.8), Vector3(3.5, 0, 7.5), Vector3(3.5, 0, 1.0)]
	firefighter_aisle_z = 1.0
	alarm_station_pos = Vector3(6.5, 1.3, 5.97)
	alarm_station_rot = Vector3(0, PI, 0)
	breaker_pos = Vector3(8.97, 1.4, 1.5)
	breaker_rot = Vector3(0, -PI / 2, 0)
	light_root_paths = ["Warehouse"]
	strobe_positions = [Vector3(0, 3.6, 3.0), Vector3(0, 3.6, -3.0)]
	exit_signs = [[Vector3(3.5, 3.0, 5.95), PI]]
	smoke_rect = Rect2(-9, -6, 18, 12)
	smoke_ceiling = 4.0
	people_noun = "workers"
	employee_wander_rect = Rect2(-6.0, 2.6, 12.0, 2.4)
	spread_message = "🔥 The fire is spreading toward the compressed-gas cylinders!"
	level_hint = "Pry the QA booth door [2]. Avoid the acid pool and keep the gas cylinders cool."

func _spawn_city() -> void:
	var city := CityBackdrop.new()
	city.name = "CityBackdrop"
	add_child(city)
	city.build(truck_route, _ambulance_route())

func _spawn_all_objects() -> void:
	warehouse = WarehouseBuilder.new()
	warehouse.name = "Warehouse"
	add_child(warehouse)
	warehouse.build()

	_create_wall_extinguisher(Vector3(-6.0, 1.4, 5.86), Vector3(0, PI, 0), FireExtinguisher.ExtType.POWDER)
	_create_wall_extinguisher(Vector3(-3.0, 1.4, 5.86), Vector3(0, PI, 0), FireExtinguisher.ExtType.CO2)
	_create_wall_extinguisher(Vector3(0.0, 1.4, 5.86), Vector3(0, PI, 0))

	barrel_hazard = _create_hazard("Flammable Drum Fire", warehouse.barrel_fire_pos, true, false, "B")
	cpu_hazard = barrel_hazard
	spread_chain.append(_create_hazard("Pallet Stack", warehouse.pallet_fire_pos, false, false, "A"))
	cylinder_hazard = _create_hazard("Gas Cylinders", warehouse.cylinder_pos, false, false, "B")
	spread_chain.append(cylinder_hazard)

	main_door = MainDoor.new()
	main_door.name = "MainDoor"
	add_child(main_door)
	main_door.global_position = Vector3(WarehouseBuilder.ENTRANCE_X, 1.2, WarehouseBuilder.HALF_Z + 0.06)
	main_door.setup(warehouse.entrance_left, warehouse.entrance_right)

	booth_door = JammedDoor.new()
	booth_door.name = "BoothDoor"
	booth_door.door_width = 1.0
	booth_door.door_height = 2.2
	booth_door.sign_text = "DOOR JAMMED\nFORCIBLE ENTRY REQUIRED"
	add_child(booth_door)
	booth_door.position = warehouse.booth_door_pos

	reception_phone = _create_emergency_phone(Vector3(-8.84, 1.1, 3.5), Vector3(0, PI / 2, 0), true, true)
	_build_safety_systems()

func _employee_specs() -> Array:
	return [
		{"name": "Tom", "mode": Employee.State.FROZEN, "pos": warehouse.operator_pos, "shirt": Color(0.95, 0.6, 0.05)},
		{"name": "Dr. Rao", "mode": Employee.State.FROZEN, "pos": warehouse.chemist_pos, "shirt": Color(0.9, 0.9, 0.95), "trapped_door": booth_door},
		{"name": "Sam", "mode": Employee.State.PANICKING, "pos": Vector3(-2.0, 0, 3.8), "shirt": Color(0.3, 0.55, 0.8)},
		{"name": "Mei", "mode": Employee.State.PANICKING, "pos": Vector3(1.0, 0, 4.2), "shirt": Color(0.75, 0.3, 0.4)},
	]

# ------------------------------------------------------------------ hazards

func _in_pool(p: Vector3) -> bool:
	return warehouse.pool_rect.has_point(Vector2(p.x, p.z))

## Air toxicity in ppm at a point: background + solvent smoke near the drum fire + the acid pool fumes.
func _toxicity_at(p: Vector3) -> float:
	var ppm := 8.0
	if barrel_hazard and barrel_hazard.is_burning:
		ppm += 200.0 * clampf(1.0 - p.distance_to(warehouse.barrel_fire_pos) / 12.0, 0.0, 1.0)
	var pc := warehouse.pool_rect.get_center()
	var pd := Vector2(p.x - pc.x, p.z - pc.y).length()
	if _in_pool(p):
		ppm += 400.0
	else:
		ppm += 200.0 * clampf(1.0 - pd / 4.0, 0.0, 1.0)
	return ppm

func _cylinder_integrity() -> float:
	if cylinders_burst:
		return 0.0
	return clampf(1.0 - cylinder_burn / CYLINDER_FUSE, 0.0, 1.0)

func _explode_cylinders() -> void:
	cylinders_burst = true
	log_event("Gas cylinders exploded")
	var pos: Vector3 = warehouse.cylinder_pos
	_spawn_fireball(pos)
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and not h.is_burning and h.global_position.distance_to(pos) < 10.0:
			h.ignite()
	if player:
		var d: float = player.global_position.distance_to(pos)
		if d < EXPLOSION_RADIUS:
			burn_contact_time += 2.5
			if player.has_method("knockback"):
				var away: Vector3 = player.global_position - pos
				away.y = 0.0
				player.knockback(away.normalized() * 8.0)
			if hud:
				hud.flash_screen(Color(1.0, 0.5, 0.05))
	if hud:
		hud.show_alert("💥 The gas cylinders EXPLODED! Keep compressed-gas cylinders cool: put the fire out before they cook off.", true, 6.0)

func _process(delta: float) -> void:
	super._process(delta)
	if is_scenario_complete or not warehouse:
		return
	if cylinder_hazard and cylinder_hazard.is_burning and not cylinders_burst:
		cylinder_burn += delta / GameSettings.spread_delay_scale()      # Realistic burns faster, Sandbox slower
		if cylinder_burn >= CYLINDER_FUSE:
			_explode_cylinders()
	elif cylinder_hazard and not cylinder_hazard.is_burning and not cylinders_burst:
		cylinder_burn = maxf(0.0, cylinder_burn - delta * 2.0)          # cooling: the fuse resets
	if player:
		toxic_ppm = _toxicity_at(player.global_position)
		if toxic_ppm > TOXIC_LIMIT:
			var over := (toxic_ppm - TOXIC_LIMIT) / TOXIC_LIMIT
			player.oxygen = maxf(0.0, player.oxygen - 40.0 * over * delta)
			player.smoke_time += delta * over
		if _in_pool(player.global_position) and hud and int(elapsed_time * 2.0) % 6 == 0:
			hud.show_alert("☣ You are standing in the corrosive spill! Get out!", false, 1.0)
	for e in employees:
		if is_instance_valid(e) and e.state != Employee.State.SAFE and e.state != Employee.State.DOWN \
				and _toxicity_at(e.global_position) > TOXIC_LIMIT * 1.6:
			e.health -= 8.0 * delta
			if e.health <= 0.0:
				e.health = 0.0
				e.state = Employee.State.DOWN
				e.say("", 0.0)
				e._apply_state_targets()
				e.emit_signal("collapsed", e)

# ------------------------------------------------------------------ HUD panel

func _level_panel_title() -> String:
	return "HAZMAT SPECTROMETRY"

func _level_panel_body() -> String:
	var ppm := int(toxic_ppm)
	var air := "SAFE" if toxic_ppm <= TOXIC_LIMIT * 0.5 else ("HARMFUL" if toxic_ppm <= TOXIC_LIMIT else "DANGEROUS ⚠")
	var integ := int(_cylinder_integrity() * 100.0)
	var tanks := "BURST" if cylinders_burst else ("%d%%%s" % [integ, "  (cooking!)" if cylinder_hazard and cylinder_hazard.is_burning else ""])
	return "Air toxicity: %d ppm (%s)\nCylinder integrity: %s\nWind: 2 m/s from the west\nActive fires: %d\nEvacuated: %d / %d\nBooth door: %s" % [
		ppm, air, tanks, _burning_count(), _safe_count(), employees.size(), "JAMMED" if booth_door and booth_door.jammed else "clear"]

func _on_restart() -> void:
	cylinder_burn = 0.0
	cylinders_burst = false
