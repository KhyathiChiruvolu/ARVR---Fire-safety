extends Node3D
class_name FireTruck

signal arrived

var route: Array = []          # world-space waypoints (Vector3)
var total_length: float = 0.0
var speed: float = 0.0
var travelled: float = 0.0
var is_moving: bool = false

var light_time: float = 0.0
var red_light: OmniLight3D
var blue_light: OmniLight3D
var red_mat: StandardMaterial3D
var blue_mat: StandardMaterial3D

func _ready() -> void:
	_build_truck()
	NpcBlocker.add_box(self, Vector3(2.6, 2.4, 7.0), Vector3(0, 1.2, 0.0))

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.5) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

# The truck faces -Z (Node3D forward), so the cab is at negative Z.
func _build_truck() -> void:
	var red = _mat(Color(0.8, 0.05, 0.05), 0.3, 0.35)
	var white = _mat(Color(0.95, 0.95, 0.95))
	var dark = _mat(Color(0.05, 0.07, 0.1), 0.6, 0.15)
	var grey = _mat(Color(0.6, 0.62, 0.66), 0.8, 0.3)
	var black = _mat(Color(0.05, 0.05, 0.05))

	_add_box(Vector3(2.5, 1.7, 4.8), Vector3(0, 1.25, 1.0), red)       # rear body
	_add_box(Vector3(2.5, 1.5, 2.0), Vector3(0, 1.15, -2.3), red)      # cab
	_add_box(Vector3(2.3, 0.6, 0.05), Vector3(0, 1.5, -3.31), dark)    # windshield
	_add_box(Vector3(2.52, 0.18, 6.8), Vector3(0, 1.0, 0.0), white)    # side stripe
	_add_box(Vector3(2.6, 0.3, 0.3), Vector3(0, 0.55, -3.4), grey)     # front bumper
	_add_box(Vector3(0.7, 0.15, 4.2), Vector3(0, 2.18, 1.0), grey)     # roof ladder
	_add_box(Vector3(2.4, 0.1, 4.6), Vector3(0, 2.13, 1.0), black)     # roof plate

	# Wheels
	for wz in [-2.3, 2.3]:
		for wx in [-1.25, 1.25]:
			var wheel = MeshInstance3D.new()
			var cyl = CylinderMesh.new()
			cyl.top_radius = 0.5
			cyl.bottom_radius = 0.5
			cyl.height = 0.4
			wheel.mesh = cyl
			wheel.material_override = black
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(wx, 0.5, wz)
			add_child(wheel)

	# Flashing light bar on the cab roof
	red_mat = _mat(Color(1, 0.05, 0.05))
	red_mat.emission_enabled = true
	red_mat.emission = Color(1, 0.05, 0.05)
	blue_mat = _mat(Color(0.1, 0.3, 1))
	blue_mat.emission_enabled = true
	blue_mat.emission = Color(0.1, 0.3, 1)
	_add_box(Vector3(0.8, 0.18, 0.35), Vector3(-0.6, 1.98, -2.3), red_mat)
	_add_box(Vector3(0.8, 0.18, 0.35), Vector3(0.6, 1.98, -2.3), blue_mat)

	red_light = OmniLight3D.new()
	red_light.light_color = Color(1, 0.1, 0.1)
	red_light.omni_range = 10.0
	red_light.position = Vector3(-0.6, 2.4, -2.3)
	add_child(red_light)
	blue_light = OmniLight3D.new()
	blue_light.light_color = Color(0.15, 0.3, 1)
	blue_light.omni_range = 10.0
	blue_light.position = Vector3(0.6, 2.4, -2.3)
	add_child(blue_light)

func start(points: Array, travel_time: float) -> void:
	route = points
	total_length = 0.0
	for i in range(route.size() - 1):
		total_length += route[i].distance_to(route[i + 1])
	speed = total_length / max(travel_time, 0.1)
	travelled = 0.0
	is_moving = true
	_apply_progress()

func remaining_distance() -> float:
	return max(0.0, total_length - travelled)

func remaining_time() -> float:
	return remaining_distance() / speed if speed > 0.0 else 0.0

func _apply_progress() -> void:
	var d = travelled
	for i in range(route.size() - 1):
		var seg_len = route[i].distance_to(route[i + 1])
		if d <= seg_len or i == route.size() - 2:
			var t = clamp(d / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
			var dir = (route[i + 1] - route[i]).normalized()
			position = route[i].lerp(route[i + 1], t)
			if is_inside_tree() and dir != Vector3.ZERO:
				look_at(global_position + dir, Vector3.UP)
			return
		d -= seg_len

func _process(delta: float) -> void:
	# Alternating red / blue flashers
	light_time += delta
	var red_on = fmod(light_time, 0.5) < 0.25
	if red_light:
		red_light.light_energy = 3.0 if red_on else 0.0
	if blue_light:
		blue_light.light_energy = 0.0 if red_on else 3.0
	if red_mat:
		red_mat.emission_energy_multiplier = 3.0 if red_on else 0.2
	if blue_mat:
		blue_mat.emission_energy_multiplier = 0.2 if red_on else 3.0

	if is_moving:
		if VehicleGuard.blocked_ahead(self, 3.4, 2.6):
			return                                            # something solid is in the way: wait
		travelled = min(total_length, travelled + speed * delta)
		_apply_progress()
		if travelled >= total_length:
			is_moving = false
			emit_signal("arrived")
