extends Node3D
class_name LabBuilder

# Procedural tech lab. Interior spans x -7..7, z -5..5 (walls 0.2 thick, 3 m high).
#
#   north (-z)   [ SERVER ROOM: two rack rows with a cold aisle between them ........ ]
#   z = -0.5     ==== partition wall, single (hot) door at x = -3.5 ====================
#   south (+z)   [ BATTERY LAB: charging racks (east), shower (west), entrance door x = 3.5 ]
#
# Exposes the positions the scenario script needs (fires, people, door leaves ...).

const WALL_H: float = 3.0
const T: float = 0.2
const PARTITION_Z: float = -0.5
const SERVER_DOOR_X: float = -3.5
const ENTRANCE_X: float = 3.5

var mats: Dictionary = {}

var entrance_left: StaticBody3D
var entrance_right: StaticBody3D
var server_leaf: StaticBody3D
var server_fire_pos: Vector3 = Vector3(2.0, 1.1, -3.6)
var arc_pos: Vector3 = Vector3(SERVER_DOOR_X, 1.0, -1.6)
var battery_fire_pos: Vector3 = Vector3(6.3, 0.9, 3.0)
var engineer_pos: Vector3 = Vector3(4.6, 0, -3.1)
var researcher_pos: Vector3 = Vector3(-6.2, 0, 4.2)
var researcher_exit: Vector3 = Vector3(-4.8, 0, 3.0)

func build() -> void:
	_make_materials()
	_build_shell()
	_build_doors()
	_build_server_room()
	_build_battery_lab()
	_build_signs()
	_build_lights()
	_build_decor()

# ------------------------------------------------------------------ helpers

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
	mats["wall"] = _mat(Color(0.82, 0.84, 0.86), 0.0, 0.9)
	mats["wall_dark"] = _mat(Color(0.35, 0.38, 0.42), 0.0, 0.9)
	mats["ceil"] = _mat(Color(0.92, 0.93, 0.94), 0.0, 0.9)
	mats["floor"] = _mat(Color(0.28, 0.3, 0.33), 0.1, 0.5)
	mats["floor_cold"] = _mat(Color(0.2, 0.38, 0.55), 0.1, 0.5)
	mats["rack"] = _mat(Color(0.09, 0.1, 0.12), 0.5, 0.35)
	mats["led_green"] = _mat(Color(0.2, 1.0, 0.35), 0.0, 0.5, 2.0)
	mats["led_blue"] = _mat(Color(0.3, 0.6, 1.0), 0.0, 0.5, 2.0)
	mats["steel"] = _mat(Color(0.7, 0.72, 0.75), 0.9, 0.25)
	mats["yellow"] = _mat(Color(0.95, 0.8, 0.1), 0.0, 0.6)
	mats["battery"] = _mat(Color(0.9, 0.45, 0.1), 0.2, 0.5)
	mats["bench"] = _mat(Color(0.55, 0.57, 0.6), 0.3, 0.5)
	mats["shower"] = _mat(Color(0.2, 0.7, 0.35), 0.1, 0.5)
	mats["curtain"] = _mat(Color(0.75, 0.88, 0.95), 0.0, 0.9)
	mats["door"] = _mat(Color(0.3, 0.33, 0.4), 0.4, 0.5)
	mats["screen"] = _mat(Color(0.1, 0.3, 0.45), 0.0, 0.3, 1.2)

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

func _label(text: String, pos: Vector3, yaw: float, size: int = 44, color: Color = Color(1, 1, 1)) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.outline_size = 6
	l.modulate = color
	l.position = pos
	l.rotation.y = yaw
	add_child(l)

# -------------------------------------------------------------------- shell

func _build_shell() -> void:
	_solid(Vector3(14.4, 0.2, 10.4), Vector3(0, -0.1, 0), "floor")
	_solid(Vector3(14.4, 0.2, 10.4), Vector3(0, WALL_H + 0.1, 0), "ceil")
	var y := WALL_H * 0.5
	# South wall either side of the entrance gap (x 2.5 .. 4.5)
	_solid(Vector3(9.7, WALL_H, T), Vector3(-2.35, y, 5.1), "wall")
	_solid(Vector3(2.7, WALL_H, T), Vector3(5.85, y, 5.1), "wall")
	_solid(Vector3(2.0, WALL_H - 2.2, T), Vector3(ENTRANCE_X, 2.2 + (WALL_H - 2.2) * 0.5, 5.1), "wall")
	_solid(Vector3(14.4, WALL_H, T), Vector3(0, y, -5.1), "wall")      # north
	_solid(Vector3(T, WALL_H, 10.4), Vector3(-7.1, y, 0), "wall")      # west
	# East wall with the rear emergency exit at the end of the cold aisle (z -3.8 .. -2.4)
	_solid(Vector3(T, WALL_H, 1.4), Vector3(7.1, y, -4.5), "wall")
	_solid(Vector3(T, WALL_H, 7.6), Vector3(7.1, y, 1.4), "wall")
	_solid(Vector3(T, WALL_H - 2.2, 1.4), Vector3(7.1, 2.2 + (WALL_H - 2.2) * 0.5, -3.1), "wall")
	# Partition between the server room and the battery lab, with a 1.1 m doorway
	var gap_l := SERVER_DOOR_X - 0.55
	var gap_r := SERVER_DOOR_X + 0.55
	_solid(Vector3(gap_l + 7.0, WALL_H, T), Vector3((gap_l - 7.0) * 0.5, y, PARTITION_Z), "wall")
	_solid(Vector3(7.0 - gap_r, WALL_H, T), Vector3((gap_r + 7.0) * 0.5, y, PARTITION_Z), "wall")
	_solid(Vector3(1.1, WALL_H - 2.2, T), Vector3(SERVER_DOOR_X, 2.2 + (WALL_H - 2.2) * 0.5, PARTITION_Z), "wall")
	# Hazard stripe along the lower wall of the battery lab
	_vis(Vector3(14.0, 0.12, 0.02), Vector3(0, 0.3, 4.98), "yellow")
	_vis(Vector3(0.02, 0.12, 4.9), Vector3(6.98, 0.3, 2.5), "yellow")

func _build_doors() -> void:
	entrance_left = _leaf(Vector3(ENTRANCE_X - 0.52, 1.1, 5.06), 0.9)
	entrance_right = _leaf(Vector3(ENTRANCE_X + 0.52, 1.1, 5.06), 0.9)
	_solid(Vector3(2.0, 0.2, 0.3), Vector3(ENTRANCE_X, -0.1, 5.1), "floor")
	server_leaf = _leaf(Vector3(SERVER_DOOR_X, 1.1, PARTITION_Z), 1.0)
	_vis(Vector3(0.18, 0.1, 0.05), Vector3(SERVER_DOOR_X + 0.4, 1.05, PARTITION_Z + 0.06), "steel")   # handle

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

# -------------------------------------------------------------- server room

func _build_server_room() -> void:
	# Cold-aisle floor strip between the rows
	_vis(Vector3(13.0, 0.02, 1.5), Vector3(0, 0.011, -3.1), "floor_cold")
	for row in [[-1.9, 1.0], [-4.3, -1.0]]:           # [z, direction the front faces (+z = toward the aisle... row A faces -z)]
		var z: float = row[0]
		var facing: float = row[1]
		for i in range(10):
			var x := -6.3 + i * 1.4
			if z > -2.5 and absf(x - SERVER_DOOR_X) < 0.9:
				continue                               # keep the doorway into the aisle open
			_rack(Vector3(x, 1.0, z), -facing)

## One server rack; its front (LEDs) faces the aisle (direction -facing on z).
func _rack(pos: Vector3, front_dir: float) -> void:
	_solid(Vector3(0.7, 2.0, 0.9), pos, "rack")
	var front_z := pos.z + front_dir * 0.46
	for j in range(6):
		var mat := "led_green" if (j + int(pos.x * 3.0)) % 3 != 0 else "led_blue"
		_vis(Vector3(0.5, 0.04, 0.02), Vector3(pos.x, 0.45 + j * 0.28, front_z), mat)

# -------------------------------------------------------------- battery lab

func _build_battery_lab() -> void:
	# Charging rack along the east wall: frame + stacked lithium packs
	_solid(Vector3(0.7, 0.08, 3.0), Vector3(6.6, 0.25, 3.0), "steel")
	_solid(Vector3(0.7, 0.08, 3.0), Vector3(6.6, 0.85, 3.0), "steel")
	_solid(Vector3(0.7, 0.08, 3.0), Vector3(6.6, 1.45, 3.0), "steel")
	for z in [1.8, 3.0, 4.2]:
		for y in [0.37, 0.97, 1.57]:
			_vis(Vector3(0.5, 0.24, 0.6), Vector3(6.55, y, z), "battery")
	# Work bench with a monitor
	_solid(Vector3(2.6, 0.9, 0.8), Vector3(-3.0, 0.45, 4.4), "bench")
	_vis(Vector3(0.6, 0.35, 0.04), Vector3(-3.4, 1.2, 4.6), "screen")
	# Emergency shower in the south-west corner, with a curtain to hide behind
	_solid(Vector3(0.1, 2.6, 0.1), Vector3(-6.6, 1.3, 4.4), "shower")
	_solid(Vector3(0.8, 0.06, 0.1), Vector3(-6.2, 2.6, 4.4), "shower")
	_vis(Vector3(0.9, 2.1, 0.03), Vector3(-6.2, 1.1, 3.7), "curtain")
	_vis(Vector3(1.3, 0.03, 1.3), Vector3(-6.2, 0.015, 4.3), "yellow")
	# Chemical storage locker
	_solid(Vector3(0.9, 1.9, 0.5), Vector3(-6.7, 0.95, 1.2), "yellow")

func _build_rear_exit_signs() -> void:
	var green := _mat(Color(0.05, 0.85, 0.3), 0.0, 0.5, 2.5)
	var sign_box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.4, 1.4)
	sign_box.mesh = bm
	sign_box.material_override = green
	sign_box.position = Vector3(6.95, 2.6, -3.1)
	add_child(sign_box)
	_label("REAR EMERGENCY
EXIT  ➜", Vector3(6.9, 2.6, -3.1), -PI / 2.0, 30)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 1.0, 0.45)
	glow.light_energy = 1.2
	glow.omni_range = 5.0
	glow.position = Vector3(6.2, 2.3, -3.1)
	add_child(glow)

func _build_signs() -> void:
	_build_rear_exit_signs()
	_label("SERVER ROOM", Vector3(SERVER_DOOR_X, 2.55, PARTITION_Z + 0.12), 0.0, 36)
	_label("BATTERY LAB\nLITHIUM STORAGE", Vector3(2.5, 2.5, -0.38), 0.0, 32, Color(1.0, 0.75, 0.2))
	_label("EMERGENCY\nSHOWER", Vector3(-6.2, 2.35, 4.9), PI, 28, Color(0.3, 1.0, 0.5))
	_label("CLEAN-AGENT ZONE\nEvacuate before release", Vector3(-1.5, 2.0, PARTITION_Z + 0.12), 0.0, 28, Color(1.0, 0.85, 0.2))

func _build_lights() -> void:
	for spec in [Vector3(-3.0, 2.8, 2.5), Vector3(3.0, 2.8, 2.5), Vector3(-3.5, 2.8, -3.1), Vector3(3.5, 2.8, -3.1)]:
		var l := OmniLight3D.new()
		l.position = spec
		l.light_energy = 1.2
		l.omni_range = 8.5
		l.light_color = Color(0.92, 0.96, 1.0)
		add_child(l)
		_vis(Vector3(1.2, 0.04, 0.3), spec + Vector3(0, 0.2, 0), "ceil")

# -------------------------------------------------------------------- furnishing

func _cyl(radius: float, height: float, pos: Vector3, mat_name: String, solid: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	mi.mesh = c
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		col.shape = shape
		body.add_child(col)
		add_child(body)

## A lab island: cabinet base, steel top, and glassware, a microscope and a laptop on it.
func _island(center: Vector3, length: float, depth: float, with_scope: bool) -> void:
	_solid(Vector3(length, 0.86, depth - 0.1), center + Vector3(0, 0.43, 0), "bench_base")
	_solid(Vector3(length + 0.06, 0.05, depth), center + Vector3(0, 0.885, 0), "bench_top")
	var x0 := center.x - length * 0.5 + 0.3
	for i in range(3):                                                     # beakers and flasks
		_cyl(0.05, 0.14, Vector3(x0 + i * 0.2, 0.98, center.z - depth * 0.2), "glass")
	_cyl(0.07, 0.1, Vector3(x0 + 0.7, 0.96, center.z + depth * 0.1), "liquid_green")
	_vis(Vector3(0.35, 0.06, 0.14), Vector3(x0 + 1.0, 0.94, center.z - depth * 0.25), "rack_tube")   # test-tube rack
	if with_scope:
		_vis(Vector3(0.2, 0.05, 0.22), Vector3(center.x + length * 0.25, 0.94, center.z), "steel")    # microscope base
		_vis(Vector3(0.06, 0.32, 0.06), Vector3(center.x + length * 0.25, 1.1, center.z - 0.05), "steel")
		_vis(Vector3(0.07, 0.18, 0.07), Vector3(center.x + length * 0.25, 1.28, center.z + 0.02), "black")
	else:
		_vis(Vector3(0.34, 0.02, 0.24), Vector3(center.x + length * 0.25, 0.925, center.z), "black")   # laptop
		_vis(Vector3(0.34, 0.22, 0.02), Vector3(center.x + length * 0.25, 1.04, center.z - 0.12), "screen")

func _shelf_unit(center: Vector3, size: Vector3) -> void:
	_solid(size, center, "bench_base")
	var levels := 4
	for i in range(levels):
		var y := center.y - size.y * 0.5 + 0.3 + i * (size.y - 0.4) / float(levels - 1)
		for k in range(3):
			var col_name: String = ["battery", "yellow", "steel"][(i + k) % 3]
			_vis(Vector3(size.x * 0.28, 0.22, 0.12), Vector3(center.x - size.x * 0.32 + k * size.x * 0.32, y, center.z + size.z * 0.5 + 0.02), col_name)

func _build_decor() -> void:
	mats["bench_base"] = _mat(Color(0.32, 0.36, 0.42), 0.2, 0.6)
	mats["bench_top"] = _mat(Color(0.85, 0.87, 0.9), 0.3, 0.3)
	mats["glass"] = _mat(Color(0.7, 0.9, 1.0), 0.0, 0.1)
	mats["liquid_green"] = _mat(Color(0.3, 0.9, 0.4), 0.0, 0.2, 0.6)
	mats["rack_tube"] = _mat(Color(0.9, 0.5, 0.15), 0.0, 0.5)
	mats["black"] = _mat(Color(0.05, 0.05, 0.06), 0.3, 0.4)
	mats["white"] = _mat(Color(0.95, 0.95, 0.97), 0.0, 0.5)
	mats["tile"] = _mat(Color(0.76, 0.79, 0.82), 0.1, 0.4)
	mats["tile_line"] = _mat(Color(0.5, 0.53, 0.57), 0.1, 0.5)
	mats["duct"] = _mat(Color(0.6, 0.63, 0.68), 0.7, 0.4)
	# Lighter tiled floor in the battery lab, with grout lines
	_vis(Vector3(13.9, 0.008, 4.4), Vector3(0, 0.004, 2.4), "tile")
	for i in range(13):
		_vis(Vector3(0.03, 0.012, 4.4), Vector3(-6.3 + i * 1.05, 0.006, 2.4), "tile_line")
	for j in range(4):
		_vis(Vector3(13.9, 0.012, 0.03), Vector3(0, 0.006, 0.6 + j * 1.05), "tile_line")
	# Raised-floor grid in the cold aisle
	for i in range(13):
		_vis(Vector3(0.02, 0.012, 1.5), Vector3(-6.0 + i * 1.0, 0.016, -3.1), "tile_line")
	# Lab islands with glassware, a microscope and a laptop; stools on the far side
	_island(Vector3(-1.2, 0.0, 2.3), 2.6, 0.9, true)
	_island(Vector3(1.0, 0.0, 3.7), 2.0, 0.8, false)
	for x in [-2.1, -1.2, -0.3]:
		_cyl(0.17, 0.5, Vector3(x, 0.27, 1.55), "steel", true)
	# Storage shelving against the partition (east half), whiteboard and monitors on the walls
	_shelf_unit(Vector3(1.5, 0.95, -0.22), Vector3(2.0, 1.9, 0.36))
	_vis(Vector3(0.05, 1.0, 1.6), Vector3(-6.95, 1.6, 2.9), "white")
	_label("BATTERY CHEMISTRY\nCharge cycle 14", Vector3(-6.9, 1.7, 2.9), PI / 2.0, 22, Color(0.1, 0.2, 0.5))
	_vis(Vector3(0.9, 0.5, 0.04), Vector3(-5.0, 1.7, PARTITION_Z + 0.13), "screen")
	_vis(Vector3(0.9, 0.5, 0.04), Vector3(-4.0, 1.7, PARTITION_Z + 0.13), "screen")
	_cyl(0.22, 0.04, Vector3(-2.0, 2.4, 4.98), "white")                                  # wall clock
	# Overhead cable trays, ventilation duct and pipework
	for z in [1.0, -1.2, -4.0]:
		_vis(Vector3(13.0, 0.08, 0.4), Vector3(0, 2.72, z), "duct")
	var duct := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.16
	dm.bottom_radius = 0.16
	dm.height = 13.0
	duct.mesh = dm
	duct.material_override = mats["duct"]
	duct.rotation_degrees = Vector3(0, 0, 90)
	duct.position = Vector3(0, 2.55, 4.4)
	add_child(duct)
