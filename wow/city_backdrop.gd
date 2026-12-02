extends Node3D
class_name CityBackdrop

# Static city around the office: ground, street grid and lots of buildings.
# Everything sits outside the office footprint (x -14..26, z -20..26), so it
# never overlaps the rooms. The fire truck route is part of the street grid.

const ROAD_WIDTH: float = 8.0
# Area the player may walk in (world XZ); invisible walls stop them at its edge
const PLAY_AREA: Rect2 = Rect2(-60.0, -45.0, 120.0, 115.0)
const OFFICE_KEEP_OUT: Rect2 = Rect2(-14.0, -20.0, 40.0, 46.0)

# Extra cross streets, as [from, to] in world XZ (y ignored)
const CROSS_STREETS: Array = [
	[Vector3(-160, 0, 25), Vector3(160, 0, 25)],
	[Vector3(-160, 0, 90), Vector3(160, 0, 90)],
	[Vector3(-160, 0, -40), Vector3(160, 0, -40)],
	[Vector3(-45, 0, -80), Vector3(-45, 0, 160)],
	[Vector3(45, 0, -80), Vector3(45, 0, 160)],
	[Vector3(-110, 0, -80), Vector3(-110, 0, 160)],
	[Vector3(110, 0, -80), Vector3(110, 0, 160)],
]

# Hand-designed neighbouring buildings: [footprint (world XZ), height, style]
const NEIGHBORS: Array = [
	[Rect2(-34, -12, 20, 22), 30.0, "glass"],     # west of the office, across a small alley
	[Rect2(23, -14, 16, 22), 22.0, "brick"],      # east
	[Rect2(-22, -34, 20, 10), 34.0, "glass"],     # behind the office
	[Rect2(4, -34, 22, 10), 18.0, "concrete"],
	[Rect2(-26, 33, 22, 14), 20.0, "brick"],      # across the street in front
	[Rect2(4, 33, 24, 14), 38.0, "glass"],
]

var reserved_rects: Array = []  # neighbour footprints, random lots keep clear of them
var ground_color: Color = Color(0.5, 0.53, 0.5)   # subclasses (suburb) change this
var ground_holes: Array = []   # optional Rect2 cut-outs in the ground (Level 1 stairwell shafts)
var road_rects: Array = []      # Rect2 in world XZ, used to keep lots off the streets
var window_tex: ImageTexture

func build(truck_route: Array, extra_route: Array = []) -> void:
	_build_ground()
	_build_play_area_walls()
	var streets: Array = []
	for i in range(truck_route.size() - 1):
		streets.append([truck_route[i], truck_route[i + 1]])
	for i in range(extra_route.size() - 1):
		streets.append([extra_route[i], extra_route[i + 1]])
	streets.append_array(CROSS_STREETS)
	for s in streets:
		_add_road(s[0], s[1])
	_add_neighbors()
	_add_buildings()

func _flat_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

func _build_ground() -> void:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = ground_color
	mat.roughness = 1.0
	if ground_holes.is_empty():
		_flat_box(Vector3(900, 0.2, 900), Vector3(0, -0.15, 0), mat)  # top face at y = -0.05
		# Walkable collision, level with the office floors (top at y = 0)
		_add_static_box(Vector3(900, 0.2, 900), Vector3(0, -0.1, 0))
		return
	# Ground with rectangular holes (stairwell shafts): horizontal bands, split around each hole
	var g := 450.0
	var holes: Array = ground_holes.duplicate()
	holes.sort_custom(func(a: Rect2, b: Rect2): return a.position.y < b.position.y)
	var cursor := -g
	for h in holes:
		if h.position.y > cursor:
			_ground_slab(Rect2(-g, cursor, 2.0 * g, h.position.y - cursor), mat)
		_ground_slab(Rect2(-g, h.position.y, h.position.x + g, h.size.y), mat)
		_ground_slab(Rect2(h.end.x, h.position.y, g - h.end.x, h.size.y), mat)
		cursor = h.end.y
	_ground_slab(Rect2(-g, cursor, 2.0 * g, g - cursor), mat)

func _ground_slab(r: Rect2, mat: Material) -> void:
	var c: Vector2 = r.get_center()
	_flat_box(Vector3(r.size.x, 0.2, r.size.y), Vector3(c.x, -0.15, c.y), mat)
	_add_static_box(Vector3(r.size.x, 0.2, r.size.y), Vector3(c.x, -0.1, c.y))

func _add_static_box(size: Vector3, pos: Vector3, layer: int = 1) -> void:
	var body = StaticBody3D.new()
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	body.collision_layer = layer
	add_child(body)

## Invisible walls so the player can only go out to a set distance from the office.
func _build_play_area_walls() -> void:
	var t = 1.0
	var h = 20.0
	var cx = PLAY_AREA.get_center().x
	var cz = PLAY_AREA.get_center().y
	_add_static_box(Vector3(PLAY_AREA.size.x + 2 * t, h, t), Vector3(cx, h * 0.5, PLAY_AREA.position.y - t * 0.5), 2)
	_add_static_box(Vector3(PLAY_AREA.size.x + 2 * t, h, t), Vector3(cx, h * 0.5, PLAY_AREA.end.y + t * 0.5), 2)
	_add_static_box(Vector3(t, h, PLAY_AREA.size.y), Vector3(PLAY_AREA.position.x - t * 0.5, h * 0.5, cz), 2)
	_add_static_box(Vector3(t, h, PLAY_AREA.size.y), Vector3(PLAY_AREA.end.x + t * 0.5, h * 0.5, cz), 2)

func _add_road(a: Vector3, b: Vector3) -> void:
	var road_mat = StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.16, 0.16, 0.18)
	road_mat.roughness = 0.9
	var line_mat = StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.9, 0.8, 0.3)

	var mid = (a + b) * 0.5
	var horizontal = absf(b.x - a.x) > absf(b.z - a.z)
	var length = (absf(b.x - a.x) if horizontal else absf(b.z - a.z)) + ROAD_WIDTH
	var size = Vector3(length, 0.06, ROAD_WIDTH) if horizontal else Vector3(ROAD_WIDTH, 0.06, length)
	_flat_box(size, Vector3(mid.x, 0.0, mid.z), road_mat)
	var line_size = Vector3(length - 2.0, 0.07, 0.15) if horizontal else Vector3(0.15, 0.07, length - 2.0)
	_flat_box(line_size, Vector3(mid.x, 0.0, mid.z), line_mat)

	road_rects.append(Rect2(mid.x - size.x * 0.5, mid.z - size.z * 0.5, size.x, size.z))

func _make_window_texture() -> ImageTexture:
	# One 4 m x 4 m tile: a facade with one lit/dark window
	var img = Image.create(32, 32, false, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	for x in range(6, 26):
		for y in range(8, 26):
			img.set_pixel(x, y, Color(0.35, 0.5, 0.65))
	return ImageTexture.create_from_image(img)

func _facade_materials() -> Array:
	window_tex = _make_window_texture()
	var mats: Array = []
	for c in [Color(0.72, 0.72, 0.75), Color(0.6, 0.65, 0.72), Color(0.78, 0.7, 0.62),
			Color(0.5, 0.55, 0.6), Color(0.68, 0.74, 0.7)]:
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.albedo_texture = window_tex
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.25, 0.25, 0.25)  # one window per 4 m
		m.roughness = 0.7
		mats.append(m)
	return mats

func _add_buildings() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var mats = _facade_materials()

	for gx in range(-150, 151, 20):
		for gz in range(-80, 161, 20):
			var w = rng.randf_range(11.0, 16.0)
			var d = rng.randf_range(11.0, 16.0)
			var lot = Rect2(gx - w * 0.5, gz - d * 0.5, w, d)
			var blocked = lot.intersects(OFFICE_KEEP_OUT)
			for rr in reserved_rects:
				if lot.intersects(rr.grow(3.0)):
					blocked = true
					break
			for r in road_rects:
				# keep a 2 m pavement gap beside every street
				if lot.intersects(r.grow(2.0)):
					blocked = true
					break
			if blocked:
				continue
			# Taller toward the outskirts, lower near the office
			var dist = Vector2(gx, gz).length()
			var h = rng.randf_range(10.0, 26.0) + clamp(dist - 40.0, 0.0, 120.0) * rng.randf_range(0.1, 0.45)
			var mi = MeshInstance3D.new()
			var box = BoxMesh.new()
			box.size = Vector3(w, h, d)
			mi.mesh = box
			mi.material_override = mats[rng.randi() % mats.size()]
			mi.position = Vector3(gx, h * 0.5 - 0.05, gz)
			add_child(mi)
			# Solid: the player can't walk through buildings
			if PLAY_AREA.grow(20.0).has_point(Vector2(gx, gz)):
				_add_static_box(box.size, mi.position)

# ------------------------------------------------------ designed neighbours

func _style_texture(style: String) -> ImageTexture:
	var img = Image.create(32, 32, false, Image.FORMAT_RGB8)
	match style:
		"glass":
			# dark glass with a light spandrel band and mullion per 4 m tile
			img.fill(Color(0.16, 0.28, 0.4))
			for x in range(32):
				for y in range(26, 32):
					img.set_pixel(x, y, Color(0.6, 0.65, 0.7))
			for y in range(32):
				for x in range(30, 32):
					img.set_pixel(x, y, Color(0.6, 0.65, 0.7))
		"brick":
			img.fill(Color(1, 1, 1))
			for x in range(5, 27):
				for y in range(6, 24):
					img.set_pixel(x, y, Color(0.25, 0.3, 0.38))
			for x in range(4, 28):
				img.set_pixel(x, 24, Color(0.85, 0.85, 0.8))   # window sill
		_:
			img.fill(Color(1, 1, 1))
			for x in range(2, 30):
				for y in range(9, 21):
					img.set_pixel(x, y, Color(0.3, 0.4, 0.5))   # ribbon window
	return ImageTexture.create_from_image(img)

func _style_material(style: String) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_texture = _style_texture(style)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	match style:
		"glass":
			m.albedo_color = Color(0.85, 0.92, 1.0)
			m.metallic = 0.85
			m.roughness = 0.15
		"brick":
			m.albedo_color = Color(0.62, 0.34, 0.26)
			m.roughness = 0.9
		_:
			m.albedo_color = Color(0.82, 0.82, 0.8)
			m.roughness = 0.85
	return m

func _add_neighbors() -> void:
	var trim = StandardMaterial3D.new()
	trim.albedo_color = Color(0.85, 0.86, 0.88)
	var plant = StandardMaterial3D.new()
	plant.albedo_color = Color(0.32, 0.34, 0.38)
	plant.metallic = 0.6
	var shop = StandardMaterial3D.new()          # lit ground-floor glazing
	shop.albedo_color = Color(0.08, 0.12, 0.16)
	shop.metallic = 0.8
	shop.roughness = 0.1
	shop.emission_enabled = true
	shop.emission = Color(1.0, 0.85, 0.55)
	shop.emission_energy_multiplier = 0.2

	for n in NEIGHBORS:
		var r: Rect2 = n[0]
		var h: float = n[1]
		var c = r.get_center()
		reserved_rects.append(r)
		# Main tower (solid)
		var body = MeshInstance3D.new()
		var box = BoxMesh.new()
		box.size = Vector3(r.size.x, h, r.size.y)
		body.mesh = box
		body.material_override = _style_material(n[2])
		body.position = Vector3(c.x, h * 0.5 - 0.05, c.y)
		add_child(body)
		_add_static_box(box.size, body.position)
		# Ground-floor shopfront band, slightly proud of the facade
		_flat_box(Vector3(r.size.x + 0.2, 4.0, r.size.y + 0.2), Vector3(c.x, 2.0, c.y), shop)
		# Roof lip and rooftop plant
		_flat_box(Vector3(r.size.x + 0.5, 0.6, r.size.y + 0.5), Vector3(c.x, h + 0.25, c.y), trim)
		_flat_box(Vector3(r.size.x * 0.4, 3.0, r.size.y * 0.35), Vector3(c.x - r.size.x * 0.15, h + 2.0, c.y), plant)
		_flat_box(Vector3(r.size.x * 0.2, 2.0, r.size.y * 0.25), Vector3(c.x + r.size.x * 0.25, h + 1.5, c.y + r.size.y * 0.1), plant)
