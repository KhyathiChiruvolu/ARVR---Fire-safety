extends Node3D
class_name TriageStation

# Outdoor triage point set up by the paramedics: a wheeled stretcher with an oxygen bottle (this is what gets
# wheeled through doors, so it is kept narrow), and a separate red-cross canopy (`canopy_only`) that stays put.
# `stretcher_top` is where a delivered victim is laid.

const STRETCHER_HEIGHT: float = 0.8

var canopy_only: bool = false

var stretcher_top: Vector3:
	get:
		return global_position + Vector3(0, STRETCHER_HEIGHT, 0)

func _ready() -> void:
	_build()

func _mat(color: Color, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

func _build() -> void:
	var steel := _mat(Color(0.75, 0.77, 0.8), 0.9)
	if canopy_only:
		_build_canopy(steel)
		for cx in [-1.3, 1.3]:
			for cz in [-1.3, 1.3]:
				NpcBlocker.add_box(self, Vector3(0.12, 2.4, 0.12), Vector3(cx, 1.2, cz))      # the four poles
		return
	NpcBlocker.add_box(self, Vector3(0.8, 0.9, 1.95), Vector3(0, 0.55, 0))              # the stretcher
	# Stretcher: mattress on a frame with four wheels, lying along Z
	_box(Vector3(0.7, 0.08, 1.9), Vector3(0, STRETCHER_HEIGHT - 0.06, 0), _mat(Color(0.2, 0.35, 0.55)))
	_box(Vector3(0.74, 0.05, 1.94), Vector3(0, STRETCHER_HEIGHT - 0.12, 0), steel)
	for sx in [-0.3, 0.3]:
		for sz in [-0.8, 0.8]:
			_box(Vector3(0.05, 0.7, 0.05), Vector3(sx, 0.4, sz), steel)
			_box(Vector3(0.1, 0.08, 0.1), Vector3(sx, 0.04, sz), _mat(Color(0.05, 0.05, 0.05)))
	# Oxygen bottle with a regulator
	var bottle := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.09
	cyl.height = 0.6
	bottle.mesh = cyl
	bottle.material_override = _mat(Color(0.95, 0.95, 0.97), 0.5)
	bottle.position = Vector3(0.5, 0.3, -0.5)
	add_child(bottle)
	_box(Vector3(0.12, 0.08, 0.12), Vector3(0.5, 0.64, -0.5), _mat(Color(0.2, 0.7, 0.3)))

func _build_canopy(steel: StandardMaterial3D) -> void:
	# Canopy with a red cross
	for cx in [-1.3, 1.3]:
		for cz in [-1.3, 1.3]:
			_box(Vector3(0.06, 2.4, 0.06), Vector3(cx, 1.2, cz), steel)
	_box(Vector3(2.9, 0.06, 2.9), Vector3(0, 2.4, 0), _mat(Color(0.95, 0.95, 0.95)))
	_box(Vector3(0.7, 0.07, 0.2), Vector3(0, 2.44, 0), _mat(Color(0.85, 0.05, 0.05)))
	_box(Vector3(0.2, 0.07, 0.7), Vector3(0, 2.44, 0), _mat(Color(0.85, 0.05, 0.05)))
	var board := Label3D.new()
	board.text = "TRIAGE"
	board.font_size = 64
	board.pixel_size = 0.004
	board.outline_size = 8
	board.modulate = Color(1, 0.3, 0.3)
	board.position = Vector3(0, 2.75, 0)
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(board)
