extends Node3D
class_name HouseBuilder

# Procedural family house. Interior spans x -6..6, z -6..6 (walls 0.2 thick), the
# front door is in the south wall at z = 6.1 (same spot as the office entrance).
#
#   north (-z)   [ bedroom ]  [ kitchen  ....  stove ]
#                [ bedroom ]  [ kitchen / dining     ]
#   south (+z)   [ living room .... front door ......]
#
# Exposes the positions other scripts need (fire spots, phone, door leaves).

const WALL_H: float = 2.8
const T: float = 0.2

var mats: Dictionary = {}
var apartment: bool = false      # 4th-floor flat: no roof, porch or garden
var night: bool = false          # 2 AM: windows show darkness instead of daylight

# Filled in by build()
var left_leaf: StaticBody3D
var right_leaf: StaticBody3D
var stove_fire_pos: Vector3
var towel_pos: Vector3
var curtain_pos: Vector3
var phone_pos: Vector3

func build() -> void:
	_make_materials()
	_build_shell()
	_build_windows()
	_build_front_door()
	_build_living_room()
	_build_kitchen()
	_build_bedroom()
	_build_decor()
	_build_lights()
	if not apartment:
		_build_roof_and_chimney()
		_build_porch()
		_build_garden()

# ------------------------------------------------------------------ helpers

func _lined_texture(bg: Color, line: Color, period: int, horizontal: bool) -> ImageTexture:
	var img = Image.create(32, 32, false, Image.FORMAT_RGB8)
	img.fill(bg)
	for i in range(32):
		for j in range(32):
			var k = j if horizontal else i
			if k % period == 0:
				img.set_pixel(i, j, line)
	return ImageTexture.create_from_image(img)

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.7) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _textured(color: Color, tex: ImageTexture, scale: float) -> StandardMaterial3D:
	var m = _mat(color, 0.0, 0.85)
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m

func _make_materials() -> void:
	mats["wall_in"] = _mat(Color(0.94, 0.91, 0.85), 0.0, 0.9)
	mats["ceil"] = _mat(Color(0.97, 0.97, 0.95), 0.0, 0.9)
	mats["floor"] = _textured(Color(0.7, 0.5, 0.34), _lined_texture(Color(1, 1, 1), Color(0.55, 0.55, 0.55), 8, false), 0.5)
	mats["tile"] = _textured(Color(0.82, 0.84, 0.86), _lined_texture(Color(1, 1, 1), Color(0.6, 0.6, 0.6), 16, true), 0.5)
	mats["siding"] = _textured(Color(0.88, 0.8, 0.62), _lined_texture(Color(1, 1, 1), Color(0.7, 0.7, 0.7), 8, true), 0.7)
	mats["roof"] = _mat(Color(0.42, 0.17, 0.13), 0.0, 0.9)
	mats["trim"] = _mat(Color(0.97, 0.97, 0.95), 0.0, 0.6)
	mats["brick"] = _mat(Color(0.6, 0.3, 0.22), 0.0, 0.95)
	mats["wood"] = _mat(Color(0.5, 0.33, 0.18), 0.0, 0.6)
	mats["wood_dark"] = _mat(Color(0.3, 0.19, 0.1), 0.0, 0.6)
	mats["sofa"] = _mat(Color(0.33, 0.4, 0.55), 0.0, 0.9)
	mats["rug"] = _mat(Color(0.62, 0.25, 0.2), 0.0, 1.0)
	mats["white"] = _mat(Color(0.93, 0.93, 0.95), 0.2, 0.4)
	mats["steel"] = _mat(Color(0.7, 0.72, 0.75), 0.9, 0.25)
	mats["dark"] = _mat(Color(0.06, 0.06, 0.08), 0.3, 0.4)
	mats["counter"] = _mat(Color(0.25, 0.25, 0.28), 0.1, 0.4)
	mats["cabinet"] = _mat(Color(0.9, 0.87, 0.8), 0.0, 0.6)
	mats["bed"] = _mat(Color(0.25, 0.4, 0.62), 0.0, 0.95)
	mats["linen"] = _mat(Color(0.95, 0.95, 0.93), 0.0, 1.0)
	mats["curtain"] = _mat(Color(0.85, 0.6, 0.3), 0.0, 1.0)
	mats["towel"] = _mat(Color(0.3, 0.55, 0.75), 0.0, 1.0)
	mats["green"] = _mat(Color(0.2, 0.45, 0.2), 0.0, 0.9)
	mats["lawn_path"] = _mat(Color(0.72, 0.72, 0.68), 0.0, 0.95)
	mats["char"] = _mat(Color(0.05, 0.04, 0.04), 0.2, 0.8)
	var glass = _mat(Color(0.6, 0.8, 0.95, 0.35), 0.1, 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["glass"] = glass
	var glass_in = _mat(Color(0.65, 0.82, 0.98), 0.0, 0.3)   # daylight seen through the window
	glass_in.emission_enabled = true
	glass_in.emission = Color(0.6, 0.78, 0.95)
	glass_in.emission_energy_multiplier = 0.9
	if night:
		glass_in.albedo_color = Color(0.03, 0.04, 0.08)
		glass_in.emission = Color(0.05, 0.07, 0.14)
		glass_in.emission_energy_multiplier = 0.15
	mats["glass_in"] = glass_in
	mats["accent_slate"] = _mat(Color(0.24, 0.29, 0.36), 0.0, 0.95)
	mats["accent_teal"] = _mat(Color(0.3, 0.5, 0.5), 0.0, 0.95)
	mats["mat_dark"] = _mat(Color(0.18, 0.16, 0.15), 0.0, 1.0)
	mats["art1"] = _mat(Color(0.85, 0.45, 0.2), 0.0, 0.8)
	mats["art2"] = _mat(Color(0.25, 0.55, 0.65), 0.0, 0.8)
	mats["art3"] = _mat(Color(0.75, 0.3, 0.4), 0.0, 0.8)
	mats["curtain_blue"] = _mat(Color(0.55, 0.65, 0.78), 0.0, 1.0)
	mats["rug_dining"] = _mat(Color(0.78, 0.72, 0.6), 0.0, 1.0)
	mats["backsplash"] = _mat(Color(0.95, 0.95, 0.96), 0.1, 0.3)
	mats["mirror"] = _mat(Color(0.75, 0.85, 0.9), 0.95, 0.05)
	mats["fruit_orange"] = _mat(Color(0.95, 0.55, 0.1), 0.0, 0.6)
	mats["fruit_red"] = _mat(Color(0.8, 0.1, 0.1), 0.0, 0.6)
	var shade = _mat(Color(0.98, 0.9, 0.7), 0.0, 0.9)
	shade.emission_enabled = true
	shade.emission = Color(1.0, 0.85, 0.55)
	shade.emission_energy_multiplier = 1.2
	mats["shade"] = shade
	var screen = _mat(Color(0.03, 0.05, 0.08), 0.3, 0.1)
	screen.emission_enabled = true
	screen.emission = Color(0.1, 0.2, 0.35)
	mats["screen"] = screen

## Visual only.
func _vis(size: Vector3, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	return mi

## Visual + collision (StaticBody).
func _solid(size: Vector3, pos: Vector3, mat_name: String) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.position = pos
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mats[mat_name]
	body.add_child(mi)
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body

# -------------------------------------------------------------------- shell

func _build_shell() -> void:
	_solid(Vector3(12.4, 0.2, 12.4), Vector3(0, -0.1, 0), "floor")
	_solid(Vector3(12.4, 0.2, 12.4), Vector3(0, 2.9, 0), "ceil")

	var h = WALL_H
	var y = h * 0.5
	# Outer walls: [size, position, outward normal]
	var outer = [
		[Vector3(5.2, h, T), Vector3(-3.6, y, 6.1), Vector3(0, 0, 1)],    # south, either side of the door
		[Vector3(5.2, h, T), Vector3(3.6, y, 6.1), Vector3(0, 0, 1)],
		[Vector3(12.4, h, T), Vector3(0, y, -6.1), Vector3(0, 0, -1)],    # north
		[Vector3(T, h, 12.4), Vector3(-6.1, y, 0), Vector3(-1, 0, 0)],    # west
		[Vector3(T, h, 12.4), Vector3(6.1, y, 0), Vector3(1, 0, 0)],      # east
	]
	for w in outer:
		_solid(w[0], w[1], "wall_in")
		# Siding on the outside face
		var n: Vector3 = w[2]
		var sz: Vector3 = w[0]
		var cl = Vector3(sz.x if n.x == 0.0 else 0.05, sz.y, sz.z if n.z == 0.0 else 0.05)
		_vis(cl, w[1] + n * (T * 0.5 + 0.025), "siding")
	# Lintel over the front door
	_solid(Vector3(2.0, 0.6, T), Vector3(0, 2.5, 6.1), "wall_in")
	_vis(Vector3(2.0, 0.6, 0.05), Vector3(0, 2.5, 6.225), "siding")

	# Bedroom partition walls (doorway in the east wall at z -3.5 .. -2.5)
	_solid(Vector3(4.5, h, 0.15), Vector3(-3.75, y, -1.0), "wall_in")
	_solid(Vector3(0.15, h, 2.5), Vector3(-1.5, y, -4.75), "wall_in")
	_solid(Vector3(0.15, h, 1.5), Vector3(-1.5, y, -1.75), "wall_in")
	_vis(Vector3(0.15, 0.6, 1.0), Vector3(-1.5, 2.5, -3.0), "wall_in")

func _build_windows() -> void:
	# Window on the south wall either side of the door, and on the other outer walls
	_window(Vector3(-3.6, 1.5, 6.1), true, 1.4, 1.1)
	_window(Vector3(3.6, 1.5, 6.1), true, 1.4, 1.1)
	_window(Vector3(2.0, 1.5, -6.1), true, 1.6, 1.0)     # kitchen (has curtains)
	_window(Vector3(-6.1, 1.5, -4.0), false, 1.4, 1.1)   # bedroom
	_window(Vector3(6.1, 1.5, 2.5), false, 1.6, 1.1)     # living room

## A window as glass panes with frames on both faces of a wall.
## along_x: the wall runs along X (normal is Z); otherwise it runs along Z.
func _window(center: Vector3, along_x: bool, w: float, hgt: float) -> void:
	var inner = -signf(center.z) if along_x else -signf(center.x)   # face that looks into the room
	for face in [-1.0, 1.0]:
		var off = 0.115 * face
		var c = center + (Vector3(0, 0, off) if along_x else Vector3(off, 0, 0))
		var sz = func(a: float, b: float, d: float) -> Vector3:
			return Vector3(a, b, d) if along_x else Vector3(d, b, a)
		_vis(sz.call(w, hgt, 0.03), c, "glass_in" if face == inner else "glass")
		_vis(sz.call(w + 0.16, 0.08, 0.06), c + Vector3(0, hgt * 0.5 + 0.04, 0), "trim")
		_vis(sz.call(w + 0.16, 0.08, 0.06), c - Vector3(0, hgt * 0.5 + 0.04, 0), "trim")
		var side = Vector3(w * 0.5 + 0.04, 0, 0) if along_x else Vector3(0, 0, w * 0.5 + 0.04)
		_vis(sz.call(0.08, hgt + 0.16, 0.06), c + side, "trim")
		_vis(sz.call(0.08, hgt + 0.16, 0.06), c - side, "trim")
		_vis(sz.call(0.04, hgt, 0.05), c, "trim")                     # centre mullion

func _build_front_door() -> void:
	left_leaf = _door_leaf(-0.52, 0.35)
	right_leaf = _door_leaf(0.52, -0.35)
	# Frame
	_vis(Vector3(2.2, 0.1, 0.3), Vector3(0, 2.25, 6.1), "trim")
	_vis(Vector3(0.1, 2.3, 0.3), Vector3(-1.05, 1.15, 6.1), "trim")
	_vis(Vector3(0.1, 2.3, 0.3), Vector3(1.05, 1.15, 6.1), "trim")
	# Solid floor strip through the doorway so the threshold is walkable
	_solid(Vector3(2.0, 0.2, 0.3), Vector3(0, -0.1, 6.1), "wood_dark")

func _door_leaf(x: float, handle_x: float) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.position = Vector3(x, 1.1, 6.06)
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = Vector3(0.9, 2.2, 0.08)
	mi.mesh = b
	mi.material_override = mats["wood_dark"]
	body.add_child(mi)
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = Vector3(0.9, 2.2, 0.08)
	col.shape = shape
	body.add_child(col)
	# Raised panels on the leaf and a handle
	for py in [0.55, -0.45]:
		var panel = MeshInstance3D.new()
		var pb = BoxMesh.new()
		pb.size = Vector3(0.62, 0.8, 0.02)
		panel.mesh = pb
		panel.material_override = mats["wood"]
		panel.position = Vector3(0, py, 0.05)
		body.add_child(panel)
	var handle = MeshInstance3D.new()
	var hb = BoxMesh.new()
	hb.size = Vector3(0.04, 0.3, 0.06)
	handle.mesh = hb
	handle.material_override = mats["steel"]
	handle.position = Vector3(handle_x, 0, 0.06)
	body.add_child(handle)
	add_child(body)
	return body

# -------------------------------------------------------------- living room

func _build_living_room() -> void:
	_vis(Vector3(3.2, 0.02, 2.4), Vector3(-2.7, 0.011, 2.0), "rug")

	# Sofa facing the TV on the west wall
	_solid(Vector3(0.9, 0.4, 2.0), Vector3(-2.2, 0.2, 2.0), "sofa")
	_solid(Vector3(0.2, 0.55, 2.0), Vector3(-1.75, 0.68, 2.0), "sofa")
	_solid(Vector3(0.9, 0.3, 0.2), Vector3(-2.2, 0.5, 0.95), "sofa")
	_solid(Vector3(0.9, 0.3, 0.2), Vector3(-2.2, 0.5, 3.05), "sofa")
	# Coffee table
	_solid(Vector3(0.8, 0.4, 1.2), Vector3(-3.6, 0.2, 2.0), "wood")
	# TV on a console
	_solid(Vector3(0.5, 0.5, 1.6), Vector3(-5.7, 0.25, 2.0), "wood_dark")
	_vis(Vector3(0.06, 0.7, 1.2), Vector3(-5.9, 1.0, 2.0), "dark")
	_vis(Vector3(0.02, 0.62, 1.12), Vector3(-5.86, 1.0, 2.0), "screen")

	# Dining table with four chairs
	_solid(Vector3(1.4, 0.05, 0.9), Vector3(3.0, 0.75, 2.8), "wood")
	for lx in [-0.6, 0.6]:
		for lz in [-0.35, 0.35]:
			_vis(Vector3(0.06, 0.75, 0.06), Vector3(3.0 + lx, 0.375, 2.8 + lz), "wood_dark")
	for c in [Vector2(2.6, 2.05), Vector2(3.4, 2.05), Vector2(2.6, 3.55), Vector2(3.4, 3.55)]:
		_solid(Vector3(0.4, 0.45, 0.4), Vector3(c.x, 0.225, c.y), "wood_dark")

	# Phone table by the west wall, near the front door
	_solid(Vector3(0.5, 0.75, 1.2), Vector3(-5.7, 0.375, 4.5), "wood")
	phone_pos = Vector3(-5.7, 0.78, 4.5)

	# Pictures

# ------------------------------------------------------------------ kitchen

func _build_kitchen() -> void:
	_vis(Vector3(7.5, 0.02, 5.0), Vector3(2.25, 0.011, -3.5), "tile")

	# Base cabinets and worktop along the north wall (stove gap at x 4.15 .. 4.85)
	_solid(Vector3(3.65, 0.9, 0.6), Vector3(2.325, 0.45, -5.7), "cabinet")
	_vis(Vector3(3.65, 0.05, 0.65), Vector3(2.325, 0.925, -5.675), "counter")
	_solid(Vector3(0.3, 0.9, 0.6), Vector3(5.0, 0.45, -5.7), "cabinet")
	_vis(Vector3(0.3, 0.05, 0.65), Vector3(5.0, 0.925, -5.675), "counter")

	# Stove with hood
	_solid(Vector3(0.7, 0.92, 0.62), Vector3(4.5, 0.46, -5.69), "steel")
	_vis(Vector3(0.66, 0.02, 0.58), Vector3(4.5, 0.93, -5.69), "dark")
	for bx in [-0.15, 0.15]:
		for bz in [-0.13, 0.13]:
			_vis(Vector3(0.14, 0.015, 0.14), Vector3(4.5 + bx, 0.945, -5.69 + bz), "counter")
	_vis(Vector3(0.8, 0.3, 0.5), Vector3(4.5, 1.9, -5.75), "steel")
	_vis(Vector3(0.25, 0.5, 0.25), Vector3(4.5, 2.4, -5.85), "steel")

	# Pan on the front-left burner: where the fire starts
	_vis(Vector3(0.3, 0.05, 0.3), Vector3(4.35, 0.98, -5.56), "char")
	_vis(Vector3(0.22, 0.02, 0.05), Vector3(4.13, 0.985, -5.42), "char")
	stove_fire_pos = Vector3(4.35, 0.68, -5.56)

	# Fridge in the corner
	_solid(Vector3(0.8, 1.8, 0.75), Vector3(5.5, 0.9, -5.55), "white")
	_vis(Vector3(0.03, 0.8, 0.05), Vector3(5.12, 1.2, -5.15), "steel")

	# Sink
	_vis(Vector3(0.6, 0.02, 0.4), Vector3(1.0, 0.955, -5.7), "steel")
	_vis(Vector3(0.05, 0.25, 0.05), Vector3(1.0, 1.08, -5.9), "steel")

	# Dish towel on the worktop next to the stove: first spread
	_vis(Vector3(0.35, 0.02, 0.28), Vector3(3.6, 0.96, -5.55), "towel")
	towel_pos = Vector3(3.6, 0.7, -5.55)

	# Curtains beside the window above the worktop: second spread
	_vis(Vector3(0.05, 0.04, 0.05), Vector3(2.0, 2.25, -5.9), "steel")
	_vis(Vector3(1.9, 0.03, 0.03), Vector3(2.0, 2.2, -5.86), "steel")   # curtain rod
	_vis(Vector3(0.55, 1.15, 0.06), Vector3(1.2, 1.62, -5.86), "curtain")
	_vis(Vector3(0.55, 1.15, 0.06), Vector3(2.8, 1.62, -5.86), "curtain")
	curtain_pos = Vector3(2.0, 1.05, -5.75)

# ------------------------------------------------------------------ bedroom

func _build_bedroom() -> void:
	_vis(Vector3(3.0, 0.02, 2.4), Vector3(-3.7, 0.011, -3.5), "rug")
	# Bed with headboard against the north wall
	_solid(Vector3(1.7, 0.4, 2.1), Vector3(-3.7, 0.2, -4.85), "wood_dark")
	_solid(Vector3(1.8, 1.0, 0.1), Vector3(-3.7, 0.7, -5.95), "wood_dark")
	_vis(Vector3(1.6, 0.2, 2.0), Vector3(-3.7, 0.5, -4.85), "linen")
	_vis(Vector3(1.62, 0.12, 1.2), Vector3(-3.7, 0.62, -4.4), "bed")
	_vis(Vector3(0.6, 0.12, 0.35), Vector3(-4.1, 0.66, -5.6), "linen")
	_vis(Vector3(0.6, 0.12, 0.35), Vector3(-3.3, 0.66, -5.6), "linen")
	# Nightstands
	_solid(Vector3(0.45, 0.5, 0.4), Vector3(-4.85, 0.25, -5.75), "wood")
	_solid(Vector3(0.45, 0.5, 0.4), Vector3(-2.55, 0.25, -5.75), "wood")
	# Wardrobe on the west wall
	_solid(Vector3(0.6, 2.0, 1.4), Vector3(-5.65, 1.0, -2.2), "wood_dark")
	_vis(Vector3(0.03, 1.8, 0.02), Vector3(-5.34, 1.0, -2.2), "steel")

func _build_lights() -> void:
	for spec in [[Vector3(0, 2.6, 2.5), 1.3, 9.0], [Vector3(3.0, 2.6, -3.0), 1.1, 8.0], [Vector3(-3.7, 2.6, -3.5), 0.9, 6.0]]:
		var l = OmniLight3D.new()
		l.position = spec[0]
		l.light_energy = spec[1]
		l.omni_range = spec[2]
		l.light_color = Color(1.0, 0.95, 0.85)
		add_child(l)
		_vis(Vector3(0.4, 0.04, 0.4), spec[0] + Vector3(0, 0.28, 0), "trim")

# ----------------------------------------------------------------- exterior

func _build_roof_and_chimney() -> void:
	# Gable roof: ridge along X. PrismMesh is symmetrical here so no rotation maths needed.
	var roof = MeshInstance3D.new()
	var prism = PrismMesh.new()
	prism.size = Vector3(13.8, 3.6, 13.8)
	roof.mesh = prism
	roof.material_override = mats["roof"]
	roof.rotation_degrees.y = 90.0
	roof.position = Vector3(0, 3.0 + 1.8, 0)
	add_child(roof)
	# Chimney
	_vis(Vector3(0.9, 2.6, 0.9), Vector3(4.2, 4.6, -3.2), "brick")
	_vis(Vector3(1.1, 0.15, 1.1), Vector3(4.2, 5.95, -3.2), "trim")
	# Trim along the base of the walls
	_vis(Vector3(12.8, 0.25, 0.06), Vector3(0, 0.125, 6.24), "trim")

func _build_porch() -> void:
	_vis(Vector3(4.0, 0.04, 2.4), Vector3(0, 0.02, 7.3), "lawn_path")
	# Porch roof and posts
	_vis(Vector3(4.6, 0.15, 2.8), Vector3(0, 2.95, 7.4), "roof")
	for x in [-1.9, 1.9]:
		_vis(Vector3(0.15, 2.9, 0.15), Vector3(x, 1.45, 8.3), "trim")
	# Porch light
	var light = OmniLight3D.new()
	light.position = Vector3(0, 2.6, 6.8)
	light.light_energy = 0.7
	light.omni_range = 5.0
	light.light_color = Color(1.0, 0.9, 0.7)
	add_child(light)
	# House number plate
	_vis(Vector3(0.35, 0.25, 0.04), Vector3(1.6, 1.7, 6.24), "dark")

func _build_garden() -> void:
	# Path from the porch out toward the road (lawn is the ground colour)
	for i in range(4):
		_vis(Vector3(1.4, 0.03, 0.7), Vector3(0, 0.015, 9.0 + i * 0.95), "lawn_path")
	# Hedges and flower beds along the front wall
	for x in [-4.6, 4.6]:
		_vis(Vector3(3.0, 0.7, 0.6), Vector3(x, 0.35, 6.8), "green")
	# Picket fence along the sides of the front yard
	for side in [-1.0, 1.0]:
		for i in range(8):
			_vis(Vector3(0.08, 0.9, 0.05), Vector3(side * 6.6, 0.45, 6.6 + i * 0.6), "trim")
		_vis(Vector3(0.05, 0.08, 4.8), Vector3(side * 6.6, 0.7, 9.0), "trim")

# ------------------------------------------------------------------- decor

func _cyl(radius: float, height: float, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var c = CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	mi.mesh = c
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	return mi

func _ball(radius: float, pos: Vector3, mat_name: String) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var s = SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	mi.mesh = s
	mi.material_override = mats[mat_name]
	mi.position = pos
	add_child(mi)
	return mi

## A framed picture hung on a wall (along_x: the wall runs along X).
func _picture(pos: Vector3, along_x: bool, w: float, h: float, art: String) -> void:
	var sz = func(a: float, b: float, d: float) -> Vector3:
		return Vector3(a, b, d) if along_x else Vector3(d, b, a)
	_vis(sz.call(w, h, 0.04), pos, "wood_dark")
	_vis(sz.call(w - 0.12, h - 0.12, 0.05), pos, art)

func _lamp(pos: Vector3, with_light: bool = true) -> void:
	_cyl(0.09, 0.05, pos + Vector3(0, 0.025, 0), "dark")
	_cyl(0.02, 0.3, pos + Vector3(0, 0.2, 0), "steel")
	_cyl(0.14, 0.2, pos + Vector3(0, 0.45, 0), "shade")
	if with_light:
		var l = OmniLight3D.new()
		l.position = pos + Vector3(0, 0.5, 0)
		l.light_color = Color(1.0, 0.85, 0.6)
		l.light_energy = 0.6
		l.omni_range = 3.5
		add_child(l)

## Rod plus a curtain panel at each side of a window, hanging just inside the room.
func _curtain_pair(center: Vector3, along_x: bool, win_w: float, drop: float, mat_name: String) -> void:
	var inward = -signf(center.z) if along_x else -signf(center.x)
	var sz = func(a: float, b: float, d: float) -> Vector3:
		return Vector3(a, b, d) if along_x else Vector3(d, b, a)
	var off = Vector3(0, 0, inward * 0.16) if along_x else Vector3(inward * 0.16, 0, 0)
	var top_y = center.y + drop * 0.5 + 0.2
	_vis(sz.call(win_w + 0.9, 0.03, 0.03), Vector3(center.x, top_y + 0.05, center.z) + off, "steel")
	for s in [-1.0, 1.0]:
		var side = Vector3(s * (win_w * 0.5 + 0.2), 0, 0) if along_x else Vector3(0, 0, s * (win_w * 0.5 + 0.2))
		_vis(sz.call(0.5, drop + 0.4, 0.05), Vector3(center.x, top_y - (drop + 0.4) * 0.5, center.z) + off + side, mat_name)

func _build_decor() -> void:
	# ---- Baseboards and crown moulding along the outer walls
	for spec in [
		[Vector3(12.0, 0.12, 0.03), Vector3(0, 0.06, -5.985)],
		[Vector3(12.0, 0.12, 0.03), Vector3(0, 0.06, 5.985)],
		[Vector3(0.03, 0.12, 12.0), Vector3(-5.985, 0.06, 0)],
		[Vector3(0.03, 0.12, 12.0), Vector3(5.985, 0.06, 0)],
		[Vector3(12.0, 0.08, 0.08), Vector3(0, 2.76, -5.96)],
		[Vector3(12.0, 0.08, 0.08), Vector3(0, 2.76, 5.96)],
		[Vector3(0.08, 0.08, 12.0), Vector3(-5.96, 2.76, 0)],
		[Vector3(0.08, 0.08, 12.0), Vector3(5.96, 2.76, 0)],
	]:
		_vis(spec[0], spec[1], "trim")

	# ---- Accent walls
	_vis(Vector3(0.03, 2.5, 3.6), Vector3(-5.975, 1.3, 2.0), "accent_slate")   # TV wall
	_vis(Vector3(2.8, 2.4, 0.03), Vector3(-3.7, 1.3, -5.975), "accent_teal")   # behind the bed

	# ---- Entry: doormat, bench, coat hooks (kept clear of the walkway x -1..1)
	_vis(Vector3(1.4, 0.015, 0.8), Vector3(0, 0.008, 5.3), "mat_dark")
	_solid(Vector3(1.2, 0.45, 0.4), Vector3(-2.0, 0.225, 5.75), "wood")
	_vis(Vector3(1.1, 0.06, 0.36), Vector3(-2.0, 0.48, 5.75), "sofa")
	for hx in [-2.4, -2.0, -1.6]:
		_vis(Vector3(0.05, 0.05, 0.08), Vector3(hx, 1.5, 5.93), "steel")
	_vis(Vector3(1.2, 0.08, 0.03), Vector3(-2.0, 1.5, 5.96), "wood_dark")

	# ---- Living room
	# Bookshelf on the east wall
	_solid(Vector3(0.35, 1.9, 1.2), Vector3(5.8, 0.95, 4.6), "wood_dark")
	for i in range(4):
		var sy = 0.45 + i * 0.42
		_vis(Vector3(0.36, 0.03, 1.15), Vector3(5.8, sy, 4.6), "wood")
		for j in range(5):
			var col = ["art1", "art2", "art3", "curtain", "towel"][(i + j) % 5]
			_vis(Vector3(0.22, 0.3, 0.14), Vector3(5.78, sy + 0.17, 4.15 + j * 0.2), col)
	# Side table and lamp by the sofa
	_solid(Vector3(0.45, 0.6, 0.45), Vector3(-2.2, 0.3, 3.4), "wood")
	_lamp(Vector3(-2.2, 0.6, 3.4))
	# Wall art (nothing hangs in front of the door)
	_picture(Vector3(2.0, 1.65, 5.94), true, 0.9, 0.65, "art2")
	_picture(Vector3(5.94, 1.7, 0.4), false, 0.9, 0.7, "art3")
	# Dining rug, vase and place mats
	_vis(Vector3(2.6, 0.015, 1.9), Vector3(3.0, 0.009, 2.8), "rug_dining")
	_cyl(0.06, 0.22, Vector3(3.0, 0.88, 2.8), "art2")
	_ball(0.1, Vector3(3.0, 1.03, 2.8), "green")
	for mx in [2.55, 3.45]:
		for mz in [2.5, 3.1]:
			_vis(Vector3(0.3, 0.008, 0.22), Vector3(mx, 0.778, mz), "linen")
	# Curtains on the windows
	_curtain_pair(Vector3(-3.6, 1.5, 6.1), true, 1.4, 1.5, "curtain_blue")
	_curtain_pair(Vector3(3.6, 1.5, 6.1), true, 1.4, 1.5, "curtain_blue")
	_curtain_pair(Vector3(6.1, 1.5, 2.5), false, 1.6, 1.5, "curtain_blue")
	# Plants
	_cyl(0.2, 0.4, Vector3(-5.4, 0.2, 5.55), "wood_dark")
	_ball(0.4, Vector3(-5.4, 0.85, 5.55), "green")
	_cyl(0.17, 0.35, Vector3(-5.6, 0.175, 0.7), "wood_dark")
	_ball(0.33, Vector3(-5.6, 0.7, 0.7), "green")
	# Wall clock on the east wall
	var clock = _cyl(0.22, 0.04, Vector3(5.95, 2.05, -1.2), "trim")
	clock.rotation_degrees.z = 90.0
	_vis(Vector3(0.02, 0.15, 0.02), Vector3(5.92, 2.09, -1.2), "dark")
	_vis(Vector3(0.02, 0.02, 0.1), Vector3(5.92, 2.05, -1.15), "dark")

	# ---- Kitchen
	_vis(Vector3(4.5, 0.5, 0.03), Vector3(2.75, 1.2, -5.985), "backsplash")
	_solid(Vector3(1.05, 0.7, 0.35), Vector3(3.5, 1.85, -5.82), "cabinet")
	_solid(Vector3(0.6, 0.7, 0.35), Vector3(0.8, 1.85, -5.82), "cabinet")
	for x in [3.25, 3.75, 0.8]:
		_vis(Vector3(0.03, 0.14, 0.03), Vector3(x, 1.6, -5.64), "steel")
	# Fruit bowl and kettle on the worktop
	_cyl(0.13, 0.06, Vector3(1.9, 0.98, -5.6), "wood_dark")
	_ball(0.06, Vector3(1.86, 1.05, -5.6), "fruit_orange")
	_ball(0.06, Vector3(1.95, 1.05, -5.56), "fruit_red")
	_cyl(0.09, 0.18, Vector3(0.45, 1.04, -5.55), "steel")
	# Runner rug
	_vis(Vector3(2.6, 0.015, 0.6), Vector3(2.6, 0.009, -4.9), "rug_dining")
	# Pendant light over the dining table
	_cyl(0.01, 0.9, Vector3(3.0, 2.45, 2.8), "dark")
	_cyl(0.28, 0.16, Vector3(3.0, 1.95, 2.8), "shade")

	# ---- Bedroom
	_curtain_pair(Vector3(-6.1, 1.5, -4.0), false, 1.4, 1.5, "curtain_blue")
	_lamp(Vector3(-4.85, 0.5, -5.75))
	_lamp(Vector3(-2.55, 0.5, -5.75), false)
	_picture(Vector3(-4.15, 1.75, -5.94), true, 0.55, 0.7, "art1")
	_picture(Vector3(-3.25, 1.75, -5.94), true, 0.55, 0.7, "art3")
	# Dresser with mirror against the partition wall
	_solid(Vector3(0.5, 0.85, 1.2), Vector3(-1.8, 0.425, -5.0), "wood")
	_vis(Vector3(0.04, 1.0, 0.8), Vector3(-1.575, 1.55, -5.0), "wood_dark")
	_vis(Vector3(0.03, 0.9, 0.7), Vector3(-1.59, 1.55, -5.0), "mirror")
	# Bed throw
	_vis(Vector3(1.64, 0.03, 0.5), Vector3(-3.7, 0.69, -4.0), "art2")
