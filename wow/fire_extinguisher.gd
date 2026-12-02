extends RigidBody3D
class_name FireExtinguisher

signal picked_up(extinguisher: FireExtinguisher)
signal dropped(extinguisher: FireExtinguisher)
signal sprayed_foam(delta: float, hit_fire: bool)
signal pin_pulled_signal
signal spray_blocked                       # trigger squeezed while the safety pin is still in
signal wrong_agent(hazard: FireHazard, fire_class: String)

enum ExtType { FOAM, CO2, POWDER }

const TYPE_INFO: Dictionary = {
	ExtType.FOAM: {"name": "WATER FOAM", "classes": "Class A", "title": "WATER", "sub": "FOAM  -  Class A", "color": Color(0.85, 0.1, 0.1), "plate": Color(0.8, 0.08, 0.08), "spray": Color(0.92, 0.96, 1.0, 0.9)},
	ExtType.CO2: {"name": "CO2", "classes": "Class B / C", "title": "CO2", "sub": "Class B / C", "color": Color(0.14, 0.14, 0.16), "plate": Color(0.08, 0.08, 0.1), "spray": Color(0.85, 0.92, 1.0, 0.45)},
	ExtType.POWDER: {"name": "DRY POWDER", "classes": "Class A / B / C", "title": "DRY POWDER", "sub": "Class A / B / C", "color": Color(0.15, 0.3, 0.8), "plate": Color(0.1, 0.25, 0.75), "spray": Color(0.97, 0.93, 0.72, 0.85)},
}

# How well each agent works on each fire class (0 = wrong tool: dangerous)
const EFFECT: Dictionary = {
	ExtType.FOAM: {"A": 1.0, "B": 0.0, "C": 0.0, "D": 0.0, "F": 0.0},
	ExtType.CO2: {"A": 0.5, "B": 1.0, "C": 1.0, "D": 0.15, "F": 0.6},
	ExtType.POWDER: {"A": 0.85, "B": 0.85, "C": 0.85, "D": 0.45, "F": 0.5},
}

# P.A.S.S. tuning
const BASE_AIM_HEIGHT: float = 0.6         # spray hitting below this (relative to the hazard origin) counts as "base"
const TOP_AIM_FACTOR: float = 0.35         # spraying the flames instead of the base is much less effective
const SWEEP_BONUS: float = 3.0             # sweeping side to side across the base
const SWEEP_MIN_RATE: float = 0.25         # rad/s of horizontal nozzle movement that counts as a sweep
const SWEEP_MAX_RATE: float = 2.6          # ...but frantic waving doesn't
const WRONG_AGENT_COOLDOWN: float = 1.2
const CLOSE_DISTANCE: float = 1.5

# VR hold pose (relative to the controller) and safety-pin geometry
const VR_HOLD_POSITION: Vector3 = Vector3(0, -0.13, -0.03)
const VR_HOLD_ROTATION: Vector3 = Vector3(-10, 180, 0)
const PIN_REST_POSITION: Vector3 = Vector3(0.09, 0.2, 0.06)
const PIN_PULL_DISTANCE: float = 0.10      # the pin pops out once dragged this far (m)
const PIN_GRAB_RADIUS: float = 0.14        # how close the free hand must be to grab the pin ring
const PICKABLE_LAYER: int = 3              # XR Tools "pickable" physics layer

@export var ext_type: ExtType = ExtType.FOAM
@export var capacity: float = 100.0
@export var max_capacity: float = 100.0
@export var depletion_rate: float = 6.0
@export var suppression_rate: float = 14.0

var is_held: bool = false
var held_by_hand: XRController3D = null    # set while a VR controller holds it
var is_spraying: bool = false
var pin_pulled: bool = false

# P.A.S.S. state for the HUD (refreshed every physics frame)
var flag_aim: bool = false
var flag_sweep: bool = false

# Statistics for the after-action report
var stat_spray_time: float = 0.0
var stat_hit_time: float = 0.0
var stat_base_time: float = 0.0
var stat_sweep_time: float = 0.0
var stat_close_time: float = 0.0
var stat_wrong_agent: int = 0

var body_mesh: MeshInstance3D
var body_col: CollisionShape3D
var foam_particles: CPUParticles3D
var spray_ray: RayCast3D
var nozzle: Node3D
var pin_mesh: MeshInstance3D
var placard: Node3D
var original_parent: Node
var original_transform: Transform3D

var _last_yaw: float = 0.0
var _has_last_yaw: bool = false
var _sweep_rate: float = 0.0
var _wrong_timer: float = 0.0
var _blocked_notified: bool = false
var _pin_rest_local: Vector3 = PIN_REST_POSITION

func _ready() -> void:
	add_to_group("fire_extinguishers")
	add_to_group("interactables")
	set_collision_layer_value(PICKABLE_LAYER, true)
	_setup_extinguisher_nodes()

func get_type_name() -> String:
	return TYPE_INFO[ext_type].name

func get_type_classes() -> String:
	return TYPE_INFO[ext_type].classes

func _setup_extinguisher_nodes() -> void:
	var info = TYPE_INFO[ext_type]

	# 3D Visual Mesh
	if not get_node_or_null("BodyMesh"):
		var body_mat = StandardMaterial3D.new()
		body_mat.albedo_color = info.color
		body_mat.roughness = 0.3
		body_mat.metallic = 0.3

		body_mesh = MeshInstance3D.new()
		body_mesh.name = "BodyMesh"
		var mesh = CylinderMesh.new()
		mesh.bottom_radius = 0.09
		mesh.top_radius = 0.09
		mesh.height = 0.40
		body_mesh.mesh = mesh
		body_mesh.set_surface_override_material(0, body_mat)
		add_child(body_mesh)

	# 3D Collision Shape for Raycast and Physics
	if not get_node_or_null("BodyCol"):
		body_col = CollisionShape3D.new()
		body_col.name = "BodyCol"
		var shape = CylinderShape3D.new()
		shape.radius = 0.12
		shape.height = 0.45
		body_col.shape = shape
		add_child(body_col)

	# Nozzle node
	nozzle = get_node_or_null("Nozzle")
	if not nozzle:
		nozzle = Node3D.new()
		nozzle.name = "Nozzle"
		nozzle.position = Vector3(0, 0.18, 0.08)
		add_child(nozzle)

		var black_mat = StandardMaterial3D.new()
		black_mat.albedo_color = Color(0.1, 0.1, 0.1)

		var nozzle_mesh = MeshInstance3D.new()
		var n_box = BoxMesh.new()
		n_box.size = Vector3(0.04, 0.04, 0.12)
		nozzle_mesh.mesh = n_box
		nozzle_mesh.set_surface_override_material(0, black_mat)
		nozzle.add_child(nozzle_mesh)

	# Wall bracket — only built once
	if not get_node_or_null("WallBracket"):
		var bracket_mat = StandardMaterial3D.new()
		bracket_mat.albedo_color = Color(0.55, 0.55, 0.60)
		bracket_mat.metallic = 0.85
		bracket_mat.roughness = 0.2

		# Back mounting plate
		var plate = MeshInstance3D.new()
		plate.name = "WallBracket"
		var plate_mesh = BoxMesh.new()
		plate_mesh.size = Vector3(0.22, 0.52, 0.04)
		plate.mesh = plate_mesh
		plate.position = Vector3(0, 0.0, -0.11)   # sits behind cylinder
		plate.set_surface_override_material(0, bracket_mat)
		add_child(plate)

		# Top strap clip
		var strap_t = MeshInstance3D.new()
		var strap_t_mesh = BoxMesh.new()
		strap_t_mesh.size = Vector3(0.20, 0.04, 0.12)
		strap_t.mesh = strap_t_mesh
		strap_t.position = Vector3(0, 0.14, -0.03)
		strap_t.set_surface_override_material(0, bracket_mat)
		add_child(strap_t)

		# Bottom strap clip
		var strap_b = MeshInstance3D.new()
		var strap_b_mesh = BoxMesh.new()
		strap_b_mesh.size = Vector3(0.20, 0.04, 0.12)
		strap_b.mesh = strap_b_mesh
		strap_b.position = Vector3(0, -0.14, -0.03)
		strap_b.set_surface_override_material(0, bracket_mat)
		add_child(strap_b)

	# Yellow safety pin (P.A.S.S. - Pull): visible until pulled
	pin_mesh = get_node_or_null("SafetyPin")
	if not pin_mesh:
		var pin_mat = StandardMaterial3D.new()
		pin_mat.albedo_color = Color(1.0, 0.85, 0.1)
		pin_mat.emission_enabled = true
		pin_mat.emission = Color(1.0, 0.8, 0.0)
		pin_mat.emission_energy_multiplier = 0.6
		pin_mesh = MeshInstance3D.new()
		pin_mesh.name = "SafetyPin"
		var pin_box = BoxMesh.new()
		pin_box.size = Vector3(0.14, 0.03, 0.03)
		pin_mesh.mesh = pin_box
		pin_mesh.material_override = pin_mat
		pin_mesh.position = Vector3(0.09, 0.2, 0.06)
		add_child(pin_mesh)
	pin_mesh.visible = not pin_pulled
	_pin_rest_local = pin_mesh.position

	# Wall placard above the extinguisher naming its agent (hidden while held)
	placard = get_node_or_null("Placard")
	if not placard:
		placard = Node3D.new()
		placard.name = "Placard"
		placard.position = Vector3(0, 0.44, -0.095)
		add_child(placard)

		var border_mat = StandardMaterial3D.new()
		border_mat.albedo_color = Color(1, 1, 1)
		var border = MeshInstance3D.new()
		var border_box = BoxMesh.new()
		border_box.size = Vector3(0.8, 0.36, 0.015)
		border.mesh = border_box
		border.material_override = border_mat
		placard.add_child(border)

		var plate_mat = StandardMaterial3D.new()
		plate_mat.albedo_color = info.plate
		var plate = MeshInstance3D.new()
		var plate_box = BoxMesh.new()
		plate_box.size = Vector3(0.76, 0.32, 0.02)
		plate.mesh = plate_box
		plate.material_override = plate_mat
		placard.add_child(plate)

		var title = Label3D.new()
		title.text = info.title
		title.font_size = 64
		title.pixel_size = 0.0018
		title.outline_size = 0
		title.modulate = Color(1, 1, 1)
		title.position = Vector3(0, 0.05, 0.013)
		placard.add_child(title)

		var sub = Label3D.new()
		sub.text = info.sub
		sub.font_size = 32
		sub.pixel_size = 0.0018
		sub.outline_size = 0
		sub.modulate = Color(1, 0.95, 0.6)
		sub.position = Vector3(0, -0.08, 0.013)
		placard.add_child(sub)

	# Foam / gas / powder particles
	foam_particles = nozzle.get_node_or_null("FoamParticles")
	if not foam_particles:
		foam_particles = CPUParticles3D.new()
		foam_particles.name = "FoamParticles"
		foam_particles.emitting = false
		foam_particles.amount = 70
		foam_particles.lifetime = 0.6
		foam_particles.speed_scale = 1.5
		foam_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
		foam_particles.direction = Vector3(0, 0, 1)
		foam_particles.spread = 15.0
		foam_particles.gravity = Vector3(0, -1.5, 0)
		foam_particles.initial_velocity_min = 6.5
		foam_particles.initial_velocity_max = 9.5
		foam_particles.scale_amount_min = 0.12
		foam_particles.scale_amount_max = 0.4

		var foam_mesh = SphereMesh.new()
		foam_mesh.radius = 0.12
		foam_mesh.height = 0.24
		var foam_mat = StandardMaterial3D.new()
		foam_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		foam_mat.albedo_color = info.spray
		foam_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
		foam_mesh.material = foam_mat
		foam_particles.mesh = foam_mesh
		nozzle.add_child(foam_particles)

	# Spray Raycast (detects fires in front of spray nozzle)
	spray_ray = nozzle.get_node_or_null("SprayRay")
	if not spray_ray:
		spray_ray = RayCast3D.new()
		spray_ray.name = "SprayRay"
		spray_ray.target_position = Vector3(0, 0, 5.5)
		spray_ray.collide_with_areas = true
		spray_ray.collide_with_bodies = true
		spray_ray.enabled = false  # only active (and visible) while held
		nozzle.add_child(spray_ray)
	spray_ray.add_exception(self)

func _physics_process(delta: float) -> void:
	flag_aim = false
	flag_sweep = false

	if is_held and is_spraying and pin_pulled and capacity > 0.0:
		if not GameSettings.sandbox():
			capacity = max(0.0, capacity - depletion_rate * delta)
		stat_spray_time += delta
		if foam_particles and not foam_particles.emitting:
			foam_particles.emitting = true

		var omega = _update_sweep_rate(delta)
		var hit_hazard = false
		_wrong_timer = max(0.0, _wrong_timer - delta)

		if spray_ray and spray_ray.is_colliding():
			var hazard = _find_hazard_in_hierarchy(spray_ray.get_collider())
			if hazard and hazard.is_burning:
				var mult: float = EFFECT[ext_type].get(hazard.fire_class, 1.0)
				if hazard.fire_class == "C" and not GameSettings.power_on and mult <= 0.0:
					mult = 0.8                 # de-energised equipment: water is safe again
				if mult <= 0.0:
					_wrong_agent_hit(hazard)
				else:
					# A — aim at the BASE of the fire, not the flames
					var hit_y = spray_ray.get_collision_point().y
					var base_aim = hit_y <= hazard.global_position.y + BASE_AIM_HEIGHT
					# S — sweep side to side across the base
					var sweeping = base_aim and absf(omega) >= SWEEP_MIN_RATE and absf(omega) <= SWEEP_MAX_RATE
					flag_aim = base_aim
					flag_sweep = sweeping

					var amount = suppression_rate * delta * mult
					amount *= 1.0 if base_aim else TOP_AIM_FACTOR
					if sweeping:
						amount *= SWEEP_BONUS
					hazard.suppress(amount)
					hit_hazard = true

					stat_hit_time += delta
					if base_aim:
						stat_base_time += delta
					if sweeping:
						stat_sweep_time += delta
					var cam = get_viewport().get_camera_3d()
					if cam and cam.global_position.distance_to(hazard.global_position) < CLOSE_DISTANCE:
						stat_close_time += delta

		emit_signal("sprayed_foam", delta, hit_hazard)

		if capacity <= 0.0:
			stop_spray()
	else:
		_has_last_yaw = false
		_sweep_rate = 0.0
		if foam_particles and foam_particles.emitting:
			foam_particles.emitting = false

## Horizontal angular velocity of the nozzle (rad/s), smoothed.
func _update_sweep_rate(delta: float) -> float:
	var dir = nozzle.global_transform.basis.z
	var yaw = atan2(dir.x, dir.z)
	if _has_last_yaw and delta > 0.0:
		var raw = angle_difference(_last_yaw, yaw) / delta
		_sweep_rate = lerp(_sweep_rate, raw, 0.25)
	_last_yaw = yaw
	_has_last_yaw = true
	return _sweep_rate

func _wrong_agent_hit(hazard: FireHazard) -> void:
	if _wrong_timer > 0.0:
		return
	_wrong_timer = WRONG_AGENT_COOLDOWN
	stat_wrong_agent += 1
	hazard.wrong_agent_reaction()
	emit_signal("wrong_agent", hazard, hazard.fire_class)

func _find_hazard_in_hierarchy(node: Node) -> FireHazard:
	var curr = node
	while curr:
		if curr is FireHazard:
			return curr
		curr = curr.get_parent()
	return null

## P — pull the safety pin. The trigger does nothing until this is done.
func pull_pin() -> void:
	if pin_pulled:
		return
	pin_pulled = true
	if pin_mesh:
		pin_mesh.visible = false
		pin_mesh.position = _pin_rest_local
	emit_signal("pin_pulled_signal")

func start_spray() -> void:
	if not pin_pulled:
		if not _blocked_notified:
			_blocked_notified = true
			emit_signal("spray_blocked")
		return
	if capacity > 0.0:
		is_spraying = true

func stop_spray() -> void:
	is_spraying = false
	_blocked_notified = false
	if foam_particles:
		foam_particles.emitting = false

## Puts the pin back, refills and clears the statistics (scenario restart).
func reset_state() -> void:
	pin_pulled = false
	if pin_mesh:
		pin_mesh.visible = true
		pin_mesh.position = _pin_rest_local
	capacity = max_capacity
	stat_spray_time = 0.0
	stat_hit_time = 0.0
	stat_base_time = 0.0
	stat_sweep_time = 0.0
	stat_close_time = 0.0
	stat_wrong_agent = 0

func pick_up(holder_parent: Node3D) -> void:
	if is_held: return
	is_held = true
	freeze = true
	if spray_ray:
		spray_ray.enabled = true
	if placard:
		placard.visible = false
	# Held item is positioned manually, so it must not collide with the world
	if body_col:
		body_col.set_deferred("disabled", true)
	original_parent = get_parent()
	original_transform = global_transform

	if get_parent():
		get_parent().remove_child(self)
	holder_parent.add_child(self)

	transform = Transform3D.IDENTITY
	position = Vector3.ZERO  # the holder slot already carries the hand offset
	rotation_degrees = Vector3(-10, 180, 0)
	emit_signal("picked_up", self)

func drop_item() -> void:
	if not is_held: return
	is_held = false
	stop_spray()
	if spray_ray:
		spray_ray.enabled = false
	if placard:
		placard.visible = true
	if body_col:
		body_col.set_deferred("disabled", false)

	var cur_global = global_transform
	if get_parent():
		get_parent().remove_child(self)
	if original_parent:
		original_parent.add_child(self)
	else:
		get_tree().current_scene.add_child(self)

	global_transform = cur_global
	freeze = false
	emit_signal("dropped", self)

# ------------------------------------------------------------------ VR (XR Tools style hooks)

## A VR controller grips the extinguisher. The hand it sits in decides which side the pin
## ring faces, so the free hand can always reach across to it.
func picked_up_by(hand: XRController3D) -> void:
	if is_held:
		return
	pick_up(hand)
	held_by_hand = hand
	position = VR_HOLD_POSITION
	rotation_degrees = VR_HOLD_ROTATION
	var on_right := hand.tracker == &"right_hand"
	_pin_rest_local = Vector3(PIN_REST_POSITION.x if on_right else -PIN_REST_POSITION.x, PIN_REST_POSITION.y, PIN_REST_POSITION.z)
	if pin_mesh:
		pin_mesh.position = _pin_rest_local

## The grip is released: the extinguisher falls, carrying the hand's velocity.
func dropped_by(_hand: XRController3D, throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if not is_held:
		return
	held_by_hand = null
	_pin_rest_local = PIN_REST_POSITION
	if pin_mesh:
		pin_mesh.position = _pin_rest_local
	drop_item()
	linear_velocity = throw_velocity

## Where the ring of the safety pin currently is (world space).
func get_pin_rest_world_position() -> Vector3:
	return to_global(_pin_rest_local)

func can_grab_pin() -> bool:
	return is_held and not pin_pulled

## The free hand is dragging the pin ring: it follows the hand and pops out past the pull distance.
## Returns true once the pin is out.
func drag_pin(hand_world_pos: Vector3) -> bool:
	if pin_pulled or not pin_mesh:
		return pin_pulled
	pin_mesh.global_position = hand_world_pos
	if hand_world_pos.distance_to(get_pin_rest_world_position()) >= PIN_PULL_DISTANCE:
		pull_pin()
		return true
	return false

## The free hand let go before the pin came out.
func release_pin() -> void:
	if not pin_pulled and pin_mesh:
		pin_mesh.position = _pin_rest_local
