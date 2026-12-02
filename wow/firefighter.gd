extends Node3D
class_name Firefighter

# NPC firefighter: walks in through the main door, follows the aisle to the
# nearest burning hazard and sprays it until it is out.

signal hazard_put_out(hazard: FireHazard)

enum State { WAITING, ENTERING, SEEKING, MOVING, SPRAYING }

const WALK_SPEED: float = 2.6
const SPRAY_RANGE: float = 3.2
const SUPPRESS_RATE: float = 28.0
const AISLE_Z: float = -5.6
const APPROACH_DISTANCE: float = 2.0    # metres in front of the hazard (toward +Z, the aisle)

var door: MainDoor = null
var entry_route: Array = []             # waypoints from the street to the office aisle
var aisle_z: float = AISLE_Z             # z of the walkway the firefighters use inside
var offset_x: float = 0.0               # spreads firefighters out side by side
var start_delay: float = 0.0

var state: State = State.WAITING
var path: Array = []
var target: FireHazard = null
var walk_phase: float = 0.0
var wait_time: float = 0.0

var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var foam: CPUParticles3D

func _ready() -> void:
	_build_model()
	NpcBlocker.add_person(self)

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.6) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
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

# Faces -Z (Node3D forward). Origin is at the feet.
func _build_model() -> void:
	var coat = _mat(Color(0.9, 0.55, 0.05))
	var pants = _mat(Color(0.12, 0.12, 0.15))
	var stripe = _mat(Color(0.9, 0.95, 0.6), 0.3, 0.3)
	var skin = _mat(Color(0.85, 0.65, 0.5))
	var helmet = _mat(Color(0.85, 0.1, 0.05), 0.2, 0.3)
	var red = _mat(Color(0.85, 0.05, 0.05), 0.3, 0.35)
	var black = _mat(Color(0.05, 0.05, 0.05))

	leg_l = Node3D.new()
	leg_l.position = Vector3(-0.11, 0.85, 0)
	add_child(leg_l)
	_box(leg_l, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(leg_l, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), black)
	leg_r = Node3D.new()
	leg_r.position = Vector3(0.11, 0.85, 0)
	add_child(leg_r)
	_box(leg_r, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(leg_r, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), black)

	_box(self, Vector3(0.5, 0.62, 0.28), Vector3(0, 1.16, 0), coat)          # torso
	_box(self, Vector3(0.52, 0.07, 0.3), Vector3(0, 1.0, 0), stripe)         # reflective bands
	_box(self, Vector3(0.52, 0.07, 0.3), Vector3(0, 1.28, 0), stripe)

	var head = MeshInstance3D.new()
	var sph = SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.24
	head.mesh = sph
	head.material_override = skin
	head.position = Vector3(0, 1.62, 0)
	add_child(head)
	_box(self, Vector3(0.32, 0.12, 0.34), Vector3(0, 1.76, 0), helmet)       # helmet
	_box(self, Vector3(0.38, 0.03, 0.12), Vector3(0, 1.71, 0.2), helmet)     # rear brim

	arm_l = Node3D.new()
	arm_l.position = Vector3(-0.33, 1.42, 0)
	add_child(arm_l)
	_box(arm_l, Vector3(0.13, 0.56, 0.13), Vector3(0, -0.27, 0), coat)
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.33, 1.42, 0)
	add_child(arm_r)
	_box(arm_r, Vector3(0.13, 0.56, 0.13), Vector3(0, -0.27, 0), coat)

	# Extinguisher in the right hand, nozzle pointing forward
	var ext = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.07
	cyl.height = 0.4
	ext.mesh = cyl
	ext.material_override = red
	ext.position = Vector3(0.22, 1.2, -0.3)
	add_child(ext)
	_box(self, Vector3(0.04, 0.04, 0.16), Vector3(0.22, 1.36, -0.38), black)

	foam = CPUParticles3D.new()
	foam.emitting = false
	foam.amount = 60
	foam.lifetime = 0.5
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	foam.direction = Vector3(0, 0, -1)
	foam.spread = 10.0
	foam.gravity = Vector3(0, -1.5, 0)
	foam.initial_velocity_min = 5.0
	foam.initial_velocity_max = 7.5
	foam.scale_amount_min = 0.1
	foam.scale_amount_max = 0.35
	var fm = SphereMesh.new()
	fm.radius = 0.1
	fm.height = 0.2
	var fmat = StandardMaterial3D.new()
	fmat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(0.92, 0.96, 1.0, 0.9)
	fmat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	fm.material = fmat
	foam.mesh = fm
	foam.position = Vector3(0.22, 1.36, -0.5)
	add_child(foam)

func _process(delta: float) -> void:
	match state:
		State.WAITING:
			start_delay -= delta
			if start_delay <= 0.0:
				path = entry_route.duplicate()
				state = State.ENTERING
			_animate_limbs(delta, false, false)
		State.ENTERING:
			if _follow_path(delta):
				state = State.SEEKING
		State.SEEKING:
			_pick_target()
			_animate_limbs(delta, false, false)
		State.MOVING:
			if not target or not target.is_burning:
				state = State.SEEKING
			elif _follow_path(delta):
				state = State.SPRAYING
		State.SPRAYING:
			_spray(delta)

	if state != State.SPRAYING and foam.emitting:
		foam.emitting = false

func _pick_target() -> void:
	var best: FireHazard = null
	var best_d: float = INF
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning:
			var d = global_position.distance_to(h.global_position)
			if d < best_d:
				best_d = d
				best = h
	target = best
	if not target:
		return
	var approach = target.global_position + Vector3(offset_x, 0, APPROACH_DISTANCE)
	approach.y = 0.0
	# Walk along the aisle first so we don't cut through the desks
	path = [Vector3(approach.x, 0, aisle_z), approach]
	state = State.MOVING

## Moves along `path`; returns true when the path is finished.
func _follow_path(delta: float) -> bool:
	if path.is_empty():
		return true
	var next: Vector3 = path[0]
	# Wait for the main door to be fully open before passing through it
	if door and next.z < 7.0 and global_position.z > 6.0 and not door.is_passable():
		door.open()
		_animate_limbs(delta, false, false)
		return false
	var to = next - global_position
	to.y = 0.0
	var dist = to.length()
	var step = WALK_SPEED * delta
	if dist <= step:
		global_position = Vector3(next.x, global_position.y, next.z)
		path.pop_front()
	else:
		var dir = to / dist
		global_position += dir * step
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clamp(10.0 * delta, 0.0, 1.0))
	_animate_limbs(delta, true, false)
	return path.is_empty()

func _spray(delta: float) -> void:
	if not target or not target.is_burning:
		state = State.SEEKING
		return
	var to = target.global_position - global_position
	to.y = 0.0
	if to.length() > SPRAY_RANGE:
		state = State.SEEKING
		return
	var dir = to.normalized()
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clamp(10.0 * delta, 0.0, 1.0))

	# Aim the foam at the flames
	var local_target = to_local(target.global_position + Vector3(0, 0.3, 0)) - foam.position
	foam.direction = local_target.normalized()
	foam.emitting = true

	_animate_limbs(delta, false, true)
	target.set_meta("by_firefighter", true)
	var was_burning = target.is_burning
	target.suppress(SUPPRESS_RATE * delta)
	if was_burning and not target.is_burning:
		emit_signal("hazard_put_out", target)

func _animate_limbs(delta: float, walking: bool, spraying: bool) -> void:
	if walking:
		walk_phase += delta * 9.0
		leg_l.rotation.x = sin(walk_phase) * 0.6
		leg_r.rotation.x = -sin(walk_phase) * 0.6
		arm_l.rotation.x = -sin(walk_phase) * 0.5
		arm_r.rotation.x = -1.0
	else:
		leg_l.rotation.x = lerp(leg_l.rotation.x, 0.0, clamp(10.0 * delta, 0.0, 1.0))
		leg_r.rotation.x = lerp(leg_r.rotation.x, 0.0, clamp(10.0 * delta, 0.0, 1.0))
		arm_l.rotation.x = lerp(arm_l.rotation.x, 0.0, clamp(10.0 * delta, 0.0, 1.0))
		arm_r.rotation.x = -1.3 if spraying else lerp(arm_r.rotation.x, -0.9, clamp(10.0 * delta, 0.0, 1.0))
