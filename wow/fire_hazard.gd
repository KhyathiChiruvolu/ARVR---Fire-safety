extends Node3D
class_name FireHazard

signal fire_extinguished(hazard: FireHazard)
signal fire_ignited(hazard: FireHazard)

@export var hazard_name: String = "Fire Hazard"
@export var is_burning: bool = false
@export var fire_intensity: float = 100.0
@export var max_intensity: float = 100.0
@export var fire_class: String = "A"   # A ordinary, B grease / liquid, C electrical
@export var show_base_mesh: bool = true  # false when the hazard sits on an existing object

var flame_layers: Array = []  # multiple CPUParticles3D for realism
var smoke_particles: CPUParticles3D
var ember_particles: CPUParticles3D
var fire_light: OmniLight3D
var glow_light: OmniLight3D
var burn_area: Area3D
var hit_area: Area3D
var base_mesh: MeshInstance3D
var light_time: float = 0.0
var class_label: Label3D
var spark_particles: CPUParticles3D
var flare_particles: CPUParticles3D

const CLASS_TEXT: Dictionary = {
	"A": "CLASS A - ORDINARY COMBUSTIBLES",
	"B": "CLASS B - GREASE / LIQUID",
	"C": "CLASS C - ELECTRICAL",
	"D": "CLASS D - LITHIUM / METAL",
	"F": "CLASS F - COOKING OIL",
}
const CLASS_COLOR: Dictionary = {
	"A": Color(0.4, 1.0, 0.5),
	"B": Color(1.0, 0.8, 0.2),
	"C": Color(0.4, 0.75, 1.0),
	"D": Color(1.0, 0.55, 0.15),
	"F": Color(1.0, 0.9, 0.3),
}

func _ready() -> void:
	add_to_group("fire_hazards")
	add_to_group("interactables")
	_setup_visuals_and_collisions()
	_build_class_label_and_fx()
	if is_burning:
		ignite()
	else:
		extinguish_completely()

func _setup_visuals_and_collisions() -> void:
	# Base object mesh
	if show_base_mesh and not get_node_or_null("BaseMesh"):
		base_mesh = MeshInstance3D.new()
		base_mesh.name = "BaseMesh"
		var mesh = BoxMesh.new()
		mesh.size = Vector3(0.5, 0.5, 0.5)
		base_mesh.mesh = mesh
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.2, 0.25)
		base_mesh.set_surface_override_material(0, mat)
		add_child(base_mesh)

	# Raycast hit Area3D (for E interaction and foam ray hits)
	if not get_node_or_null("HitArea"):
		hit_area = Area3D.new()
		hit_area.name = "HitArea"
		var h_col = CollisionShape3D.new()
		var h_shape = BoxShape3D.new()
		h_shape.size = Vector3(1.0, 1.4, 1.0)
		h_col.shape = h_shape
		h_col.position = Vector3(0, 0.3, 0)
		hit_area.add_child(h_col)
		add_child(hit_area)

	# --- LAYER 1: Core flame — tight, hot white-yellow center ---
	var core = CPUParticles3D.new()
	core.name = "CoreFlame"
	core.amount = 30
	core.lifetime = 0.4
	core.speed_scale = 1.5
	core.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	core.emission_sphere_radius = 0.08
	core.direction = Vector3(0, 1, 0)
	core.spread = 8.0
	core.gravity = Vector3(0, 3.0, 0)
	core.initial_velocity_min = 1.2
	core.initial_velocity_max = 2.5
	core.scale_amount_min = 0.05
	core.scale_amount_max = 0.18
	var core_mesh = SphereMesh.new()
	core_mesh.radius = 0.08
	core_mesh.height = 0.16
	var core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.0, 0.95, 0.6, 0.95)
	core_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	core_mesh.material = core_mat
	core.mesh = core_mesh
	core.position = Vector3(0, 0.28, 0)
	add_child(core)
	flame_layers.append(core)

	# --- LAYER 2: Mid flame — orange tongues ---
	var mid = CPUParticles3D.new()
	mid.name = "MidFlame"
	mid.amount = 45
	mid.lifetime = 0.65
	mid.speed_scale = 1.2
	mid.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mid.emission_sphere_radius = 0.18
	mid.direction = Vector3(0, 1, 0)
	mid.spread = 18.0
	mid.gravity = Vector3(0, 4.5, 0)
	mid.initial_velocity_min = 0.8
	mid.initial_velocity_max = 2.0
	mid.scale_amount_min = 0.1
	mid.scale_amount_max = 0.35
	var mid_mesh = SphereMesh.new()
	mid_mesh.radius = 0.12
	mid_mesh.height = 0.28
	var mid_mat = StandardMaterial3D.new()
	mid_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mid_mat.albedo_color = Color(1.0, 0.45, 0.06, 0.88)
	mid_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mid_mesh.material = mid_mat
	mid.mesh = mid_mesh
	mid.position = Vector3(0, 0.28, 0)
	add_child(mid)
	flame_layers.append(mid)

	# --- LAYER 3: Outer flame — deep red-orange, large, turbulent ---
	var outer = CPUParticles3D.new()
	outer.name = "OuterFlame"
	outer.amount = 35
	outer.lifetime = 0.9
	outer.speed_scale = 0.9
	outer.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	outer.emission_sphere_radius = 0.28
	outer.direction = Vector3(0, 1, 0)
	outer.spread = 28.0
	outer.gravity = Vector3(0, 2.5, 0)
	outer.initial_velocity_min = 0.5
	outer.initial_velocity_max = 1.4
	outer.scale_amount_min = 0.2
	outer.scale_amount_max = 0.55
	var out_mesh = SphereMesh.new()
	out_mesh.radius = 0.18
	out_mesh.height = 0.38
	var out_mat = StandardMaterial3D.new()
	out_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	out_mat.albedo_color = Color(0.85, 0.18, 0.04, 0.72)
	out_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	out_mesh.material = out_mat
	outer.mesh = out_mesh
	outer.position = Vector3(0, 0.28, 0)
	add_child(outer)
	flame_layers.append(outer)

	# --- Embers — tiny bright sparks flying upward ---
	ember_particles = CPUParticles3D.new()
	ember_particles.name = "Embers"
	ember_particles.amount = 22
	ember_particles.lifetime = 1.8
	ember_particles.speed_scale = 0.9
	ember_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ember_particles.emission_sphere_radius = 0.15
	ember_particles.direction = Vector3(0, 1, 0)
	ember_particles.spread = 40.0
	ember_particles.gravity = Vector3(0.2, 1.8, 0.1)
	ember_particles.initial_velocity_min = 1.2
	ember_particles.initial_velocity_max = 3.0
	ember_particles.scale_amount_min = 0.03
	ember_particles.scale_amount_max = 0.09
	var emb_mesh = SphereMesh.new()
	emb_mesh.radius = 0.04
	emb_mesh.height = 0.08
	var emb_mat = StandardMaterial3D.new()
	emb_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	emb_mat.albedo_color = Color(1.0, 0.9, 0.3, 1.0)
	emb_mat.emission_enabled = true
	emb_mat.emission = Color(1.0, 0.7, 0.1)
	emb_mat.emission_energy_multiplier = 3.0
	emb_mesh.material = emb_mat
	ember_particles.mesh = emb_mesh
	ember_particles.position = Vector3(0, 0.28, 0)
	add_child(ember_particles)

	# --- Smoke — billowing dark plume rising from flames ---
	smoke_particles = CPUParticles3D.new()
	smoke_particles.name = "SmokeParticles"
	smoke_particles.amount = 30
	smoke_particles.lifetime = 2.5
	smoke_particles.speed_scale = 0.7
	smoke_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke_particles.emission_sphere_radius = 0.25
	smoke_particles.direction = Vector3(0, 1, 0)
	smoke_particles.spread = 22.0
	smoke_particles.gravity = Vector3(0.3, 1.2, 0.0)
	smoke_particles.initial_velocity_min = 0.4
	smoke_particles.initial_velocity_max = 1.0
	smoke_particles.scale_amount_min = 0.3
	smoke_particles.scale_amount_max = 1.0
	var smk_mesh = SphereMesh.new()
	smk_mesh.radius = 0.28
	smk_mesh.height = 0.55
	var smk_mat = StandardMaterial3D.new()
	smk_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	smk_mat.albedo_color = Color(0.15, 0.14, 0.13, 0.32)
	smk_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	smk_mesh.material = smk_mat
	smoke_particles.mesh = smk_mesh
	smoke_particles.position = Vector3(0, 0.7, 0)
	add_child(smoke_particles)

	# --- Primary OmniLight — orange-red, flickers ---
	if not get_node_or_null("FireLight"):
		fire_light = OmniLight3D.new()
		fire_light.name = "FireLight"
		fire_light.light_color = Color(1.0, 0.42, 0.08)
		fire_light.light_energy = 4.5
		fire_light.omni_range = 7.0
		fire_light.omni_attenuation = 1.5
		fire_light.shadow_enabled = true
		fire_light.position = Vector3(0, 0.5, 0)
		add_child(fire_light)

	# --- Secondary glow light — deep red base bloom ---
	if not get_node_or_null("GlowLight"):
		glow_light = OmniLight3D.new()
		glow_light.name = "GlowLight"
		glow_light.light_color = Color(1.0, 0.15, 0.02)
		glow_light.light_energy = 1.8
		glow_light.omni_range = 4.0
		glow_light.omni_attenuation = 2.0
		glow_light.shadow_enabled = false
		glow_light.position = Vector3(0, 0.15, 0)
		add_child(glow_light)

	# --- Burn Area3D (player walks into it → danger alert) ---
	if not get_node_or_null("BurnArea"):
		burn_area = Area3D.new()
		burn_area.name = "BurnArea"
		burn_area.add_to_group("fire_hazard_burn_areas")
		var col = CollisionShape3D.new()
		var shape = CylinderShape3D.new()
		shape.radius = 1.0
		shape.height = 1.8
		col.shape = shape
		col.position = Vector3(0, 0.9, 0)
		burn_area.add_child(col)
		add_child(burn_area)

func _process(delta: float) -> void:
	if is_burning:
		light_time += delta
		var ratio = fire_intensity / max_intensity

		# Multi-frequency flicker for natural fire rhythm
		var f1 = sin(light_time * 11.0) * 0.6
		var f2 = sin(light_time * 7.3 + 0.9) * 0.35
		var f3 = sin(light_time * 19.0) * 0.15
		var flicker = (f1 + f2 + f3)

		if fire_light:
			fire_light.light_energy = clamp((4.0 + flicker * 1.2) * ratio, 0.0, 8.0)
			fire_light.omni_range = clamp((6.5 + flicker * 0.5) * ratio, 1.0, 10.0)
			fire_light.light_color = Color(
				1.0,
				clamp(0.35 + abs(sin(light_time * 5.0)) * 0.15, 0.25, 0.55),
				0.04
			)
		if glow_light:
			glow_light.light_energy = clamp((1.5 + flicker * 0.4) * ratio, 0.0, 3.0)

		# Scale all particle layers with intensity
		for layer in flame_layers:
			if layer:
				var r = clamp(ratio, 0.1, 1.0)
				layer.amount = int(clamp(layer.amount * r, 4, 60))
				layer.speed_scale = clamp(1.0 + flicker * 0.15, 0.6, 1.8) * r

func ignite() -> void:
	is_burning = true
	fire_intensity = max_intensity
	for layer in flame_layers:
		if layer: layer.emitting = true
	if ember_particles: ember_particles.emitting = true
	if smoke_particles: smoke_particles.emitting = true
	if fire_light: fire_light.visible = true
	if glow_light: glow_light.visible = true
	if burn_area: burn_area.monitoring = true
	if class_label: class_label.visible = true
	emit_signal("fire_ignited", self)

func suppress(amount: float) -> void:
	if not is_burning:
		return
	fire_intensity = max(0.0, fire_intensity - amount)
	if fire_intensity <= 0.0:
		extinguish_completely()

func extinguish_completely() -> void:
	is_burning = false
	fire_intensity = 0.0
	for layer in flame_layers:
		if layer: layer.emitting = false
	if ember_particles: ember_particles.emitting = false
	if smoke_particles: smoke_particles.emitting = false
	if fire_light: fire_light.visible = false
	if glow_light: glow_light.visible = false
	if burn_area: burn_area.monitoring = false
	if class_label: class_label.visible = false
	emit_signal("fire_extinguished", self)

func interact_trigger() -> void:
	if not is_burning:
		ignite()

# ---------------------------------------------------- fire class + wrong-agent effects

func _build_class_label_and_fx() -> void:
	class_label = Label3D.new()
	class_label.text = CLASS_TEXT.get(fire_class, "")
	class_label.font_size = 40
	class_label.pixel_size = 0.004
	class_label.outline_size = 8
	class_label.modulate = CLASS_COLOR.get(fire_class, Color(1, 1, 1))
	class_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	class_label.position = Vector3(0, 1.5, 0)
	class_label.visible = false
	add_child(class_label)

	# Electric spark burst (water/foam on an electrical fire)
	spark_particles = CPUParticles3D.new()
	spark_particles.one_shot = true
	spark_particles.emitting = false
	spark_particles.amount = 50
	spark_particles.lifetime = 0.5
	spark_particles.explosiveness = 1.0
	spark_particles.direction = Vector3(0, 1, 0)
	spark_particles.spread = 80.0
	spark_particles.initial_velocity_min = 2.0
	spark_particles.initial_velocity_max = 5.0
	spark_particles.gravity = Vector3(0, -6, 0)
	var spark_mesh = SphereMesh.new()
	spark_mesh.radius = 0.025
	spark_mesh.height = 0.05
	var spark_mat = StandardMaterial3D.new()
	spark_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color(0.7, 0.9, 1.0)
	spark_mesh.material = spark_mat
	spark_particles.mesh = spark_mesh
	spark_particles.position = Vector3(0, 0.5, 0)
	add_child(spark_particles)

	# Grease fireball (water/foam on a grease fire)
	flare_particles = CPUParticles3D.new()
	flare_particles.one_shot = true
	flare_particles.emitting = false
	flare_particles.amount = 80
	flare_particles.lifetime = 0.8
	flare_particles.explosiveness = 0.9
	flare_particles.direction = Vector3(0, 1, 0)
	flare_particles.spread = 65.0
	flare_particles.initial_velocity_min = 3.0
	flare_particles.initial_velocity_max = 6.0
	flare_particles.gravity = Vector3(0, 2.0, 0)
	flare_particles.scale_amount_min = 0.5
	flare_particles.scale_amount_max = 1.2
	var flare_mesh = SphereMesh.new()
	flare_mesh.radius = 0.15
	flare_mesh.height = 0.3
	var flare_mat = StandardMaterial3D.new()
	flare_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	flare_mat.albedo_color = Color(1.0, 0.5, 0.1, 0.85)
	flare_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	flare_mesh.material = flare_mat
	flare_particles.mesh = flare_mesh
	flare_particles.position = Vector3(0, 0.4, 0)
	add_child(flare_particles)

## Called when the wrong extinguishing agent is sprayed on this fire.
func wrong_agent_reaction() -> void:
	match fire_class:
		"C":
			spark_particles.restart()
			spark_particles.emitting = true
		"B", "F":
			flare_particles.restart()
			flare_particles.emitting = true
			fire_intensity = min(max_intensity, fire_intensity + 35.0)
