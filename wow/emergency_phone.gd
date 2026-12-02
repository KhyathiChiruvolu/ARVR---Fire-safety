extends Node3D
class_name EmergencyPhone

signal phone_used
signal number_dialed(number: String)      # VR keypad; main.gd decides what the number does

var is_interactable: bool = true
# false when the phone sits on an existing model (e.g. the reception desk phone)
var build_visuals: bool = true
var wall_bracket: bool = true   # false for a phone standing on a table
var has_been_called: bool = false
var ambulance_called: bool = false      # 108 dialled (main.gd sets it)

var phone_body: MeshInstance3D
var handset: MeshInstance3D
var dial_mesh: MeshInstance3D
var screen_mesh: MeshInstance3D
var indicator_light: OmniLight3D
var blink_time: float = 0.0

# VR keypad: a floating 3D dial pad woken by touching / pointing at the phone
const KEYPAD_LAYOUT: Array = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "X"]
const KEYPAD_IDLE_HIDE: float = 25.0
var keypad: Node3D
var keypad_display: Label3D
var keypad_buttons: Array = []
var dialed: String = ""
var _keypad_idle: float = 0.0
var _result_timer: float = -1.0

func _ready() -> void:
	add_to_group("interactables")
	_build_phone()
	if XRMode.active:
		_build_vr_keypad()

func _build_phone() -> void:
	if not build_visuals:
		_build_hit_area(Vector3(0.45, 0.3, 0.45), Vector3.ZERO)
		return

	# --- Phone base body ---
	var body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.12, 0.12, 0.15)
	body_mat.roughness = 0.3
	body_mat.metallic = 0.6

	phone_body = MeshInstance3D.new()
	phone_body.name = "PhoneBody"
	var body_box = BoxMesh.new()
	body_box.size = Vector3(0.22, 0.06, 0.26)
	phone_body.mesh = body_box
	phone_body.set_surface_override_material(0, body_mat)
	add_child(phone_body)

	# --- Handset on top ---
	var handset_mat = StandardMaterial3D.new()
	handset_mat.albedo_color = Color(0.08, 0.08, 0.10)
	handset_mat.roughness = 0.5

	handset = MeshInstance3D.new()
	handset.name = "Handset"
	var h_box = BoxMesh.new()
	h_box.size = Vector3(0.07, 0.05, 0.20)
	handset.mesh = h_box
	handset.position = Vector3(-0.04, 0.055, 0.0)
	handset.set_surface_override_material(0, handset_mat)
	add_child(handset)

	# --- Dial/number pad face ---
	var dial_mat = StandardMaterial3D.new()
	dial_mat.albedo_color = Color(0.18, 0.18, 0.22)
	dial_mat.roughness = 0.2

	dial_mesh = MeshInstance3D.new()
	dial_mesh.name = "DialPad"
	var d_box = BoxMesh.new()
	d_box.size = Vector3(0.10, 0.008, 0.12)
	dial_mesh.mesh = d_box
	dial_mesh.position = Vector3(0.04, 0.034, 0.02)
	dial_mesh.set_surface_override_material(0, dial_mat)
	add_child(dial_mesh)

	# --- Glowing red emergency indicator light ---
	var indicator_mat = StandardMaterial3D.new()
	indicator_mat.albedo_color = Color(1.0, 0.08, 0.08)
	indicator_mat.emission_enabled = true
	indicator_mat.emission = Color(1.0, 0.1, 0.1)
	indicator_mat.emission_energy_multiplier = 3.0
	indicator_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED

	var indicator_vis = MeshInstance3D.new()
	indicator_vis.name = "IndicatorDot"
	var i_mesh = SphereMesh.new()
	i_mesh.radius = 0.015
	i_mesh.height = 0.03
	indicator_vis.mesh = i_mesh
	indicator_vis.set_surface_override_material(0, indicator_mat)
	indicator_vis.position = Vector3(0.08, 0.04, -0.10)
	add_child(indicator_vis)

	# --- Label "CALL 101" screen ---
	var screen_mat = StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.05, 0.5, 0.05)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.1, 0.9, 0.1)
	screen_mat.emission_energy_multiplier = 1.2

	screen_mesh = MeshInstance3D.new()
	screen_mesh.name = "Screen"
	var s_box = BoxMesh.new()
	s_box.size = Vector3(0.12, 0.006, 0.05)
	screen_mesh.mesh = s_box
	screen_mesh.position = Vector3(0.04, 0.034, -0.06)
	screen_mesh.set_surface_override_material(0, screen_mat)
	add_child(screen_mesh)

	# --- Wall bracket ---
	if wall_bracket:
		var bracket_mat = StandardMaterial3D.new()
		bracket_mat.albedo_color = Color(0.6, 0.6, 0.65)
		bracket_mat.metallic = 0.9
		bracket_mat.roughness = 0.15

		var bracket = MeshInstance3D.new()
		bracket.name = "WallBracket"
		var b_box = BoxMesh.new()
		b_box.size = Vector3(0.28, 0.3, 0.06)
		bracket.mesh = b_box
		bracket.position = Vector3(0, 0.08, -0.16)
		bracket.set_surface_override_material(0, bracket_mat)
		add_child(bracket)

	# --- Ambient glow from indicator light ---
	indicator_light = OmniLight3D.new()
	indicator_light.name = "IndicatorLight"
	indicator_light.light_color = Color(1.0, 0.1, 0.1)
	indicator_light.light_energy = 0.8
	indicator_light.omni_range = 1.2
	indicator_light.position = Vector3(0.08, 0.1, -0.10)
	add_child(indicator_light)

	# --- Collision for player interaction ---
	_build_hit_area(Vector3(0.4, 0.4, 0.5), Vector3(0, 0.1, 0))

func _build_hit_area(size: Vector3, offset: Vector3) -> void:
	var hit_area = Area3D.new()
	hit_area.name = "HitArea"
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = offset
	hit_area.add_child(col)
	add_child(hit_area)

func _process(delta: float) -> void:
	# Blink indicator light if fire is active
	blink_time += delta * 3.5
	if indicator_light:
		indicator_light.light_energy = 0.5 + 0.6 * abs(sin(blink_time))

	if keypad and keypad.visible:
		if _result_timer >= 0.0:
			_result_timer -= delta
			if _result_timer < 0.0:
				dialed = ""
				if has_been_called:
					hide_keypad()
				else:
					_refresh_display()
		else:
			_keypad_idle += delta
			if _keypad_idle > KEYPAD_IDLE_HIDE:
				hide_keypad()

# ------------------------------------------------------------------ VR keypad

func _build_vr_keypad() -> void:
	# Invisible touch / laser target around the whole phone that wakes the keypad
	var wake := XRButton3D.new()
	wake.name = "WakeButton"
	wake.visible_body = false
	wake.button_size = Vector3(0.3, 0.25, 0.3)
	wake.position = Vector3(0, 0.1, 0)
	wake.pressed.connect(show_keypad)
	add_child(wake)

	keypad = Node3D.new()
	keypad.name = "VRKeypad"
	keypad.top_level = true        # orientation is set toward the player, not by the phone's rotation
	keypad.visible = false
	add_child(keypad)

	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.26, 0.5, 0.01)
	panel.mesh = panel_mesh
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.05, 0.05, 0.07)
	panel_mat.roughness = 0.5
	panel.material_override = panel_mat
	panel.position = Vector3(0, 0.05, -0.008)
	keypad.add_child(panel)

	var title := Label3D.new()
	title.text = "101 FIRE   108 MEDICAL"
	title.font_size = 34
	title.pixel_size = 0.0007
	title.modulate = Color(1.0, 0.85, 0.2)
	title.position = Vector3(0, 0.265, 0.0)
	keypad.add_child(title)

	keypad_display = Label3D.new()
	keypad_display.font_size = 56
	keypad_display.pixel_size = 0.0008
	keypad_display.modulate = Color(0.3, 1.0, 0.4)
	keypad_display.position = Vector3(0, 0.195, 0.0)
	keypad.add_child(keypad_display)

	for i in range(KEYPAD_LAYOUT.size()):
		var key: String = KEYPAD_LAYOUT[i]
		var button := XRButton3D.new()
		button.label_text = "✕" if key == "X" else key
		button.button_size = Vector3(0.06, 0.06, 0.02)
		if key == "C" or key == "X":
			button.base_color = Color(0.45, 0.1, 0.1)
			button.hover_color = Color(0.7, 0.2, 0.2)
		button.position = Vector3((i % 3 - 1) * 0.078, 0.09 - (i / 3) * 0.078, 0.012)
		button.pressed.connect(_on_key.bind(key))
		keypad.add_child(button)
		keypad_buttons.append(button)
	_set_keypad_active(false)

func _set_keypad_active(on: bool) -> void:
	keypad.visible = on
	for b in keypad_buttons:
		b.set_deferred("monitorable", on)

func show_keypad() -> void:
	if keypad == null or keypad.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Hover above the phone, turned toward the player (yaw only, so it stays upright)
	var pos := global_position + Vector3(0, 0.32, 0)
	var to_cam := cam.global_position - pos
	to_cam.y = 0.0
	if to_cam.length() < 0.01:
		to_cam = Vector3.BACK
	to_cam = to_cam.normalized()
	keypad.global_transform = Transform3D(Basis.looking_at(-to_cam, Vector3.UP), pos + to_cam * 0.12)
	dialed = ""
	_result_timer = -1.0
	_keypad_idle = 0.0
	_refresh_display()
	_set_keypad_active(true)

func hide_keypad() -> void:
	if keypad:
		_set_keypad_active(false)

func _refresh_display() -> void:
	if not keypad_display:
		return
	if has_been_called and ambulance_called:
		keypad_display.text = "SERVICES\nNOTIFIED"
		keypad_display.font_size = 36
	else:
		keypad_display.font_size = 56
		keypad_display.text = dialed if dialed != "" else "_ _ _"

func _on_key(key: String) -> void:
	_keypad_idle = 0.0
	if _result_timer >= 0.0:
		return
	if key == "X":
		hide_keypad()
		return
	if has_been_called and ambulance_called:
		return
	if key == "C":
		dialed = ""
	elif dialed.length() < 3:
		dialed += key
	_refresh_display()
	if dialed.length() == 3:
		var number := dialed
		number_dialed.emit(number)        # main only reacts to 101
		keypad_display.font_size = 34
		keypad_display.text = "CALLING...\nHELP IS COMING" if (has_been_called or ambulance_called) else "NOT AN\nEMERGENCY NO."
		_result_timer = 1.6

func call_emergency() -> void:
	if has_been_called:
		return
	has_been_called = true
	emit_signal("phone_used")
