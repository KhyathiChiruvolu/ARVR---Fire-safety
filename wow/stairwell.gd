extends Node3D
class_name Stairwell

# Level 1 emergency fire stairwell, recessed into the north-west end of the office (west wall).
#
#   office (x > -8.1)  |door at x = -8.1, z = -10|  landing (x -10.4 .. -8.2)  |stairs down (x -10.4 .. -13.6)|
#
# The door is chained shut (JammedDoor): the crowbar [2] frees it. Once open, employees who reach the
# stairwell count as safe (see Employee.alt_exit_*), and green light floods into the office.
# Everything is in world coordinates, so this node sits at the origin.

signal opened

const DOOR_X: float = -8.1
const DOOR_Z: float = -10.0
const DOOR_W: float = 1.4
const IN_X0: float = -14.0                     # interior extents
const IN_X1: float = -8.2
const IN_Z0: float = -11.4
const IN_Z1: float = -8.6
const STAIR_TOP_X: float = -9.4                # the stairs start here and descend westwards
const STAIR_RUN: float = 3.6
const STAIR_DROP: float = 2.2
const STEPS: int = 12
const ROOM_H: float = 3.0
const HOLE: Rect2 = Rect2(IN_X0, IN_Z0, STAIR_TOP_X - IN_X0, IN_Z1 - IN_Z0)
# Underground passage north from the bottom of the stairs, then a second flight up to the rear alley
const TUN_X0: float = -14.0
const TUN_X1: float = -12.8
const TUN_Z_SOUTH: float = -11.4               # meets the bottom of the stairs
const UP_BOTTOM_Z: float = -17.0               # the up-flight starts here
const UP_RUN: float = 3.6
const UP_TOP_Z: float = UP_BOTTOM_Z - UP_RUN   # ground level again: the rear alley
const HOLE2: Rect2 = Rect2(TUN_X0, UP_TOP_Z, TUN_X1 - TUN_X0, UP_RUN)
const HOLES: Array = [HOLE, HOLE2]

var door: JammedDoor
var zone: Rect2 = Rect2(-14.0, IN_Z0, 5.6, IN_Z1 - IN_Z0)      # x < -8.4: past the door
var spot: Vector3 = Vector3(-8.9, 0.0, -10.0)
var exit_light: OmniLight3D
var _exit_mat: StandardMaterial3D
var mats: Dictionary = {}

func _mat(color: Color, metallic: float = 0.0, rough: float = 0.85, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _vis(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi

func _solid(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)

func _label(text: String, pos: Vector3, yaw: float, size: int, color: Color, px: float = 0.004) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 4
	l.modulate = color
	l.position = pos
	l.rotation.y = yaw
	add_child(l)
	return l

## `office_wall` is the open office's west wall body (its Col / Mesh children are replaced by three pieces
## that leave a doorway).
func build(office_wall: Node) -> void:
	mats["concrete"] = _mat(Color(0.6, 0.61, 0.63))
	mats["dark"] = _mat(Color(0.38, 0.39, 0.42))
	mats["steel"] = _mat(Color(0.72, 0.74, 0.78), 0.9, 0.3)
	mats["yellow"] = _mat(Color(0.98, 0.82, 0.05), 0.0, 0.6)
	mats["black"] = _mat(Color(0.05, 0.05, 0.06), 0.0, 0.7)
	_cut_doorway(office_wall)
	_build_shell()
	_build_stairs()
	_build_signage_and_lights()
	_build_door()

func _cut_doorway(office_wall: Node) -> void:
	var wall_mat: Material = null
	if office_wall:
		var col := office_wall.get_node_or_null("Col") as CollisionShape3D
		var mesh := office_wall.get_node_or_null("Mesh") as MeshInstance3D
		if col:
			col.disabled = true
		if mesh:
			mesh.visible = false
			wall_mat = mesh.get_surface_override_material(0)
	if wall_mat == null:
		wall_mat = mats["concrete"]
	var half := DOOR_W * 0.5
	var z_lo := DOOR_Z - half
	var z_hi := DOOR_Z + half
	_solid(Vector3(0.2, 3.0, z_lo + 12.0), Vector3(DOOR_X, 1.5, (z_lo - 12.0) * 0.5), wall_mat)          # north of the door: z -12 .. z_lo
	_solid(Vector3(0.2, 3.0, 0.0 - z_hi), Vector3(DOOR_X, 1.5, z_hi * 0.5), wall_mat)                     # south of the door: z_hi .. 0
	_solid(Vector3(0.2, 3.0 - 2.25, DOOR_W), Vector3(DOOR_X, 2.25 + (3.0 - 2.25) * 0.5, DOOR_Z), wall_mat)   # lintel

func _build_shell() -> void:
	var w: Material = mats["concrete"]
	var d: Material = mats["dark"]
	var len_x := IN_X1 - IN_X0 + 0.3
	var cx := (IN_X0 + IN_X1) * 0.5 - 0.05
	var drop := STAIR_DROP
	var mid_z := (IN_Z0 + IN_Z1) * 0.5
	# North and south walls: above ground for the whole length
	for z in [IN_Z0 - 0.1, IN_Z1 + 0.1]:
		_solid(Vector3(len_x, ROOM_H, 0.2), Vector3(cx, ROOM_H * 0.5, z), w)
	# Shaft walls below ground. The north one leaves the mouth of the passage (x TUN_X0 .. TUN_X1) open.
	_solid(Vector3(HOLE.size.x + 0.2, drop + 0.1, 0.2), Vector3(HOLE.get_center().x - 0.1, -drop * 0.5 + 0.05, IN_Z1 + 0.1), d)
	var north_len := (STAIR_TOP_X + 0.1) - TUN_X1
	_solid(Vector3(north_len, drop + 0.1, 0.2), Vector3(TUN_X1 + north_len * 0.5, -drop * 0.5 + 0.05, IN_Z0 - 0.1), d)
	# West end wall (from the bottom up)
	_solid(Vector3(0.2, ROOM_H + drop, IN_Z1 - IN_Z0 + 0.4), Vector3(IN_X0 - 0.1, (ROOM_H - drop) * 0.5, mid_z), w)
	# Roof slab
	_solid(Vector3(len_x, 0.15, IN_Z1 - IN_Z0 + 0.4), Vector3(cx, ROOM_H + 0.07, mid_z), d)
	# Landing slab (grey concrete on the ground) and the floor at the bottom of the shaft
	_vis(Vector3(IN_X1 - STAIR_TOP_X, 0.02, IN_Z1 - IN_Z0), Vector3((IN_X1 + STAIR_TOP_X) * 0.5, 0.012, mid_z), d)
	_solid(Vector3(HOLE.size.x, 0.2, HOLE.size.y), Vector3(HOLE.get_center().x, -drop - 0.1, HOLE.get_center().y), d)
	# Yellow/black hazard edge where the floor drops away
	_hazard_strip(STAIR_TOP_X + 0.1, 0.02)
	_build_tunnel()

func _hazard_strip(x: float, y: float) -> void:
	var width := IN_Z1 - IN_Z0
	var seg := width / 10.0
	for i in range(10):
		_vis(Vector3(0.18, 0.02, seg), Vector3(x, y, IN_Z0 + seg * (i + 0.5)), mats["yellow"] if i % 2 == 0 else mats["black"])

## Underground passage from the bottom of the stairs north to the foot of the up-flight. The ground itself
## is its ceiling; the floor is 2.6 m down.
func _build_tunnel() -> void:
	var d: Material = mats["dark"]
	var len_z := TUN_Z_SOUTH - UP_BOTTOM_Z
	var cz := (TUN_Z_SOUTH + UP_BOTTOM_Z) * 0.5
	var cx := (TUN_X0 + TUN_X1) * 0.5
	_solid(Vector3(TUN_X1 - TUN_X0, 0.2, len_z + 0.2), Vector3(cx, -STAIR_DROP - 0.1, cz), d)
	for x in [TUN_X0 - 0.1, TUN_X1 + 0.1]:
		_solid(Vector3(0.2, STAIR_DROP + 0.1, len_z + 0.2), Vector3(x, -STAIR_DROP * 0.5 + 0.05, cz), d)
	# Walls of the up-flight shaft
	var up_cz := UP_BOTTOM_Z - UP_RUN * 0.5
	for x in [TUN_X0 - 0.1, TUN_X1 + 0.1]:
		_solid(Vector3(0.2, STAIR_DROP + 0.1, UP_RUN + 0.2), Vector3(x, -STAIR_DROP * 0.5 + 0.05, up_cz), d)
	for z in [-12.4, -14.6, -16.6]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(0.9, 1.0, 0.95)
		lamp.light_energy = 1.1
		lamp.omni_range = 4.5
		lamp.position = Vector3(cx, -0.6, z)
		add_child(lamp)
	_label("REAR EXIT  ➜", Vector3(TUN_X0 + 0.02, -0.9, cz), PI / 2.0, 40, Color(0.4, 1.0, 0.55))
	_label("REAR EXIT  ➜", Vector3(TUN_X1 - 0.02, -0.9, cz), -PI / 2.0, 40, Color(0.4, 1.0, 0.55))

## One flight of stairs. `top` is the ground-level end of the flight; the stairs descend from it along the
## horizontal direction `dir` (axis-aligned, unit length) by `drop` over `run`, `width` wide. A smooth ramp
## carries the collision; the steps, nosings and handrails are visual.
func _flight(top: Vector3, dir: Vector3, run: float, drop: float, width: float, steps: int) -> void:
	var theta := atan2(drop, run)
	var length := sqrt(run * run + drop * drop)
	var c := cos(theta)
	var sn := sin(theta)
	var side := Vector3(-dir.z, 0.0, dir.x)                          # horizontal, across the flight
	var x_axis := Vector3(dir.x * c, -sn, dir.z * c)                 # down the slope
	var z_axis := side
	var y_axis := z_axis.cross(x_axis)                               # up, off the slope
	var basis := Basis(x_axis, y_axis, z_axis)
	var mid := top + dir * (run * 0.5) + Vector3(0, -drop * 0.5, 0)
	var ramp := StaticBody3D.new()
	ramp.transform = Transform3D(basis, mid - y_axis * 0.1)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length + 0.05, 0.2, width)
	col.shape = shape
	ramp.add_child(col)
	add_child(ramp)
	var step_run := run / steps
	var rise := drop / steps
	var along_x: bool = absf(dir.x) > 0.5
	for i in range(steps):
		var tread := -rise * (i + 0.5)
		var p := top + dir * (step_run * (i + 0.5))
		var size := Vector3(step_run, tread + drop, width) if along_x else Vector3(width, tread + drop, step_run)
		_vis(size, Vector3(p.x, (tread - drop) * 0.5, p.z), mats["concrete"])
		var seg := width / 8.0
		for k in range(8):
			var q := top + dir * (step_run * i + 0.035) + side * (-width * 0.5 + seg * (k + 0.5))
			var nsize := Vector3(0.07, 0.02, seg) if along_x else Vector3(seg, 0.02, 0.07)
			_vis(nsize, Vector3(q.x, tread + 0.01, q.z), mats["yellow"] if k % 2 == 0 else mats["black"])

func _build_stairs() -> void:
	var mid_z := (IN_Z0 + IN_Z1) * 0.5
	_flight(Vector3(STAIR_TOP_X, 0.0, mid_z), Vector3(-1, 0, 0), STAIR_RUN, STAIR_DROP, IN_Z1 - IN_Z0, STEPS)
	# Second flight: from the passage back up to ground level in the rear alley (descends towards +Z)
	_flight(Vector3((TUN_X0 + TUN_X1) * 0.5, 0.0, UP_TOP_Z), Vector3(0, 0, 1), UP_RUN, STAIR_DROP, TUN_X1 - TUN_X0, 12)

func _build_signage_and_lights() -> void:
	# Illuminated green EXIT sign above the door, on the office side
	_exit_mat = _mat(Color(0.05, 0.85, 0.3), 0.0, 0.5, 2.5)
	_vis(Vector3(0.05, 0.3, 0.95), Vector3(DOOR_X + 0.13, 2.55, DOOR_Z), _exit_mat)
	_label("EXIT", Vector3(DOOR_X + 0.17, 2.55, DOOR_Z), PI / 2.0, 60, Color(1, 1, 1), 0.0035)
	exit_light = OmniLight3D.new()
	exit_light.light_color = Color(0.3, 1.0, 0.45)
	exit_light.light_energy = 0.5
	exit_light.omni_range = 9.0
	exit_light.position = Vector3(DOOR_X + 1.2, 2.5, DOOR_Z)
	add_child(exit_light)
	# Bright, clean interior light
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.95, 0.97, 1.0)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.position = Vector3(-10.6, 2.6, DOOR_Z)
	add_child(lamp)
	_vis(Vector3(1.2, 0.04, 0.3), Vector3(-10.6, 2.95, DOOR_Z), _mat(Color(1, 1, 0.95), 0.0, 0.5, 1.5))
	var lamp_low := OmniLight3D.new()
	lamp_low.light_color = Color(0.9, 0.95, 1.0)
	lamp_low.light_energy = 1.2
	lamp_low.omni_range = 7.0
	lamp_low.position = Vector3(-12.6, 0.4, DOOR_Z)
	add_child(lamp_low)
	_label("FIRE STAIRWELL\nPRESSURISED: SMOKE-FREE", Vector3(IN_X0 + 0.15, 2.2, DOOR_Z), PI / 2.0, 40, Color(0.4, 1.0, 0.55))
	_label("EXIT STAIRS  ▼", Vector3(IN_X0 + 0.15, 1.3, DOOR_Z), PI / 2.0, 44, Color(1, 1, 1))

func _build_door() -> void:
	door = JammedDoor.new()
	door.name = "StairwellDoor"
	door.door_width = DOOR_W
	door.door_height = 2.2
	door.style = "chain"
	door.sign_text = "FIRE EXIT STAIRWELL\nCHAINED SHUT\nPRY WITH CROWBAR"
	door.lock_prompt = "🔒 STAIRWELL LOCKED — Press [2] for Crowbar."
	add_child(door)
	door.position = Vector3(DOOR_X, 1.1, DOOR_Z)
	door.rotation = Vector3(0, PI / 2.0, 0)             # front faces the office, swings into the stairwell
	# Safety vision glass panel in the steel leaf, between the chain and the warning plate
	if not door.leaves.is_empty():
		var leaf: Node = door.leaves[0]["pivot"].get_child(0)
		var glass := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.36, 0.24, 0.1)
		glass.mesh = b
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.55, 0.8, 0.9, 0.5)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.roughness = 0.1
		glass.material_override = gm
		glass.position = Vector3(0, 0.47, 0)
		leaf.add_child(glass)
	door.pried.connect(_on_pried)

func _on_pried() -> void:
	Employee.alt_exit_zone = zone
	Employee.alt_exit_spot = spot
	Employee.alt_exit_open = true
	var tw := create_tween()                              # green light floods into the corridor
	tw.tween_property(exit_light, "light_energy", 3.5, 0.5)
	opened.emit()

## Anywhere in the sealed, smoke-free stairwell system (landing, stairs, passage, up-flight).
func sheltered(p: Vector3) -> bool:
	var v := Vector2(p.x, p.z)
	if zone.has_point(v):
		return true
	return p.y < 0.4 and Rect2(TUN_X0, UP_TOP_Z, TUN_X1 - TUN_X0, TUN_Z_SOUTH - UP_TOP_Z).has_point(v)

func is_open() -> bool:
	return Employee.alt_exit_open

func contains(p: Vector3) -> bool:
	return zone.has_point(Vector2(p.x, p.z)) and p.y > -3.5

func reset() -> void:
	Employee.alt_exit_open = false
	if exit_light:
		exit_light.light_energy = 0.5
