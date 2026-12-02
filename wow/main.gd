extends Node3D

var hud_scene: PackedScene = preload("res://hud.tscn")
var hud: HUD = null

var elapsed_time: float = 0.0
var score: int = 1000
var total_fires: int = 0
var fires_remaining: int = 0
var extinguished_count: int = 0
var burn_contacts: int = 0
var burn_contact_time: float = 0.0
var emergency_called: bool = false

var total_spray_time: float = 0.001
var effective_spray_time: float = 0.001
var is_scenario_complete: bool = false

var player = null                      # PlayerController (desktop) or XRPlayer (VR): same public surface
var hud_panel: Node3D = null            # VR only: the floating panel the HUD is drawn on

# Campaign / utilities (levels override level_id and the breaker placement in _init)
var level_id: int = 0
var circuit_breaker: CircuitBreaker = null
var breaker_pos: Vector3 = Vector3(7.97, 1.4, 3.2)
var breaker_rot: Vector3 = Vector3(0, -PI / 2, 0)
var auto_blackout: bool = true           # Realistic: an electrical fire burns out the building power
var has_hot_door: bool = false
var power_cut_time: float = -1.0
var backdraft_count: int = 0
var backdraft_penalty: int = 0
var _forced_blackout: bool = false
var _blackout_done: bool = false
var _next_scene: String = ""
var _radio: AudioStreamPlayer = null
var _eta_said: Dictionary = {}
const BLACKOUT_AFTER: float = 45.0

# Medical response
const AMBULANCE_TRAVEL_TIME: float = 30.0
const MEDICAL_CALL_DEADLINE: float = 45.0        # "promptly": ambulance requested within this of the first collapse
const MEDICAL_PENALTY: int = 250
var ambulance: Ambulance = null
var paramedics: Array = []
var triage: TriageStation = null
var triage_canopy: TriageStation = null
var map_parts: Array = []                       # extra outlines on the map: [{rect, label, color}]
var triage_pos: Vector3 = Vector3.ZERO
var ambulance_called: bool = false
var ambulance_call_time: float = -1.0
var first_collapse_time: float = -1.0
var medical_collapsed_total: int = 0
var medical_saved: int = 0
var medical_fatalities: int = 0
var patients_loaded: Array = []
var patients_in_transit: int = 0
var hospital_delivered: int = 0
var _departing: bool = false
var _depart_warned: bool = false
var _first_load_time: float = -1.0
var stairwell: Stairwell = null
var stairwell_opened: bool = false
var stairwell_rescues: int = 0
var level_hint: String = ""                      # extra line under the opening alert
var _arrived_time: float = 0.0
var _all_clear_said: bool = false
var _treating: bool = false
var _stretcher_moving: bool = false
var _stretcher_tween: Tween = null
var _carried_victim: Employee = null
const AMBULANCE_OUTBOUND_TIME: float = 40.0
const AMBULANCE_WAIT: float = 40.0               # how long it waits for more casualties after the first is loaded

# Fire spread: CPU fire ignites the paper hazards in order while the previous one burns
const SPREAD_DELAY: float = 10.0
var cpu_hazard: FireHazard = null
var reception_phone: EmergencyPhone = null

# Fire truck dispatched by dialing 101 (route in world coordinates; office spans z -12..6)
var truck_route: Array = [Vector3(-45, 0, 100), Vector3(-45, 0, 25), Vector3(0, 0, 25), Vector3(0, 0, 12.5)]   # track 1: fire engine from the WEST
const TRUCK_TRAVEL_TIME: float = 45.0
var map_rect: Rect2 = Rect2(-8.0, -12.0, 16.0, 18.0)   # building footprint shown on the truck map
var truck: FireTruck = null
var street_y: float = 0.0                      # height of the street below the floor the fire is on (apartment: -9)
var main_door: MainDoor = null
var firefighters: Array = []

# People to lead to safety (employees in the office, family in the house)
var employees: Array = []
var employees_rescued: int = 0
var employees_down: int = 0
var people_noun: String = "employees"
var employee_wander_rect: Rect2 = Rect2(-6.5, -1.2, 13.0, 2.4)   # where panicking people run around

# Firefighters: from the truck, through the main door, along the office aisle
const FIREFIGHTER_COUNT: int = 2
var firefighter_entry_route: Array = [
	Vector3(0, 0, 6.8), Vector3(0, 0, 4.5), Vector3(0, 0, -1.2),
	Vector3(5.6, 0, -1.2), Vector3(5.6, 0, -5.6),
]
var firefighter_aisle_z: float = -5.6
var spread_message: String = "🔥 Fire is spreading to the papers!"
var spread_chain: Array = []
var spread_index: int = 0
var spread_timer: float = 0.0

# --- Safety systems (alarm, smoke) and after-action report ---
const WRONG_AGENT_PENALTY: int = 150
const SMOKE_PENALTY_PER_SEC: float = 15.0
const CALL_DEADLINE: float = 60.0            # seconds: "promptly" for the 101 checklist item
var alarm_system: AlarmSystem = null
var alarm_station: AlarmPullStation = null
var smoke_system: SmokeSystem = null
# Office defaults; the house overrides these in its _init
var alarm_station_pos: Vector3 = Vector3(1.9, 1.3, 5.97)
var alarm_station_rot: Vector3 = Vector3(0, PI, 0)
var light_root_paths: Array = ["OpenOffice", "Entrance", "ConferenceRoom", "ManagerOffice"]
var strobe_positions: Array = [Vector3(0, 2.6, 5.0), Vector3(0, 2.6, -5.0)]
var exit_signs: Array = [[Vector3(0, 2.75, 5.95), PI]]
var smoke_rect: Rect2 = Rect2(-8, -12, 16, 18)
var smoke_ceiling: float = 3.0
var alarm_time: float = -1.0
var call_time: float = -1.0
var first_spray_time: float = -1.0
var wrong_agent_penalty: int = 0
var events: Array = []
var path_samples: PackedVector3Array = PackedVector3Array()
var path_timer: float = 0.0

func _ready():
	GameSettings.power_on = true
	Employee.alt_exit_open = false
	_setup_player_mode()
	_spawn_city()
	_spawn_all_objects()
	_setup_hud()
	_connect_signals()
	_spawn_employees()
	start_scenario()
	if not XRMode.active:
		add_child(PauseMenu.new())          # Esc

## The scene carries both rigs. Keep the one that matches XRMode (headset / simulator -> XROrigin3D,
## otherwise the keyboard & mouse Player) and remove the other so only one camera and body exist.
func _setup_player_mode() -> void:
	var desktop_player := get_node_or_null("Player")
	var xr_rig := get_node_or_null("XROrigin3D")
	if XRMode.active:
		if desktop_player:
			remove_child(desktop_player)
			desktop_player.queue_free()
		if not XRMode.using_simulator:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)      # the Player had captured it in its _ready
		player = xr_rig
	else:
		if xr_rig:
			remove_child(xr_rig)
			xr_rig.queue_free()
		player = desktop_player

func _spawn_city() -> void:
	var city = CityBackdrop.new()
	city.name = "CityBackdrop"
	add_child(city)
	city.ground_holes = Stairwell.HOLES                     # shafts for the fire stairwell
	city.build(truck_route, _ambulance_route())

	var exterior = OfficeExterior.new()
	exterior.name = "OfficeExterior"
	add_child(exterior)
	exterior.build()

func _spawn_all_objects() -> void:
	# --- WALL-MOUNTED FIRE EXTINGUISHERS ---
	# Walls in office_room.gd:
	#   Left wall  centre X = -10, inner face X = -9.75
	#   Right wall centre X = +10, inner face X = +9.75
	#   Front wall centre Z = +6,  inner face Z = +5.75
	# Extinguisher cylinder radius = 0.09, so body centre = face + 0.09 = ±9.64 / +5.64
	# We also add a small wall-bracket offset (+0.04) to keep the mesh fully clear.

	# Right wall — mid-room
	_create_wall_extinguisher(
		Vector3(7.86, 1.4, -1.0),   # bracket flush against east wall inner face (x=8.0)
		Vector3(0, -PI / 2, 0),     # face inward (-X)
		FireExtinguisher.ExtType.CO2
	)

	# Left wall — mid-room
	_create_wall_extinguisher(
		Vector3(-7.86, 1.4, -1.0),  # west wall inner face (x=-8.0)
		Vector3(0, PI / 2, 0),      # face inward (+X)
		FireExtinguisher.ExtType.POWDER
	)

	# Near entrance — front wall, left side
	_create_wall_extinguisher(
		Vector3(-3.0, 1.4, 5.86),   # south wall inner face (z=6.0)
		Vector3(0, PI, 0)            # face into room (-Z)
	)

	# Near entrance — front wall, right side
	_create_wall_extinguisher(
		Vector3(3.0, 1.4, 5.86),
		Vector3(0, PI, 0)
	)

	# --- Fire scenario: burnt CPU -> paper on the neighbouring desks ---
	# Uses the existing workstations in the open office. The CPU tower is the
	# workstation's pedestal; the fire spreads to paper sheets left on the next
	# two desks (placed on the desktop right beside the pedestal).
	var desks = get_node_or_null("OpenOffice/Desks")
	if desks:
		var cpu_desk = desks.get_node_or_null("WS_R1S1")
		if cpu_desk:
			var pedestal = cpu_desk.get_node_or_null("Pedestal")
			if pedestal:
				var char_mat = StandardMaterial3D.new()
				char_mat.albedo_color = Color(0.06, 0.05, 0.05)
				char_mat.roughness = 0.9
				pedestal.material_override = char_mat
			cpu_hazard = _create_hazard("Burnt CPU", cpu_desk.global_position + Vector3(0.4, 0.3, 0.06), true, false, "C")

		# Paper sheets on the desks the fire can spread to, in spread order
		for desk_name in ["WS_R1S2", "WS_R1S3"]:
			var desk = desks.get_node_or_null(desk_name)
			if desk:
				var paper_pos = _add_paper_stack(desk)
				spread_chain.append(_create_hazard("Burning Papers", paper_pos, false, false))

	# --- Main entrance door (existing leaves, now openable) ---
	var door_l = get_node_or_null("Entrance/Structure/SolidDoor_L")
	var door_r = get_node_or_null("Entrance/Structure/SolidDoor_R")
	if door_l and door_r:
		main_door = MainDoor.new()
		main_door.name = "MainDoor"
		add_child(main_door)
		main_door.global_position = Vector3(0, 1.2, 6.06)
		main_door.setup(door_l, door_r)

	# --- Emergency telephone: the existing phone on the reception desk ---
	var desk_phone = get_node_or_null("Entrance/ReceptionDesk/DeskTelephone")
	if desk_phone:
		reception_phone = _create_emergency_phone(desk_phone.global_position + Vector3(0, 0.15, 0), Vector3.ZERO, false)

	_build_safety_systems()
	_build_stairwell()

## Level 1: chained emergency stairwell recessed into the north-west corner; the crowbar opens the way.
func _build_stairwell() -> void:
	stairwell = Stairwell.new()
	stairwell.name = "Stairwell"
	add_child(stairwell)
	stairwell.build(get_node_or_null("OpenOffice/Structure/WallW"))
	stairwell.door.pried.connect(_on_stairwell_pried)
	# Backup CO2 extinguisher and an emergency wall phone inside
	_create_wall_extinguisher(Vector3(-9.0, 1.4, -11.28), Vector3(0, 0, 0), FireExtinguisher.ExtType.CO2)
	_create_emergency_phone(Vector3(-9.4, 1.25, -8.76), Vector3(0, PI, 0), true, true)
	level_hint = "The fire-exit stairwell (north-west corner) is chained shut: pry it open with the crowbar [2] for a second way out."

func _on_stairwell_pried() -> void:
	stairwell_opened = true
	log_event("Forced the fire-exit stairwell with the crowbar")
	if hud:
		hud.show_alert("🔓 Stairwell door forced open! Lead people into the stairwell: it is smoke-free.", false, 5.0)

func _create_wall_extinguisher(pos: Vector3, rot: Vector3, type: FireExtinguisher.ExtType = FireExtinguisher.ExtType.FOAM) -> FireExtinguisher:
	var ext = FireExtinguisher.new()
	ext.ext_type = type
	ext.position = pos
	ext.rotation = rot
	ext.freeze = true
	add_child(ext)
	return ext

## Adds a small stack of paper sheets on a desktop; returns the world position for its fire.
func _add_paper_stack(desk: Node3D) -> Vector3:
	var paper_mat = StandardMaterial3D.new()
	paper_mat.albedo_color = Color(0.96, 0.96, 0.92)
	for i in range(4):
		var sheet = MeshInstance3D.new()
		var box = BoxMesh.new()
		box.size = Vector3(0.21, 0.004, 0.297)
		sheet.mesh = box
		sheet.material_override = paper_mat
		sheet.position = Vector3(-0.38 + i * 0.01, 0.742 + i * 0.004, 0.0)
		sheet.rotation_degrees.y = i * 7.0 - 10.0
		desk.add_child(sheet)
	return desk.global_position + Vector3(-0.38, 0.5, 0.0)

func _create_hazard(hname: String, pos: Vector3, start_burning: bool, with_base_mesh: bool = true, fire_class: String = "A") -> FireHazard:
	var hazard = FireHazard.new()
	hazard.fire_class = fire_class
	hazard.show_base_mesh = with_base_mesh
	hazard.hazard_name = hname
	hazard.is_burning = start_burning
	hazard.position = pos
	add_child(hazard)
	return hazard

func _create_emergency_phone(pos: Vector3, rot: Vector3, with_visuals: bool = true, with_bracket: bool = true) -> EmergencyPhone:
	var phone = EmergencyPhone.new()
	phone.build_visuals = with_visuals
	phone.wall_bracket = with_bracket
	phone.position = pos
	phone.rotation = rot
	phone.phone_used.connect(_on_phone_used)
	phone.number_dialed.connect(_on_number_dialed)      # VR keypad; the desktop dials through the HUD
	add_child(phone)
	return phone

func _setup_hud() -> void:
	if not hud:
		if XRMode.active and player:
			# No 2D screen in a headset: the HUD scene is drawn onto a laser-clickable panel that
			# floats in front of the player (XRPlayer keeps it there).
			hud_panel = VRPanel.create(hud_scene, Vector2(1280, 720), Vector2(1.6, 0.9), true)
			hud_panel.name = "HUDPanel"
			add_child(hud_panel)
			hud = hud_panel.get_scene_instance() as HUD
			player.set_hud(hud, hud_panel)
		else:
			hud = hud_scene.instantiate()
			add_child(hud)
		hud.set_map_routes(truck_route, _ambulance_route(), map_rect, map_parts)
		hud.restart_requested.connect(restart_scenario)
		hud.next_level_requested.connect(_on_next_level)
		hud.number_dialed.connect(_on_number_dialed)
		hud.menu_requested.connect(_on_menu_requested)

func _connect_signals() -> void:
	if player:
		if not player.burn_state_changed.is_connected(_on_player_burn_changed):
			player.burn_state_changed.connect(_on_player_burn_changed)

	for ext in get_tree().get_nodes_in_group("fire_extinguishers"):
		if ext is FireExtinguisher:
			if not ext.sprayed_foam.is_connected(_on_extinguisher_sprayed):
				ext.sprayed_foam.connect(_on_extinguisher_sprayed)
			if not ext.picked_up.is_connected(_on_extinguisher_picked_up):
				ext.picked_up.connect(_on_extinguisher_picked_up)
			if not ext.wrong_agent.is_connected(_on_wrong_agent):
				ext.wrong_agent.connect(_on_wrong_agent)
			if not ext.pin_pulled_signal.is_connected(_on_pin_pulled):
				ext.pin_pulled_signal.connect(_on_pin_pulled)
			if not ext.spray_blocked.is_connected(_on_spray_blocked):
				ext.spray_blocked.connect(_on_spray_blocked)

	for hazard in get_tree().get_nodes_in_group("fire_hazards"):
		if hazard is FireHazard:
			if not hazard.fire_extinguished.is_connected(_on_hazard_extinguished):
				hazard.fire_extinguished.connect(_on_hazard_extinguished)

	for node in get_tree().get_nodes_in_group("interactables"):
		if node is MainDoor and not node.backdraft.is_connected(_on_backdraft):
			node.backdraft.connect(_on_backdraft)

func start_scenario() -> void:
	elapsed_time = 0.0
	score = 1000
	extinguished_count = 0
	burn_contacts = 0
	burn_contact_time = 0.0
	total_spray_time = 0.001
	effective_spray_time = 0.001
	is_scenario_complete = false
	emergency_called = false
	alarm_time = -1.0
	call_time = -1.0
	first_spray_time = -1.0
	wrong_agent_penalty = 0
	ambulance_called = false
	ambulance_call_time = -1.0
	first_collapse_time = -1.0
	medical_collapsed_total = 0
	medical_saved = 0
	medical_fatalities = 0
	patients_loaded.clear()
	patients_in_transit = 0
	hospital_delivered = 0
	_treating = false
	_stretcher_moving = false
	_carried_victim = null
	_all_clear_said = false
	_departing = false
	_depart_warned = false
	_first_load_time = -1.0
	power_cut_time = -1.0
	backdraft_count = 0
	backdraft_penalty = 0
	_forced_blackout = false
	_blackout_done = false
	_eta_said.clear()
	events.clear()
	path_samples = PackedVector3Array()
	path_timer = 0.0
	_recount_hazards()
	if cpu_hazard:
		log_event("Fire started: %s" % cpu_hazard.hazard_name)
	if alarm_system:
		alarm_system.start_detector()
	if hud:
		var start_hint := "🔥 Fire detected! Pull the alarm, take the RIGHT extinguisher (check the fire class) & call 101!"
		if XRMode.active:
			start_hint = "🔥 Fire! Touch the alarm lever, GRIP the RIGHT extinguisher, pull its pin with your free hand & dial 101 on the phone!"
		if GameSettings.realistic():
			start_hint = "🔥 Fire detected."                # no guidance in Realistic
		elif level_hint != "":
			start_hint += "\n" + level_hint
		hud.show_alert(start_hint, false, 9.0)

func _process(delta: float) -> void:
	_separate_people()
	if alarm_system and hud:
		hud.set_alarm_hint(alarm_system.is_sounding())
	if hud and not employees.is_empty():
		var guided := 0
		for e in employees:
			if is_instance_valid(e) and e.state == Employee.State.GUIDED:
				guided += 1
		hud.set_employee_status(employees_rescued, employees.size(), employees_down, guided, people_noun)
	if truck and hud:
		hud.update_truck_map(truck.position, truck.remaining_time(), truck.remaining_distance())

	if is_scenario_complete:
		return

	elapsed_time += delta
	_update_fire_spread(delta)
	if player:
		path_timer += delta
		if path_timer >= 0.5:
			path_timer = 0.0
			path_samples.append(player.global_position)
	_recount_hazards()

	if player and player.is_touching_fire:
		burn_contact_time += delta

	var time_penalty  = int(elapsed_time * 4.0)
	var burn_penalty  = int(burn_contact_time * 80.0)
	var smoke_penalty = int(player.smoke_time * SMOKE_PENALTY_PER_SEC) if player else 0
	# checklist bonuses (alarm, 101 call, distance, smoke, technique) are added in the after-action report
	score = max(0, 1000 + (extinguished_count * 500) - time_penalty - burn_penalty - smoke_penalty - wrong_agent_penalty - backdraft_penalty)
	if GameSettings.sandbox():
		score = 1000 + extinguished_count * 500             # no time / burn / smoke / mistake penalties
	_update_utilities()
	_update_medical()
	_update_level_panel(delta)
	if stairwell and player and stairwell.sheltered(player.global_position):
		player.oxygen = minf(100.0, player.oxygen + 60.0 * delta)          # pressurised, smoke-free air

	var foam_val = 100.0
	if player and player.held_extinguisher:
		foam_val = player.held_extinguisher.capacity

	if hud:
		hud.update_hud(score, elapsed_time, foam_val)
	if player and player.has_method("update_status"):
		player.update_status(score, elapsed_time)         # wrist display in VR

	if fires_remaining == 0 and total_fires > 0:
		_on_scenario_victory()

## Realistic burnout of the building power, and the radio countdown for the fire engine.
func _update_utilities() -> void:
	if GameSettings.realistic() and auto_blackout and not _blackout_done and circuit_breaker \
			and GameSettings.power_on and cpu_hazard and cpu_hazard.is_burning and elapsed_time > BLACKOUT_AFTER:
		_blackout_done = true
		_forced_blackout = true
		circuit_breaker.set_power(false)
		_forced_blackout = false
		if hud:
			hud.show_alert("⚡ ELECTRICAL BURNOUT: building power lost! Use your headlamp [T].", true, 5.0)
	if truck and not _eta_said.has("done"):
		var eta: float = truck.remaining_time()
		for m in [30, 10]:
			if eta <= m and not _eta_said.has(m):
				_eta_said[m] = true
				_radio_say("📻 DISPATCH: Engine 3 is %d seconds out. Hold your position." % m)

func _radio_say(text: String) -> void:
	if hud:
		hud.show_alert(text, false, 4.0)
	if _radio == null:
		_radio = AudioStreamPlayer.new()
		_radio.stream = _make_radio_stream()
		_radio.volume_db = -8.0
		add_child(_radio)
	_radio.play()

## Walkie-talkie squelch: a two-tone chirp followed by a burst of static, generated in code.
func _make_radio_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := int(MIX_RATE * 0.7)
	var samples := PackedByteArray()
	samples.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var v := 0.0
		if t < 0.12:
			v = sin(TAU * 1400.0 * t) * 0.35
		elif t < 0.24:
			v = sin(TAU * 1000.0 * t) * 0.35
		elif t < 0.55:
			v = (randf() * 2.0 - 1.0) * 0.22 * (1.0 - (t - 0.24) / 0.31)
		samples.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = samples
	return wav

# ------------------------------------------------------------------ breaker + backdraft

func _on_power_changed(on: bool) -> void:
	GameSettings.power_on = on
	if on:
		if alarm_system:
			alarm_system.power_restore()
		log_event("Main power restored")
		if hud:
			hud.show_alert("Power restored.", false, 3.0)
		return
	if alarm_system:
		alarm_system.power_cut()
	if power_cut_time < 0.0 and not _forced_blackout:
		power_cut_time = elapsed_time
	log_event("Building power lost" if _forced_blackout else "Main power isolated at the breaker")
	# Electrical arcs die with the supply
	var killed := 0
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning and h.has_meta("arc"):
			h.extinguish_completely()
			killed += 1
	if hud and not _forced_blackout:
		var msg := "⚡ Power isolated. Emergency lighting only: use your headlamp [T]."
		if killed > 0:
			msg = "⚡ Power isolated: the electrical arcs are dead. Headlamp [T] for the dark."
		hud.show_alert(msg, false, 4.5)

func _on_backdraft(door: MainDoor) -> void:
	if not GameSettings.realistic():
		# Normal / Sandbox: a rush of smoke and heat as a warning, no explosion
		log_event("Opened a hot door (no backdraft outside Realistic mode)")
		if smoke_system:
			smoke_system.level = maxf(smoke_system.floor_limit, smoke_system.level - 0.3)
		if hud:
			hud.show_alert("🔥 The room behind was superheated: smoke rolls out. In REALISTIC mode that is a backdraft! Check doors with [F] and stay low.", false, 5.0)
		return
	backdraft_count += 1
	log_event("Backdraft: opened a hot door" + (" (unchecked)" if not door.checked else ""))
	var crouched: bool = player != null and bool(player.get("is_crouching"))
	_spawn_fireball(door.global_position + Vector3(0, 0.6, 0))
	if smoke_system:
		smoke_system.level = maxf(smoke_system.floor_limit, smoke_system.level - 0.6)
	if spread_index < spread_chain.size():
		spread_chain[spread_index].ignite()
		spread_index += 1
	if crouched:
		if hud:
			hud.flash_screen(Color(1.0, 0.55, 0.1))
			hud.show_alert("💥 BACKDRAFT! You stayed low: the blast rolls over your head.", false, 4.0)
		return
	burn_contact_time += 1.5
	if not door.checked:
		backdraft_penalty += 100
	if player and player.has_method("knockback"):
		var away: Vector3 = player.global_position - door.global_position
		away.y = 0.0
		player.knockback(away.normalized() * 9.0)
	if hud:
		hud.flash_screen(Color(1.0, 0.5, 0.05))
		hud.show_alert("💥 BACKDRAFT! Never open a hot door standing up: crouch and check it with [F] first.", true, 5.0)

func _spawn_fireball(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 60
	p.lifetime = 1.1
	p.spread = 180.0
	p.direction = Vector3(0, 0, 1)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, 0.6, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.1, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	p.mesh = mesh
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

func _update_fire_spread(delta: float) -> void:
	if spread_index >= spread_chain.size():
		return
	var source: FireHazard = cpu_hazard if spread_index == 0 else spread_chain[spread_index - 1]
	if not source or not source.is_burning:
		spread_timer = 0.0  # spread stops once the source fire is put out
		return
	spread_timer += delta
	if spread_timer >= SPREAD_DELAY * GameSettings.spread_delay_scale():
		spread_chain[spread_index].ignite()
		spread_index += 1
		spread_timer = 0.0
		log_event("Fire spread to: %s" % spread_chain[spread_index - 1].hazard_name)
		if hud:
			hud.show_alert(spread_message, false, 3.0)

func _recount_hazards() -> void:
	var hazards = get_tree().get_nodes_in_group("fire_hazards")
	total_fires = hazards.size()
	var remaining = 0
	for h in hazards:
		if h is FireHazard and h.is_burning:
			remaining += 1
	fires_remaining = remaining

func _on_extinguisher_sprayed(delta: float, hit_fire: bool) -> void:
	total_spray_time += delta
	if first_spray_time < 0.0:
		first_spray_time = elapsed_time
	if hit_fire:
		effective_spray_time += delta

func _on_extinguisher_picked_up(_ext: FireExtinguisher) -> void:
	if hud:
		hud.show_alert("🧯 Extinguisher equipped! Hold [Left Click] to spray!", false, 3.0)

func _on_hazard_extinguished(hazard: FireHazard) -> void:
	log_event("Fire out: %s (%s)" % [hazard.hazard_name, "firefighters" if hazard.get_meta("by_firefighter", false) else "you"])
	if hazard.get_meta("by_firefighter", false):
		if hud:
			hud.show_alert("🚒 Firefighters put out: %s" % hazard.hazard_name, false, 2.5)
		return
	extinguished_count += 1
	if hud:
		hud.show_alert("✅ %s EXTINGUISHED! +500 PTS" % hazard.hazard_name.to_upper(), false, 2.5)

func _on_player_burn_changed(is_burning: bool) -> void:
	if is_burning:
		burn_contacts += 1

func _on_menu_requested() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")

func _on_phone_used() -> void:
	emergency_called = true

## Only 101 does anything; every other number is ignored.
func _on_number_dialed(number: String) -> void:
	if number == "108":                          # 108 is the medical number; 101 stays fire only
		_request_ambulance()
		return
	if number != "101" or not reception_phone or reception_phone.has_been_called:
		return
	reception_phone.call_emergency()
	call_time = elapsed_time
	log_event("Called emergency services (101)")
	if hud:
		hud.hide_dial_pad()
		hud.show_emergency_call_dialog()
	_dispatch_fire_truck()
	_radio_say("📻 DISPATCH: Copy that, caller. Engine 3 dispatched, ETA %d seconds. Stay clear and keep people out." % int(TRUCK_TRAVEL_TIME))

func _dispatch_fire_truck() -> void:
	if truck:
		return
	truck = FireTruck.new()
	add_child(truck)
	truck.arrived.connect(_on_truck_arrived)
	truck.start(truck_route, TRUCK_TRAVEL_TIME)
	if hud:
		hud.show_truck_map(truck_route, map_rect)

func _on_truck_arrived() -> void:
	log_event("Fire truck arrived")
	if hud:
		hud.set_truck_arrived()
		hud.show_alert("🚒 Firefighters have arrived and are entering the building!", false, 5.0)
	_deploy_firefighters()

## Where firefighter i steps out. Apartment: they arrive by the lift at the 4th-floor corridor.
func _firefighter_spawn_pos(i: int) -> Vector3:
	return truck.global_position + Vector3(-1.9 + i * 3.8, 0, -3.7)

## Where paramedic i appears when the ambulance parks, and where the stretcher waits.
func _paramedic_spawn_pos(i: int) -> Vector3:
	return ambulance.global_transform * Vector3(-0.5 + i * 1.0, 0, 3.4)

func _triage_home(route: Array) -> Vector3:
	return route.back() + Vector3(3.6, 0, 5.4)              # beside the road, so the ambulance never drives through it

func _deploy_firefighters() -> void:
	if not firefighters.is_empty() or not truck:
		return
	for i in range(FIREFIGHTER_COUNT):
		var ff = Firefighter.new()
		ff.door = main_door
		ff.entry_route = firefighter_entry_route
		ff.aisle_z = firefighter_aisle_z
		ff.offset_x = -0.6 + i * 1.2
		ff.start_delay = i * 1.2
		add_child(ff)
		# Step out at the front corners of the truck
		ff.global_position = _firefighter_spawn_pos(i)
		firefighters.append(ff)

func _on_scenario_victory() -> void:
	is_scenario_complete = true
	log_event("All fires out")
	if alarm_system:
		alarm_system.silence()
	var report = _build_report()
	score = report.final_score
	report["extra"] = []
	if int(report.get("medical_penalty", 0)) > 0:
		report.extra.append("☠ -%d pts: casualty untreated / fatal asphyxiation (x%d)" % [report.medical_penalty, report.casualties_lost])
	elif medical_saved > 0:
		report.extra.append("🚑 Lives saved by medical response: %d" % medical_saved)
	if GameSettings.sandbox():
		report.extra.append("Sandbox: this run is not saved.")
	else:
		var saved := SaveSystem.record(level_id, report.final_score, report.grade_letter, report.time_text)
		if saved.new_best:
			report.extra.append("★ New best for this level!")
		if saved.unlocked != "":
			report.extra.append("🔓 Unlocked: %s" % saved.unlocked)
	_next_scene = SaveSystem.next_scene(level_id)        # any completion opens the next level
	report["next_scene"] = _next_scene
	if hud:
		hud.show_after_action_report(report)

## Hook for levels with extra state (hot doors, clean-agent system ...).
func _on_restart() -> void:
	pass

func _on_next_level() -> void:
	if _next_scene != "":
		get_tree().change_scene_to_file(_next_scene)

func restart_scenario() -> void:
	if player:
		if player.get("toolbelt"):
			player.toolbelt.reset()
		if player.held_extinguisher:
			player._drop_held_extinguisher()
		if player.has_method("reset_position"):
			player.reset_position(Vector3(0, 0, 3))       # VR: the origin sits on the floor
		else:
			player.global_position = Vector3(0, 1, 3)

	spread_index = 0
	spread_timer = 0.0
	for hazard in get_tree().get_nodes_in_group("fire_hazards"):
		if hazard is FireHazard:
			if hazard == cpu_hazard:
				hazard.ignite()
			elif hazard.is_burning:
				hazard.extinguish_completely()

	for ext in get_tree().get_nodes_in_group("fire_extinguishers"):
		if ext is FireExtinguisher:
			ext.reset_state()

	for phone in get_tree().get_nodes_in_group("interactables"):
		if phone is EmergencyPhone:
			phone.has_been_called = false
			phone.ambulance_called = false

	for ff in firefighters:
		if is_instance_valid(ff):
			ff.queue_free()
	firefighters.clear()
	for hazard in get_tree().get_nodes_in_group("fire_hazards"):
		if hazard.has_meta("by_firefighter"):
			hazard.remove_meta("by_firefighter")
	if main_door:
		main_door.close(true)
	if truck:
		truck.queue_free()
		truck = null
	if _stretcher_tween:
		_stretcher_tween.kill()
	_stretcher_run += 1
	for node in get_tree().get_nodes_in_group("interactables"):
		if node is JammedDoor:
			node.reset()
	if stairwell:
		stairwell.reset()
	stairwell_opened = false
	stairwell_rescues = 0
	for node in [ambulance, triage, triage_canopy]:
		if is_instance_valid(node):
			node.queue_free()
	for pm in paramedics:
		if is_instance_valid(pm):
			pm.queue_free()
	ambulance = null
	triage = null
	triage_canopy = null
	paramedics.clear()
	if hud:
		hud.hide_truck_map()
		hud.hide_pass_state()
	if alarm_system:
		alarm_system.reset()
	if alarm_station:
		alarm_station.reset()
	GameSettings.power_on = true
	if circuit_breaker:
		circuit_breaker.reset()
	if smoke_system:
		smoke_system.reset()
	_on_restart()
	if player:
		player.oxygen = 100.0
		player.smoke_time = 0.0
	_spawn_employees()

	start_scenario()

# ------------------------------------------------------ safety systems + after-action report

func log_event(text: String) -> void:
	events.append({"t": elapsed_time, "text": text})

func _fmt_time(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

## Alarm pull station, alarm/emergency lighting and the smoke layer.
func _build_safety_systems() -> void:
	alarm_station = AlarmPullStation.new()
	alarm_station.name = "AlarmPullStation"
	alarm_station.position = alarm_station_pos
	alarm_station.rotation = alarm_station_rot
	alarm_station.alarm_pulled.connect(_on_alarm_pulled)
	add_child(alarm_station)

	alarm_system = AlarmSystem.new()
	alarm_system.name = "AlarmSystem"
	add_child(alarm_system)
	var roots: Array = []
	for p in light_root_paths:
		roots.append(get_node_or_null(p))
	alarm_system.setup(roots, strobe_positions, exit_signs)

	smoke_system = SmokeSystem.new()
	smoke_system.name = "SmokeSystem"
	add_child(smoke_system)
	smoke_system.setup(smoke_rect, smoke_ceiling)

	circuit_breaker = CircuitBreaker.new()
	circuit_breaker.name = "CircuitBreaker"
	circuit_breaker.position = breaker_pos
	circuit_breaker.rotation = breaker_rot
	circuit_breaker.power_changed.connect(_on_power_changed)
	add_child(circuit_breaker)

func _on_alarm_pulled() -> void:
	if alarm_time < 0.0:
		alarm_time = elapsed_time
	log_event("Fire alarm pulled")
	alarm_system.activate()
	if hud:
		hud.show_alert("🚨 FIRE ALARM ACTIVATED — emergency lighting on. Call 101!", false, 5.0)

func _on_pin_pulled() -> void:
	log_event("Safety pin pulled")
	if hud:
		hud.show_alert("P — Pin pulled. Now AIM at the base of the fire and squeeze.", false, 3.0)

func _on_spray_blocked() -> void:
	if hud:
		hud.show_alert("The safety pin is still in — press [R] to pull it first.", false, 2.5)

func _on_wrong_agent(_hazard: FireHazard, fire_class: String) -> void:
	wrong_agent_penalty += WRONG_AGENT_PENALTY
	if fire_class == "C":
		log_event("Wrong agent: foam on an electrical fire (shock)")
		if hud:
			hud.show_alert("⚡ ELECTRIC SHOCK! Never use water/foam on electrical fires — use CO2 or dry powder!", false, 5.0)
			hud.flash_screen(Color(0.6, 0.8, 1.0))
	else:
		log_event("Wrong agent: foam on a grease fire (flare-up)")
		if hud:
			hud.show_alert("🔥 GREASE FLARE-UP! Water/foam spreads a grease fire — use CO2 or dry powder!", false, 5.0)
			hud.flash_screen(Color(1.0, 0.45, 0.1))

func _build_report() -> Dictionary:
	var hit_t := 0.0
	var base_t := 0.0
	var sweep_t := 0.0
	var close_t := 0.0
	var wrong := 0
	var foam_used := 0.0
	for ext in get_tree().get_nodes_in_group("fire_extinguishers"):
		if ext is FireExtinguisher:
			hit_t += ext.stat_hit_time
			base_t += ext.stat_base_time
			sweep_t += ext.stat_sweep_time
			close_t += ext.stat_close_time
			wrong += ext.stat_wrong_agent
			foam_used = max(foam_used, ext.max_capacity - ext.capacity)
	var eff = clamp(effective_spray_time / total_spray_time, 0.0, 1.0)
	var base_ratio = base_t / hit_t if hit_t > 0.01 else 0.0
	var sweep_ratio = sweep_t / base_t if base_t > 0.01 else 0.0
	var smoke_s = player.smoke_time if player else 0.0

	var items: Array = []

	# 1. Alarm first
	var alarm_ok = alarm_time >= 0.0 and (first_spray_time < 0.0 or alarm_time <= first_spray_time)
	var alarm_note = ""
	if alarm_time < 0.0:
		alarm_note = "You never pulled the fire alarm."
	elif not alarm_ok:
		alarm_note = "Pulled only after you had started fighting the fire."
	items.append({"label": "Sounded the fire alarm first", "ok": alarm_ok, "points": 200 if alarm_ok else 0, "max": 200, "note": alarm_note})

	# 2. Called 101 promptly
	var call_ok = call_time >= 0.0 and call_time <= CALL_DEADLINE
	var call_note = ""
	if call_time < 0.0:
		call_note = "Emergency services were never called."
	elif not call_ok:
		call_note = "Called after %s (target: within %d s)." % [_fmt_time(call_time), int(CALL_DEADLINE)]
	items.append({"label": "Called emergency services (101) promptly", "ok": call_ok, "points": 300 if call_ok else 0, "max": 300, "note": call_note})

	# 3. Safe distance while spraying
	var dist_ok = hit_t > 0.5 and close_t / hit_t <= 0.15
	var dist_note = ""
	if hit_t <= 0.5:
		dist_note = "No extinguisher spray time recorded."
	elif not dist_ok:
		dist_note = "%d%% of your spraying was closer than %.1f m." % [int(close_t / hit_t * 100.0), FireExtinguisher.CLOSE_DISTANCE]
	items.append({"label": "Kept a safe distance (2-3 m)", "ok": dist_ok, "points": 150 if dist_ok else 0, "max": 150, "note": dist_note})

	# 4. Stayed below the smoke line
	var smoke_ok = smoke_s <= 3.0
	var smoke_note = "" if smoke_ok else "%d s spent with your head in the smoke." % int(smoke_s)
	items.append({"label": "Stayed below the smoke line", "ok": smoke_ok, "points": 150 if smoke_ok else 0, "max": 150, "note": smoke_note})

	# 5. Efficiency and foam economy
	var economy = clamp(1.0 - foam_used / 100.0, 0.0, 1.0) if hit_t > 0.01 else 0.0
	var tech_points = int(200.0 * (0.6 * eff + 0.4 * economy)) if hit_t > 0.01 else 0
	var tech_ok = tech_points >= 100
	items.append({"label": "Extinguishing efficiency & foam economy", "ok": tech_ok, "points": tech_points, "max": 200,
			"note": "" if hit_t > 0.01 else "No extinguisher used by you."})

	# 6. Led everyone to safety
	if not employees.is_empty():
		var total = employees.size()
		var inside = total - employees_rescued - employees_down
		var all_ok = employees_rescued == total
		var people_note = ""
		if not all_ok:
			var parts: Array = []
			if inside > 0:
				parts.append("%d still inside" % inside)
			if employees_down > 0:
				parts.append("%d collapsed in smoke or fire" % employees_down)
			people_note = "%d of %d %s got out (%s)." % [employees_rescued, total, people_noun, ", ".join(parts)]
		var people_points = max(0, int(300.0 * employees_rescued / total) - 100 * employees_down)
		items.append({"label": "Led everyone to safety", "ok": all_ok, "points": people_points, "max": 300, "note": people_note})

	# Medical response (only when someone actually collapsed)
	var medical_penalty := 0
	if first_collapse_time >= 0.0:
		var lost := medical_fatalities
		for e in employees:
			if is_instance_valid(e) and e.state == Employee.State.DOWN:
				lost += 1                              # still lying inside at the end: untreated
		medical_penalty = 0 if GameSettings.sandbox() else MEDICAL_PENALTY * lost
		var saved_pts := int(300.0 * medical_saved / maxf(float(medical_collapsed_total), 1.0))
		var all_saved := medical_saved >= medical_collapsed_total
		var saved_note := ""
		if not all_saved:
			saved_note = "%d of %d casualties reached the paramedics in time." % [medical_saved, medical_collapsed_total]
			if not ambulance_called:
				saved_note += " No ambulance was ever called."
		items.append({"label": "Ambulance summoned & victim stabilized", "ok": all_saved, "points": saved_pts, "max": 300, "note": saved_note})
		var gap := ambulance_call_time - first_collapse_time
		var prompt_ok := ambulance_called and gap <= MEDICAL_CALL_DEADLINE
		var prompt_note := ""
		if not ambulance_called:
			prompt_note = "Dial 108 as soon as someone collapses."
		elif not prompt_ok:
			prompt_note = "Ambulance requested %d s after the collapse (target: within %d s)." % [int(gap), int(MEDICAL_CALL_DEADLINE)]
		items.append({"label": "Prompt medical emergency call (< 45 s)", "ok": prompt_ok, "points": 150 if prompt_ok else 0, "max": 150, "note": prompt_note})
		var delivered := hospital_delivered + (patients_in_transit if _departing else 0)
		var hosp_pts := int(500.0 * delivered / maxf(float(medical_collapsed_total), 1.0))
		var hosp_note := ""
		if delivered < medical_collapsed_total:
			hosp_note = "%d of %d casualties were driven to City Hospital." % [delivered, medical_collapsed_total]
		items.append({"label": "Patient delivered to City Hospital", "ok": delivered >= medical_collapsed_total, "points": hosp_pts, "max": 500, "note": hosp_note})

	# 7. Utilities: isolate the power before fighting an electrical fire
	var has_electrical := false
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.fire_class == "C":
			has_electrical = true
	if circuit_breaker and has_electrical:
		var iso_ok = power_cut_time >= 0.0 and (first_spray_time < 0.0 or power_cut_time <= first_spray_time)
		items.append({"label": "Isolated the power before fighting the electrical fire", "ok": iso_ok, "points": 200 if iso_ok else 0, "max": 200,
				"note": "" if iso_ok else "The breaker was not thrown before you sprayed (CO2 or powder are still safe live)."})

	# 8. Checked the door for heat
	if has_hot_door:
		var door_ok = backdraft_count == 0
		items.append({"label": "Did not open a hot door into a backdraft", "ok": door_ok, "points": 150 if door_ok else 0, "max": 150,
				"note": "" if door_ok else "Press [F] to feel a door and stay low before opening a hot one."})

	# 9. Level 1: forced the chained fire-exit stairwell and used it as a second escape route
	if stairwell:
		var stair_ok := stairwell_opened and stairwell_rescues > 0
		items.append({"label": "Forced emergency stairwell with crowbar & secured alternate escape route", "ok": stair_ok,
				"points": 200 if stair_ok else 0, "max": 200,
				"note": "" if stair_ok else ("Lead at least one person into the stairwell." if stairwell_opened else "Pry the chained stairwell door with the crowbar [2].")})

	var bonus := 0
	var checks_ok := 0
	for it in items:
		bonus += it.points
	for i in range(4):
		if items[i].ok:
			checks_ok += 1

	var letter := "F"
	if checks_ok == 4 and tech_ok and employees_down == 0:
		letter = "S"
	elif checks_ok >= 3:
		letter = "A"
	elif checks_ok >= 2:
		letter = "B"
	elif checks_ok >= 1:
		letter = "C"
	var grade: String = {"S": "S  —  EXCELLENT", "A": "A  —  VERY GOOD", "B": "B  —  PASS", "C": "C  —  NEEDS PRACTICE", "F": "F  —  FAILED"}[letter]

	# Timeline (first 10 events) and player path / fire locations for the replay map
	var lines: Array = []
	for e in events:
		if lines.size() >= 10:
			break
		lines.append("%s  %s" % [_fmt_time(e.t), e.text])
	var path = path_samples
	if player:
		path.append(player.global_position)
	var haz: Array = []
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard:
			haz.append({"pos": h.global_position, "name": h.hazard_name})

	return {
		"final_score": maxi(0, score + bonus - medical_penalty),
		"medical_penalty": medical_penalty,
		"casualties_lost": medical_penalty / MEDICAL_PENALTY,
		"grade": grade,
		"grade_letter": letter,
		"time_text": _fmt_time(elapsed_time),
		"items": items,
		"base_pct": int(base_ratio * 100.0),
		"sweep_pct": int(sweep_ratio * 100.0),
		"eff_pct": int(eff * 100.0),
		"foam_used": int(foam_used),
		"wrong": wrong,
		"events": lines,
		"path": path,
		"hazards": haz,
		"building_rect": map_rect,
	}

## Switch the alarm sound off (key X).
func silence_alarm() -> void:
	if alarm_system and alarm_system.is_sounding():
		alarm_system.silence()
		if hud:
			hud.show_alert("🔕 Alarm silenced", false, 2.0)

# ------------------------------------------------------------------ people to rescue

## One entry per person: name, mode (Employee.State), pos, shirt and (for hiders) exit.
func _employee_specs() -> Array:
	var specs: Array = []
	var desks = get_node_or_null("OpenOffice/Desks")
	if desks:
		# Two people hiding under their desks (front of a workstation is local +Z)
		for h in [["Priya", "WS_R1S7", Color(0.75, 0.25, 0.35)], ["Marcus", "WS_R2N3", Color(0.25, 0.45, 0.75)], ["Dana", "WS_R1N4", Color(0.6, 0.35, 0.7)], ["Leo", "WS_R2N6", Color(0.35, 0.55, 0.75)]]:
			var desk = desks.get_node_or_null(h[1])
			if desk:
				var hide_pos: Vector3 = desk.global_transform * Vector3(-0.2, 0.0, -0.12)
				var out_pos: Vector3 = desk.global_transform * Vector3(-0.2, 0.0, 0.95)
				hide_pos.y = 0.0
				out_pos.y = 0.0
				specs.append({"name": h[0], "mode": Employee.State.HIDING, "pos": hide_pos, "exit": out_pos, "shirt": h[2]})
	specs.append({"name": "Aisha", "mode": Employee.State.PANICKING, "pos": Vector3(4.5, 0, 0.2), "shirt": Color(0.9, 0.6, 0.15)})
	specs.append({"name": "Ben", "mode": Employee.State.PANICKING, "pos": Vector3(-5.5, 0, 0.8), "shirt": Color(0.3, 0.65, 0.45)})
	specs.append({"name": "Chen", "mode": Employee.State.FROZEN, "pos": Vector3(0.0, 0, -4.6), "shirt": Color(0.55, 0.4, 0.7)})
	return specs

func _spawn_employees() -> void:
	for e in employees:
		if is_instance_valid(e):
			e.queue_free()
	employees.clear()
	employees_rescued = 0
	employees_down = 0
	var specs = _employee_specs()
	for i in range(specs.size()):
		var s = specs[i]
		var emp = Employee.new()
		emp.emp_name = s.name
		emp.start_state = s.mode
		emp.shirt_color = s.shirt
		emp.wander_rect = employee_wander_rect
		emp.leader = player
		emp.door = main_door
		emp.trapped_door = s.get("trapped_door", null)
		emp.smoke = smoke_system
		emp.assembly_point = Vector3(-7.0 + i * 1.3, 0.0, 9.5)
		if s.has("exit"):
			emp.exit_point = s.exit
			emp.has_exit_point = true
		emp.calmed.connect(_on_employee_calmed)
		emp.rescued.connect(_on_employee_rescued)
		emp.collapsed.connect(_on_employee_collapsed)
		emp.died.connect(_on_employee_died)
		emp.stabilized.connect(_on_employee_stabilized)
		add_child(emp)
		emp.global_position = s.pos
		if emp.has_exit_point:
			emp.face_toward(emp.exit_point)
		employees.append(emp)

func _on_employee_calmed(emp: Employee) -> void:
	log_event("Calmed %s" % emp.emp_name)
	if hud:
		hud.show_alert("%s is following you. Stay low and lead them out through the main door!" % emp.emp_name, false, 4.0)

func _on_employee_rescued(emp: Employee) -> void:
	employees_rescued += 1
	var via_stairs: bool = stairwell != null and stairwell.contains(emp.global_position)
	if via_stairs:
		stairwell_rescues += 1
	log_event("%s reached safety%s" % [emp.emp_name, " (via the stairwell)" if via_stairs else ""])
	if hud:
		hud.show_alert("%s is safe %s!  (%d / %d)" % [emp.emp_name, "in the stairwell" if via_stairs else "outside", employees_rescued, employees.size()], false, 3.0)

func _medical_deadline() -> float:
	if GameSettings.realistic():
		return 60.0
	if GameSettings.sandbox():
		return 180.0
	return 90.0

func _on_employee_collapsed(emp: Employee) -> void:
	employees_down += 1
	medical_collapsed_total += 1
	if first_collapse_time < 0.0:
		first_collapse_time = elapsed_time
	emp.start_critical(_medical_deadline())
	log_event("%s collapsed (smoke / fire)" % emp.emp_name)
	if hud:
		if ambulance_called:
			hud.show_alert("🚨 CASUALTY DOWN: %s collapsed! The ambulance is coming: drag them (hold E) to the triage zone outside!" % emp.emp_name, true, 6.0)
		else:
			hud.show_alert("🚨 CASUALTY DOWN: %s collapsed from smoke! Go to the emergency phone and dial 108, then drag them out (hold E)!" % emp.emp_name, true, 7.0)

func _on_employee_died(emp: Employee) -> void:
	medical_fatalities += 1
	log_event("%s did not survive (no treatment in time)" % emp.emp_name)
	if hud:
		hud.flash_screen(Color(0.4, 0.0, 0.0))
		hud.show_alert("💀 %s did not survive. Casualties need paramedics fast." % emp.emp_name, true, 5.0)

func _on_employee_stabilized(emp: Employee) -> void:
	# A treated casualty counts as rescued, no longer as down
	employees_down = maxi(0, employees_down - 1)
	employees_rescued += 1
	medical_saved += 1
	log_event("%s stabilized by paramedics" % emp.emp_name)
	if hud:
		hud.show_alert("✅ %s is stable: oxygen mask on, pulse steady. Life saved!" % emp.emp_name, false, 5.0)

# ------------------------------------------------------------------ ambulance + paramedics

func _ambulance_route() -> Array:
	# Track 2 (108 ambulance): from City General Hospital in the EAST down its own road, then in along
	# the cross street and parks beside the fire engine. The fire engine (track 1) comes from the WEST.
	var end: Vector3 = truck_route.back()
	var park := Vector3(end.x + 4.5, street_y, end.z)
	return [Vector3(45, street_y, 100), Vector3(45, street_y, 25), Vector3(park.x, street_y, 25), park]

func _outbound_route() -> Array:
	# Same road back to the hospital
	var r: Array = _ambulance_route()
	r.reverse()
	return r

func _request_ambulance() -> void:
	if ambulance_called:
		if hud:
			hud.show_alert("The ambulance is already on its way." if not _departing else "The ambulance is transporting a patient. Dial 108 again once it has returned.", false, 3.0)
		return
	ambulance_called = true
	if ambulance_call_time < 0.0:
		ambulance_call_time = elapsed_time
	if reception_phone:
		reception_phone.ambulance_called = true
	log_event("Called 108 (ambulance)")
	var route := _ambulance_route()
	triage_pos = _triage_home(route)                       # the stretcher's home: behind the ambulance
	ambulance = Ambulance.new()
	ambulance.name = "Ambulance"
	add_child(ambulance)
	ambulance.arrived.connect(_on_ambulance_arrived)
	ambulance.reached_hospital.connect(_on_reached_hospital)
	ambulance.start(route, AMBULANCE_TRAVEL_TIME)
	if hud:
		hud.hide_dial_pad()
		hud.show_ambulance_map(route, map_rect)
	_radio_say("📻 108 EMERGENCY MEDICAL SERVICES: Ambulance dispatched to your coordinates! ETA %d seconds." % int(AMBULANCE_TRAVEL_TIME))

func _on_ambulance_arrived() -> void:
	log_event("Ambulance arrived")
	_arrived_time = elapsed_time
	_all_clear_said = false
	_treating = false
	_stretcher_moving = false
	if is_instance_valid(triage):
		triage.queue_free()
	if is_instance_valid(triage_canopy):
		triage_canopy.queue_free()
	triage_canopy = TriageStation.new()                      # the canopy stays where it is set up
	triage_canopy.name = "TriageCanopy"
	triage_canopy.canopy_only = true
	add_child(triage_canopy)
	triage_canopy.global_position = triage_pos
	triage = TriageStation.new()                             # the stretcher is the only part that moves
	triage.name = "TriageStation"
	add_child(triage)
	triage.global_position = triage_pos
	for i in range(2):
		var pm := Paramedic.new()
		pm.start_delay = 1.5 + i * 1.5
		pm.station_spot = triage_pos + Vector3(-0.55 + i * 1.1, 0, 0.2)
		add_child(pm)
		pm.global_position = _paramedic_spawn_pos(i)
		pm.treatment_done.connect(_on_treatment_done)
		paramedics.append(pm)
	if hud:
		hud.set_ambulance_status("🚑 108 Ambulance has ARRIVED")
	_radio_say("📻 PARAMEDICS: On scene with the stretcher and trauma kit. Scanning for casualties...")

## Where the crew waits for casualties that are still inside: just outside the front door.
func _threshold_pos() -> Vector3:
	var p: Vector3 = firefighter_entry_route[0] if not firefighter_entry_route.is_empty() else Vector3(0, 0, 8)
	return Vector3(p.x, 0, p.z + 2.2)

func _nearest_paramedic(pos: Vector3) -> Paramedic:
	var best: Paramedic = null
	for pm in paramedics:
		if is_instance_valid(pm) and (best == null or pm.global_position.distance_to(pos) < best.global_position.distance_to(pos)):
			best = pm
	return best

## Rolls the stretcher to `spot`; the crew walks with it.
func _move_stretcher(spot: Vector3, then: Callable = Callable()) -> void:
	_move_stretcher_path(_path_to(spot), then)

## Waypoints from the stretcher's current place to `spot`, going through the front door when one
## end is inside the building and the other outside.
func _path_to(spot: Vector3) -> Array:
	spot.y = 0.0                                  # the floor the door is on
	var path: Array = []
	if is_instance_valid(triage) and is_instance_valid(main_door):
		var d: Vector3 = main_door.global_position
		var outer := Vector3(d.x, 0, d.z + 1.6)
		var inner := Vector3(d.x, 0, d.z - 1.6)
		var from_inside: bool = triage.global_position.z < Employee.SAFE_Z
		var to_inside: bool = spot.z < Employee.SAFE_Z
		if from_inside != to_inside:
			if not main_door.is_open:
				main_door.open()
			if to_inside:
				path = [outer, inner]
			else:
				path = [inner, outer]
	path.append(spot)
	return path

var _stretcher_run: int = 0

## Follows `path`: Vector3 waypoints, plus optional steps {"call": level} (bring the lift to a level) and
## {"ride": level} (ride the lift to a level). Scenarios with a lift implement _lift_call / _stretcher_ride.
func _move_stretcher_path(path: Array, then: Callable = Callable()) -> void:
	if not is_instance_valid(triage) or path.is_empty():
		return
	_stretcher_moving = true
	if _stretcher_tween:
		_stretcher_tween.kill()
	_stretcher_run += 1
	var token := _stretcher_run
	for p in path:
		if token != _stretcher_run or not is_instance_valid(triage):
			return
		if p is Dictionary:
			if p.has("call"):
				await _lift_call(int(p["call"]))
			else:
				await _stretcher_ride(int(p["ride"]))
			continue
		var pt: Vector3 = p
		var dv := pt - triage.global_position
		if Vector2(dv.x, dv.z).length() > 0.3:
			triage.rotation.y = PI * 0.5 if absf(dv.x) > absf(dv.z) else 0.0        # long side along the way
		_crew_follow(pt)
		_stretcher_tween = create_tween()
		_stretcher_tween.tween_property(triage, "global_position", pt, maxf(triage.global_position.distance_to(pt) / 2.2, 0.2))
		await _stretcher_tween.finished
	if token != _stretcher_run or not is_instance_valid(triage):
		return
	_stretcher_moving = false
	if then.is_valid():
		then.call()

## People are solid: standing NPCs, paramedics and firefighters push each other apart, and none of them
## can stand inside the ambulance or the fire truck.
const PERSON_RADIUS: float = 0.28

func _separate_people() -> void:
	var people: Array = []
	for e in employees:
		if is_instance_valid(e) and e.visible and e.dragger == null \
				and e.state != Employee.State.DOWN and e.state != Employee.State.STABILIZED and e.state != Employee.State.DEAD:
			people.append(e)
	for pm in paramedics:
		if is_instance_valid(pm):
			people.append(pm)
	for ff in firefighters:
		if is_instance_valid(ff):
			people.append(ff)
	for i in range(people.size()):
		for j in range(i + 1, people.size()):
			var a: Node3D = people[i]
			var b: Node3D = people[j]
			if absf(a.global_position.y - b.global_position.y) > 1.5:
				continue
			var d := a.global_position - b.global_position
			d.y = 0.0
			var dist := d.length()
			if dist < PERSON_RADIUS * 2.0 and dist > 0.001:
				var push := d / dist * (PERSON_RADIUS * 2.0 - dist) * 0.5
				a.global_position += push
				b.global_position -= push
	for v in [ambulance, truck]:
		if not is_instance_valid(v):
			continue
		var half := Vector2(1.2, 2.75) if v == ambulance else Vector2(1.3, 3.5)
		for p in people:
			if v == truck and firefighters.has(p):
				continue                                           # the crew steps out of its own truck
			var l: Vector3 = v.to_local(p.global_position)
			if absf(p.global_position.y - v.global_position.y) > 2.0:
				continue
			var hx := half.x + PERSON_RADIUS
			var hz := half.y + PERSON_RADIUS
			if absf(l.x) < hx and absf(l.z) < hz:
				if hx - absf(l.x) < hz - absf(l.z):
					l.x = signf(l.x if l.x != 0.0 else 1.0) * hx
				else:
					l.z = signf(l.z if l.z != 0.0 else 1.0) * hz
				p.global_position = v.to_global(l)

func _lift_call(_level: int) -> void:
	pass

func _stretcher_ride(_to_level: int) -> void:
	pass

func _crew_follow(pt: Vector3) -> void:
	for i in range(paramedics.size()):
		var pm = paramedics[i]
		if is_instance_valid(pm) and pm.state != Paramedic.State.TREATING:
			pm.global_position.y = pt.y
			pm.station_spot = pt + Vector3(-0.55 + i * 1.1, 0, 0.3)
			pm.state = Paramedic.State.WALKING

func _deliver_victim(emp: Employee) -> void:
	_treating = true
	emp.stabilize()
	emp.global_position = triage.stretcher_top + Vector3(0, -0.28, 0)
	emp.rotation.y = triage.rotation.y
	var best: Paramedic = _nearest_paramedic(emp.global_position)
	if best:
		best.treat(emp)

## CPR and the oxygen mask are done: wheel the stretcher back and load the patient.
func _on_treatment_done(victim: Employee) -> void:
	victim.show_mask()
	_carried_victim = victim
	_radio_say("📻 PARAMEDICS: Patient is breathing, oxygen on. Loading into the ambulance!")
	_move_stretcher(triage_pos, _finish_loading.bind(victim))

func _finish_loading(victim: Employee) -> void:
	_carried_victim = null
	_treating = false
	_load_patient(victim)

func _load_patient(victim: Employee) -> void:
	if not is_instance_valid(victim) or _departing or not is_instance_valid(ambulance):
		return
	victim.visible = false                        # on the gurney inside the ambulance
	patients_loaded.append(victim)
	if _first_load_time < 0.0:
		_first_load_time = elapsed_time
	log_event("%s loaded into the ambulance" % victim.emp_name)
	if hud:
		hud.show_alert("🚑 %s is loaded into the ambulance." % victim.emp_name, false, 3.5)

func _begin_departure() -> void:
	_departing = true
	patients_in_transit = patients_loaded.size()
	_depart_warned = false
	ambulance.close_doors()
	if hud:
		hud.show_map()
	for pm in paramedics:
		if is_instance_valid(pm):
			pm.queue_free()                       # they ride along
	paramedics.clear()
	log_event("Ambulance departed for the hospital with %d patient(s)" % patients_in_transit)
	_radio_say("📻 PARAMEDICS: Doors closed: transporting to City Hospital. Sirens on!")
	get_tree().create_timer(1.3).timeout.connect(_ambulance_leave)

func _ambulance_leave() -> void:
	if not is_instance_valid(ambulance):
		return
	ambulance.depart(_outbound_route(), AMBULANCE_OUTBOUND_TIME)

func _on_reached_hospital() -> void:
	hospital_delivered += patients_in_transit
	patients_in_transit = 0
	patients_loaded.clear()
	_departing = false
	_first_load_time = -1.0
	ambulance_called = false                       # a new 108 call can be made
	if reception_phone:
		reception_phone.ambulance_called = false
	log_event("Patient delivered to City Hospital")
	if is_instance_valid(ambulance):
		ambulance.queue_free()
	ambulance = null
	if hud:
		hud.clear_ambulance_map()
		hud.show_alert("🏥 Patient safely delivered to City Hospital Emergency Ward! (+500 pts)", false, 6.0)

## Casualty clocks + ambulance track on the HUD, and the paramedic crew's behaviour:
##  - a casualty lying OUTSIDE: the stretcher rolls to them and the crew starts CPR + oxygen
##  - a casualty still INSIDE: the crew opens the front door and wheels the stretcher in to them
##  - nobody down: the lead reports "no critical casualties"
## Then the stretcher goes back to the ambulance, the patient is loaded and it drives off.
var _panel_timer: float = 0.0

func _burning_count() -> int:
	var n := 0
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning:
			n += 1
	return n

func _safe_count() -> int:
	var n := 0
	for e in employees:
		if is_instance_valid(e) and e.state == Employee.State.SAFE:
			n += 1
	return n

## Level panel heading; scenarios override this and _level_panel_body().
func _level_panel_title() -> String:
	return "INCIDENT DASHBOARD"

func _level_panel_body() -> String:
	var truck_txt := "en route" if (truck and truck.is_moving) else ("on scene" if truck else "not called")
	var amb := "not called"
	if is_instance_valid(ambulance):
		amb = "en route to hospital" if ambulance.outbound else ("inbound" if ambulance.is_moving else "on scene")
	return "Evacuated: %d / %d
Active fires: %d
Power: %s
101 Fire: %s
108 EMS: %s" % [
		_safe_count(), employees.size(), _burning_count(), "ON" if GameSettings.power_on else "CUT", truck_txt, amb]

func _update_level_panel(delta: float) -> void:
	_panel_timer -= delta
	if _panel_timer > 0.0 or not hud:
		return
	_panel_timer = 0.25
	hud.set_level_panel(_level_panel_title(), _level_panel_body())

func _update_medical() -> void:
	var parts: Array = []
	var parked: bool = is_instance_valid(ambulance) and not ambulance.is_moving and not ambulance.outbound and not _departing
	var victims: Array = []
	for e in employees:
		if is_instance_valid(e) and e.state == Employee.State.DOWN:
			victims.append(e)
			parts.append("🚨 %s  %ds" % [e.emp_name, int(ceil(maxf(e.critical_timer, 0.0)))])
	if is_instance_valid(_carried_victim) and triage:
		_carried_victim.global_position = triage.stretcher_top + Vector3(0, -0.28, 0)   # rides on the stretcher
		_carried_victim.rotation.y = triage.rotation.y
	if parked and triage and not _stretcher_moving and not _treating:
		var handled := false
		for v in victims:
			if Vector2(v.global_position.x - triage.global_position.x, v.global_position.z - triage.global_position.z).length() < 2.4:
				_deliver_victim(v)
				handled = true
				break
		if not handled and not victims.is_empty():
			_send_crew_to(victims[0])
		elif not handled and victims.is_empty() and patients_loaded.is_empty() and medical_collapsed_total == 0 \
				and not _all_clear_said and elapsed_time - _arrived_time > 8.0:
			_all_clear_said = true
			var lead := _nearest_paramedic(triage.global_position)
			if lead:
				lead.say("All clear!", 4.0)
			_radio_say("📻 PARAMEDICS: Triage complete: no critical casualties found. Standing by on precautionary watch.")
	if is_instance_valid(ambulance):
		var text := ""
		if ambulance.is_moving:
			var eta := int(ceil(ambulance.remaining_time()))
			text = ("🚑 Transporting to City Hospital: %ds" if ambulance.outbound else "🚑 108 Ambulance Inbound: %ds") % eta
			parts.append(text)
		if hud:
			hud.update_ambulance_map(ambulance.position, ambulance.outbound, text)
	if parked and patients_loaded.size() > 0 and not _treating:
		var pending := not victims.is_empty()
		var waited := elapsed_time - _first_load_time
		if not pending or waited >= AMBULANCE_WAIT:
			_begin_departure()
		elif waited >= AMBULANCE_WAIT - 10.0 and not _depart_warned:
			_depart_warned = true
			_radio_say("📻 PARAMEDICS: We leave in 10 seconds! Bring the remaining casualties now!")
	if hud:
		hud.set_medical_status("     ".join(parts))

func _send_crew_to(victim: Employee) -> void:
	var outside: bool = victim.global_position.z > Employee.SAFE_Z
	var spot: Vector3 = victim.global_position + Vector3(0, 0, 0.9)     # stop just short of the casualty
	spot.y = 0.0
	if triage.global_position.distance_to(spot) < 1.8:
		return                                    # already there, waiting for the hand-over
	var lead := _nearest_paramedic(triage.global_position)
	if lead:
		lead.say("Casualty outside: moving in!" if outside else "Entering the building with the stretcher!", 4.0)
	if not outside:
		_radio_say("📻 PARAMEDICS: Casualty located inside. Entering with the stretcher and oxygen!")
	_move_stretcher(spot)
