extends Control

# Start menu: choose the location to train in.

# Monochrome palette (white / black / grey)
const BLACK := Color(0.04, 0.04, 0.04)
const DARK_GREY := Color(0.12, 0.12, 0.12)
const MID_GREY := Color(0.3, 0.3, 0.3)
const LIGHT_GREY := Color(0.72, 0.72, 0.72)
const WHITE := Color(1, 1, 1)

var _difficulty_buttons: Array = []
var _difficulty_note: Label

func _ready() -> void:
	# Three ways to run this scene:
	#  - inside a SubViewport: it is the flat 2D menu drawn on the VR panel (see _build_vr_menu)
	#  - in VR: build a small 3D room with the player rig and the menu panel 2 m in front of them
	#  - on the desktop: the plain full-screen menu
	if get_viewport() is SubViewport:
		_build_ui()
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if XRMode.active:
		_build_vr_menu()
	else:
		_build_ui()

## VR start menu: the same 2D menu (this very scene) rendered onto a panel that the controller's
## laser pointer can click. A dark floor gives the player something to stand on.
func _build_vr_menu() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var floor_col := CollisionShape3D.new()
	var floor_shape := CylinderShape3D.new()
	floor_shape.radius = 4.0
	floor_shape.height = 0.1
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0, -0.05, 0)
	floor_body.add_child(floor_col)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 4.0
	disc.bottom_radius = 4.0
	disc.height = 0.1
	floor_mesh.mesh = disc
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.12, 0.12, 0.14)
	floor_mesh.material_override = floor_mat
	floor_mesh.position = Vector3(0, -0.05, 0)
	floor_body.add_child(floor_mesh)
	add_child(floor_body)

	var rig := (load("res://xr_origin.tscn") as PackedScene).instantiate()
	add_child(rig)                       # origin at (0,0,0), facing -Z

	var panel := VRPanel.create(load("res://menu.tscn") as PackedScene, Vector2(960, 760), Vector2(2.0, 1.58))
	panel.name = "MenuPanel"
	add_child(panel)
	panel.position = Vector3(0, 1.6, -2.0)

func _style(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	return sb

func _style_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _style(DARK_GREY, MID_GREY, 2))
	btn.add_theme_stylebox_override("hover", _style(MID_GREY, WHITE, 2))
	btn.add_theme_stylebox_override("pressed", _style(WHITE, WHITE, 2))
	btn.add_theme_stylebox_override("focus", _style(DARK_GREY, LIGHT_GREY, 2))
	btn.add_theme_color_override("font_color", WHITE)
	btn.add_theme_color_override("font_hover_color", WHITE)
	btn.add_theme_color_override("font_focus_color", WHITE)
	btn.add_theme_color_override("font_pressed_color", BLACK)

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BLACK
	add_child(bg)

	# Soft grey gradient rising from the bottom edge
	var grad = Gradient.new()
	grad.set_color(0, Color(0.5, 0.5, 0.5, 0.0))
	grad.set_color(1, Color(0.5, 0.5, 0.5, 0.25))
	var gtex = GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	var tex_rect = TextureRect.new()
	tex_rect.texture = gtex
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.anchor_top = 0.55
	tex_rect.anchor_right = 1.0
	tex_rect.anchor_bottom = 1.0
	add_child(tex_rect)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	var title = Label.new()
	title.text = "FIRE EMERGENCY TRAINING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", WHITE)
	vbox.add_child(title)

	var rule = ColorRect.new()   # thin divider under the title
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = MID_GREY
	vbox.add_child(rule)

	vbox.add_child(_section_label("SELECT SCENARIO"))
	for loc in SaveSystem.LEVELS:
		vbox.add_child(_make_option(loc))

	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(spacer)

	var exit_btn = Button.new()
	exit_btn.custom_minimum_size = Vector2(520, 60)
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	exit_btn.focus_mode = Control.FOCUS_ALL
	exit_btn.text = "Exit Simulation"
	exit_btn.add_theme_font_size_override("font_size", 22)
	_style_button(exit_btn)
	exit_btn.pressed.connect(_quit_game)
	vbox.add_child(exit_btn)

	GameSettings.difficulty = GameSettings.Difficulty.NORMAL

func _section_label(text: String) -> Label:
	var l = Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", MID_GREY.lightened(0.35))
	return l

func _select_difficulty(index: int) -> void:
	GameSettings.difficulty = index
	for i in range(_difficulty_buttons.size()):
		_difficulty_buttons[i].button_pressed = (i == index)
	_difficulty_note.text = "%s\n%s" % [GameSettings.DESCRIPTIONS[index], GameSettings.PURPOSES[index]]

func _make_option(loc: Dictionary) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(520, 60)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_ALL
	btn.text = loc.title
	btn.add_theme_font_size_override("font_size", 22)
	_style_button(btn)
	if not SaveSystem.is_unlocked(loc.id):
		btn.text += "   (locked: finish the previous level)"
		btn.disabled = true
	else:
		btn.pressed.connect(_start_location.bind(loc.scene))
	return btn

func _start_location(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)

func _quit_game() -> void:
	get_tree().quit()

