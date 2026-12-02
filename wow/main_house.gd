extends "res://main.gd"

# Apartment scenario (a flat on the 4th floor, reached by lift). Reuses everything in main.gd (HUD, scoring, fire spread, phone,
# fire truck, firefighters); only the world and the fire set-up differ.
# Route/geometry settings are assigned in _init so they are in place before
# main.gd's _ready builds the world.

func _init() -> void:
	level_id = 1
	street_y = -9.0                                  # the street is four floors (9 m) below the flat
	breaker_pos = Vector3(5.97, 1.4, 4.4)
	breaker_rot = Vector3(0, -PI / 2, 0)
	# The fire engine parks on the street, beside the lift tower
	truck_route = [Vector3(-45, street_y, 100), Vector3(-45, street_y, 25), Vector3(15.0, street_y, 25), Vector3(15.0, street_y, 20)]
	map_rect = Rect2(-6.6, -6.3, 17.6, 29.8)                      # the whole apartment block (lift tower included)
	map_parts = [
		{"rect": Rect2(-6.2, -6.2, 12.4, 12.4), "label": "FLAT A", "color": Color(1.0, 0.55, 0.3)},
		{"rect": Rect2(-6.3, 6.2, 15.3, 4.6), "label": "HALL", "color": Color(0.98, 0.85, 0.7)},
		{"rect": Rect2(-6.2, 11.0, 12.4, 12.4), "label": "FLAT B", "color": Color(0.95, 0.7, 0.55)},
		{"rect": Rect2(9.0, 7.2, 2.0, 2.4), "label": "LIFT", "color": Color(0.5, 0.65, 0.85), "out": true},
	]
	firefighter_entry_route = [Vector3(0, 0, 8.6), Vector3(0, 0, 6.8), Vector3(0, 0, 4.5), Vector3(0, 0, 0.5)]
	firefighter_aisle_z = 0.5
	# Safety systems for the house
	alarm_station_pos = Vector3(5.97, 1.2, -0.5)
	alarm_station_rot = Vector3(0, -PI / 2, 0)
	light_root_paths = ["House"]
	strobe_positions = [Vector3(0, 2.4, 5.0), Vector3(3.0, 2.4, -3.0)]
	exit_signs = [[Vector3(0, 2.5, 5.95), PI]]
	smoke_rect = Rect2(-6, -6, 12, 12)
	smoke_ceiling = 2.8
	people_noun = "family members"
	employee_wander_rect = Rect2(-1.2, -1.0, 2.4, 4.0)
	spread_message = "🔥 The fire is spreading through the kitchen!"
	level_hint = "2 AM fire, 4th floor: headlamp [T]. Grease fire: NO water! The lift is at the end of the corridor."


func _spawn_city() -> void:
	# The city, four floors down
	var city := CityBackdrop.new()
	city.name = "CityBackdrop"
	add_child(city)
	city.build(truck_route, _ambulance_route())
	city.position.y = street_y

func _spawn_all_objects() -> void:
	var house = HouseBuilder.new()
	house.name = "House"
	house.night = true
	house.apartment = true
	add_child(house)
	house.build()
	_make_it_night(house)

	# The apartment block: tower body, corridor outside the flat and the glass lift
	apartment = ApartmentBuilder.new()
	apartment.name = "Apartment"
	add_child(apartment)
	apartment.build(player)
	_create_wall_extinguisher(Vector3(7.0, 1.4, 10.56), Vector3(0, PI, 0))           # corridor
	_build_flat_b()

	# --- Wall-mounted extinguishers (bracket flush with the inner wall faces) ---
	_create_wall_extinguisher(Vector3(-5.2, 1.4, 5.86), Vector3(0, PI, 0))        # by the front door
	_create_wall_extinguisher(Vector3(5.86, 1.4, -2.6), Vector3(0, -PI / 2, 0), FireExtinguisher.ExtType.CO2)     # kitchen, east wall
	_create_wall_extinguisher(Vector3(-5.86, 1.4, 0.2), Vector3(0, PI / 2, 0), FireExtinguisher.ExtType.POWDER)    # living room, west wall

	# --- Fire scenario: stove fire -> kitchen towel -> curtains ---
	cpu_hazard = _create_hazard("Kitchen Stove Fire", house.stove_fire_pos, true, false, "F")      # class F: cooking oil
	spread_chain.append(_create_hazard("Burning Towel", house.towel_pos, false, false))
	spread_chain.append(_create_hazard("Burning Curtains", house.curtain_pos, false, false))

	# --- Front door (openable) ---
	main_door = MainDoor.new()
	main_door.name = "MainDoor"
	add_child(main_door)
	main_door.global_position = Vector3(0, 1.2, 6.06)
	main_door.setup(house.left_leaf, house.right_leaf)

	# --- Phone on the table by the front door ---
	reception_phone = _create_emergency_phone(house.phone_pos, Vector3(0, PI / 2, 0), true, false)

	_build_safety_systems()

## 2 AM: no daylight, the interior lights are (almost) out, so the headlamp is essential.
var apartment: ApartmentBuilder = null

## The second flat on this floor, across the corridor: the same layout turned round, front door facing north.
func _build_flat_b() -> void:
	var flat_b := HouseBuilder.new()
	flat_b.name = "FlatB"
	flat_b.night = true
	flat_b.apartment = true
	add_child(flat_b)
	flat_b.position = Vector3(0, 0, ApartmentBuilder.FLAT_B_Z)
	flat_b.rotation.y = PI
	flat_b.build()
	_make_it_night(flat_b)
	var door_b := MainDoor.new()
	door_b.name = "FlatBDoor"
	add_child(door_b)
	door_b.global_position = Vector3(0, 1.2, ApartmentBuilder.FLAT_B_Z - 6.06)
	door_b.setup(flat_b.right_leaf, flat_b.left_leaf)            # world-left / world-right are swapped by the turn
	for e in door_b.leaves:
		e["angle"] = -e["angle"]                                 # ... and so are the swing directions

## Firefighters arrive by the lift: they appear in the corridor beside it.
func _firefighter_spawn_pos(i: int) -> Vector3:
	return Vector3(6.5, 0.0, 7.6 + i * 1.2)

## The triage point (canopy and stretcher) stays at street level beside the ambulance, near the lift.
func _triage_home(_route: Array) -> Vector3:
	return Vector3(12.5, street_y, 13.5)

const LIFT_CAR_TOP: Vector3 = Vector3(10.0, 0.0, 8.4)
const LIFT_CAR_BOTTOM: Vector3 = Vector3(10.0, -9.0, 8.4)
const LIFT_STREET_FRONT: Vector3 = Vector3(10.0, -9.0, 11.6)
const LIFT_CORRIDOR: Vector3 = Vector3(7.8, 0.0, 8.4)

## The bed goes up to the flat in the lift and comes back down the same way.
func _path_to(spot: Vector3) -> Array:
	var here_street: bool = triage.global_position.y < -4.5
	var there_street: bool = spot.y < -4.5
	if here_street == there_street:
		if here_street:
			return [spot]
		return super._path_to(spot)
	var path: Array = []
	if here_street:
		path = [{"call": 1}, LIFT_STREET_FRONT, LIFT_CAR_BOTTOM, {"ride": 0}, LIFT_CORRIDOR]
		path.append_array(super._path_to(spot))
	else:
		path = super._path_to(LIFT_CORRIDOR)
		path.append_array([{"call": 0}, LIFT_CAR_TOP, {"ride": 1}, LIFT_STREET_FRONT, spot])
	return path

func _lift_call(level: int) -> void:
	if apartment == null:
		return
	var lift := apartment.lift
	var waited := 0.0
	while lift.moving and waited < 30.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if lift.level != level:
		lift.request(level)
		while lift.moving and waited < 60.0:
			await get_tree().create_timer(0.25).timeout
			waited += 0.25

## The stretcher and the crew ride the car to `to_level`.
func _stretcher_ride(to_level: int) -> void:
	if apartment == null or not is_instance_valid(triage):
		return
	var lift := apartment.lift
	lift.request(to_level)
	while lift.moving:
		_place_on_car(lift)
		await get_tree().physics_frame
	_place_on_car(lift)

func _place_on_car(lift: ApartmentLift) -> void:
	var cp: Vector3 = lift.car.global_position
	triage.global_position = cp
	triage.rotation.y = PI * 0.5
	for i in range(paramedics.size()):
		var pm = paramedics[i]
		if is_instance_valid(pm):
			pm.global_position = cp + Vector3(-0.8 + i * 1.6, 0, 0)

func _on_restart() -> void:
	if apartment:
		apartment.reset_lift()

func _make_it_night(house: Node) -> void:
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		var env := we.environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.015, 0.02, 0.045)
		env.ambient_light_color = Color(0.3, 0.36, 0.55)
		env.ambient_light_energy = 0.07
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_color = Color(0.5, 0.6, 1.0)
		sun.light_energy = 0.07
	for l in house.find_children("*", "OmniLight3D", true, false):
		if l.position.z < 6.5:                       # the porch light stays on
			l.light_energy *= 0.03

func _level_panel_title() -> String:
	return "LOW-LIGHT TACTICAL"

func _level_panel_body() -> String:
	var belt = player.get("toolbelt") if player else null
	var lamp := "ON" if (belt and belt.flashlight.visible) else "OFF  (press T)"
	return "Headlamp: %s\nEvacuated: %d / %d\nActive fires: %d" % [lamp, _safe_count(), employees.size(), _burning_count()]

func _employee_specs() -> Array:
	return [
		# hiding under the dining table (chairs block the sides, so they crawl out toward the door)
		{"name": "Lily", "mode": Employee.State.HIDING, "pos": Vector3(3.0, 0, 2.6), "exit": Vector3(3.0, 0, 4.3), "shirt": Color(0.85, 0.35, 0.55)},
		{"name": "Sam", "mode": Employee.State.PANICKING, "pos": Vector3(0.0, 0, 1.0), "shirt": Color(0.3, 0.55, 0.85)},
		{"name": "Nana", "mode": Employee.State.FROZEN, "pos": Vector3(-4.5, 0, 0.3), "shirt": Color(0.6, 0.45, 0.75)},
		# frozen with fear in the bedroom
		{"name": "Mia", "mode": Employee.State.FROZEN, "pos": Vector3(-3.6, 0, -2.2), "shirt": Color(0.95, 0.6, 0.7)},
	]
