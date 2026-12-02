class_name VRWristHUD
extends Node3D

# Small status display strapped to the left wrist: extinguisher type + agent level,
# P.A.S.S. indicators, oxygen, score and timer. Built from meshes + Label3D (no viewport needed).

const OFF := Color(0.35, 0.35, 0.38)
const ON := Color(0.3, 1.0, 0.4)
const BAR_WIDTH := 0.11

var _type_label: Label3D
var _agent_fill: MeshInstance3D
var _o2_fill: MeshInstance3D
var _pass_labels: Array[Label3D] = []
var _info_label: Label3D

func _ready() -> void:
	var bg := MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(0.15, 0.12)
	bg.mesh = bg_mesh
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.03, 0.03, 0.05, 0.82)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bg.material_override = bg_mat
	add_child(bg)

	_type_label = _label("NO EXTINGUISHER", Vector3(0, 0.048, 0.001), 0.0006, 30, Color(1, 0.9, 0.4))
	_agent_fill = _bar(Vector3(0, 0.03, 0.001), Color(0.9, 0.95, 1.0))

	for i in range(4):
		var l := _label("PASS"[i], Vector3(-0.045 + i * 0.03, 0.008, 0.001), 0.0007, 40, OFF)
		_pass_labels.append(l)

	_label("O2", Vector3(-0.062, -0.017, 0.001), 0.0005, 26, Color(0.7, 0.9, 1.0))
	_o2_fill = _bar(Vector3(0.012, -0.017, 0.001), Color(0.3, 0.8, 1.0))
	_info_label = _label("", Vector3(0, -0.044, 0.001), 0.00055, 28, Color(1, 0.85, 0.2))

func _label(text: String, pos: Vector3, px: float, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = px
	l.font_size = size
	l.modulate = color
	l.outline_size = 0
	l.no_depth_test = true
	l.position = pos
	add_child(l)
	return l

func _bar(pos: Vector3, color: Color) -> MeshInstance3D:
	var back := MeshInstance3D.new()
	var back_mesh := QuadMesh.new()
	back_mesh.size = Vector2(BAR_WIDTH, 0.01)
	back.mesh = back_mesh
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.15, 0.15, 0.18)
	back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back.material_override = back_mat
	back.position = pos
	add_child(back)

	var fill := MeshInstance3D.new()
	var fill_mesh := QuadMesh.new()
	fill_mesh.size = Vector2(BAR_WIDTH, 0.01)
	fill.mesh = fill_mesh
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = color
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill.material_override = fill_mat
	fill.position = Vector3(0, 0, 0.0005)
	back.add_child(fill)
	return fill

func _set_bar(fill: MeshInstance3D, fraction: float, color: Color) -> void:
	fraction = clampf(fraction, 0.001, 1.0)
	fill.scale.x = fraction
	fill.position.x = -BAR_WIDTH * 0.5 * (1.0 - fraction)
	(fill.material_override as StandardMaterial3D).albedo_color = color

func update_state(ext: FireExtinguisher, oxygen: float, score: int, elapsed: float) -> void:
	if ext:
		_type_label.text = "%s  %s" % [ext.get_type_name(), ext.get_type_classes()]
		var frac := ext.capacity / maxf(ext.max_capacity, 0.001)
		_set_bar(_agent_fill, frac, Color(0.9, 0.95, 1.0) if frac > 0.25 else Color(1.0, 0.4, 0.2))
		var lit := [ext.pin_pulled, ext.flag_aim, ext.is_spraying, ext.flag_sweep]
		for i in range(4):
			_pass_labels[i].modulate = ON if lit[i] else OFF
	else:
		_type_label.text = "NO EXTINGUISHER"
		_set_bar(_agent_fill, 0.001, Color(0.9, 0.95, 1.0))
		for l in _pass_labels:
			l.modulate = OFF
	_set_bar(_o2_fill, oxygen / 100.0, Color(0.3, 0.8, 1.0) if oxygen > 30.0 else Color(1.0, 0.3, 0.2))
	_info_label.text = "SCORE %d   %d:%02d" % [score, int(elapsed) / 60, int(elapsed) % 60]
