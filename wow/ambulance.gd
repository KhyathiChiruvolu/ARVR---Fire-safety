extends Node3D
class_name Ambulance

# Procedural white ambulance with a red stripe and cross, flashing red/white beacons and a two-tone
# siren. Drives a route like FireTruck, then opens its rear doors. Faces -Z (cab at negative Z);
# the rear doors are at +Z.

signal arrived                 # parked at the building (inbound leg done)
signal reached_hospital        # outbound leg done

var route: Array = []
var total_length: float = 0.0
var speed: float = 0.0
var travelled: float = 0.0
var is_moving: bool = false
var outbound: bool = false                   # true on the trip from the building to the hospital

var _light_time: float = 0.0
var _red_light: OmniLight3D
var _white_light: OmniLight3D
var _red_mat: StandardMaterial3D
var _white_mat: StandardMaterial3D
var _door_pivots: Array = []
var _siren: AudioStreamPlayer3D

func _ready() -> void:
	_build()
	NpcBlocker.add_box(self, Vector3(2.4, 2.5, 5.5), Vector3(0, 1.25, 0.05))

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi

func _build() -> void:
	var white := _mat(Color(0.96, 0.96, 0.97), 0.2, 0.35)
	var red := _mat(Color(0.85, 0.05, 0.08), 0.2, 0.4)
	var dark := _mat(Color(0.05, 0.07, 0.1), 0.6, 0.15)
	var grey := _mat(Color(0.6, 0.62, 0.66), 0.8, 0.3)
	var black := _mat(Color(0.05, 0.05, 0.05))

	_box(Vector3(2.3, 1.9, 3.7), Vector3(0, 1.4, 0.85), white)         # patient box
	_box(Vector3(2.3, 1.5, 1.7), Vector3(0, 1.2, -1.75), white)        # cab
	_box(Vector3(2.1, 0.55, 0.05), Vector3(0, 1.6, -2.62), dark)       # windshield
	_box(Vector3(2.32, 0.28, 5.6), Vector3(0, 1.0, 0.3), red)          # side stripe
	_box(Vector3(2.4, 0.28, 0.3), Vector3(0, 0.55, -2.7), grey)        # bumper
	# Red crosses on both sides and the rear
	for sx in [-1.16, 1.16]:
		_box(Vector3(0.04, 0.8, 0.26), Vector3(sx, 1.65, 0.8), red)
		_box(Vector3(0.04, 0.26, 0.8), Vector3(sx, 1.65, 0.8), red)
	# Wheels
	for wz in [-1.75, 2.0]:
		for wx in [-1.2, 1.2]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.45
			cyl.bottom_radius = 0.45
			cyl.height = 0.35
			wheel.mesh = cyl
			wheel.material_override = black
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(wx, 0.45, wz)
			add_child(wheel)

	# "108 AMBULANCE" branding on both sides and the roof
	for side in [[1.17, 90.0], [-1.17, -90.0]]:
		var l := Label3D.new()
		l.text = "108 AMBULANCE"
		l.font_size = 44
		l.pixel_size = 0.006
		l.outline_size = 0
		l.modulate = Color(0.85, 0.05, 0.08)
		l.position = Vector3(side[0], 1.62, 1.85)
		l.rotation_degrees = Vector3(0, side[1], 0)
		add_child(l)
	var roof := Label3D.new()
	roof.text = "108"
	roof.font_size = 96
	roof.pixel_size = 0.01
	roof.outline_size = 0
	roof.modulate = Color(0.85, 0.05, 0.08)
	roof.position = Vector3(0, 2.36, 0.85)
	roof.rotation_degrees = Vector3(-90, 0, 0)
	add_child(roof)

	# Roof beacons: red and white strobes
	_red_mat = _mat(Color(1, 0.05, 0.05))
	_red_mat.emission_enabled = true
	_red_mat.emission = Color(1, 0.05, 0.05)
	_white_mat = _mat(Color(1, 1, 1))
	_white_mat.emission_enabled = true
	_white_mat.emission = Color(0.9, 0.95, 1.0)
	_box(Vector3(0.7, 0.16, 0.3), Vector3(-0.55, 2.42, -1.55), _red_mat)
	_box(Vector3(0.7, 0.16, 0.3), Vector3(0.55, 2.42, -1.55), _white_mat)
	_box(Vector3(0.3, 0.14, 0.3), Vector3(0, 2.4, 2.4), _red_mat)
	_red_light = OmniLight3D.new()
	_red_light.light_color = Color(1, 0.1, 0.1)
	_red_light.omni_range = 9.0
	_red_light.position = Vector3(-0.55, 2.8, -1.55)
	add_child(_red_light)
	_white_light = OmniLight3D.new()
	_white_light.light_color = Color(0.9, 0.95, 1.0)
	_white_light.omni_range = 9.0
	_white_light.position = Vector3(0.55, 2.8, -1.55)
	add_child(_white_light)

	# Rear doors (hinged at the outer edges, swing open on arrival) and a bare interior behind them
	_box(Vector3(2.0, 1.6, 0.05), Vector3(0, 1.4, 2.55), _mat(Color(0.75, 0.78, 0.8)))
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 1.1, 1.4, 2.72)
		add_child(pivot)
		_box(Vector3(1.08, 1.75, 0.05), Vector3(-side * 0.54, 0, 0), white, pivot)
		_box(Vector3(0.1, 0.5, 0.02), Vector3(-side * 0.54, 0, 0.03), red, pivot)
		_door_pivots.append([pivot, side])

	_siren = AudioStreamPlayer3D.new()
	_siren.stream = _make_siren_stream()
	_siren.unit_size = 18.0
	_siren.volume_db = -3.0
	add_child(_siren)

## Two-tone medical siren: alternates 720 Hz / 960 Hz every half second.
func _make_siren_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := MIX_RATE
	var samples := PackedByteArray()
	samples.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var f := 720.0 if fmod(t, 1.0) < 0.5 else 960.0
		var v := sin(TAU * f * t) * 0.32 + sin(TAU * f * 2.0 * t) * 0.08
		samples.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = samples
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav

func start(points: Array, travel_time: float) -> void:
	route = points
	total_length = 0.0
	for i in range(route.size() - 1):
		total_length += route[i].distance_to(route[i + 1])
	speed = total_length / maxf(travel_time, 0.1)
	travelled = 0.0
	is_moving = true
	_apply_progress()
	if _siren:
		_siren.play()

func remaining_distance() -> float:
	return maxf(0.0, total_length - travelled)

func remaining_time() -> float:
	return remaining_distance() / speed if speed > 0.0 else 0.0

func open_doors() -> void:
	for entry in _door_pivots:
		var tw := create_tween()
		tw.tween_property(entry[0], "rotation:y", entry[1] * deg_to_rad(115.0), 0.9).set_trans(Tween.TRANS_SINE)

func close_doors() -> void:
	for entry in _door_pivots:
		var tw := create_tween()
		tw.tween_property(entry[0], "rotation:y", 0.0, 0.8).set_trans(Tween.TRANS_SINE)

## Doors shut, sirens on: drives the (already reversed) route to the hospital.
func depart(points: Array, travel_time: float) -> void:
	outbound = true
	start(points, travel_time)

func _apply_progress() -> void:
	var d := travelled
	for i in range(route.size() - 1):
		var seg_len: float = route[i].distance_to(route[i + 1])
		if d <= seg_len or i == route.size() - 2:
			var t := clampf(d / seg_len, 0.0, 1.0) if seg_len > 0.0 else 0.0
			var dir: Vector3 = (route[i + 1] - route[i]).normalized()
			position = route[i].lerp(route[i + 1], t)
			if is_inside_tree() and dir != Vector3.ZERO:
				look_at(global_position + dir, Vector3.UP)
			return
		d -= seg_len

func _process(delta: float) -> void:
	_light_time += delta
	var red_on := fmod(_light_time, 0.4) < 0.2
	_red_light.light_energy = 3.0 if red_on else 0.0
	_white_light.light_energy = 0.0 if red_on else 3.0
	_red_mat.emission_energy_multiplier = 3.0 if red_on else 0.2
	_white_mat.emission_energy_multiplier = 0.2 if red_on else 3.0
	if is_moving:
		if VehicleGuard.blocked_ahead(self, 2.7, 2.4):
			return                                            # something solid is in the way: wait
		travelled = minf(total_length, travelled + speed * delta)
		_apply_progress()
		if travelled >= total_length:
			is_moving = false
			if outbound:
				if _siren:
					_siren.stop()
				reached_hospital.emit()
				return
			if _siren:
				_siren.stop()                       # sirens off once parked; the beacons keep flashing
			open_doors()
			arrived.emit()
