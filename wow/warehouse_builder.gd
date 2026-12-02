extends Node3D
class_name WarehouseBuilder

# Procedural chemical warehouse. Interior spans x -9..9, z -6..6 (walls 0.2 thick, 4 m high).
#
#   north (-z)   [ QA BOOTH (NW, locked door) ][ pallet racks ......... ][ gas cylinders (NE) ]
#   middle       [ drum area (fire) ][ ACID POOL ][ open floor ]
#   south (+z)   [ workbench / extinguishers ..... entrance (two leaves) at x = 3.5 ]

const WALL_H: float = 4.0
const T: float = 0.2
const ENTRANCE_X: float = 3.5
const HALF_X: float = 9.0
const HALF_Z: float = 6.0
const BOOTH_DOOR_X: float = -7.2
const BOOTH_WALL_Z: float = -2.5

var mats: Dictionary = {}
var entrance_left: StaticBody3D
var entrance_right: StaticBody3D
var barrel_fire_pos: Vector3 = Vector3(2.0, 0.9, -2.5)
var cylinder_pos: Vector3 = Vector3(7.6, 1.0, -4.4)
var pallet_fire_pos: Vector3 = Vector3(-1.0, 0.8, -4.6)
var operator_pos: Vector3 = Vector3(5.2, 0, -0.6)
var chemist_pos: Vector3 = Vector3(-7.2, 0, -4.6)
var pool_rect: Rect2 = Rect2(-3.6, -0.6, 3.0, 2.6)     # x, z, width, depth of the acid pool
var booth_door_pos: Vector3 = Vector3(BOOTH_DOOR_X, 1.1, BOOTH_WALL_Z)

func build() -> void:
	_make_materials()
	_build_shell()
	_build_entrance()
	_build_booth()
	_build_racks()
	_build_drums()
	_build_cylinders()
	_build_pool()
	_build_forklift_scene()
	_build_signs()
	_build_lights()
	_build_decor()

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.7, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _make_materials() -> void:
	mats["wall"] = _mat(Color(0.62, 0.64, 0.66), 0.0, 0.9)
	mats["ceil"] = _mat(Color(0.5, 0.52, 0.55), 0.0, 0.9)
	mats["floor"] = _mat(Color(0.36, 0.37, 0.38), 0.1, 0.6)
	mats["yellow"] = _mat(Color(0.95, 0.8, 0.1), 0.0, 0.6)
	mats["rack"] = _mat(Color(0.15, 0.3, 0.6), 0.5, 0.4)
	mats["crate"] = _mat(Color(0.65, 0.5, 0.3), 0.0, 0.9)
	mats["drum_blue"] = _mat(Color(0.1, 0.3, 0.7), 0.4, 0.4)
	mats["drum_red"] = _mat(Color(0.75, 0.1, 0.1), 0.4, 0.4)
	mats["cyl"] = _mat(Color(0.7, 0.72, 0.75), 0.8, 0.3)
	mats["cyl_top"] = _mat(Color(0.85, 0.15, 0.1), 0.6, 0.3)
	mats["pool"] = _mat(Color(0.55, 0.95, 0.15, 0.75), 0.2, 0.1, 0.6)
	mats["pool"].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["door"] = _mat(Color(0.3, 0.33, 0.4), 0.4, 0.5)
	mats["glass"] = _mat(Color(0.6, 0.8, 0.9, 0.35), 0.0, 0.1)
	mats["glass"].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["forklift"] = _mat(Color(0.95, 0.6, 0.05), 0.3, 0.5)
	mats["ceil_light"] = _mat(Color(1, 1, 0.95), 0.0, 0.5, 1.0)

func _vis(size: Vector3, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	return mi

func _solid(size: Vector3, pos: Vector3, mat_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mats[mat_name]
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body

func _cylinder(radius: float, height: float, pos: Vector3, mat_name: String, solid: bool = true) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	mi.mesh = c
	mi.material_override = mats[mat_name]
	body.add_child(mi)
	if solid:
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		col.shape = shape
		body.add_child(col)
	add_child(body)

func _label(text: String, pos: Vector3, yaw: float, size: int = 44, color: Color = Color(1, 1, 1)) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.outline_size = 6
	l.modulate = color
	l.position = pos
	l.rotation.y = yaw
	add_child(l)

func _build_shell() -> void:
	_solid(Vector3(18.4, 0.2, 12.4), Vector3(0, -0.1, 0), "floor")
	_solid(Vector3(18.4, 0.2, 12.4), Vector3(0, WALL_H + 0.1, 0), "ceil")
	var y := WALL_H * 0.5
	var zs := HALF_Z + T * 0.5
	# South wall either side of the entrance gap (x 2.5 .. 4.5)
	_solid(Vector3(11.5, WALL_H, T), Vector3(-3.25, y, zs), "wall")
	_solid(Vector3(4.5, WALL_H, T), Vector3(6.75, y, zs), "wall")
	_solid(Vector3(2.0, WALL_H - 2.2, T), Vector3(ENTRANCE_X, 2.2 + (WALL_H - 2.2) * 0.5, zs), "wall")
	_solid(Vector3(18.4, WALL_H, T), Vector3(0, y, -zs), "wall")
	_solid(Vector3(T, WALL_H, 12.4), Vector3(-HALF_X - T * 0.5, y, 0), "wall")
	_solid(Vector3(T, WALL_H, 12.4), Vector3(HALF_X + T * 0.5, y, 0), "wall")
	_vis(Vector3(18.0, 0.12, 0.02), Vector3(0, 0.3, HALF_Z - 0.02), "yellow")

func _build_entrance() -> void:
	entrance_left = _leaf(Vector3(ENTRANCE_X - 0.52, 1.1, HALF_Z + 0.06), 0.9)
	entrance_right = _leaf(Vector3(ENTRANCE_X + 0.52, 1.1, HALF_Z + 0.06), 0.9)
	_solid(Vector3(2.0, 0.2, 0.3), Vector3(ENTRANCE_X, -0.1, HALF_Z + 0.1), "floor")

func _leaf(pos: Vector3, width: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(width, 2.2, 0.08)
	mi.mesh = b
	mi.material_override = mats["door"]
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 2.2, 0.08)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body

## Glass-topped quality-testing booth in the north-west corner; its only door is a JammedDoor.
func _build_booth() -> void:
	var gap_l := BOOTH_DOOR_X - 0.55
	var gap_r := BOOTH_DOOR_X + 0.55
	_solid(Vector3(gap_l + HALF_X, 2.8, T), Vector3((gap_l - HALF_X) * 0.5, 1.4, BOOTH_WALL_Z), "wall")
	_solid(Vector3(-5.5 - gap_r, 2.8, T), Vector3((gap_r - 5.5) * 0.5, 1.4, BOOTH_WALL_Z), "wall")
	_solid(Vector3(1.1, 0.6, T), Vector3(BOOTH_DOOR_X, 2.5, BOOTH_WALL_Z), "wall")          # above the door
	_vis(Vector3(HALF_X - 5.5, 0.9, 0.05), Vector3((-HALF_X - 5.5) * 0.5, 3.25, BOOTH_WALL_Z), "glass")
	_solid(Vector3(T, 2.8, 3.5), Vector3(-5.5, 1.4, -4.25), "wall")
	_vis(Vector3(0.05, 0.9, 3.5), Vector3(-5.5, 3.25, -4.25), "glass")
	_solid(Vector3(3.5, 0.06, 3.5), Vector3(-7.25, 2.83, -4.25), "ceil")
	_solid(Vector3(1.6, 0.9, 0.7), Vector3(-8.1, 0.45, -5.5), "wall")                         # test bench
	_label("QA TESTING BOOTH", Vector3(BOOTH_DOOR_X, 3.0, BOOTH_WALL_Z + 0.14), 0.0, 30)

func _build_racks() -> void:
	# Pallet racking along the north wall east of the booth
	for i in range(4):
		var x := -3.2 + i * 2.4
		for lvl in [0.6, 1.7, 2.8]:
			_solid(Vector3(2.0, 0.1, 0.9), Vector3(x, lvl, -5.4), "rack")
			_vis(Vector3(1.5, 0.5, 0.7), Vector3(x, lvl + 0.3, -5.4), "crate")
	# Free-standing crate stacks
	_solid(Vector3(1.2, 1.2, 1.2), Vector3(-5.0, 0.6, 2.2), "crate")
	_solid(Vector3(1.2, 1.2, 1.2), Vector3(-5.0, 1.8, 2.2), "crate")
	_solid(Vector3(1.2, 0.8, 1.2), Vector3(7.5, 0.4, 3.2), "crate")

func _build_drums() -> void:
	for i in range(6):
		var col := "drum_blue" if i % 2 == 0 else "drum_red"
		_cylinder(0.3, 0.9, Vector3(1.0 + (i % 3) * 0.7, 0.45, -2.9 + (i / 3) * 0.7), col)

func _build_cylinders() -> void:
	for i in range(4):
		var p := Vector3(7.0 + i * 0.45, 0.6, -4.9)
		_cylinder(0.14, 1.2, p, "cyl")
		_cylinder(0.15, 0.14, p + Vector3(0, 0.6, 0), "cyl_top", false)
	_vis(Vector3(2.4, 0.15, 0.7), Vector3(7.75, 0.08, -4.9), "yellow")
	_label("COMPRESSED GAS\nKEEP COOL", Vector3(7.75, 2.0, -5.85), 0.0, 30, Color(1.0, 0.4, 0.2))

func _build_pool() -> void:
	var c := pool_rect.get_center()
	_vis(Vector3(pool_rect.size.x, 0.03, pool_rect.size.y), Vector3(c.x, 0.02, c.y), "pool")
	_label("CORROSIVE\nSPILL", Vector3(c.x, 1.3, pool_rect.position.y - 0.1), 0.0, 32, Color(0.7, 1.0, 0.2))

func _build_forklift_scene() -> void:
	# Toppled pallet load pinning the operator, next to a forklift
	_solid(Vector3(1.4, 0.5, 1.0), Vector3(operator_pos.x + 0.9, 0.25, operator_pos.z), "crate")
	_solid(Vector3(1.0, 0.6, 1.0), Vector3(operator_pos.x + 0.6, 0.8, operator_pos.z + 0.3), "crate")
	_solid(Vector3(1.3, 1.0, 2.2), Vector3(operator_pos.x + 2.0, 0.6, operator_pos.z + 1.6), "forklift")
	_solid(Vector3(1.3, 1.4, 0.1), Vector3(operator_pos.x + 2.0, 1.7, operator_pos.z + 0.6), "forklift")

func _build_signs() -> void:
	_label("CHEMICAL WAREHOUSE\nHAZMAT STORAGE", Vector3(0, 3.4, HALF_Z - 0.1), PI, 40, Color(1.0, 0.85, 0.2))
	_label("FLAMMABLE LIQUIDS", Vector3(1.7, 2.0, -3.6), 0.0, 26, Color(1.0, 0.3, 0.2))

func _build_lights() -> void:
	for spec in [Vector3(-5, 3.6, 2.5), Vector3(0, 3.6, 2.5), Vector3(5, 3.6, 2.5), Vector3(-2, 3.6, -3), Vector3(4, 3.6, -3)]:
		var l := OmniLight3D.new()
		l.position = spec
		l.light_energy = 1.3
		l.omni_range = 9.0
		l.light_color = Color(0.95, 0.96, 0.9)
		add_child(l)
		_vis(Vector3(1.2, 0.04, 0.3), spec + Vector3(0, 0.3, 0), "ceil_light")

# -------------------------------------------------------------------- furnishing

func _pallet_stack(center: Vector3, layers: int, box_mat: String) -> void:
	_solid(Vector3(1.2, 0.15, 1.0), center + Vector3(0, 0.075, 0), "pallet")
	for i in range(layers):
		_solid(Vector3(1.05, 0.55, 0.85), center + Vector3(0, 0.15 + 0.275 + i * 0.55, 0), box_mat)
	_vis(Vector3(1.08, 0.04, 0.04), center + Vector3(0, 0.45, 0.43), "yellow")               # strapping

func _build_decor() -> void:
	mats["pallet"] = _mat(Color(0.6, 0.45, 0.25), 0.0, 0.95)
	mats["box_white"] = _mat(Color(0.88, 0.86, 0.8), 0.0, 0.9)
	mats["box_blue"] = _mat(Color(0.2, 0.35, 0.6), 0.0, 0.9)
	mats["steel"] = _mat(Color(0.7, 0.72, 0.75), 0.8, 0.3)
	mats["desk"] = _mat(Color(0.5, 0.4, 0.3), 0.0, 0.7)
	mats["black"] = _mat(Color(0.05, 0.05, 0.06), 0.3, 0.4)
	mats["screen"] = _mat(Color(0.1, 0.3, 0.45), 0.0, 0.3, 1.2)
	mats["truss"] = _mat(Color(0.28, 0.3, 0.34), 0.6, 0.5)
	mats["shutter"] = _mat(Color(0.5, 0.52, 0.55), 0.5, 0.5)
	mats["red"] = _mat(Color(0.8, 0.1, 0.1), 0.3, 0.5)
	mats["cabinet"] = _mat(Color(0.95, 0.8, 0.1), 0.2, 0.6)
	# Safety lane markings on the floor (yellow)
	_vis(Vector3(17.6, 0.012, 0.12), Vector3(0, 0.008, 4.4), "yellow")
	_vis(Vector3(17.6, 0.012, 0.12), Vector3(0, 0.008, 5.0), "yellow")
	_vis(Vector3(0.12, 0.012, 10.0), Vector3(-5.0, 0.008, -0.6), "yellow")
	_vis(Vector3(0.12, 0.012, 8.0), Vector3(5.6, 0.008, 0.6), "yellow")
	# Steel roof trusses across the hall, purlins along it and a ventilation duct
	for x in [-7.5, -4.5, -1.5, 1.5, 4.5, 7.5]:
		_vis(Vector3(0.18, 0.28, 12.0), Vector3(x, 3.85, 0), "truss")
	for z in [-3.5, 0.0, 3.5]:
		_vis(Vector3(18.0, 0.14, 0.14), Vector3(0, 3.72, z), "truss")
	var duct := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.2
	dm.bottom_radius = 0.2
	dm.height = 17.0
	duct.mesh = dm
	duct.material_override = mats["steel"]
	duct.rotation_degrees = Vector3(0, 0, 90)
	duct.position = Vector3(0, 3.4, 1.8)
	add_child(duct)
	# West wall: two racks of boxed stock
	for z in [0.6, 1.8]:
		_solid(Vector3(0.6, 2.4, 1.1), Vector3(-8.65, 1.2, z), "rack")
		for lvl in [0.35, 1.05, 1.75]:
			_vis(Vector3(0.45, 0.5, 0.9), Vector3(-8.6, lvl + 0.15, z), "crate")
	# Drum pallet, pallets of goods, and a pallet jack
	_solid(Vector3(1.3, 0.12, 1.3), Vector3(-8.3, 0.06, -1.1), "pallet")
	for k in range(4):
		_cylinder(0.28, 0.9, Vector3(-8.6 + (k % 2) * 0.6, 0.57, -1.4 + (k / 2) * 0.6), "drum_blue" if k % 2 == 0 else "drum_red")
	_pallet_stack(Vector3(-7.6, 0.0, 4.7), 3, "box_white")
	_pallet_stack(Vector3(-6.2, 0.0, 4.7), 2, "box_blue")
	_pallet_stack(Vector3(7.4, 0.0, -2.2), 2, "box_white")
	_solid(Vector3(0.5, 0.14, 1.1), Vector3(6.2, 0.11, 2.6), "steel")
	_vis(Vector3(0.05, 0.9, 0.05), Vector3(6.2, 0.55, 3.1), "red")
	# Foreman's desk against the east wall
	_solid(Vector3(0.7, 0.75, 1.4), Vector3(8.5, 0.375, 2.2), "desk")
	_vis(Vector3(0.05, 0.3, 0.45), Vector3(8.75, 1.0, 2.2), "screen")
	_cylinder(0.22, 0.5, Vector3(7.8, 0.25, 2.2), "black")
	# Flammable-liquids cabinet, fire hose reel and warning signs
	_solid(Vector3(0.55, 1.8, 0.9), Vector3(-2.2, 0.9, -5.55), "cabinet")
	_label("FLAMMABLE", Vector3(-2.2, 1.6, -5.08), 0.0, 24, Color(0.8, 0.1, 0.1))
	_cylinder(0.3, 0.12, Vector3(8.85, 1.3, 5.6), "red")
	_label("FORKLIFT TRAFFIC\nWATCH FOR PEDESTRIANS", Vector3(0, 2.6, -5.85), 0.0, 32, Color(1.0, 0.85, 0.2))
	_label("NO SMOKING", Vector3(-8.9, 2.4, 3.5), PI / 2.0, 34, Color(1, 0.3, 0.3))
	# Closed roller shutter on the east wall (loading dock): NOT an exit
	_vis(Vector3(0.1, 2.8, 2.6), Vector3(HALF_X - 0.05, 1.4, 4.4), "shutter")
	for i in range(9):
		_vis(Vector3(0.12, 0.05, 2.6), Vector3(HALF_X - 0.05, 0.3 + i * 0.3, 4.4), "steel")
	_label("LOADING DOCK\nCLOSED", Vector3(HALF_X - 0.12, 3.2, 4.4), -PI / 2.0, 28, Color(1, 1, 1))
