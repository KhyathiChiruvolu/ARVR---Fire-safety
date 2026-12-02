extends "res://main.gd"

# Level 3: Tech Server Lab. Reuses everything in main.gd (HUD, scoring, spread, phone, fire truck,
# breaker, door heat) and adds the clean-agent system and the lab's fire set-up:
#   - server rack fire (class C) behind a HOT door: backdraft risk
#   - electrical arc across the doorway into the cold aisle: dies only when the power is isolated
#   - lithium battery rack (class D, thermal runaway): water is useless, powder / CO2 / blanket
#   - clean-agent release: puts out the server-room fires in 10 s but floods the room with inert gas

const AGENT_DELAY: float = 10.0            # countdown between the pull and the discharge
const AGENT_FLOOD: float = 25.0            # how long the sealed room stays flooded
const AGENT_OXYGEN_DRAIN: float = 40.0     # oxygen per second for the player inside
const AGENT_PERSON_DAMAGE: float = 45.0    # health per second for people inside

var lab: LabBuilder
var server_door: JammedDoor
var clean_station: AlarmPullStation
var arc_hazard: FireHazard
var server_rect: Rect2 = Rect2(-7.0, -5.0, 14.0, 4.5)
var agent_timer: float = -1.0
var agent_flood: float = 0.0
var _last_count: int = -1

func _init() -> void:
	level_id = 2
	has_hot_door = true
	auto_blackout = false                  # the breaker is the puzzle here
	# The fire engine stops in the street in front of the entrance (x = 3.5)
	truck_route = [Vector3(-45, 0, 100), Vector3(-45, 0, 25), Vector3(3.5, 0, 25), Vector3(3.5, 0, 12.0)]
	map_rect = Rect2(-8.0, -6.0, 16.0, 12.0)
	firefighter_entry_route = [Vector3(3.5, 0, 6.8), Vector3(3.5, 0, 4.5), Vector3(3.5, 0, 0.8)]
	firefighter_aisle_z = 0.8
	alarm_station_pos = Vector3(6.0, 1.3, 4.97)
	alarm_station_rot = Vector3(0, PI, 0)
	breaker_pos = Vector3(6.97, 1.4, 0.8)
	breaker_rot = Vector3(0, -PI / 2, 0)
	light_root_paths = ["Lab"]
	strobe_positions = [Vector3(0, 2.8, 2.5), Vector3(0, 2.8, -3.0)]
	exit_signs = [[Vector3(ENTRANCE_SIGN_X, 2.85, 4.95), PI]]
	smoke_rect = Rect2(-7, -5, 14, 10)
	smoke_ceiling = 3.0
	people_noun = "technicians"
	employee_wander_rect = Rect2(-5.0, 1.0, 10.0, 3.0)
	spread_message = "🔥 Thermal runaway: the lithium battery rack is catching!"
	level_hint = "Priya is locked in the server room: pry the HOT door [2] (check with [F]). Rear exit: end of the cold aisle."

const ENTRANCE_SIGN_X: float = 3.5

func _spawn_city() -> void:
	var city := CityBackdrop.new()
	city.name = "CityBackdrop"
	add_child(city)
	city.build(truck_route, _ambulance_route())

func _spawn_all_objects() -> void:
	lab = LabBuilder.new()
	lab.name = "Lab"
	add_child(lab)
	lab.build()

	# --- Wall-mounted extinguishers along the south wall (one of each agent) ---
	_create_wall_extinguisher(Vector3(-5.0, 1.4, 4.86), Vector3(0, PI, 0), FireExtinguisher.ExtType.CO2)
	_create_wall_extinguisher(Vector3(-2.5, 1.4, 4.86), Vector3(0, PI, 0), FireExtinguisher.ExtType.POWDER)
	_create_wall_extinguisher(Vector3(0.5, 1.4, 4.86), Vector3(0, PI, 0))

	# --- Fires ---
	cpu_hazard = _create_hazard("Server Rack Fire", lab.server_fire_pos, true, false, "C")
	cpu_hazard.set_meta("server", true)
	arc_hazard = _create_hazard("Server Row Arc", lab.arc_pos, true, false, "C")
	arc_hazard.set_meta("arc", true)
	arc_hazard.set_meta("server", true)
	spread_chain.append(_create_hazard("Lithium Battery Rack", lab.battery_fire_pos, false, false, "D"))

	# --- Doors: entrance (two leaves) and the server-room door (one leaf, hot) ---
	main_door = MainDoor.new()
	main_door.name = "MainDoor"
	add_child(main_door)
	main_door.global_position = Vector3(LabBuilder.ENTRANCE_X, 1.2, 5.06)
	main_door.setup(lab.entrance_left, lab.entrance_right)

	server_door = JammedDoor.new()
	server_door.name = "ServerDoor"
	server_door.style = "maglock"
	server_door.build_geometry = false                  # the leaf comes from the lab builder
	server_door.door_width = 1.0
	server_door.sign_text = "AIRLOCK LOCK FAULT\nFORCIBLE ENTRY REQUIRED"
	add_child(server_door)
	server_door.global_position = Vector3(LabBuilder.SERVER_DOOR_X, 1.2, LabBuilder.PARTITION_Z)
	server_door._add_leaf(lab.server_leaf, -0.5, PI / 2.0)
	server_door.set_hot(true)

	# --- Phone on the west wall ---
	reception_phone = _create_emergency_phone(Vector3(-6.84, 1.1, 1.6), Vector3(0, PI / 2, 0), true, true)

	_build_safety_systems()
	# Rear emergency exit (east end of the cold aisle): reaching the yard outside counts as safe
	Employee.alt_exit_zone = Rect2(7.4, -4.0, 4.0, 1.8)
	Employee.alt_exit_spot = Vector3(9.0, 0, -3.1)
	Employee.alt_exit_open = true

	# --- Clean-agent release, on the battery-lab side of the partition wall ---
	clean_station = AlarmPullStation.new()
	clean_station.name = "CleanAgentStation"
	clean_station.title_text = "CLEAN AGENT\nRELEASE"
	clean_station.action_prompt = "Release the clean-agent gas (seals the server room!)"
	clean_station.done_prompt = "Clean-agent discharge under way ⚠"
	clean_station.housing_color = Color(0.9, 0.7, 0.05)
	clean_station.position = Vector3(-1.5, 1.3, LabBuilder.PARTITION_Z + 0.13)
	clean_station.alarm_pulled.connect(_on_clean_agent_pulled)
	add_child(clean_station)

func _level_panel_title() -> String:
	return "LAB SYSTEMS"

func _level_panel_body() -> String:
	var racks := "ELECTRIFIED ⚠" if (GameSettings.power_on and arc_hazard and arc_hazard.is_burning) else "safe"
	var agent := "STANDBY"
	if agent_timer >= 0.0:
		agent = "DISCHARGE in %d s" % int(ceil(agent_timer))
	elif agent_flood > 0.0:
		agent = "FLOODED: venting %d s" % int(ceil(agent_flood))
	var door := "SEALED" if server_door and server_door.jammed else ("open" if server_door and server_door.is_open else "closed")
	return "Mains power: %s
Server racks: %s
Clean agent: %s
Server-room door: %s
Evacuated: %d / %d
Active fires: %d" % [
		"ON" if GameSettings.power_on else "CUT", racks, agent, door, _safe_count(), employees.size(), _burning_count()]

func _employee_specs() -> Array:
	return [
		{"name": "Dr. Chen", "mode": Employee.State.HIDING, "pos": lab.researcher_pos, "exit": lab.researcher_exit, "shirt": Color(0.85, 0.85, 0.9)},
		{"name": "Priya", "mode": Employee.State.FROZEN, "pos": lab.engineer_pos, "shirt": Color(0.25, 0.6, 0.55), "trapped_door": server_door},
	]

# ------------------------------------------------------------------ clean agent

func _on_clean_agent_pulled() -> void:
	if agent_timer >= 0.0 or agent_flood > 0.0:
		return
	agent_timer = AGENT_DELAY
	_last_count = -1
	log_event("Clean-agent release pulled")
	if hud:
		hud.show_alert("☣ CLEAN-AGENT RELEASE in %d s: the server room will be SEALED and its air displaced. GET EVERYONE OUT!" % int(AGENT_DELAY), true, 6.0)

func _discharge() -> void:
	agent_flood = AGENT_FLOOD
	server_door.close(true)
	server_door.jammed = true                     # sealed: only the crowbar [2] gets you out
	var out := 0
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning and h.has_meta("server"):
			h.extinguish_completely()
			out += 1
	log_event("Clean agent discharged: %d server fires out" % out)
	if hud:
		hud.show_alert("Clean agent discharged: server fires smothered. Do NOT enter until it vents.", false, 5.0)

func _in_server_room(p: Vector3) -> bool:
	return server_rect.has_point(Vector2(p.x, p.z)) and p.y < 3.5

func _process(delta: float) -> void:
	super._process(delta)
	if is_scenario_complete:
		return
	if agent_timer >= 0.0:
		agent_timer -= delta
		var whole := int(ceil(agent_timer))
		if whole != _last_count and whole >= 1 and whole <= 5 and hud:
			_last_count = whole
			hud.show_alert("☣ Clean-agent release in %d ..." % whole, true, 1.2)
		if agent_timer <= 0.0:
			agent_timer = -1.0
			_discharge()
	if agent_flood > 0.0:
		agent_flood -= delta
		if player and _in_server_room(player.global_position):
			player.oxygen = maxf(0.0, player.oxygen - AGENT_OXYGEN_DRAIN * delta)
			player.smoke_time += delta
		for e in employees:
			if is_instance_valid(e) and e.state != Employee.State.SAFE and e.state != Employee.State.DOWN \
					and _in_server_room(e.global_position):
				e.health -= AGENT_PERSON_DAMAGE * delta
				if e.health <= 0.0:
					e.health = 0.0
					e.state = Employee.State.DOWN
					e.say("", 0.0)
					e._apply_state_targets()
					e.emit_signal("collapsed", e)
		if agent_flood <= 0.0:
			agent_flood = 0.0
			server_door.jammed = false
			if hud:
				hud.show_alert("The server room has vented. It is safe to enter again.", false, 4.0)

func _on_restart() -> void:
	agent_timer = -1.0
	agent_flood = 0.0
	if server_door:
		server_door.reset()                              # main.gd already reset it: shut and locked again
		server_door.checked = false
		server_door.set_hot(true)
	if clean_station:
		clean_station.reset()
	if arc_hazard and not arc_hazard.is_burning:
		arc_hazard.ignite()
