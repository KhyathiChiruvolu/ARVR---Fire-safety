extends Node3D
class_name ApartmentBuilder

# The apartment block around the 4th-floor flat (the flat itself is HouseBuilder's house at y = 0):
#   - the tower body under the flat, down to the street at y = STREET_Y
#   - the corridor outside the flat's front door (x -6.3 .. 9.0, z 6.2 .. 10.8)
#   - the glass lift at its east end (ApartmentLift), with call panels on the corridor, in the car and at the street

const STREET_Y: float = -9.0
const CORR_X0: float = -6.3
const CORR_X1: float = 9.0
const CORR_Z0: float = 6.2
const CORR_Z1: float = 10.8
const LIFT_ORIGIN: Vector3 = Vector3(10.0, 0.0, 8.4)
const H: float = 3.0
const FLAT_B_Z: float = 17.2          # centre of the second flat, across the corridor (its front door faces north)
const TOWER_Z1: float = FLAT_B_Z + 6.3

var lift: ApartmentLift
var mats: Dictionary = {}
var stations: Array = []            # AlarmPullStation call panels

func _mat(color: Color, metallic: float = 0.0, rough: float = 0.85, emission: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.metallic = metallic
	m.roughness = rough
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _vis(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _solid(size: Vector3, pos: Vector3, mat: Material) -> void:
	_vis(size, pos, mat)
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)

func _label(text: String, pos: Vector3, yaw: float, size: int, color: Color, px: float = 0.004) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 4
	l.modulate = color
	l.position = pos
	l.rotation.y = yaw
	add_child(l)

func build(player: Node3D) -> void:
	mats["concrete"] = _mat(Color(0.62, 0.62, 0.64))
	mats["dark"] = _mat(Color(0.3, 0.31, 0.34))
	mats["wall"] = _mat(Color(0.86, 0.84, 0.8))
	mats["floor"] = _mat(Color(0.42, 0.36, 0.3), 0.0, 0.5)
	mats["glass"] = _mat(Color(0.35, 0.5, 0.65), 0.2, 0.15, 0.0, 0.5)
	mats["win"] = _mat(Color(0.12, 0.16, 0.24), 0.3, 0.2)
	_build_tower()
	_build_corridor()
	_build_lift(player)

func _build_tower() -> void:
	# Solid body from the street up to the underside of the 4th-floor slab
	var x0 := -6.6
	var x1 := CORR_X1
	var z0 := -6.3
	var z1 := TOWER_Z1
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_solid(Vector3(x1 - x0, -STREET_Y - 0.2, z1 - z0), Vector3(cx, STREET_Y * 0.5 - 0.1, cz), mats["concrete"])
	# Two flats per floor: a window group for each flat on the north and south faces, and on the lower floors
	for fy in [-6.0, -3.0]:
		for zface in [z1 + 0.03, z0 - 0.03]:
			_vis(Vector3(6.0, 1.3, 0.1), Vector3(-3.3, fy - 0.3, zface), mats["win"])
			_vis(Vector3(6.0, 1.3, 0.1), Vector3(4.2, fy - 0.3, zface), mats["win"])
		_vis(Vector3(0.1, 1.3, 6.0), Vector3(x0 - 0.03, fy - 0.3, 0.0), mats["win"])
		_vis(Vector3(0.1, 1.3, 6.0), Vector3(x0 - 0.03, fy - 0.3, FLAT_B_Z), mats["win"])
	for fy in [-6.0, -3.0, -8.5]:
		_vis(Vector3(x1 - x0 + 0.1, 0.12, z1 - z0 + 0.1), Vector3(cx, fy + 0.9, cz), mats["dark"])     # floor slabs (ledges)
	for fy in [-8.0, -5.0, -2.0]:
		_label("APT %d" % (int((fy + 9.0) / 3.0) + 1) + "A", Vector3(-3.3, fy + 0.6, z0 - 0.08), PI, 24, Color(0.9, 0.9, 0.9), 0.005)
		_label("APT %d" % (int((fy + 9.0) / 3.0) + 1) + "B", Vector3(4.2, fy + 0.6, z0 - 0.08), PI, 24, Color(0.9, 0.9, 0.9), 0.005)
	# Ground-floor lobby doors on the south face and the sign
	_vis(Vector3(2.4, 2.4, 0.1), Vector3(-1.0, STREET_Y + 1.2, z1 + 0.03), mats["win"])
	_label("SUNRISE APARTMENTS", Vector3(-1.0, STREET_Y + 3.0, z1 + 0.1), 0.0, 44, Color(1, 1, 1), 0.006)
	_label("BLOCK B", Vector3(-1.0, STREET_Y + 2.5, z1 + 0.1), 0.0, 32, Color(0.9, 0.9, 0.9), 0.005)

func _build_corridor() -> void:
	var len_x := CORR_X1 - CORR_X0
	var len_z := CORR_Z1 - CORR_Z0
	var cx := (CORR_X0 + CORR_X1) * 0.5
	var cz := (CORR_Z0 + CORR_Z1) * 0.5
	_solid(Vector3(len_x, 0.2, len_z + 0.2), Vector3(cx, -0.1, cz + 0.1), mats["floor"])          # floor (reaches the flats' thresholds)
	_solid(Vector3(len_x + 0.2, 0.2, len_z + 0.2), Vector3(cx, H + 0.1, cz), mats["concrete"])      # ceiling
	# South side: flat B's own front wall runs x -6.2 .. 6.2; only the east end (x 6.3 .. 9.0) needs a wall
	var sx0 := 6.3
	var sx := (sx0 + CORR_X1) * 0.5
	var slen := CORR_X1 - sx0
	_solid(Vector3(slen, 0.9, 0.2), Vector3(sx, 0.45, CORR_Z1 + 0.1), mats["wall"])
	_solid(Vector3(slen, 0.6, 0.2), Vector3(sx, H - 0.3, CORR_Z1 + 0.1), mats["wall"])
	_vis(Vector3(slen, 1.5, 0.1), Vector3(sx, 1.65, CORR_Z1 + 0.1), mats["glass"])
	var glass_col := StaticBody3D.new()
	var gc := CollisionShape3D.new()
	var gs := BoxShape3D.new()
	gs.size = Vector3(slen, 1.5, 0.1)
	gc.shape = gs
	glass_col.position = Vector3(sx, 1.65, CORR_Z1 + 0.1)
	glass_col.add_child(gc)
	add_child(glass_col)
	# A window at the west end of the corridor
	_vis(Vector3(0.1, 1.2, 2.4), Vector3(CORR_X0 - 0.16, 1.55, cz), mats["glass"])
	# West end wall, north wall east of the flat, shaft frame wall either side of the lift opening
	_solid(Vector3(0.2, H, len_z), Vector3(CORR_X0 - 0.1, H * 0.5, cz), mats["wall"])
	_solid(Vector3(CORR_X1 - 6.2, H, 0.2), Vector3((6.2 + CORR_X1) * 0.5, H * 0.5, CORR_Z0 - 0.1), mats["wall"])
	var open_z0: float = LIFT_ORIGIN.z - ApartmentLift.HALF_Z
	var open_z1: float = LIFT_ORIGIN.z + ApartmentLift.HALF_Z
	_solid(Vector3(0.2, H, open_z0 - CORR_Z0), Vector3(CORR_X1 + 0.1, H * 0.5, (CORR_Z0 + open_z0) * 0.5), mats["dark"])
	_solid(Vector3(0.2, H, CORR_Z1 - open_z1), Vector3(CORR_X1 + 0.1, H * 0.5, (open_z1 + CORR_Z1) * 0.5), mats["dark"])
	# Lights and signs
	for x in [-3.5, 0.0, 3.5, 6.8]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.8)
		l.light_energy = 0.9
		l.omni_range = 6.0
		l.position = Vector3(x, 2.7, cz)
		add_child(l)
		_vis(Vector3(0.9, 0.04, 0.25), Vector3(x, 2.95, cz), _mat(Color(1, 0.95, 0.85), 0.0, 0.5, 1.5))
	_label("FLOOR 4", Vector3(CORR_X0 + 0.15, 2.3, cz), PI / 2.0, 60, Color(1.0, 0.75, 0.25), 0.006)
	_label("APT 4B", Vector3(-1.4, 1.75, CORR_Z0 + 0.02), 0.0, 40, Color(1, 1, 1), 0.004)
	_label("APT 4A", Vector3(-1.4, 1.75, CORR_Z1 + 0.0), PI, 40, Color(1, 1, 1), 0.004)
	_label("LIFT  ➜", Vector3(6.6, 2.3, CORR_Z0 + 0.02), 0.0, 44, Color(1, 1, 1), 0.005)

func _build_lift(player: Node3D) -> void:
	lift = ApartmentLift.new()
	lift.name = "Lift"
	lift.player = player
	add_child(lift)
	lift.build(LIFT_ORIGIN)
	# Call panel on the corridor wall next to the lift (front faces west, into the corridor)
	_add_panel(self, Vector3(CORR_X1 - 0.1, 1.2, CORR_Z0 + 0.6), Vector3(0, -PI / 2, 0), "LIFT\nCALL", 0)
	# Panel inside the car: rides up or down
	_add_panel(lift.car, Vector3(ApartmentLift.HALF_X - 0.12, 1.2, -0.4), Vector3(0, -PI / 2, 0), "LIFT", -1)
	# Call panel on a post at street level, west of the car
	_add_panel(self, Vector3(CORR_X1 + 0.6, STREET_Y + 1.2, LIFT_ORIGIN.z - ApartmentLift.HALF_Z - 0.6), Vector3(0, PI, 0), "LIFT\nCALL", 1)
	_vis(Vector3(0.1, 1.2, 0.1), Vector3(CORR_X1 + 0.6, STREET_Y + 0.6, LIFT_ORIGIN.z - ApartmentLift.HALF_Z - 0.7), mats["dark"])

## level: 0 = call to the 4th floor, 1 = call to the street, -1 = ride (send the car to the other stop)
func _add_panel(parent: Node3D, pos: Vector3, rot: Vector3, title: String, level: int) -> void:
	var st := AlarmPullStation.new()
	st.title_text = title
	st.action_prompt = "Ride the lift" if level < 0 else ("Call the lift" if level == 0 else "Call the lift")
	st.done_prompt = "Lift on its way..."
	st.housing_color = Color(0.2, 0.35, 0.7)
	st.position = pos
	st.rotation = rot
	parent.add_child(st)
	st.alarm_pulled.connect(_on_panel.bind(st, level))
	stations.append(st)

func _on_panel(st: AlarmPullStation, level: int) -> void:
	if level < 0:
		lift.toggle()
	else:
		lift.request(level)
	st.reset()                                            # the button can be pressed again straight away

func reset_lift() -> void:
	# Scenario restart: back to the 4th floor
	if lift.moving:
		lift.moving = false
	lift.y = ApartmentLift.TOP_Y
	lift.target_y = ApartmentLift.TOP_Y
	lift.car.position.y = 0.0
	lift._arrive(0)
