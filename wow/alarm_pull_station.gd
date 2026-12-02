extends Node3D
class_name AlarmPullStation

# Wall-mounted manual call point. Its front faces local +Z; rotate the node so that
# +Z points into the room. Pulling it (E) sounds the building alarm.

signal alarm_pulled

var is_pulled: bool = false
var lever: MeshInstance3D
# Reused for other pull stations (e.g. the clean-agent release) by changing these before add_child
var title_text: String = "FIRE ALARM\nPULL DOWN"
var action_prompt: String = "Pull Fire Alarm"
var done_prompt: String = "Fire alarm activated ✅"
var housing_color: Color = Color(0.85, 0.05, 0.05)

func _ready() -> void:
	add_to_group("interactables")
	_build()

func _mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.4
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _build() -> void:
	var red = _mat(housing_color)
	_box(Vector3(0.2, 0.28, 0.04), Vector3.ZERO, red)                                   # housing
	_box(Vector3(0.14, 0.14, 0.02), Vector3(0, -0.02, 0.025), _mat(Color(0.95, 0.95, 0.95)))   # pull plate
	lever = _box(Vector3(0.05, 0.1, 0.03), Vector3(0, 0.0, 0.05), _mat(Color(1.0, 0.85, 0.1), 0.4))
	# Small red indicator lamp
	_box(Vector3(0.03, 0.03, 0.02), Vector3(0.07, 0.1, 0.025), _mat(Color(1, 0.1, 0.1), 1.5))

	var text = Label3D.new()
	text.text = title_text
	text.font_size = 32
	text.pixel_size = 0.0022
	text.outline_size = 4
	text.position = Vector3(0, 0.095, 0.022)
	add_child(text)

	var hit = Area3D.new()
	hit.name = "HitArea"
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	col.shape = box
	col.position = Vector3(0, 0, 0.2)
	hit.add_child(col)
	add_child(hit)

	# VR: the lever can be touched with a fingertip or clicked with the laser pointer
	if XRMode.active:
		var lever_touch := XRButton3D.new()
		lever_touch.name = "LeverTouch"
		lever_touch.visible_body = false
		lever_touch.button_size = Vector3(0.16, 0.2, 0.1)
		lever_touch.position = Vector3(0, 0, 0.06)
		lever_touch.pressed.connect(pull)
		add_child(lever_touch)

func pull() -> void:
	if is_pulled:
		return
	is_pulled = true
	if lever:
		create_tween().tween_property(lever, "position:y", -0.06, 0.15)      # lever drops
	emit_signal("alarm_pulled")

func reset() -> void:
	is_pulled = false
	if lever:
		lever.position.y = 0.0
