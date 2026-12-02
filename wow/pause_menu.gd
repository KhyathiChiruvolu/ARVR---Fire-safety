class_name PauseMenu
extends CanvasLayer

# Esc: pauses the scenario and opens Resume / Restart / sliders / Quit to menu.

var _panel: PanelContainer
var _sens_label: Label
var _vol_label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS            # keep working while the tree is paused
	layer = 20
	visible = false
	_build()

func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	return sb

func _build() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.07, 0.08, 0.98), Color(0.8, 0.8, 0.8)))
	center.add_child(_panel)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(380, 0)
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)

	box.add_child(_button("RESUME GAME", resume))
	box.add_child(_button("RESTART SCENARIO", _on_restart))

	_sens_label = Label.new()
	box.add_child(_sens_label)
	box.add_child(_slider(0.0005, 0.006, GameSettings.mouse_sensitivity, _on_sensitivity))
	_vol_label = Label.new()
	box.add_child(_vol_label)
	box.add_child(_slider(0.0, 1.0, GameSettings.volume, _on_volume))
	_refresh_labels()

	box.add_child(_button("QUIT TO MAIN MENU", _on_quit))

func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(callback)
	return b

func _slider(lo: float, hi: float, value: float, callback: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = value
	s.value_changed.connect(callback)
	return s

func _refresh_labels() -> void:
	_sens_label.text = "Mouse sensitivity: %d%%" % int(GameSettings.mouse_sensitivity / 0.002 * 100.0)
	_vol_label.text = "Volume: %d%%" % int(GameSettings.volume * 100.0)

func _on_sensitivity(v: float) -> void:
	GameSettings.mouse_sensitivity = v
	_refresh_labels()

func _on_volume(v: float) -> void:
	GameSettings.volume = v
	GameSettings.apply_volume()
	_refresh_labels()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			resume()
		else:
			pause()
		get_viewport().set_input_as_handled()

func pause() -> void:
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func resume() -> void:
	visible = false
	get_tree().paused = false
	SaveSystem.save_settings()
	# Keep the cursor if a full-screen panel (report, dial pad, help) is what the player is using
	var hud = get_node_or_null("/root/Main/HUD")
	var ui_open: bool = hud != null and (hud.is_menu_open() or hud._report_open())
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if ui_open else Input.MOUSE_MODE_CAPTURED)

func _on_restart() -> void:
	var main := get_tree().current_scene
	resume()
	if main and main.has_method("restart_scenario"):
		main.restart_scenario()

func _on_quit() -> void:
	SaveSystem.save_settings()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")
