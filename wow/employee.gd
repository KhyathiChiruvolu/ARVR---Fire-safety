extends Node3D
class_name Employee

# A person caught in the fire (office employee / family member). They start out hiding,
# panicking or frozen with fear. Look at them, get close and press E: they calm down and
# follow the player's footsteps. Lead them out through the (opened) main door.
# Standing in smoke or next to flames hurts them; crouching while leading keeps them low.

signal calmed(emp: Employee)
signal rescued(emp: Employee)
signal collapsed(emp: Employee)
signal medical_emergency_triggered(emp: Employee)   # a collapsed person's survival clock has started
signal stabilized(emp: Employee)                    # delivered to the paramedics and treated
signal died(emp: Employee)                          # the clock ran out

enum State { HIDING, PANICKING, FROZEN, GUIDED, SAFE, DOWN, STABILIZED, DEAD }

const PANIC_SPEED: float = 3.2
const FOLLOW_SPEED: float = 3.4
const FOLLOW_GAP: float = 1.4
const LOSE_DISTANCE: float = 9.0
const CALM_RANGE: float = 3.2
const SAFE_Z: float = 6.6                 # past the front wall = outside
# Optional second way out (Level 1 fire stairwell): once opened, reaching this area counts as safe
static var alt_exit_open: bool = false
static var alt_exit_zone: Rect2 = Rect2()
static var alt_exit_spot: Vector3 = Vector3.ZERO
const SMOKE_DAMAGE: float = 3.5           # health per second with the head in smoke
const FIRE_DAMAGE: float = 30.0
const FIRE_RADIUS: float = 1.4
const PROBE_RADIUS: float = 0.25

var emp_name: String = "Employee"
var start_state: int = State.HIDING
var shirt_color: Color = Color(0.3, 0.5, 0.8)
var exit_point: Vector3 = Vector3.ZERO
var has_exit_point: bool = false
var wander_rect: Rect2 = Rect2(-6.0, -1.0, 12.0, 2.0)
var leader: Node3D = null
var door: MainDoor = null
var smoke: SmokeSystem = null
var assembly_point: Vector3 = Vector3(0, 0, 9.5)

var state: int = State.HIDING
var health: float = 100.0

var rig: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var label: Label3D

var crouch: float = 0.0
var curl: float = 0.0
var down: float = 0.0
var crouch_target: float = 0.0
var curl_target: float = 0.0
var down_target: float = 0.0
var walking: bool = false
var arm_mode: String = "walk"
var walk_phase: float = 0.0

var forced_path: Array = []
var trail: Array = []
var speech: String = ""
var speech_time: float = 0.0
var critical_timer: float = -1.0          # seconds of life left while collapsed (-1 = not running)
var trapped_door: MainDoor = null          # while jammed, nobody can be led out
var dragger: Node3D = null                # the player, while dragging this victim
var mask: MeshInstance3D                  # oxygen mask, shown once treated
var speech_cycle: float = 1.0

var _probe: SphereShape3D
var _excluded: Array[RID] = []
var _clock: float = 0.0
var _wander_target: Vector3 = Vector3.ZERO
var _has_wander_target: bool = false
var _pause: float = 0.0
var _stuck: float = 0.0

func _ready() -> void:
	state = start_state
	add_to_group("employees")
	_blocker = NpcBlocker.add_person(self)
	_probe = SphereShape3D.new()
	_probe.radius = PROBE_RADIUS
	if leader is CollisionObject3D:
		_excluded.append((leader as CollisionObject3D).get_rid())
	_build_model()
	_apply_state_targets()
	# Snap straight into the starting pose
	crouch = crouch_target
	curl = curl_target
	speech_cycle = randf_range(0.5, 2.5)

# ----------------------------------------------------------------------- model

func _mat(color: Color, roughness: float = 0.7) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## Faces -Z. Origin at the feet; the `rig` pivots at the hips so the body can crouch / curl up.
func _build_model() -> void:
	var shirt = _mat(shirt_color)
	var pants = _mat(Color(0.16, 0.17, 0.22))
	var shoe = _mat(Color(0.05, 0.05, 0.05))
	var skin = _mat(Color(0.86, 0.66, 0.5))
	var hair = _mat(Color(0.12, 0.09, 0.07))
	var white = _mat(Color(0.95, 0.95, 0.95))
	var lanyard = _mat(Color(0.1, 0.25, 0.7))

	rig = Node3D.new()
	rig.position = Vector3(0, 0.85, 0)
	add_child(rig)

	leg_l = Node3D.new()
	leg_l.position = Vector3(-0.11, 0, 0)
	rig.add_child(leg_l)
	_box(leg_l, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(leg_l, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), shoe)
	leg_r = Node3D.new()
	leg_r.position = Vector3(0.11, 0, 0)
	rig.add_child(leg_r)
	_box(leg_r, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(leg_r, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), shoe)

	_box(rig, Vector3(0.46, 0.6, 0.26), Vector3(0, 0.3, 0), shirt)                 # torso
	_box(rig, Vector3(0.02, 0.26, 0.01), Vector3(0.0, 0.42, -0.135), lanyard)      # lanyard + ID badge
	_box(rig, Vector3(0.09, 0.12, 0.01), Vector3(0.0, 0.26, -0.135), white)

	var head = MeshInstance3D.new()
	var sph = SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.24
	head.mesh = sph
	head.material_override = skin
	head.position = Vector3(0, 0.77, 0)
	rig.add_child(head)
	_box(rig, Vector3(0.26, 0.1, 0.27), Vector3(0, 0.86, 0.02), hair)
	mask = _box(rig, Vector3(0.14, 0.1, 0.06), Vector3(0, 0.74, -0.12), _mat(Color(0.5, 0.85, 0.95), 0.1))   # oxygen mask
	mask.visible = false

	arm_l = Node3D.new()
	arm_l.position = Vector3(-0.31, 0.57, 0)
	rig.add_child(arm_l)
	_box(arm_l, Vector3(0.12, 0.55, 0.12), Vector3(0, -0.27, 0), shirt)
	_box(arm_l, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.58, 0), skin)
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.31, 0.57, 0)
	rig.add_child(arm_r)
	_box(arm_r, Vector3(0.12, 0.55, 0.12), Vector3(0, -0.27, 0), shirt)
	_box(arm_r, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.58, 0), skin)

	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.0035
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0)
	label.position = Vector3(0, 2.0, 0)
	add_child(label)

	# Big invisible target on its own layer (6) so only the player's interaction ray sees it
	var hit = Area3D.new()
	hit.name = "HitArea"
	hit.collision_layer = 32
	hit.collision_mask = 0
	hit.monitoring = false
	var col = CollisionShape3D.new()
	var shape = SphereShape3D.new()
	shape.radius = 0.75
	col.shape = shape
	col.position = Vector3(0, 0.85, 0)
	hit.add_child(col)
	add_child(hit)

## Turn on the spot to look at a world position.
func face_toward(p: Vector3) -> void:
	var d = p - global_position
	d.y = 0.0
	if d.length() > 0.01:
		rotation.y = atan2(-d.x, -d.z)

# ------------------------------------------------------------------ interaction

func prompt_text(from: Vector3) -> String:
	match state:
		State.HIDING, State.PANICKING, State.FROZEN:
			if trapped_door and trapped_door.jammed:
				return "%s is trapped behind a jammed door: equip the crowbar [2] and pry it open" % emp_name
			if _flat_dist(from) > CALM_RANGE:
				return "%s needs help - get closer" % emp_name
			return "[E] Calm %s down and lead them out" % emp_name
		State.GUIDED:
			return "%s is following you - lead them out of the building" % emp_name
		State.SAFE:
			return "%s is safe" % emp_name
		State.DOWN:
			if dragger:
				return "Dragging %s: take them to the TRIAGE zone outside (release E to let go)" % emp_name
			return "[Hold E] Drag %s to safety  (%d s left)" % [emp_name, int(ceil(maxf(critical_timer, 0.0)))]
		State.STABILIZED:
			return "%s is stable and on oxygen" % emp_name
		State.DEAD:
			return "%s did not survive" % emp_name
	return "%s has collapsed" % emp_name

func help(helper: Node3D) -> void:
	if trapped_door and trapped_door.jammed and (state == State.HIDING or state == State.PANICKING or state == State.FROZEN):
		say("The door is chained shut! Break it open!", 2.5)
		return
	if state != State.HIDING and state != State.PANICKING and state != State.FROZEN:
		return
	if _flat_dist(helper.global_position) > CALM_RANGE:
		say("Please come closer!", 1.8)
		return
	var was = state
	state = State.GUIDED
	trail.clear()
	if was == State.HIDING and has_exit_point:
		forced_path = [exit_point]
	say(["Okay... I'm right behind you.", "Thank you! Let's go!", "Please get me out of here!"].pick_random(), 3.0)
	_apply_state_targets()
	emit_signal("calmed", self)

func say(text: String, duration: float) -> void:
	speech = text
	speech_time = duration

# ---------------------------------------------------------------------- update

var _blocker: StaticBody3D = null

func _physics_process(delta: float) -> void:
	if _blocker:
		# solid while standing; not while lying down, being dragged or on the stretcher
		var solid: bool = dragger == null and visible and state != State.DOWN and state != State.STABILIZED and state != State.DEAD
		_blocker.collision_layer = NpcBlocker.LAYER if solid else 0
	_clock += delta
	speech_time -= delta
	if speech_time <= 0.0:
		speech = ""
	walking = false
	match state:
		State.HIDING:
			_do_hiding(delta)
		State.PANICKING:
			_do_panic(delta)
		State.FROZEN:
			_do_frozen(delta)
		State.GUIDED:
			_do_guided(delta)
		State.SAFE:
			_do_safe(delta)
		State.DOWN:
			_do_down(delta)
	if state != State.SAFE and state != State.DOWN and state != State.STABILIZED and state != State.DEAD:
		_take_damage(delta)
	_apply_pose(delta)
	_refresh_label()

func _apply_state_targets() -> void:
	crouch_target = 0.0
	curl_target = 0.0
	down_target = 0.0
	match state:
		State.HIDING:
			curl_target = 1.0
			arm_mode = "cover"
		State.PANICKING:
			arm_mode = "panic"
		State.FROZEN:
			arm_mode = "face"
		State.GUIDED:
			arm_mode = "walk"
		State.SAFE:
			arm_mode = "wave"
		State.DOWN, State.STABILIZED, State.DEAD:
			down_target = 1.0
			arm_mode = "limp"

# ---------------------------------------------------------------- medical

## Called by the scenario when this person collapses: the survival clock starts.
func start_critical(seconds: float) -> void:
	critical_timer = seconds
	medical_emergency_triggered.emit(self)

func begin_drag(by: Node3D) -> void:
	if state == State.DOWN:
		dragger = by

func end_drag() -> void:
	dragger = null

## Delivered to the paramedics: the clock stops.
func stabilize() -> void:
	if state != State.DOWN:
		return
	state = State.STABILIZED
	dragger = null
	critical_timer = -1.0
	_apply_state_targets()
	stabilized.emit(self)

func show_mask() -> void:
	if mask:
		mask.visible = true

func _do_down(delta: float) -> void:
	if dragger:
		var lp: Vector3 = dragger.global_position
		if _flat_dist(lp) > 3.2:
			dragger = null                      # let go: too far away
		else:
			var back: Vector3 = dragger.global_transform.basis.z
			back.y = 0.0
			var spot := lp + back.normalized() * 1.15
			spot.y = 0.0
			_step_toward(spot, 5.0, delta)
			rotation.y = lerp_angle(rotation.y, atan2(back.x, back.z), clampf(6.0 * delta, 0.0, 1.0))
	if critical_timer > 0.0:
		critical_timer -= delta
		if critical_timer <= 0.0:
			critical_timer = -1.0
			state = State.DEAD
			dragger = null
			say("", 0.0)
			_apply_state_targets()
			died.emit(self)

func _do_hiding(delta: float) -> void:
	speech_cycle -= delta
	if speech_cycle <= 0.0:
		say(["Please... someone help!", "I'm scared...", "Is it over?"].pick_random(), 2.5)
		speech_cycle = randf_range(5.0, 8.0)

func _do_frozen(delta: float) -> void:
	speech_cycle -= delta
	if speech_cycle <= 0.0:
		say(["I... I can't move.", "Fire... it's the fire...", "I can't breathe..."].pick_random(), 2.5)
		speech_cycle = randf_range(5.0, 8.0)

func _do_panic(delta: float) -> void:
	speech_cycle -= delta
	if speech_cycle <= 0.0:
		say(["FIRE!!", "Help me!", "Where is the exit?!", "We're going to die!"].pick_random(), 1.8)
		speech_cycle = randf_range(2.5, 4.0)
	if _pause > 0.0:
		_pause -= delta
		return
	if not _has_wander_target:
		_pick_wander_target()
	var moved = _step_toward(_wander_target, PANIC_SPEED, delta)
	walking = moved > 0.0
	if moved < PANIC_SPEED * delta * 0.3:
		_stuck += delta
	else:
		_stuck = 0.0
	if _flat_dist(_wander_target) < 0.25 or _stuck > 0.5:
		_has_wander_target = false
		_stuck = 0.0
		_pause = randf_range(0.3, 1.0)

func _pick_wander_target() -> void:
	var burning: Array = []
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning:
			burning.append(h)
	for i in range(10):
		var p = Vector3(randf_range(wander_rect.position.x, wander_rect.end.x), 0.0,
				randf_range(wander_rect.position.y, wander_rect.end.y))
		var ok = true
		for h in burning:
			if Vector2(h.global_position.x - p.x, h.global_position.z - p.z).length() < 2.5:
				ok = false
				break
		if ok:
			_wander_target = p
			_has_wander_target = true
			return
	_has_wander_target = false
	_pause = 1.0

func _do_guided(delta: float) -> void:
	# Crawl out from under the desk first
	if not forced_path.is_empty():
		curl_target = 0.7
		var wp: Vector3 = forced_path[0]
		_step_toward(wp, FOLLOW_SPEED * 0.6, delta, true)
		walking = true
		if _flat_dist(wp) < 0.08:
			forced_path.pop_front()
		return
	curl_target = 0.0
	if leader == null:
		return
	var lp = leader.global_position
	lp.y = 0.0
	crouch_target = 1.0 if bool(leader.get("is_crouching")) else 0.0

	# follow the player's footsteps, so we walk the same way round the furniture
	if trail.is_empty() or trail.back().distance_to(lp) > 0.45:
		trail.append(lp)
	var d = _flat_dist(lp)
	if d > LOSE_DISTANCE:
		say("Wait for me!", 1.5)
		return
	if global_position.z > SAFE_Z or _in_alt_exit():
		_become_safe()
		return
	if d > FOLLOW_GAP and not trail.is_empty():
		var wp: Vector3 = trail[0]
		var gz = global_position.z
		if door and gz > 4.4 and gz < SAFE_Z and wp.z > gz and not door.is_passable():
			say("The door is closed - open it!", 1.5)
			return
		if _flat_dist(wp) < 0.2:
			trail.pop_front()
			return
		var speed = FOLLOW_SPEED * (0.55 if crouch_target > 0.5 else 1.0)
		var moved = _step_toward(wp, speed, delta)
		walking = moved > 0.0
		if moved < speed * delta * 0.25:
			_stuck += delta
			if _stuck > 2.5:
				_stuck = 0.0
				# jammed on furniture: step back in behind the player
				var back = leader.global_transform.basis.z
				back.y = 0.0
				global_position = Vector3(lp.x, global_position.y, lp.z) + back.normalized() * 1.5
				trail.clear()
		else:
			_stuck = 0.0
	if global_position.z > SAFE_Z or _in_alt_exit():
		_become_safe()

func _in_alt_exit() -> bool:
	return alt_exit_open and alt_exit_zone.has_point(Vector2(global_position.x, global_position.z))

func _become_safe() -> void:
	if _in_alt_exit():
		assembly_point = alt_exit_spot + Vector3(randf_range(-0.5, 0.3), 0, randf_range(-0.7, 0.7))
	state = State.SAFE
	forced_path.clear()
	say("Thank you!", 4.0)
	_apply_state_targets()
	emit_signal("rescued", self)

func _do_safe(delta: float) -> void:
	if _flat_dist(assembly_point) > 0.15:
		var moved = _step_toward(assembly_point, FOLLOW_SPEED, delta, true)
		walking = moved > 0.0
		arm_mode = "walk"
	else:
		arm_mode = "wave"
		rotation.y = lerp_angle(rotation.y, 0.0, clampf(4.0 * delta, 0.0, 1.0))   # look back at the building

func _take_damage(delta: float) -> void:
	var dmg = 0.0
	var head = Vector3(global_position.x, global_position.y + _head_height(), global_position.z)
	if smoke and smoke.is_in_smoke(head):
		dmg += SMOKE_DAMAGE
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning:
			if Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length() < FIRE_RADIUS:
				dmg += FIRE_DAMAGE
	if dmg > 0.0:
		health -= dmg * GameSettings.damage_scale() * delta
		if health <= 0.0:
			health = 0.0
			state = State.DOWN
			say("", 0.0)
			_apply_state_targets()
			emit_signal("collapsed", self)

func _head_height() -> float:
	var h = lerpf(1.65, 1.05, crouch)
	return lerpf(h, 0.55, curl)

# -------------------------------------------------------------------- movement

func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

## Moves toward `target` on the floor plane; returns the distance actually covered.
func _step_toward(target: Vector3, speed: float, delta: float, ignore_walls: bool = false) -> float:
	var to = target - global_position
	to.y = 0.0
	var dist = to.length()
	if dist < 0.001:
		return 0.0
	var dir = to / dist
	var motion = dir * minf(speed * delta, dist)
	if not ignore_walls:
		motion = _slide(motion)
	global_position += motion
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(10.0 * delta, 0.0, 1.0))
	return motion.length()

## Sphere sweep against desks, walls and furniture; slides along them.
func _clear_fraction(motion: Vector3) -> float:
	var params = PhysicsShapeQueryParameters3D.new()
	params.shape = _probe
	params.transform = Transform3D(Basis(), global_position + Vector3(0, 0.55, 0))
	params.motion = motion
	params.collide_with_areas = false
	params.exclude = _excluded
	var result = get_world_3d().direct_space_state.cast_motion(params)
	if result.size() < 1:
		return 1.0
	return clampf(result[0], 0.0, 1.0)

func _slide(motion: Vector3) -> Vector3:
	var f = _clear_fraction(motion)
	if f >= 0.999:
		return motion
	var best = motion * f
	for axis in [Vector3(motion.x, 0, 0), Vector3(0, 0, motion.z)]:
		if axis.length() > 0.0001:
			var fa = _clear_fraction(axis)
			if axis.length() * fa > best.length():
				best = axis * fa
	return best

# ------------------------------------------------------------------- animation

func _apply_pose(delta: float) -> void:
	var k = clampf(10.0 * delta, 0.0, 1.0)
	crouch = lerpf(crouch, crouch_target, k)
	curl = lerpf(curl, curl_target, k)
	down = lerpf(down, down_target, k)

	var h = lerpf(lerpf(0.85, 0.5, crouch), 0.16, curl)
	rig.position.y = lerpf(h, 0.2, down)
	rig.rotation.x = -0.7 * crouch - 1.0 * curl - 1.45 * down
	var leg_scale = lerpf(1.0, 0.59, crouch)
	leg_l.scale.y = leg_scale
	leg_r.scale.y = leg_scale

	var swing = 0.0
	if walking:
		walk_phase += delta * (12.0 if state == State.PANICKING else 8.0)
		swing = sin(walk_phase) * 0.6
	leg_l.rotation.x = lerpf(leg_l.rotation.x, swing + 2.2 * curl, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, -swing + 2.2 * curl, k)

	var ta_l = 0.0
	var ta_r = 0.0
	match arm_mode:
		"walk":
			ta_l = -swing * 0.8
			ta_r = swing * 0.8
		"panic":
			ta_l = 2.7 + sin(_clock * 14.0) * 0.45
			ta_r = 2.7 + sin(_clock * 14.0 + PI) * 0.45
		"face":
			ta_l = 2.0 + sin(_clock * 28.0) * 0.05
			ta_r = ta_l
		"cover":
			ta_l = 2.5
			ta_r = 2.5
		"wave":
			ta_r = 2.8 + sin(_clock * 9.0) * 0.4
	arm_l.rotation.x = lerpf(arm_l.rotation.x, ta_l, k)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, ta_r, k)

	label.position.y = lerpf(_head_height() + 0.4, 0.7, down)

func _refresh_label() -> void:
	var status = ""
	var col = Color(1, 1, 1)
	match state:
		State.HIDING:
			status = "Hiding - scared"
			col = Color(1.0, 0.85, 0.4)
		State.PANICKING:
			status = "PANICKING!"
			col = Color(1.0, 0.4, 0.3)
		State.FROZEN:
			status = "Frozen with fear"
			col = Color(1.0, 0.85, 0.4)
		State.GUIDED:
			status = "Following you"
			col = Color(0.5, 1.0, 0.6)
		State.SAFE:
			status = "Safe"
			col = Color(0.4, 1.0, 0.5)
		State.DOWN:
			status = "Collapsed"
			if critical_timer > 0.0:
				status += "  %ds" % int(ceil(critical_timer))
			col = Color(1.0, 0.25, 0.25)
		State.STABILIZED:
			status = "Stable (oxygen)"
			col = Color(0.5, 0.9, 1.0)
		State.DEAD:
			status = "Did not survive"
			col = Color(0.6, 0.6, 0.6)
	if state != State.SAFE and state != State.DOWN and health < 60.0:
		status += "  (hurt %d%%)" % int(health)
		col = col.lerp(Color(1.0, 0.3, 0.2), 0.5)
	var text = "%s\n%s" % [emp_name, status]
	if speech != "":
		text += "\n\"%s\"" % speech
	if label.text != text:
		label.text = text
	label.modulate = col
