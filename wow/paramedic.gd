extends Node3D
class_name Paramedic

# NPC paramedic: steps out of the ambulance's rear doors and takes up position at the triage
# station outside, calling for casualties to be brought out. When a victim is delivered to the
# stretcher they check the pulse and fit an oxygen mask.

signal treatment_done(victim: Employee)

enum State { WAITING_TO_EXIT, WALKING, STANDING, TREATING }

const WALK_SPEED: float = 2.4
const TREAT_TIME: float = 4.0

var start_delay: float = 0.0
var station_spot: Vector3 = Vector3.ZERO      # where this paramedic stands at the triage station
var state: State = State.WAITING_TO_EXIT

var _victim: Employee = null
var _treat_timer: float = 0.0
var _shout_timer: float = 4.0
var _speech_time: float = 0.0
var _walk_phase: float = 0.0
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _label: Label3D

func _ready() -> void:
	_build_model()
	NpcBlocker.add_person(self)

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

# Faces -Z. Origin at the feet.
func _build_model() -> void:
	var jacket := _mat(Color(0.7, 0.9, 0.1))             # high-vis yellow-green
	var pants := _mat(Color(0.12, 0.25, 0.18))
	var stripe := _mat(Color(0.95, 0.95, 0.95), 0.3, 0.3)
	var skin := _mat(Color(0.82, 0.62, 0.48))
	var cap := _mat(Color(0.95, 0.95, 0.97))
	var red := _mat(Color(0.85, 0.05, 0.05))
	var black := _mat(Color(0.05, 0.05, 0.05))

	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.11, 0.85, 0)
	add_child(_leg_l)
	_box(_leg_l, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(_leg_l, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), black)
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.11, 0.85, 0)
	add_child(_leg_r)
	_box(_leg_r, Vector3(0.18, 0.85, 0.22), Vector3(0, -0.42, 0), pants)
	_box(_leg_r, Vector3(0.2, 0.1, 0.3), Vector3(0, -0.82, -0.04), black)

	_box(self, Vector3(0.5, 0.62, 0.28), Vector3(0, 1.16, 0), jacket)
	_box(self, Vector3(0.52, 0.07, 0.3), Vector3(0, 1.0, 0), stripe)
	_box(self, Vector3(0.52, 0.07, 0.3), Vector3(0, 1.3, 0), stripe)
	_box(self, Vector3(0.14, 0.14, 0.02), Vector3(0, 1.3, -0.15), red)                 # chest cross
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.24
	head.mesh = sph
	head.material_override = skin
	head.position = Vector3(0, 1.66, 0)
	add_child(head)
	_box(self, Vector3(0.28, 0.08, 0.3), Vector3(0, 1.78, 0), cap)
	_box(self, Vector3(0.08, 0.02, 0.08), Vector3(0, 1.83, -0.08), red)

	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.32, 1.42, 0)
	add_child(_arm_l)
	_box(_arm_l, Vector3(0.12, 0.55, 0.12), Vector3(0, -0.27, 0), jacket)
	_box(_arm_l, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.58, 0), skin)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.32, 1.42, 0)
	add_child(_arm_r)
	_box(_arm_r, Vector3(0.12, 0.55, 0.12), Vector3(0, -0.27, 0), jacket)
	_box(_arm_r, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.58, 0), skin)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 36
	_label.pixel_size = 0.0035
	_label.outline_size = 10
	_label.modulate = Color(0.7, 1.0, 0.7)
	_label.position = Vector3(0, 2.15, 0)
	_label.no_depth_test = true
	add_child(_label)

func say(text: String, duration: float = 3.0) -> void:
	_label.text = text
	_speech_time = duration

## Wheel the victim into care: check the pulse, then fit the oxygen mask.
func treat(victim: Employee) -> void:
	_victim = victim
	state = State.TREATING
	_treat_timer = TREAT_TIME
	say("Checking pulse...", 2.0)

func _physics_process(delta: float) -> void:
	_speech_time -= delta
	if _speech_time <= 0.0:
		_label.text = ""
	var walking := false
	match state:
		State.WAITING_TO_EXIT:
			start_delay -= delta
			if start_delay <= 0.0:
				state = State.WALKING
		State.WALKING:
			var to := station_spot - global_position
			to.y = 0.0
			if to.length() < 0.15:
				state = State.STANDING
			else:
				global_position += to.normalized() * minf(WALK_SPEED * delta, to.length())
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(8.0 * delta, 0.0, 1.0))
				walking = true
		State.STANDING:
			_shout_timer -= delta
			if _shout_timer <= 0.0:
				_shout_timer = randf_range(6.0, 9.0)
				say(["Bring them out here!", "Casualties this way!", "We're ready for the injured!"].pick_random(), 3.0)
		State.TREATING:
			_treat_timer -= delta
			if _treat_timer < TREAT_TIME * 0.5 and _label.text == "Checking pulse...":
				say("Oxygen mask on!", 2.5)
			if _treat_timer <= 0.0:
				state = State.STANDING
				say("Stable. Good work!", 3.0)
				treatment_done.emit(_victim)
				_victim = null
	# Walk / work animation
	if walking:
		_walk_phase += delta * 8.0
	var swing := sin(_walk_phase) * 0.6 if walking else 0.0
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, 0.3)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, 0.3)
	var arm_target_l := -swing * 0.8
	var arm_target_r := swing * 0.8
	if state == State.TREATING:
		arm_target_l = -0.9 + sin(Time.get_ticks_msec() * 0.012) * 0.15      # working over the patient
		arm_target_r = -0.9 - sin(Time.get_ticks_msec() * 0.012) * 0.15
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_target_l, 0.3)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_target_r, 0.3)
