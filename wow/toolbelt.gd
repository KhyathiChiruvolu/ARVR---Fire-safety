class_name Toolbelt
extends Node

# The player's tool slots (keys 1-4 / mouse wheel) plus the headlamp (T).
#   1  Extinguisher   whatever the player has picked up (E); Left Click sprays
#   2  Crowbar         Left Click on a jammed door pries it open
#   3  Fire blanket    Left Click on a small fire smothers it (limited supply)

signal slot_changed(slot: int)

const SLOT_NAMES: Array = ["", "EXTINGUISHER", "", "CROWBAR", "FIRE BLANKET"]
const TOOL_SLOTS: Array = [1, 3, 4]      # the thermal camera (slot 2) has been removed
const TOOL_REACH: float = 2.6
const BLANKET_STRENGTH: float = 70.0
const HEAT_RANGE: float = 18.0

const THERMAL_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
vec3 iron(float t) {
	float r = smoothstep(0.2, 0.55, t);
	float g = smoothstep(0.5, 0.85, t);
	float b = smoothstep(0.05, 0.3, t) * (1.0 - smoothstep(0.35, 0.65, t)) + smoothstep(0.88, 1.0, t);
	return clamp(vec3(r, g, b), 0.0, 1.0);
}
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(iron(pow(l, 1.5) * 0.7), 1.0);
}
"""

var player: PlayerController
var slot: int = 1
var tic_on: bool = false
var blankets_left: int = 3
var flashlight: SpotLight3D

var _models: Dictionary = {}          # slot -> Node3D (held models for slots 2-4)
var _thermal_layer: CanvasLayer
var _markers: Dictionary = {}         # instance id -> MeshInstance3D
var _last_ext: FireExtinguisher = null

func setup(p: PlayerController) -> void:
	player = p
	_build_models()
	_build_thermal_overlay()
	flashlight = SpotLight3D.new()
	flashlight.name = "Headlamp"
	flashlight.visible = false
	flashlight.spot_range = 16.0
	flashlight.spot_angle = 38.0
	flashlight.light_energy = 3.0
	flashlight.shadow_enabled = false
	player.camera.add_child(flashlight)
	select(1)

func _mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)

func _build_models() -> void:
	# Thermal camera: a chunky handheld with a glowing screen
	var tic := Node3D.new()
	var body := BoxMesh.new()
	body.size = Vector3(0.14, 0.2, 0.06)
	_part(tic, body, Vector3.ZERO, _mat(Color(0.9, 0.7, 0.1)))
	var screen := BoxMesh.new()
	screen.size = Vector3(0.11, 0.12, 0.01)
	_part(tic, screen, Vector3(0, 0.02, 0.035), _mat(Color(1.0, 0.45, 0.1), 1.2))
	# Crowbar: a long bar with a hooked end
	var bar := Node3D.new()
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.012
	shaft.bottom_radius = 0.012
	shaft.height = 0.55
	_part(bar, shaft, Vector3.ZERO, _mat(Color(0.25, 0.25, 0.28)))
	var hook := CylinderMesh.new()
	hook.top_radius = 0.012
	hook.bottom_radius = 0.012
	hook.height = 0.12
	_part(bar, hook, Vector3(0.0, 0.29, -0.04), _mat(Color(0.25, 0.25, 0.28)), Vector3(50, 0, 0))
	# Fire blanket: a folded red pouch
	var blanket := Node3D.new()
	var pouch := BoxMesh.new()
	pouch.size = Vector3(0.22, 0.28, 0.06)
	_part(blanket, pouch, Vector3.ZERO, _mat(Color(0.75, 0.08, 0.08)))
	var label := BoxMesh.new()
	label.size = Vector3(0.14, 0.05, 0.005)
	_part(blanket, label, Vector3(0, 0.04, 0.032), _mat(Color(1, 1, 1)))
	for pair in [[2, tic], [3, bar], [4, blanket]]:
		var model: Node3D = pair[1]
		model.visible = false
		model.position = Vector3(0.05, -0.05, 0.0)      # held_slot already carries the hand offset
		model.rotation_degrees = Vector3(-15, 200, 0) if pair[0] != 3 else Vector3(-70, 180, 0)
		player.held_slot.add_child(model)
		_models[pair[0]] = model

func _build_thermal_overlay() -> void:
	_thermal_layer = CanvasLayer.new()
	_thermal_layer.layer = 0                       # under the HUD so the HUD stays readable
	_thermal_layer.visible = false
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = THERMAL_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	rect.material = sm
	_thermal_layer.add_child(rect)
	add_child(_thermal_layer)

# ------------------------------------------------------------------ selection

func select(n: int) -> void:
	if n == 2 and slot == 2:
		tic_on = not tic_on                        # pressing 2 again toggles the camera
	else:
		slot = n
		tic_on = (n == 2)
	for k in _models:
		_models[k].visible = (k == slot)
	_apply_thermal()
	slot_changed.emit(slot)
	_refresh_hud()

func _refresh_hud() -> void:
	var hud = player.get_node_or_null("/root/Main/HUD")
	if hud and hud.has_method("set_active_tool"):
		hud.set_active_tool(slot, tic_on, blankets_left)

func _apply_thermal() -> void:
	_thermal_layer.visible = tic_on
	var smoke = player.get_node_or_null("/root/Main/SmokeSystem")
	if smoke:
		smoke.thermal_clear = tic_on               # the camera sees straight through the smoke layer
	if not tic_on:
		for m in _markers.values():
			m.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if player == null or Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED or player._is_dialing():
		return
	for i in range(1, 4):
		if event.is_action_pressed("inventory_%d" % i):
			select(TOOL_SLOTS[i - 1])                # keys 1-3: extinguisher, crowbar, blanket
			return
	if event.is_action_pressed("flashlight"):
		flashlight.visible = not flashlight.visible
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				select(TOOL_SLOTS[wrapi(TOOL_SLOTS.find(slot) - 1, 0, TOOL_SLOTS.size())])
			MOUSE_BUTTON_WHEEL_DOWN:
				select(TOOL_SLOTS[wrapi(TOOL_SLOTS.find(slot) + 1, 0, TOOL_SLOTS.size())])
			MOUSE_BUTTON_LEFT:
				_primary_click()

# ------------------------------------------------------------------ tools

func _looked_at() -> Node:
	if player.interaction_ray.is_colliding():
		return player._find_interactable(player.interaction_ray.get_collider())
	return null

func _in_reach(node: Node) -> bool:
	return node is Node3D and (node as Node3D).global_position.distance_to(player.camera.global_position) <= TOOL_REACH + 1.0

func _primary_click() -> void:
	var target: Node = _looked_at()
	match slot:
		2:
			tic_on = not tic_on
			_apply_thermal()
			_refresh_hud()
		3:
			if target is MainDoor and _in_reach(target) and target.pry():
				_alert("Door forced open with the crowbar.")
		4:
			if target is FireHazard and target.is_burning and _in_reach(target) and blankets_left > 0:
				blankets_left -= 1
				target.suppress(100.0 if target.fire_class == "F" else BLANKET_STRENGTH)   # a blanket smothers a grease fire outright
				_alert("Blanket thrown over the fire (%d left)." % blankets_left)
				_refresh_hud()

func _alert(text: String) -> void:
	var hud = player.get_node_or_null("/root/Main/HUD")
	if hud:
		hud.show_alert(text, false, 2.5)

## Contextual prompt for the active tool ("" = let the player's default prompt show).
func prompt() -> String:
	var target: Node = _looked_at()
	match slot:
		2:
			return "[Left Click / 2] Thermal camera %s" % ("OFF" if tic_on else "ON")
		3:
			if target is MainDoor and target.jammed and _in_reach(target):
				return "[Left Click] Pry the jammed door open"
			return "Crowbar: aim at a jammed door"
		4:
			if target is FireHazard and target.is_burning and _in_reach(target):
				return "[Left Click] Smother the fire with the blanket (%d left)" % blankets_left
			return "Fire blanket (%d left): get close to a small fire" % blankets_left
	return ""

func reset() -> void:
	blankets_left = 3
	tic_on = false
	select(1)

# ------------------------------------------------------------------ per-frame

func _process(_delta: float) -> void:
	if player == null:
		return
	var ext := player.held_extinguisher
	if ext != _last_ext:
		if ext:
			select(1)                               # picking one up puts it in the hand
		elif is_instance_valid(_last_ext):
			_last_ext.visible = true
		_last_ext = ext
	if ext:
		ext.visible = (slot == 1)
		if slot != 1:
			ext.stop_spray()
	if tic_on:
		_update_heat_markers()

func _marker(id: int, radius: float, color: Color) -> MeshInstance3D:
	if not _markers.has(id) or not is_instance_valid(_markers[id]):
		var mi := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mi.mesh = mesh
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.no_depth_test = true                     # heat shows through walls
		m.render_priority = 5
		mi.material_override = m
		mi.top_level = true
		add_child(mi)
		_markers[id] = mi
	return _markers[id]

func _update_heat_markers() -> void:
	var cam_pos := player.camera.global_position
	var seen: Dictionary = {}
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning and h.global_position.distance_to(cam_pos) < HEAT_RANGE:
			var mi: MeshInstance3D = _marker(h.get_instance_id(), 0.45, Color(1, 1, 1))
			mi.global_position = h.global_position + Vector3(0, 0.3, 0)
			seen[mi] = true
	for e in get_tree().get_nodes_in_group("employees"):
		if e is Employee and e.state != Employee.State.SAFE and e.global_position.distance_to(cam_pos) < HEAT_RANGE:
			var mi: MeshInstance3D = _marker(e.get_instance_id(), 0.32, Color(0.62, 0.62, 0.62))
			var crouched: bool = e.state == Employee.State.DOWN or e.state == Employee.State.HIDING
			mi.scale = Vector3(1, 1.8 if not crouched else 0.9, 1)
			mi.global_position = e.global_position + Vector3(0, 0.9 if not crouched else 0.35, 0)
			seen[mi] = true
	for m in _markers.values():
		if is_instance_valid(m):
			m.visible = seen.has(m)
