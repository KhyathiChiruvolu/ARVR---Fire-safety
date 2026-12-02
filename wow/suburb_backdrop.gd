extends CityBackdrop
class_name SuburbBackdrop

# Residential neighbourhood around the house: same street grid, walkable ground and
# play-area limits as the city backdrop, but the lots hold houses, hedges and trees.

const WALL_COLORS: Array = [
	Color(0.9, 0.84, 0.7), Color(0.75, 0.82, 0.88), Color(0.86, 0.72, 0.62),
	Color(0.82, 0.88, 0.78), Color(0.93, 0.9, 0.86),
]
const ROOF_COLORS: Array = [
	Color(0.42, 0.17, 0.13), Color(0.25, 0.27, 0.32), Color(0.35, 0.24, 0.16), Color(0.2, 0.3, 0.22),
]

# Hand-placed houses beside the player's house: [centre XZ, size XZ, facing (+1 = door toward +Z)]
const NEIGHBOR_HOUSES: Array = [
	[Vector2(-17, 0), Vector2(10, 9), 1.0],      # west
	[Vector2(17, 0), Vector2(10, 9), 1.0],       # east
	[Vector2(-14, -17), Vector2(11, 9), 1.0],    # behind
	[Vector2(14, -17), Vector2(11, 9), 1.0],
	[Vector2(-14, 38), Vector2(11, 9), -1.0],    # across the street, facing us
	[Vector2(14, 38), Vector2(11, 9), -1.0],
]

var wall_mats: Array = []
var roof_mats: Array = []
var door_mat: StandardMaterial3D
var glass_mat: StandardMaterial3D
var trunk_mesh: CylinderMesh
var crown_mesh: SphereMesh
var trunk_mat: StandardMaterial3D
var crown_mats: Array = []
var hedge_mat: StandardMaterial3D

func _init() -> void:
	ground_color = Color(0.36, 0.55, 0.3)   # lawns

func _prepare_materials() -> void:
	for c in WALL_COLORS:
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		wall_mats.append(m)
	for c in ROOF_COLORS:
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		roof_mats.append(m)
	door_mat = StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.3, 0.19, 0.1)
	glass_mat = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.3, 0.45, 0.6)
	glass_mat.metallic = 0.6
	glass_mat.roughness = 0.1
	trunk_mat = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.35, 0.24, 0.14)
	for c in [Color(0.2, 0.5, 0.22), Color(0.28, 0.58, 0.25), Color(0.18, 0.42, 0.2)]:
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		crown_mats.append(m)
	hedge_mat = StandardMaterial3D.new()
	hedge_mat.albedo_color = Color(0.16, 0.38, 0.18)
	trunk_mesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.2
	trunk_mesh.height = 2.4
	crown_mesh = SphereMesh.new()
	crown_mesh.radius = 1.5
	crown_mesh.height = 3.0

# ---- overrides of the city layout ------------------------------------------

func _add_neighbors() -> void:
	_prepare_materials()
	var rng = RandomNumberGenerator.new()
	rng.seed = 11
	for n in NEIGHBOR_HOUSES:
		var c: Vector2 = n[0]
		var s: Vector2 = n[1]
		reserved_rects.append(Rect2(c - s * 0.5, s))
		_add_house(c, s, n[2], rng.randi() % wall_mats.size(), rng.randi() % roof_mats.size(), true)
		# Trees in the yard beside each house
		_add_tree(Vector3(c.x + s.x * 0.5 + 1.8, 0, c.y + n[2] * 3.5))
		_add_tree(Vector3(c.x - s.x * 0.5 - 1.8, 0, c.y - n[2] * 2.5))
	# Trees around the player's own house
	for p in [Vector3(-9.5, 0, 9.0), Vector3(9.5, 0, 10.5), Vector3(-10.0, 0, -9.0), Vector3(10.0, 0, -9.5), Vector3(0, 0, -10.5)]:
		_add_tree(p)

func _add_buildings() -> void:
	# Fill the remaining lots with houses facing the nearest east-west street
	var rng = RandomNumberGenerator.new()
	rng.seed = 5
	var streets_z = [-40.0, 25.0, 90.0]
	for gx in range(-150, 151, 20):
		for gz in range(-80, 161, 20):
			var w = rng.randf_range(9.0, 12.0)
			var d = rng.randf_range(8.0, 10.0)
			var lot = Rect2(gx - w * 0.5, gz - d * 0.5, w, d)
			var blocked = lot.intersects(OFFICE_KEEP_OUT)
			for rr in reserved_rects:
				if lot.intersects(rr.grow(3.0)):
					blocked = true
					break
			for r in road_rects:
				if lot.intersects(r.grow(3.0)):
					blocked = true
					break
			if blocked:
				continue
			var nearest = streets_z[0]
			for sz in streets_z:
				if absf(sz - gz) < absf(nearest - gz):
					nearest = sz
			var facing = 1.0 if nearest > gz else -1.0
			_add_house(Vector2(gx, gz), Vector2(w, d), facing, rng.randi() % wall_mats.size(), rng.randi() % roof_mats.size(), PLAY_AREA.grow(20.0).has_point(Vector2(gx, gz)))
			if rng.randf() < 0.8:
				_add_tree(Vector3(gx + w * 0.5 + 1.5, 0, gz + rng.randf_range(-3.0, 3.0)))
			if rng.randf() < 0.5:
				_add_tree(Vector3(gx - w * 0.5 - 1.5, 0, gz + rng.randf_range(-3.0, 3.0)))

# ---- pieces ------------------------------------------------------------------

## A simple house: walls, gable roof, door, windows, chimney. `facing` = +1 puts the
## door on the +Z side, -1 on the -Z side.
func _add_house(center: Vector2, size: Vector2, facing: float, wall_i: int, roof_i: int, solid: bool) -> void:
	var h = 3.2
	var body = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(size.x, h, size.y)
	body.mesh = box
	body.material_override = wall_mats[wall_i]
	body.position = Vector3(center.x, h * 0.5, center.y)
	add_child(body)
	if solid:
		_add_static_box(box.size, body.position)

	# Gable roof, ridge along X
	var roof = MeshInstance3D.new()
	var prism = PrismMesh.new()
	prism.size = Vector3(size.y + 1.0, 2.6, size.x + 1.0)
	roof.mesh = prism
	roof.material_override = roof_mats[roof_i]
	roof.rotation_degrees.y = 90.0
	roof.position = Vector3(center.x, h + 1.3, center.y)
	add_child(roof)

	# Chimney
	_flat_box(Vector3(0.8, 2.0, 0.8), Vector3(center.x + size.x * 0.25, h + 1.6, center.y), roof_mats[(roof_i + 1) % roof_mats.size()])

	# Front door and windows on the door side
	var fz = center.y + facing * (size.y * 0.5 + 0.03)
	_flat_box(Vector3(1.0, 2.1, 0.08), Vector3(center.x, 1.05, fz), door_mat)
	for wx in [-size.x * 0.3, size.x * 0.3]:
		_flat_box(Vector3(1.3, 1.1, 0.08), Vector3(center.x + wx, 1.7, fz), glass_mat)
	# Windows on the back and sides
	_flat_box(Vector3(1.3, 1.1, 0.08), Vector3(center.x, 1.7, center.y - facing * (size.y * 0.5 + 0.03)), glass_mat)
	for sx in [-1.0, 1.0]:
		_flat_box(Vector3(0.08, 1.1, 1.3), Vector3(center.x + sx * (size.x * 0.5 + 0.03), 1.7, center.y), glass_mat)
	# Hedge along the front of the house
	_flat_box(Vector3(size.x * 0.9, 0.7, 0.6), Vector3(center.x, 0.35, center.y + facing * (size.y * 0.5 + 0.9)), hedge_mat)

func _add_tree(pos: Vector3) -> void:
	var trunk = MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.material_override = trunk_mat
	trunk.position = pos + Vector3(0, 1.2, 0)
	add_child(trunk)
	var crown = MeshInstance3D.new()
	crown.mesh = crown_mesh
	crown.material_override = crown_mats[int(absf(pos.x * 7.0 + pos.z * 3.0)) % crown_mats.size()]
	crown.position = pos + Vector3(0, 3.6, 0)
	add_child(crown)
	# Solid trunk so the player can't walk through trees inside the play area
	if PLAY_AREA.grow(5.0).has_point(Vector2(pos.x, pos.z)):
		_add_static_box(Vector3(0.5, 2.4, 0.5), pos + Vector3(0, 1.2, 0))
