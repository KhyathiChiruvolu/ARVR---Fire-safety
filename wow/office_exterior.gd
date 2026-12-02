extends Node3D
class_name OfficeExterior

# Decorative exterior for the existing office block (outer walls x = ±8.2,
# z = -12.05 .. 6.2, height 3 m). Everything here sits OUTSIDE the walls, so the
# interior is untouched: cladding and glass panels, an entrance canopy with a
# sign, a roof edge, a forecourt with planters and street lamps.

const WALL_TOP: float = 3.0
const CHARCOAL := Color(0.16, 0.17, 0.2)
const LIGHT := Color(0.9, 0.91, 0.93)

var mats: Dictionary = {}

func build() -> void:
	_make_materials()
	_build_south_facade()
	_build_west_facade()
	_build_east_lobby_facade()
	_build_canopy_and_sign()
	_build_roof()
	_build_forecourt()

func _make_materials() -> void:
	mats["charcoal"] = _mat(CHARCOAL, 0.6, 0.35)
	mats["light"] = _mat(LIGHT, 0.1, 0.5)
	mats["frame"] = _mat(Color(0.7, 0.72, 0.76), 0.9, 0.25)
	mats["wood"] = _mat(Color(0.55, 0.38, 0.22), 0.0, 0.6)
	mats["concrete"] = _mat(Color(0.72, 0.72, 0.7), 0.0, 0.95)
	mats["green"] = _mat(Color(0.18, 0.42, 0.2), 0.0, 0.9)
	var glass = _mat(Color(0.12, 0.24, 0.34), 0.9, 0.08)
	glass.emission_enabled = true
	glass.emission = Color(0.1, 0.2, 0.3)
	glass.emission_energy_multiplier = 0.25
	mats["glass"] = glass
	var lamp = _mat(Color(1.0, 0.95, 0.75), 0.0, 0.4)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.9, 0.6)
	lamp.emission_energy_multiplier = 3.0
	mats["lamp"] = lamp

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.6) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _box(size: Vector3, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	return mi

## Cladding for a wall run. `origin` is the outer face at the start of the run,
## `length` runs along +X (south wall) or +Z (side walls); `out` is the outward
## direction (+1 / -1) along the wall's normal axis.
func _cladding(start: float, length: float, face: float, along_x: bool, out: float) -> void:
	var mid = start + length * 0.5
	# Local helper: size/position with the wall axis and normal axis swapped as needed
	var s = func(along: float, h: float, depth: float) -> Vector3:
		return Vector3(along, h, depth) if along_x else Vector3(depth, h, along)
	var p = func(along_pos: float, y: float, depth_off: float) -> Vector3:
		var n = face + out * depth_off
		return Vector3(along_pos, y, n) if along_x else Vector3(n, y, along_pos)

	_box(s.call(length, 0.25, 0.1), p.call(mid, 0.125, 0.05), "charcoal")            # plinth
	_box(s.call(length, 2.4, 0.06), p.call(mid, 1.45, 0.03), "charcoal")             # panel wall
	_box(s.call(length - 0.5, 1.3, 0.08), p.call(mid, 1.7, 0.06), "glass")           # glass ribbon
	_box(s.call(length, 0.06, 0.12), p.call(mid, 1.02, 0.06), "frame")               # sill
	_box(s.call(length, 0.06, 0.12), p.call(mid, 2.38, 0.06), "frame")               # head
	var count = int(length / 1.5)
	for i in range(count + 1):                                                        # mullions
		var a = start + 0.25 + (length - 0.5) * float(i) / float(max(count, 1))
		_box(s.call(0.06, 1.3, 0.1), p.call(a, 1.7, 0.07), "frame")
	_box(s.call(length, 0.4, 0.2), p.call(mid, 2.9, 0.1), "light")                   # fascia band

func _build_south_facade() -> void:
	_cladding(-8.2, 6.9, 6.2, true, 1.0)   # x -8.2 .. -1.3
	_cladding(1.3, 6.9, 6.2, true, 1.0)    # x 1.3 .. 8.2

func _build_west_facade() -> void:
	# z -12.05 .. 6.2, with a gap (z -11.2 .. -8.8) for the fire-stairwell door
	_cladding(-12.05, 0.85, -8.2, false, -1.0)
	_cladding(-8.8, 15.0, -8.2, false, -1.0)

func _build_east_lobby_facade() -> void:
	_cladding(0.2, 6.0, 8.2, false, 1.0)   # lobby part of the east wall (z 0.2 .. 6.2)

func _build_canopy_and_sign() -> void:
	# Cantilevered canopy over the entrance
	_box(Vector3(5.6, 0.18, 2.6), Vector3(0, 3.05, 7.4), "light")
	_box(Vector3(5.6, 0.06, 0.06), Vector3(0, 2.94, 8.7), "frame")
	# Warm light strip under the canopy
	var strip = _box(Vector3(4.0, 0.04, 0.1), Vector3(0, 2.95, 7.6), "lamp")
	strip.name = "CanopyLight"
	var light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.9, 0.7)
	light.light_energy = 0.8
	light.omni_range = 6.0
	light.position = Vector3(0, 2.7, 7.4)
	add_child(light)
	# Sign plate + lettering above the door
	_box(Vector3(3.2, 0.5, 0.06), Vector3(0, 2.72, 6.27), "charcoal")
	var sign_text = Label3D.new()
	sign_text.text = "NEXUS WORKS"
	sign_text.font_size = 72
	sign_text.pixel_size = 0.0055
	sign_text.outline_size = 6
	sign_text.modulate = Color(0.95, 0.97, 1.0)
	sign_text.position = Vector3(0, 2.72, 6.32)
	add_child(sign_text)

func _build_roof() -> void:
	# Roof slab + parapet + rooftop plant
	_box(Vector3(16.8, 0.1, 18.6), Vector3(0, 3.27, -3.0), "concrete")
	_box(Vector3(16.8, 0.5, 0.25), Vector3(0, 3.55, 6.15), "light")          # south edge
	_box(Vector3(16.8, 0.5, 0.25), Vector3(0, 3.55, -12.15), "light")        # north edge
	_box(Vector3(0.25, 0.5, 18.6), Vector3(-8.35, 3.55, -3.0), "light")      # west edge
	_box(Vector3(0.25, 0.5, 6.2), Vector3(8.35, 3.55, 3.05), "light")        # east edge (lobby part)
	_box(Vector3(3.0, 1.2, 2.0), Vector3(-4.0, 3.9, -6.0), "frame")          # HVAC units
	_box(Vector3(2.4, 1.0, 1.8), Vector3(3.0, 3.8, -8.0), "frame")

func _build_forecourt() -> void:
	# Paving beside the entrance road (road starts at z = 7, x = ±4)
	_box(Vector3(8.0, 0.04, 8.0), Vector3(-8.0, 0.02, 10.2), "concrete")
	_box(Vector3(8.0, 0.04, 8.0), Vector3(8.0, 0.02, 10.2), "concrete")
	_box(Vector3(8.0, 0.04, 0.8), Vector3(0, 0.02, 6.6), "concrete")

	# Planters with hedges either side of the door
	for x in [-6.0, 6.0]:
		_box(Vector3(3.0, 0.5, 0.7), Vector3(x, 0.27, 7.0), "charcoal")
		_box(Vector3(2.8, 0.45, 0.55), Vector3(x, 0.72, 7.0), "green")
	# Wooden benches
	for x in [-6.0, 6.0]:
		_box(Vector3(1.8, 0.08, 0.45), Vector3(x, 0.45, 9.5), "wood")
		_box(Vector3(0.08, 0.42, 0.4), Vector3(x - 0.75, 0.21, 9.5), "charcoal")
		_box(Vector3(0.08, 0.42, 0.4), Vector3(x + 0.75, 0.21, 9.5), "charcoal")

	# Street lamps along the entrance road
	for pos in [Vector3(-5.0, 0, 13.0), Vector3(5.0, 0, 13.0), Vector3(-5.0, 0, 20.0), Vector3(5.0, 0, 20.0)]:
		_build_lamp(pos)

func _build_lamp(pos: Vector3) -> void:
	var pole = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.07
	cyl.height = 5.0
	pole.mesh = cyl
	pole.material_override = mats["charcoal"]
	pole.position = pos + Vector3(0, 2.5, 0)
	add_child(pole)
	var toward_road = -signf(pos.x)
	_box(Vector3(0.9, 0.06, 0.1), pos + Vector3(toward_road * 0.4, 5.0, 0), "charcoal")
	_box(Vector3(0.35, 0.08, 0.2), pos + Vector3(toward_road * 0.8, 4.95, 0), "lamp")
