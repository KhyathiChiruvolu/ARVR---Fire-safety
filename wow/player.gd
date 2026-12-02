extends CharacterBody3D
class_name PlayerController

signal burn_state_changed(is_burning: bool)

const SPEED = 5.0
const SPRINT_MULT = 1.55
const STAMINA_DRAIN = 22.0
const STAMINA_RECOVER = 14.0
const BOB_FREQ = 9.0
const BOB_AMP = 0.035

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var body_col: CollisionShape3D = $CollisionShape3D

var interaction_ray: RayCast3D
var held_slot: Node3D
var burn_detector: Area3D
var alarm_player: AudioStreamPlayer

var held_extinguisher: FireExtinguisher = null
var is_touching_fire: bool = false
var current_target_interactable: Node = null

# Crouching and smoke
const STAND_HEAD_Y: float = 0.75
const CROUCH_HEAD_Y: float = -0.05
const STAND_HEIGHT: float = 1.75
const CROUCH_HEIGHT: float = 1.0
const OXYGEN_DRAIN: float = 7.0
const OXYGEN_RECOVER: float = 15.0
var is_crouching: bool = false
var oxygen: float = 100.0
var in_smoke: bool = false
var smoke_time: float = 0.0
var cough_player: AudioStreamPlayer
var cough_timer: float = 0.0
var stamina: float = 100.0
var is_sprinting: bool = false
var _bob_time: float = 0.0
var _turn_roll: float = 0.0
var toolbelt: Toolbelt
var breath_player: AudioStreamPlayer
var _knock: Vector3 = Vector3.ZERO
var _drag_target: Employee = null

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_setup_interaction_and_detector()
	collision_mask |= NpcBlocker.LAYER | 2                    # people, vehicles and the invisible play-area walls

func _setup_interaction_and_detector() -> void:
	interaction_ray = RayCast3D.new()
	interaction_ray.name = "InteractionRay"
	interaction_ray.target_position = Vector3(0, 0, -4.5)
	interaction_ray.collide_with_areas = true
	interaction_ray.collide_with_bodies = true
	interaction_ray.set_collision_mask_value(6, true)      # people (layer 6) can be targeted
	interaction_ray.enabled = true
	camera.add_child(interaction_ray)

	held_slot = Node3D.new()
	held_slot.name = "HeldSlot"
	held_slot.position = Vector3(0.3, -0.28, -0.5)
	camera.add_child(held_slot)

	alarm_player = AudioStreamPlayer.new()
	alarm_player.name = "FireAlarm"
	alarm_player.stream = _make_alarm_stream()
	add_child(alarm_player)

	breath_player = AudioStreamPlayer.new()
	breath_player.name = "Breathing"
	breath_player.stream = _make_breath_stream()
	add_child(breath_player)

	cough_player = AudioStreamPlayer.new()
	cough_player.name = "Cough"
	cough_player.stream = _make_cough_stream()
	add_child(cough_player)

	toolbelt = Toolbelt.new()
	toolbelt.name = "Toolbelt"
	add_child(toolbelt)
	toolbelt.setup(self)

	burn_detector = Area3D.new()
	burn_detector.name = "BurnDetector"
	var col = CollisionShape3D.new()
	var shape = CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.8
	col.shape = shape
	burn_detector.add_child(col)
	add_child(burn_detector)

## Fire-alarm style beeping generated in code (no audio asset needed): a sharp 1.8 kHz
## beep, 0.25 s on / 0.25 s off, repeating every second.
static func _make_alarm_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	const BEEP_LEN := 0.25
	const PERIOD := 0.5
	var samples := PackedByteArray()
	samples.resize(MIX_RATE * 2)
	for i in range(MIX_RATE):
		var s := float(i) / MIX_RATE
		var pos := fmod(s, PERIOD)
		var v := 0.0
		if pos < BEEP_LEN:
			# short fade in/out so the beep doesn't click
			var env: float = min(1.0, min(pos, BEEP_LEN - pos) / 0.008)
			v = (sin(TAU * 1800.0 * s) + 0.35 * sin(TAU * 5400.0 * s)) * 0.4 * env
		samples.encode_s16(i * 2, int(clamp(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = samples
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = MIX_RATE
	return wav

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * GameSettings.mouse_sensitivity)
		head.rotate_x(-event.relative.y * GameSettings.mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-80), deg_to_rad(80))
		_turn_roll = clampf(_turn_roll - event.relative.x * 0.0004, -0.04, 0.04)

	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("interact"):
			_try_interact_action()
		elif event.is_action_pressed("check_door") and not _is_dialing():
			_check_door()
		elif event.keycode == KEY_R and held_extinguisher and not _is_dialing():
			held_extinguisher.pull_pin()
		elif event.keycode == KEY_X and not _is_dialing():
			var main_node = get_node_or_null("/root/Main")
			if main_node and main_node.has_method("silence_alarm"):
				main_node.silence_alarm()

func _is_dialing() -> bool:
	var hud = get_node_or_null("/root/Main/HUD")
	return hud != null and hud.is_menu_open()

func _try_interact_action() -> void:
	if _is_dialing():
		return
	if current_target_interactable is Employee:
		current_target_interactable.help(self)
		return
	if held_extinguisher:
		_drop_held_extinguisher()
		return

	if current_target_interactable is FireExtinguisher:
		_pick_up_extinguisher(current_target_interactable)
	elif current_target_interactable is FireHazard:
		current_target_interactable.interact_trigger()
	elif current_target_interactable is EmergencyPhone:
		_use_emergency_phone(current_target_interactable)
	elif current_target_interactable is MainDoor:
		current_target_interactable.toggle()
	elif current_target_interactable is AlarmPullStation:
		current_target_interactable.pull()
	elif current_target_interactable is CircuitBreaker:
		current_target_interactable.toggle()

## Hold E on a collapsed person to drag them backwards; let go to drop them.
func _update_drag() -> void:
	var holding := Input.is_action_pressed("interact") and not _is_dialing() and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	if _drag_target:
		if not holding or not is_instance_valid(_drag_target) or _drag_target.state != Employee.State.DOWN:
			if is_instance_valid(_drag_target):
				_drag_target.end_drag()
			_drag_target = null
		return
	if holding and current_target_interactable is Employee:
		var victim: Employee = current_target_interactable
		if victim.state == Employee.State.DOWN and victim.global_position.distance_to(global_position) < 2.8:
			_drag_target = victim
			victim.begin_drag(self)

## [F]: feel the door handle for heat before opening.
func _check_door() -> void:
	if not interaction_ray.is_colliding():
		return
	var door = _find_interactable(interaction_ray.get_collider())
	if door is MainDoor and door.global_position.distance_to(camera.global_position) < 3.5:
		var hud = get_node_or_null("/root/Main/HUD")
		if hud:
			hud.show_alert(door.check_heat(), door.hot, 4.0)

## Blast / shove from the world (backdraft); decays over about half a second.
func knockback(impulse: Vector3) -> void:
	_knock = impulse

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	var input_dir := Vector2.ZERO
	if not _is_dialing():
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_update_crouch(delta)
	# Sprint (Shift): drains stamina, not while crouched, and thin air / smoke makes it worse
	var wants_sprint = Input.is_action_pressed("sprint") and input_dir != Vector2.ZERO and not is_crouching and stamina > 0.0 and _drag_target == null
	is_sprinting = wants_sprint and (is_sprinting or stamina > 12.0)
	stamina = clampf(stamina + (-STAMINA_DRAIN if is_sprinting else STAMINA_RECOVER) * delta, 0.0, 100.0)
	var speed = SPEED * (0.5 if is_crouching else 1.0) * (SPRINT_MULT if is_sprinting else 1.0) * (0.6 if _drag_target else 1.0) * (0.45 if oxygen <= 0.0 else 1.0)
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	velocity.x += _knock.x
	velocity.z += _knock.z
	_knock = _knock.move_toward(Vector3.ZERO, 22.0 * delta)
	move_and_slide()
	_update_head_bob(delta, input_dir != Vector2.ZERO and is_on_floor())
	_update_held_slot_clearance()
	_handle_raycast_and_spray()
	_update_drag()
	_handle_burn_detection()
	_update_smoke(delta)

## Sweeps a sphere from the camera out to the held slot and pulls the slot back
## toward the camera if walls are in the way, so the extinguisher never clips
## through geometry (facing a wall or walking along one).
const HELD_REST_POS := Vector3(0.3, -0.28, -0.5)
const HELD_CLEARANCE_RADIUS := 0.2

func _update_held_slot_clearance() -> void:
	var fraction := 1.0
	if held_extinguisher:
		var sphere := SphereShape3D.new()
		sphere.radius = HELD_CLEARANCE_RADIUS
		var from := camera.global_position
		var tip := camera.to_global(HELD_REST_POS + Vector3(0, 0, -HELD_CLEARANCE_RADIUS))
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = sphere
		params.transform = Transform3D(Basis(), from)
		params.motion = tip - from
		params.exclude = [get_rid()]
		params.collide_with_areas = false
		var result := get_world_3d().direct_space_state.cast_motion(params)
		if result.size() >= 1:
			fraction = clamp(result[0], 0.0, 1.0)
	held_slot.position = HELD_REST_POS * fraction

func _handle_raycast_and_spray() -> void:
	var prompt_text = ""
	current_target_interactable = null

	if held_extinguisher:
		if not held_extinguisher.pin_pulled:
			prompt_text = "[R] PULL THE SAFETY PIN   |   [E / Q] Drop"
		else:
			prompt_text = "Aim at the BASE  -  [Hold Left Click / Space] Squeeze  -  Sweep side to side   |   [E / Q] Drop"
		if interaction_ray.is_colliding():
			var looked_at = _find_interactable(interaction_ray.get_collider())
			if looked_at is Employee:
				current_target_interactable = looked_at
				prompt_text = looked_at.prompt_text(global_position)
		if _is_dialing():
			held_extinguisher.stop_spray()
		elif toolbelt.slot == 1 and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)):
			held_extinguisher.start_spray()
		else:
			held_extinguisher.stop_spray()
	else:
		if interaction_ray.is_colliding():
			var collider = interaction_ray.get_collider()
			var interactable = _find_interactable(collider)
			if interactable:
				current_target_interactable = interactable
				if interactable is FireExtinguisher:
					prompt_text = "[E] Pick Up %s Extinguisher (%s)" % [interactable.get_type_name(), interactable.get_type_classes()]
				elif interactable is FireHazard and not interactable.is_burning:
					prompt_text = "[E] Trigger Hazard — %s" % interactable.hazard_name
				elif interactable is Employee:
					prompt_text = interactable.prompt_text(global_position)
				elif interactable is MainDoor:
					if interactable.jammed:
						var lp = interactable.get("lock_prompt")
						prompt_text = lp if (lp != null and lp != "") else "[Press 2] Equip the crowbar, then [Left Click] to pry the door open"
					else:
						prompt_text = ("[E] Close Door" if interactable.is_open else "[E] Open Door") + ("" if interactable.is_open else "   |   [F] Feel door temperature")
				elif interactable is AlarmPullStation:
					prompt_text = interactable.done_prompt if interactable.is_pulled else "[E] " + interactable.action_prompt
				elif interactable is CircuitBreaker:
					prompt_text = "[E] Cut the main power" if interactable.power_on else "[E] Restore the main power"
				elif interactable is EmergencyPhone:
					if not interactable.has_been_called:
						prompt_text = "[E] Use Phone — dial 101 (fire) / 108 (ambulance)"
					elif not interactable.ambulance_called:
						prompt_text = "[E] Use Phone — dial 108 for an ambulance"
					else:
						prompt_text = "Emergency Services Notified ✅"

	if _drag_target:
		prompt_text = _drag_target.prompt_text(global_position)
	if toolbelt.slot != 1:
		var tool_prompt: String = toolbelt.prompt()
		if tool_prompt != "":
			prompt_text = tool_prompt
	var hud = get_node_or_null("/root/Main/HUD")
	if hud:
		hud.set_interaction_prompt(prompt_text)
		hud.set_reticle(current_target_interactable != null)
		if held_extinguisher:
			hud.set_pass_state(held_extinguisher)
		else:
			hud.hide_pass_state()

func _pick_up_extinguisher(ext: FireExtinguisher) -> void:
	held_extinguisher = ext
	ext.pick_up(held_slot)

func _drop_held_extinguisher() -> void:
	if held_extinguisher:
		held_extinguisher.drop_item()
		held_extinguisher = null

func _use_emergency_phone(phone: EmergencyPhone) -> void:
	if phone.has_been_called and phone.ambulance_called:
		return
	var hud = get_node_or_null("/root/Main/HUD")
	if hud:
		hud.show_dial_pad()

func _handle_burn_detection() -> void:
	var inside_fire = false
	for area in burn_detector.get_overlapping_areas():
		if area.is_in_group("fire_hazard_burn_areas") and area.monitoring:
			inside_fire = true
			break

	if inside_fire != is_touching_fire:
		is_touching_fire = inside_fire
		emit_signal("burn_state_changed", is_touching_fire)
		# Alarm sounds for as long as the player stands in the fire
		if is_touching_fire:
			alarm_player.play()
		else:
			alarm_player.stop()
		var hud = get_node_or_null("/root/Main/HUD")
		if hud:
			hud.set_burn_danger_state(is_touching_fire)

func _find_interactable(node: Node) -> Node:
	var curr = node
	while curr:
		if curr is FireExtinguisher or curr is FireHazard or curr is EmergencyPhone or curr is MainDoor or curr is AlarmPullStation or curr is Employee or curr is CircuitBreaker:
			return curr
		curr = curr.get_parent()
	return null

## Hold Ctrl to crouch: the camera drops and the capsule shrinks, keeping you under smoke.
func _update_crouch(delta: float) -> void:
	var want = Input.is_action_pressed("crouch") and not _is_dialing()
	if want != is_crouching:
		is_crouching = want
		var shape = body_col.shape as CapsuleShape3D
		shape.height = CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
		# keep the feet where they are: the capsule bottom stays at local y = -0.975
		body_col.position.y = -0.975 + shape.height * 0.5
	var target_y = CROUCH_HEAD_Y if is_crouching else STAND_HEAD_Y
	head.position.y = lerp(head.position.y, target_y, clamp(10.0 * delta, 0.0, 1.0))

## Gentle walking sway of the camera (bigger and faster while sprinting, flat when standing still).
func _update_head_bob(delta: float, moving: bool) -> void:
	var rate = BOB_FREQ * (1.4 if is_sprinting else 1.0) * (0.6 if is_crouching else 1.0)
	if moving:
		_bob_time += delta * rate
	var amp = BOB_AMP * (1.5 if is_sprinting else 1.0) if moving else 0.0
	var target = Vector3(cos(_bob_time * 0.5) * amp * 0.6, sin(_bob_time) * amp, 0.0)
	camera.position = camera.position.lerp(target, clampf(12.0 * delta, 0.0, 1.0))
	# Subtle roll: lean into strafing and into fast turns
	var strafe := Input.get_axis("move_left", "move_right") if not _is_dialing() else 0.0
	camera.rotation.z = lerpf(camera.rotation.z, -strafe * 0.02 + _turn_roll, clampf(8.0 * delta, 0.0, 1.0))
	_turn_roll = lerpf(_turn_roll, 0.0, clampf(6.0 * delta, 0.0, 1.0))

func _update_smoke(delta: float) -> void:
	var smoke = get_node_or_null("/root/Main/SmokeSystem")
	in_smoke = smoke != null and smoke.is_in_smoke(camera.global_position)
	if in_smoke:
		oxygen = max(0.0, oxygen - OXYGEN_DRAIN * GameSettings.oxygen_drain_scale() * delta)
		smoke_time += delta
		cough_timer -= delta
		if cough_timer <= 0.0:
			cough_player.play()
			cough_timer = randf_range(1.6, 2.6)
	else:
		oxygen = min(100.0, oxygen + OXYGEN_RECOVER * delta)
		cough_timer = 0.4
	# Laboured breathing once the air is running out
	if oxygen < 30.0 and not breath_player.playing:
		breath_player.play()
	elif oxygen >= 45.0 and breath_player.playing:
		breath_player.stop()
	var hud = get_node_or_null("/root/Main/HUD")
	if hud:
		hud.set_smoke_state(in_smoke, oxygen)
		hud.set_stamina(stamina)

## Slow, ragged breathing (noise swelling in and out, ~2.6 s loop), generated in code.
static func _make_breath_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := int(MIX_RATE * 2.6)
	var samples := PackedByteArray()
	samples.resize(n * 2)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / MIX_RATE
		var phase := fmod(t, 1.3) / 1.3
		var env := pow(sin(PI * phase), 2.0) * (1.0 if phase < 0.6 else 0.7)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.22)          # crude low-pass: airy rather than hissy
		samples.encode_s16(i * 2, int(clampf(lp * env * 0.9, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = samples
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav

## Short double cough generated in code (no audio asset needed).
static func _make_cough_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := int(MIX_RATE * 0.5)
	var samples := PackedByteArray()
	samples.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var env := exp(-fmod(t, 0.22) * 18.0) * (1.0 if t < 0.44 else 0.0)
		var v := ((randf() * 2.0 - 1.0) * 0.5 + sin(TAU * 140.0 * t) * 0.3) * env * 0.8
		samples.encode_s16(i * 2, int(clamp(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = samples
	return wav
