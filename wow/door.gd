extends Node3D
class_name MainDoor

# Wraps the two existing entrance door leaves so they swing open inward on a hinge.
# The player interacts with the HitArea (E); firefighters open it when they arrive.

const OPEN_TIME: float = 0.8

var is_open: bool = false
var is_animating: bool = false
var leaves: Array = []          # [{pivot: Node3D, angle: float}]
var tween: Tween
var open_time: float = OPEN_TIME

func _ready() -> void:
	add_to_group("interactables")
	var hit_area = Area3D.new()
	hit_area.name = "HitArea"
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 1.4)
	col.shape = box
	hit_area.add_child(col)
	add_child(hit_area)

## left / right are the existing door leaf bodies (each 0.9 m wide).
func setup(left: Node3D, right: Node3D) -> void:
	_add_leaf(left, -0.45, PI / 2.0)    # left hinge on the outer edge, opens inward (toward -Z)
	_add_leaf(right, 0.45, -PI / 2.0)

func _add_leaf(leaf: Node3D, hinge_offset: float, open_angle: float) -> void:
	var pivot = Node3D.new()
	leaf.get_parent().add_child(pivot)
	pivot.global_position = leaf.global_position + Vector3(hinge_offset, 0, 0)
	leaf.reparent(pivot, true)
	leaves.append({"pivot": pivot, "angle": open_angle})

## Jammed doors (set by a scenario) will not open until pried with the crowbar.
var jammed: bool = false

# Door heat: a superheated room behind the door makes opening it a backdraft
signal backdraft(door: MainDoor)
var hot: bool = false
var checked: bool = false
var _puff: CPUParticles3D

func set_hot(value: bool) -> void:
	hot = value
	if value and _puff == null:
		_puff = CPUParticles3D.new()
		_puff.amount = 24
		_puff.lifetime = 1.6
		_puff.direction = Vector3(0, 1, 0)
		_puff.spread = 35.0
		_puff.gravity = Vector3(0, 0.4, 0)
		_puff.initial_velocity_min = 0.2
		_puff.initial_velocity_max = 0.5
		_puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_puff.emission_box_extents = Vector3(0.9, 0.02, 0.15)
		_puff.position = Vector3(0, -1.05, 0)
		var mesh := SphereMesh.new()
		mesh.radius = 0.09
		mesh.height = 0.18
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.25, 0.23, 0.22, 0.55)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = mat
		_puff.mesh = mesh
		add_child(_puff)
	if _puff:
		_puff.emitting = value

## Player pressed [F]: report what the handle feels like.
func check_heat() -> String:
	checked = true
	if hot:
		return "🔥 The handle is HOT and smoke is puffing under the door. BACKDRAFT RISK: stay low, stand clear, or keep it shut!"
	return "The door is cool to the touch. Probably safe to open."

func pry() -> bool:
	if not jammed:
		return false
	jammed = false
	open()
	return true

func is_passable() -> bool:
	return is_open and not is_animating

func toggle() -> void:
	if jammed:
		return
	if is_open:
		close()
	else:
		open()

func open() -> void:
	if is_open:
		return
	if hot:
		hot = false
		if _puff:
			_puff.emitting = false
		backdraft.emit(self)
	_animate(true)

func close(instant: bool = false) -> void:
	if not is_open and not is_animating:
		return
	_animate(false, instant)

func _animate(opening: bool, instant: bool = false) -> void:
	is_open = opening
	if tween:
		tween.kill()
	if instant:
		for l in leaves:
			l.pivot.rotation.y = l.angle if opening else 0.0
		is_animating = false
		return
	is_animating = true
	tween = create_tween().set_parallel(true)
	for l in leaves:
		tween.tween_property(l.pivot, "rotation:y", l.angle if opening else 0.0, open_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.finished.connect(func(): is_animating = false)
