extends Node3D
class_name ApartmentLift

# Glass lift on the east side of the apartment building. The car carries the player between the 4th-floor
# corridor (y = 0) and the street (y = -9). Its west gate opens onto the corridor at the top, its south gate
# opens onto the street at the bottom; both stay shut while it moves, so nobody can step out into the shaft.
# `origin` is the car's floor centre at the TOP stop (world coordinates).

signal arrived(level: int)          # 0 = 4th floor, 1 = street

const TOP_Y: float = 0.0
const BOTTOM_Y: float = -9.0
const SPEED: float = 1.8
const HALF_X: float = 1.0
const HALF_Z: float = 1.2

var player: Node3D = null
var car: StaticBody3D
var y: float = TOP_Y
var target_y: float = TOP_Y
var moving: bool = false
var level: int = 0                  # where the car is (or is heading)
var _gate_w: StaticBody3D
var _gate_s: StaticBody3D
var _top_doors: StaticBody3D        # fixed doors on the corridor side: shut unless the car is parked at the top
var _display: Label3D

func _mat(color: Color, emission: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.metallic = 0.3
	m.roughness = 0.4
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _panel(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, solid: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	body.add_child(mi)
	if solid:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
	parent.add_child(body)
	return body

func _set_gate(gate: StaticBody3D, closed: bool) -> void:
	gate.visible = closed
	for c in gate.get_children():
		if c is CollisionShape3D:
			c.disabled = not closed

## `origin` is the world position of the car's floor centre at the top stop.
func build(origin: Vector3) -> void:
	position = origin
	var steel := _mat(Color(0.55, 0.58, 0.62))
	var glass := _mat(Color(0.42, 0.45, 0.5))                    # opaque painted steel panels
	var frame := _mat(Color(0.25, 0.27, 0.3))
	# --- Fixed shaft: four corner posts full height, glass walls north and east, roof above the top stop
	var h := TOP_Y - BOTTOM_Y + 3.4
	var mid_y := (TOP_Y + BOTTOM_Y) * 0.5 + 1.7 - TOP_Y
	for cx in [-HALF_X - 0.05, HALF_X + 0.05]:
		for cz in [-HALF_Z - 0.05, HALF_Z + 0.05]:
			_panel(self, Vector3(0.12, h, 0.12), Vector3(cx, mid_y, cz), frame)
	_panel(self, Vector3(0.05, h, HALF_Z * 2.0), Vector3(HALF_X + 0.05, mid_y, 0), glass)         # east wall
	_panel(self, Vector3(HALF_X * 2.0, h, 0.05), Vector3(0, mid_y, -HALF_Z - 0.05), glass)         # north wall
	_panel(self, Vector3(HALF_X * 2.0 + 0.4, 0.2, HALF_Z * 2.0 + 0.4), Vector3(0, TOP_Y + 3.5, 0), frame)   # roof
	# Corridor-side doors (west face at the top)
	_top_doors = _panel(self, Vector3(0.06, 2.6, HALF_Z * 2.0), Vector3(-HALF_X - 0.05, TOP_Y + 1.3, 0), steel)
	# --- The car
	car = StaticBody3D.new()
	car.name = "LiftCar"
	add_child(car)
	_panel(car, Vector3(HALF_X * 2.0, 0.2, HALF_Z * 2.0), Vector3(0, -0.1, 0), steel)              # floor
	_panel(car, Vector3(HALF_X * 2.0, 0.1, HALF_Z * 2.0), Vector3(0, 2.5, 0), steel)               # ceiling
	_panel(car, Vector3(HALF_X * 2.0, 2.4, 0.06), Vector3(0, 1.2, -HALF_Z + 0.03), glass)          # north
	_panel(car, Vector3(0.06, 2.4, HALF_Z * 2.0), Vector3(HALF_X - 0.03, 1.2, 0), glass)           # east
	_gate_w = _panel(car, Vector3(0.06, 2.3, HALF_Z * 2.0), Vector3(-HALF_X + 0.03, 1.15, 0), steel)
	_gate_s = _panel(car, Vector3(HALF_X * 2.0, 2.3, 0.06), Vector3(0, 1.15, HALF_Z - 0.03), steel)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.97, 0.9)
	lamp.light_energy = 1.4
	lamp.omni_range = 4.0
	lamp.position = Vector3(0, 2.2, 0)
	car.add_child(lamp)
	_display = Label3D.new()
	_display.text = "4F"
	_display.font_size = 48
	_display.pixel_size = 0.005
	_display.modulate = Color(1.0, 0.7, 0.2)
	_display.position = Vector3(0, 2.25, -HALF_Z + 0.08)
	car.add_child(_display)
	_arrive(0)

func inside_car(p: Vector3) -> bool:
	var l := car.to_local(p)
	return absf(l.x) < HALF_X and absf(l.z) < HALF_Z and l.y > -0.4 and l.y < 2.4      # desktop capsule centre or VR floor origin

func request(to_level: int) -> void:
	if moving or to_level == level:
		return
	level = to_level
	target_y = TOP_Y if to_level == 0 else BOTTOM_Y
	moving = true
	_set_gate(_gate_w, true)
	_set_gate(_gate_s, true)
	_set_gate_top(true)
	_display.text = "▲" if to_level == 0 else "▼"

func toggle() -> void:
	request(1 if level == 0 else 0)

func _set_gate_top(closed: bool) -> void:
	_top_doors.visible = closed
	for c in _top_doors.get_children():
		if c is CollisionShape3D:
			c.disabled = not closed

func _arrive(to_level: int) -> void:
	moving = false
	level = to_level
	_set_gate(_gate_w, to_level != 0)              # west gate opens onto the corridor at the top
	_set_gate(_gate_s, to_level != 1)              # south gate opens onto the street at the bottom
	_set_gate_top(to_level != 0)
	_display.text = "4F" if to_level == 0 else "G"
	arrived.emit(to_level)

func _physics_process(delta: float) -> void:
	if not moving:
		return
	var old := y
	y = move_toward(y, target_y, SPEED * delta)
	var dy := y - old
	var riding: bool = player != null and inside_car(player.global_position)
	car.position.y = y - TOP_Y
	if riding:
		player.global_position.y += dy
	if is_equal_approx(y, target_y):
		_arrive(level)
