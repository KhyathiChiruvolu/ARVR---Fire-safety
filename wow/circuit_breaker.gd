extends Node3D
class_name CircuitBreaker

# Wall-mounted main breaker box (front faces local +Z; rotate so +Z points into the room).
# Cutting the power kills electrical arcs and makes water safe on electrical fires, but plunges
# the building into emergency lighting: bring the headlamp (T).

signal power_changed(on: bool)

var power_on: bool = true
var lever: MeshInstance3D
var lamp_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("interactables")
	_build()

func _mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _build() -> void:
	_box(Vector3(0.55, 0.75, 0.1), Vector3.ZERO, _mat(Color(0.45, 0.47, 0.5)))                    # cabinet
	_box(Vector3(0.47, 0.67, 0.02), Vector3(0, 0, 0.055), _mat(Color(0.32, 0.34, 0.37)))          # door plate
	_box(Vector3(0.14, 0.24, 0.03), Vector3(0, 0.08, 0.08), _mat(Color(0.12, 0.12, 0.13)))        # lever slot
	lever = _box(Vector3(0.07, 0.11, 0.05), Vector3(0, 0.13, 0.1), _mat(Color(0.9, 0.1, 0.1), 0.3))
	var lamp := _box(Vector3(0.05, 0.05, 0.02), Vector3(0.17, 0.29, 0.07), _mat(Color(0.2, 1.0, 0.3), 1.5))
	lamp_mat = lamp.material_override
	var text := Label3D.new()
	text.text = "MAIN POWER\n400V"
	text.font_size = 32
	text.pixel_size = 0.0022
	text.outline_size = 4
	text.position = Vector3(0, -0.15, 0.07)
	add_child(text)
	var hit := Area3D.new()
	hit.name = "HitArea"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.8, 0.4)
	col.shape = box
	col.position = Vector3(0, 0, 0.15)
	hit.add_child(col)
	add_child(hit)

func toggle() -> void:
	set_power(not power_on)

func set_power(on: bool, silent: bool = false) -> void:
	if on == power_on:
		return
	power_on = on
	if lever:
		lever.position.y = 0.13 if on else 0.03
	if lamp_mat:
		lamp_mat.albedo_color = Color(0.2, 1.0, 0.3) if on else Color(1.0, 0.15, 0.1)
		lamp_mat.emission = lamp_mat.albedo_color
	if not silent:
		power_changed.emit(on)

func reset() -> void:
	set_power(true, true)
