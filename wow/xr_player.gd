class_name XRPlayer
extends XROrigin3D

# The VR counterpart of PlayerController (player.gd): same public surface for main.gd
# (held_extinguisher, oxygen, smoke_time, is_touching_fire, burn_state_changed ...), but driven by
# a headset and two motion controllers.
#
#   Grip (free hand)         pick up an extinguisher
#   Grip (other hand)        grab the yellow pin ring and pull it out (>10 cm)
#   Index trigger (holding)  spray; rhythmic rumble. With the pin still in: buzz + click
#   Index trigger (free)     press / use what the hand touches: alarm, phone, door, people
#   Fingertip touch          pull the alarm lever, tap phone keys
#   Right laser pointer      click menus, the HUD panel and the phone from a distance
#   A / X (holding hand)     pull the pin without the two-hand gesture (accessibility)
#   A / X (free hand)        silence the alarm
#   B / Y                    show / hide the floating HUD panel
#   Menu                     back to the main menu

signal burn_state_changed(is_burning: bool)

const OXYGEN_DRAIN: float = 7.0
const OXYGEN_RECOVER: float = 15.0
const CROUCH_CAMERA_HEIGHT: float = 1.15
const GRAB_RADIUS: float = 0.2
const USE_RADIUS: float = 0.12
const POKE_RADIUS: float = 0.025
const POKE_OFFSET: Vector3 = Vector3(0, 0, -0.1)             # index fingertip, controller space
const PANEL_DISTANCE: float = 1.5
const PANEL_FOLLOW_SPEED: float = 2.5
const SPRAY_PULSE_INTERVAL: float = 0.1

var held_extinguisher: FireExtinguisher = null
var is_touching_fire: bool = false
var is_crouching: bool = false
var oxygen: float = 100.0
var in_smoke: bool = false
var smoke_time: float = 0.0

var hud: HUD = null                  # set by main.gd (it lives on a floating 3D panel in VR)
var hud_panel: Node3D = null

@onready var camera: XRCamera3D = $XRCamera3D
@onready var left_hand: XRController3D = $LeftHand
@onready var right_hand: XRController3D = $RightHand

var burn_detector: Area3D
var burn_shape: CapsuleShape3D
var alarm_player: AudioStreamPlayer
var cough_player: AudioStreamPlayer
var click_player: AudioStreamPlayer3D
var wrist_hud: VRWristHUD
var pointer: Node = null

var _grab_areas: Dictionary = {}     # XRController3D -> Area3D
var _use_areas: Dictionary = {}
var _hand_velocity: Dictionary = {}
var _last_hand_pos: Dictionary = {}
var _pin_hand: XRController3D = null
var _cough_timer: float = 0.0
var _spray_pulse: float = 0.0
var _burn_pulse: float = 0.0
var _panel_yaw: float = 0.0
var _score: int = 0
var _elapsed: float = 0.0
var _wrist_timer: float = 0.0

func _ready() -> void:
	var _body := XRToolsPlayerBody.find_instance(self)
	if _body:
		_body.collision_mask |= NpcBlocker.LAYER | 2            # people, vehicles and the invisible play-area walls
	if not XRMode.active:                 # desktop run: main.gd removes this node, do no work
		set_process(false)
		set_physics_process(false)
		return
	if XRMode.using_simulator:
		camera.current = true             # no headset drives the viewport, so make the camera current by hand
	pointer = right_hand.get_node_or_null("FunctionPointer")
	if pointer:
		pointer.set("collide_with_areas", true)     # lets the laser hit 3D buttons (phone keypad)

	for hand in [left_hand, right_hand]:
		_setup_hand(hand)

	_setup_burn_detector()

	alarm_player = AudioStreamPlayer.new()
	alarm_player.stream = PlayerController._make_alarm_stream()
	add_child(alarm_player)
	cough_player = AudioStreamPlayer.new()
	cough_player.stream = PlayerController._make_cough_stream()
	add_child(cough_player)
	click_player = AudioStreamPlayer3D.new()
	click_player.stream = _make_click_stream()
	add_child(click_player)

	wrist_hud = VRWristHUD.new()
	wrist_hud.name = "WristHUD"
	wrist_hud.position = Vector3(0.0, 0.07, 0.09)
	wrist_hud.rotation_degrees = Vector3(-65, 0, 0)
	left_hand.add_child(wrist_hud)

func _setup_hand(hand: XRController3D) -> void:
	hand.button_pressed.connect(_on_button_pressed.bind(hand))
	hand.button_released.connect(_on_button_released.bind(hand))
	_hand_velocity[hand] = Vector3.ZERO
	_last_hand_pos[hand] = hand.global_position

	# Where the hand can pick things up from
	var grab := Area3D.new()
	grab.name = "GrabArea"
	grab.collision_layer = 0
	grab.collision_mask = 1
	grab.add_child(_sphere_shape(GRAB_RADIUS))
	grab.position = Vector3(0, 0, -0.05)
	hand.add_child(grab)
	_grab_areas[hand] = grab

	# Where the hand can press / use things (world hit areas on layer 1, people on layer 6)
	var use := Area3D.new()
	use.name = "UseArea"
	use.collision_layer = 0
	use.collision_mask = 1 | 32
	use.add_child(_sphere_shape(USE_RADIUS))
	use.position = Vector3(0, 0, -0.06)
	hand.add_child(use)
	_use_areas[hand] = use

	# Fingertip: touching an XRButton3D presses it
	var poke := Area3D.new()
	poke.name = "PokeArea"
	poke.collision_layer = 0
	poke.collision_mask = XRButton3D.POINTABLE_LAYER
	poke.add_child(_sphere_shape(POKE_RADIUS))
	poke.position = POKE_OFFSET
	poke.area_entered.connect(_on_poke.bind(hand))
	hand.add_child(poke)

func _sphere_shape(radius: float) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	return col

func _setup_burn_detector() -> void:
	# Follows the player's body under the headset: kneel under the smoke, step into fire and it burns
	burn_detector = Area3D.new()
	burn_detector.name = "BurnDetector"
	burn_detector.collision_layer = 0
	burn_shape = CapsuleShape3D.new()
	burn_shape.radius = 0.35
	burn_shape.height = 1.7
	var col := CollisionShape3D.new()
	col.shape = burn_shape
	burn_detector.add_child(col)
	add_child(burn_detector)

## Hands the HUD over: main.gd builds it (on a floating panel) and tells us where it is.
func set_hud(hud_node: HUD, panel: Node3D) -> void:
	hud = hud_node
	hud_panel = panel
	_panel_yaw = _camera_yaw()

# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	_track_hand_velocity(delta)
	_update_pin_drag()
	_update_spray(delta)
	_update_hud_panel(delta)
	_update_prompt()
	_wrist_timer -= delta
	if _wrist_timer <= 0.0:
		_wrist_timer = 0.1
		wrist_hud.update_state(held_extinguisher, oxygen, _score, _elapsed)

func _physics_process(delta: float) -> void:
	is_crouching = camera.position.y < CROUCH_CAMERA_HEIGHT
	_update_burn(delta)
	_update_smoke(delta)

## Called by main.gd every frame with the numbers it already computes for the 2D HUD.
func update_status(score: int, elapsed: float) -> void:
	_score = score
	_elapsed = elapsed

func _track_hand_velocity(delta: float) -> void:
	for hand in _hand_velocity.keys():
		var pos: Vector3 = hand.global_position
		var raw: Vector3 = (pos - _last_hand_pos[hand]) / maxf(delta, 0.0001)
		_hand_velocity[hand] = _hand_velocity[hand].lerp(raw, 0.3)
		_last_hand_pos[hand] = pos

func _camera_yaw() -> float:
	var fwd := -camera.global_transform.basis.z
	return atan2(fwd.x, fwd.z)

func _update_hud_panel(delta: float) -> void:
	if not hud_panel or not hud_panel.visible:
		return
	_panel_yaw = lerp_angle(_panel_yaw, _camera_yaw(), clampf(PANEL_FOLLOW_SPEED * delta, 0.0, 1.0))
	var dir := Vector3(sin(_panel_yaw), 0.0, cos(_panel_yaw))
	var pos := camera.global_position + dir * PANEL_DISTANCE + Vector3(0, -0.1, 0)
	hud_panel.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos)

func _update_prompt() -> void:
	if not hud:
		return
	var prompt := ""
	if held_extinguisher:
		if not held_extinguisher.pin_pulled:
			prompt = "PULL THE PIN: grip the yellow ring with your free hand and pull it out"
		else:
			prompt = "Aim at the BASE - squeeze the trigger - sweep side to side"
		hud.set_pass_state(held_extinguisher)
	else:
		hud.hide_pass_state()
	hud.set_interaction_prompt(prompt)

# ---------------------------------------------------------------- extinguisher

func _update_spray(delta: float) -> void:
	var ext := held_extinguisher
	if ext == null:
		return
	var hand := ext.held_by_hand
	# Poll the trigger so a pin pulled mid-squeeze starts spraying, and an empty tank stops the rumble
	var want := hand != null and hand.is_button_pressed("trigger_click")
	if want and not ext.is_spraying:
		ext.start_spray()
	elif not want and ext.is_spraying:
		ext.stop_spray()
	if ext.is_spraying and ext.pin_pulled and ext.capacity > 0.0:
		_spray_pulse -= delta
		if _spray_pulse <= 0.0:
			_spray_pulse = SPRAY_PULSE_INTERVAL
			var strong := (Time.get_ticks_msec() / 100) % 2 == 0
			_haptic(hand, 0.55 if strong else 0.3, 120)
	else:
		_spray_pulse = 0.0

func _update_pin_drag() -> void:
	if _pin_hand == null:
		return
	var ext := held_extinguisher
	if ext == null or ext.pin_pulled:
		_pin_hand = null
		return
	if ext.drag_pin(_pin_hand.global_position):
		_haptic(_pin_hand, 1.0, 180)              # the pin pops out
		_haptic(ext.held_by_hand, 0.6, 120)
		_pin_hand = null

func _pick_up(hand: XRController3D) -> void:
	var grab: Area3D = _grab_areas[hand]
	var best: FireExtinguisher = null
	var best_d := INF
	for body in grab.get_overlapping_bodies():
		if body is FireExtinguisher and not body.is_held:
			var d: float = body.global_position.distance_to(hand.global_position)
			if d < best_d:
				best_d = d
				best = body
	if best == null:
		return
	held_extinguisher = best
	best.picked_up_by(hand)
	_haptic(hand, 0.7, 120)
	if hand == right_hand and pointer:
		pointer.set("enabled", false)          # the trigger sprays now, not clicks

func _drop(hand: XRController3D) -> void:
	var ext := held_extinguisher
	if ext == null or ext.held_by_hand != hand:
		return
	held_extinguisher = null
	_pin_hand = null
	ext.stop_spray()
	ext.dropped_by(hand, _hand_velocity[hand])
	if hand == right_hand and pointer:
		pointer.set("enabled", true)

## Used by main.gd when the scenario restarts.
func _drop_held_extinguisher() -> void:
	if held_extinguisher and held_extinguisher.held_by_hand:
		_drop(held_extinguisher.held_by_hand)

## Puts the player back at the start of the scenario.
func reset_position(pos: Vector3) -> void:
	var body := XRToolsPlayerBody.find_instance(self)
	if body:
		body.teleport(Transform3D(Basis(), pos))
	else:
		global_position = pos

# ---------------------------------------------------------------- input

func _on_button_pressed(action: String, hand: XRController3D) -> void:
	match action:
		"grip_click":
			_on_grip_pressed(hand)
		"trigger_click":
			_on_trigger_pressed(hand)
		"ax_button":
			if held_extinguisher and held_extinguisher.held_by_hand == hand:
				held_extinguisher.pull_pin()          # one-handed fallback
				_haptic(hand, 1.0, 180)
			else:
				var main := get_tree().current_scene
				if main and main.has_method("silence_alarm"):
					main.silence_alarm()
		"by_button":
			if hud_panel:
				hud_panel.visible = not hud_panel.visible
		"menu_button":
			if hud:
				hud.menu_requested.emit()

func _on_button_released(action: String, hand: XRController3D) -> void:
	if action != "grip_click":
		return
	if _pin_hand == hand:
		_pin_hand = null
		if held_extinguisher:
			held_extinguisher.release_pin()
	_drop(hand)

func _on_grip_pressed(hand: XRController3D) -> void:
	var ext := held_extinguisher
	if ext:
		# Free hand near the pin ring: start pulling it
		if ext.held_by_hand != hand and ext.can_grab_pin() \
				and hand.global_position.distance_to(ext.get_pin_rest_world_position()) <= FireExtinguisher.PIN_GRAB_RADIUS:
			_pin_hand = hand
			_haptic(hand, 0.4, 80)
		return
	_pick_up(hand)

func _on_trigger_pressed(hand: XRController3D) -> void:
	var ext := held_extinguisher
	if ext and ext.held_by_hand == hand:
		if not ext.pin_pulled:
			_haptic(hand, 0.9, 90)                 # short rejection buzz + audio click
			click_player.global_position = hand.global_position
			click_player.play()
		return
	_use_at_hand(hand)

## Free-hand trigger: activate whatever the hand is touching.
func _use_at_hand(hand: XRController3D) -> void:
	var use: Area3D = _use_areas[hand]
	var best: Node3D = null
	var best_d := INF
	for area in use.get_overlapping_areas():
		var target := _find_use_target(area)
		if target == null:
			continue
		var d := hand.global_position.distance_to(target.global_position)
		if target is MainDoor:
			d += 5.0                               # prefer the thing right in the hand over the door frame
		if d < best_d:
			best_d = d
			best = target
	if best == null:
		return
	_haptic(hand, 0.5, 80)
	if best is Employee:
		best.help(self)
	elif best is AlarmPullStation:
		best.pull()
	elif best is EmergencyPhone:
		best.show_keypad()
	elif best is MainDoor:
		best.toggle()
	elif best is CircuitBreaker:
		best.toggle()
	elif best is FireHazard and not best.is_burning:
		best.interact_trigger()

func _find_use_target(node: Node) -> Node3D:
	var curr := node
	while curr:
		if curr is Employee or curr is AlarmPullStation or curr is EmergencyPhone \
				or curr is MainDoor or curr is FireHazard or curr is CircuitBreaker:
			return curr as Node3D
		curr = curr.get_parent()
	return null

func _on_poke(area: Area3D, hand: XRController3D) -> void:
	if area is XRButton3D and area.press():
		_haptic(hand, 0.6, 70)

# ---------------------------------------------------------------- burn + smoke

func _update_burn(delta: float) -> void:
	# Capsule under the head: from the floor up to just above the eyes
	var head := camera.position
	burn_shape.height = maxf(0.7, head.y + 0.1)
	burn_detector.position = Vector3(head.x, burn_shape.height * 0.5, head.z)

	var inside_fire := false
	for area in burn_detector.get_overlapping_areas():
		if area.is_in_group("fire_hazard_burn_areas") and area.monitoring:
			inside_fire = true
			break

	if inside_fire != is_touching_fire:
		is_touching_fire = inside_fire
		burn_state_changed.emit(is_touching_fire)
		if is_touching_fire:
			alarm_player.play()
		else:
			alarm_player.stop()
		if hud:
			hud.set_burn_danger_state(is_touching_fire)

	if is_touching_fire:                           # heat: both controllers throb
		_burn_pulse -= delta
		if _burn_pulse <= 0.0:
			_burn_pulse = 0.25
			_haptic(left_hand, 0.5, 200)
			_haptic(right_hand, 0.5, 200)

func _update_smoke(delta: float) -> void:
	var smoke := get_tree().current_scene.get_node_or_null("SmokeSystem")
	in_smoke = smoke != null and smoke.is_in_smoke(camera.global_position)
	if in_smoke:
		oxygen = maxf(0.0, oxygen - OXYGEN_DRAIN * delta)
		smoke_time += delta
		_cough_timer -= delta
		if _cough_timer <= 0.0:
			cough_player.play()
			_cough_timer = randf_range(1.6, 2.6)
	else:
		oxygen = minf(100.0, oxygen + OXYGEN_RECOVER * delta)
		_cough_timer = 0.4
	if hud:
		hud.set_smoke_state(in_smoke, oxygen)

# ---------------------------------------------------------------- feedback

func _haptic(hand: XRController3D, magnitude: float, duration_ms: int) -> void:
	if hand == null:
		return
	var event := XRToolsRumbleEvent.new()
	event.magnitude = magnitude
	event.duration_ms = duration_ms
	XRToolsRumbleManager.add("xr_player_%s" % hand.tracker, event, [hand.tracker])

## Dry "click" of a trigger squeezed against a safety pin (generated, no audio asset needed).
func _make_click_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := int(MIX_RATE * 0.08)
	var samples := PackedByteArray()
	samples.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var v := ((randf() * 2.0 - 1.0) * 0.6 + sin(TAU * 900.0 * t) * 0.4) * exp(-t * 70.0)
		samples.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = samples
	return wav
