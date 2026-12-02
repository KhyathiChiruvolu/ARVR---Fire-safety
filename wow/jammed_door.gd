extends MainDoor
class_name JammedDoor

# A chained (or magnetically locked) emergency door. It cannot be opened with [E]; equip the
# crowbar (slot 3) and left-click: the lock snaps in a shower of sparks and the door bursts open.
# Front of the door is local +Z (the side the crowbar user stands on); it swings toward -Z.
#
# style "chain":   padlock and chains across the leaf/leaves, warning sign
# style "maglock": failed magnetic lock box above the door (used where the door already exists,
#                  then build_geometry is false and the caller adds the leaf with _add_leaf)

@export var door_width: float = 1.0
@export var door_height: float = 2.2
@export var double_door: bool = false
@export var style: String = "chain"
@export var build_geometry: bool = true
@export var sign_text: String = "EMERGENCY EXIT BLOCKED\nFORCIBLE ENTRY REQUIRED"
var start_jammed: bool = true
var lock_prompt: String = ""                     # custom prompt while locked (empty = the default crowbar hint)
signal pried

var _lock_nodes: Array = []
var _sparks: CPUParticles3D
var _crunch: AudioStreamPlayer3D
var _lamp_mat: StandardMaterial3D

func _ready() -> void:
	super._ready()
	jammed = start_jammed
	if build_geometry:
		_build_door()
	_build_lock()
	_build_effects()

func _mat(color: Color, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.45
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

## Frame plus one or two steel leaves, hinged on the outer edges.
func _build_door() -> void:
	var steel := _mat(Color(0.33, 0.36, 0.4), 0.7)
	var frame := _mat(Color(0.2, 0.21, 0.24), 0.6)
	var half_w := door_width * 0.5
	var half_h := door_height * 0.5
	_box(self, Vector3(door_width + 0.24, 0.12, 0.2), Vector3(0, half_h + 0.06, 0), frame)
	_box(self, Vector3(0.12, door_height + 0.12, 0.2), Vector3(-half_w - 0.06, 0, 0), frame)
	_box(self, Vector3(0.12, door_height + 0.12, 0.2), Vector3(half_w + 0.06, 0, 0), frame)
	var leaf_w := door_width * (0.5 if double_door else 1.0)
	var hinges: Array = [-half_w, half_w] if double_door else [-half_w]
	for hinge_x in hinges:
		var side: float = 1.0 if hinge_x < 0.0 else -1.0     # leaf extends from the hinge toward the centre
		var pivot := Node3D.new()
		pivot.position = Vector3(hinge_x, 0, 0)
		add_child(pivot)
		var leaf := StaticBody3D.new()
		leaf.position = Vector3(side * leaf_w * 0.5, 0, 0)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(leaf_w - 0.02, door_height, 0.08)
		mi.mesh = bm
		mi.material_override = steel
		leaf.add_child(mi)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(leaf_w - 0.02, door_height, 0.08)
		col.shape = shape
		leaf.add_child(col)
		_box(leaf, Vector3(leaf_w - 0.3, 0.06, 0.02), Vector3(0, door_height * 0.3, 0.05), frame)     # stiffening ribs
		_box(leaf, Vector3(leaf_w - 0.3, 0.06, 0.02), Vector3(0, -door_height * 0.3, 0.05), frame)
		_box(leaf, Vector3(0.04, 0.3, 0.05), Vector3(-side * (leaf_w * 0.5 - 0.12), -0.05, 0.06), _mat(Color(0.75, 0.77, 0.8), 0.9))   # push bar handle
		pivot.add_child(leaf)
		# hinge angle: the leaf on the left swings one way, the right one the other; both open toward -Z
		leaves.append({"pivot": pivot, "angle": (PI / 2.0) * side})

func _build_lock() -> void:
	_lock_nodes.clear()
	var y_top := door_height * 0.5
	if style == "chain":
		var chain := _mat(Color(0.12, 0.12, 0.13), 0.9)
		var links := int(door_width / 0.13)
		for row in [0.28, -0.02]:
			for i in range(links):
				var x := -door_width * 0.5 + 0.09 + i * 0.13
				var horizontal := i % 2 == 0
				_lock_nodes.append(_box(self, Vector3(0.12, 0.05, 0.035) if horizontal else Vector3(0.05, 0.11, 0.035), Vector3(x, row, 0.07), chain))
		var brass := _mat(Color(0.82, 0.62, 0.15), 0.9)
		_lock_nodes.append(_box(self, Vector3(0.16, 0.2, 0.07), Vector3(0, 0.1, 0.09), brass))              # padlock body
		_lock_nodes.append(_box(self, Vector3(0.09, 0.09, 0.05), Vector3(0, 0.25, 0.09), _mat(Color(0.7, 0.72, 0.75), 0.9)))   # shackle
	else:
		# Failed magnetic lock: a dead box over the door with a red fault lamp
		var body := _box(self, Vector3(0.6, 0.12, 0.1), Vector3(0, y_top - 0.12, 0.07), _mat(Color(0.15, 0.15, 0.17), 0.6))
		_lamp_mat = _mat(Color(1.0, 0.1, 0.1), 0.0, 2.5)
		var lamp := _box(self, Vector3(0.08, 0.05, 0.03), Vector3(0.2, y_top - 0.12, 0.13), _lamp_mat)
		_lock_nodes.append(body)
		_lock_nodes.append(lamp)
		var fault := Label3D.new()
		fault.text = "LOCK FAULT"
		fault.font_size = 28
		fault.pixel_size = 0.0025
		fault.modulate = Color(1.0, 0.3, 0.2)
		fault.position = Vector3(-0.1, y_top - 0.12, 0.13)
		add_child(fault)
		_lock_nodes.append(fault)
	# Warning sign
	var plate := _box(self, Vector3(0.9, 0.3, 0.02), Vector3(0, y_top - 0.32 if style == "chain" else y_top - 0.36, 0.06), _mat(Color(0.8, 0.05, 0.05)))
	var text := Label3D.new()
	text.text = sign_text
	text.font_size = 24
	text.pixel_size = 0.0022
	text.outline_size = 0
	text.modulate = Color(1, 1, 1)
	text.position = Vector3(0, 0, 0.013)
	plate.add_child(text)
	_lock_nodes.append(plate)

func _build_effects() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.one_shot = true
	_sparks.emitting = false
	_sparks.explosiveness = 1.0
	_sparks.amount = 60
	_sparks.lifetime = 0.7
	_sparks.direction = Vector3(0, 0.5, 1)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 2.5
	_sparks.initial_velocity_max = 5.5
	_sparks.gravity = Vector3(0, -9.0, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.015
	mesh.height = 0.03
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.75, 0.2)
	mesh.material = mat
	_sparks.mesh = mesh
	_sparks.position = Vector3(0, 0.1, 0.15)
	add_child(_sparks)
	_crunch = AudioStreamPlayer3D.new()
	_crunch.stream = _make_crunch_stream()
	_crunch.unit_size = 12.0
	add_child(_crunch)

## Metal crunch + snap generated in code: a low thump, noise burst and a ringing 1.7 kHz snap.
func _make_crunch_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	var n := int(MIX_RATE * 0.45)
	var samples := PackedByteArray()
	samples.resize(n * 2)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var v := sin(TAU * 70.0 * t) * exp(-t * 14.0) * 0.8
		v += (randf() * 2.0 - 1.0) * exp(-t * 18.0) * 0.6
		if t > 0.12:
			v += sin(TAU * 1700.0 * t) * exp(-(t - 0.12) * 40.0) * 0.5
		samples.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = samples
	return wav

## Crowbar: sparks, crunch, the lock snaps off and the door bursts open.
func pry() -> bool:
	if not jammed:
		return false
	jammed = false
	_sparks.restart()
	_sparks.emitting = true
	_crunch.play()
	for n in _lock_nodes:
		if is_instance_valid(n):
			if style == "chain" and n is MeshInstance3D and n.get_child_count() == 0:
				var tw := create_tween()                  # chain and padlock drop away
				tw.tween_property(n, "position:y", n.position.y - 1.1, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_callback(n.queue_free)
			else:
				n.queue_free()
	_lock_nodes.clear()
	pried.emit()
	var normal_time := open_time
	open_time = 0.3                                     # violently
	open()
	open_time = normal_time
	return true

## Scenario restart: shut, locked, lock visuals restored.
func reset() -> void:
	for n in _lock_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_build_lock()
	close(true)
	jammed = start_jammed
