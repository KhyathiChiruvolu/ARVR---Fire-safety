extends CanvasLayer
class_name HUD

signal restart_requested
signal number_dialed(number: String)
signal menu_requested
signal next_level_requested

@onready var score_label: Label = $TopRightContainer/VBoxContainer/ScoreLabel
@onready var timer_label: Label = $TopRightContainer/VBoxContainer/TimerLabel
@onready var foam_bar: ProgressBar = $TopRightContainer/VBoxContainer/FoamContainer/FoamBar

@onready var alert_panel: PanelContainer = $TopCenterContainer/AlertPanel
@onready var alert_label: Label = $TopCenterContainer/AlertPanel/AlertLabel
@onready var burn_overlay: ColorRect = $BurnOverlay

@onready var prompt_label: Label = $CenterContainer/VBoxContainer/PromptLabel
@onready var victory_modal: PanelContainer = $VictoryModal
@onready var victory_stats_label: Label = $VictoryModal/VBoxContainer/StatsLabel
@onready var restart_button: Button = $VictoryModal/VBoxContainer/RestartButton

var alert_timer: float = 0.0
var alert_duration: float = 3.0
var is_danger_alert: bool = false
var burn_pulse_time: float = 0.0

# Dial pad (built in code)
const MAX_DIAL_DIGITS: int = 12
var dial_root: Control
var dial_display: Label
var dialed_number: String = ""

# Fire truck map (built in code)
var truck_panel: PanelContainer
var truck_map: TruckMapView
var truck_status: Label

# P.A.S.S. panel, smoke / oxygen UI, screen flash and after-action report (built in code)
const PASS_ON := Color(0.35, 1.0, 0.45)
const PASS_OFF := Color(0.55, 0.55, 0.55)
var pass_panel: PanelContainer
var pass_type_label: Label
var pass_labels: Array = []
var smoke_overlay: ColorRect
var oxygen_panel: PanelContainer
var oxygen_bar: ProgressBar
var stamina_bar: ProgressBar
var aar_next: Button
var medical_label: Label
var truck_title: Label
var ambulance_status: Label
var reticle: ColorRect
var toolbar: HBoxContainer
var flash_rect: ColorRect
var aar_panel: PanelContainer
var aar_left: Label
var aar_timeline: Label
var aar_map: AarMapView
var instr_panel: PanelContainer
var alarm_hint: Label
var people_label: Label

func _ready() -> void:
	victory_modal.visible = false
	burn_overlay.visible = false
	alert_panel.visible = false
	prompt_label.text = ""
	restart_button.pressed.connect(_on_restart_pressed)
	_build_dial_pad()
	_build_truck_map()
	_build_pass_panel()
	_build_smoke_ui()
	_build_stamina_and_crosshair()
	_build_report_panel()
	_build_instructions()
	_build_alarm_hint()
	_build_people_label()
	_build_medical_label()
	_build_level_panel()

	# Main menu access: victory-screen button plus an F1 hint
	var menu_btn = Button.new()
	menu_btn.text = "MAIN MENU"
	menu_btn.custom_minimum_size = Vector2(180, 40)
	menu_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu_btn.pressed.connect(func(): emit_signal("menu_requested"))
	restart_button.get_parent().add_child(menu_btn)
	var hint = Label.new()
	hint.text = "F1 — Main Menu"
	if XRMode.active:      # drawn on the floating VR panel: controller hints instead of keys
		hint.text = "Left Menu button — Main Menu   |   B / Y — hide this panel"
	hint.modulate = Color(1, 1, 1, 0.55)
	hint.add_theme_font_size_override("font_size", 12)
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)

func _process(delta: float) -> void:
	# Burn overlay pulsation
	if burn_overlay.visible:
		burn_pulse_time += delta * 10.0
		var alpha = 0.25 + 0.15 * sin(burn_pulse_time)
		burn_overlay.color = Color(1.0, 0.0, 0.0, alpha)

	# Alert timeout
	if alert_panel.visible and not is_danger_alert:
		alert_timer -= delta
		if alert_timer <= 0.0:
			alert_panel.visible = false

func update_hud(score: int, elapsed_time: float, foam_level: float) -> void:
	score_label.text = "SCORE: %d" % score
	
	var mins = int(elapsed_time) / 60
	var secs = fmod(elapsed_time, 60.0)
	timer_label.text = "TIME: %02d:%04.1f" % [mins, secs]
	
	foam_bar.value = foam_level

func set_interaction_prompt(msg: String) -> void:
	prompt_label.text = msg

func show_alert(msg: String, is_danger: bool = false, duration: float = 3.0) -> void:
	alert_label.text = msg
	alert_panel.visible = true
	is_danger_alert = is_danger
	alert_timer = duration
	
	var sb = StyleBoxFlat.new()
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	
	if is_danger:
		sb.bg_color = Color(0.85, 0.1, 0.1, 0.95)
		sb.border_color = Color(1.0, 0.8, 0.2)
		sb.border_width_left = 3
		sb.border_width_top = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 3
	else:
		sb.bg_color = Color(0.12, 0.15, 0.22, 0.9)
		sb.border_color = Color(0.2, 0.6, 1.0)
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 2
		
	alert_panel.add_theme_stylebox_override("panel", sb)

func set_burn_danger_state(in_danger: bool) -> void:
	burn_overlay.visible = in_danger
	if in_danger:
		show_alert("⚠️ DANGER! YOU ARE TOUCHING FIRE! STEP BACK!", true)
	else:
		if is_danger_alert:
			alert_panel.visible = false
			is_danger_alert = false

func show_victory_screen(score: int, elapsed_time: float, efficiency: float, burn_contacts: int, grade: String) -> void:
	victory_modal.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	var mins = int(elapsed_time) / 60
	var secs = fmod(elapsed_time, 60.0)
	var time_str = "%02d:%04.1f" % [mins, secs]
	
	var text = "FIRES EXTINGUISHED SUCCESSFULLY!\n\n"
	text += "Final Score: %d PTS\n" % score
	text += "Performance Grade: [ %s ]\n\n" % grade
	text += "Completion Time: %s\n" % time_str
	text += "Foam Spray Efficiency: %d%%\n" % int(efficiency)
	text += "Fire Danger Contacts: %d\n" % burn_contacts
	
	victory_stats_label.text = text

func _on_restart_pressed() -> void:
	victory_modal.visible = false
	if aar_panel:
		aar_panel.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	emit_signal("restart_requested")

func show_emergency_call_dialog() -> void:
	# Show a prominent 101 call dialog
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.12, 0.35, 0.97)
	sb.border_color = Color(0.3, 0.6, 1.0)
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	alert_panel.add_theme_stylebox_override("panel", sb)
	alert_label.text = "📞 CALLING 101 — FIRE EMERGENCY SERVICES\n\"Fire at this location! Requesting immediate assistance!\"\n🚒 Fire truck dispatched — watch the map for its arrival."
	alert_label.add_theme_font_size_override("font_size", 16)
	alert_panel.visible = true
	is_danger_alert = false
	alert_timer = 7.0


# ---------------------------------------------------------------- dial pad

func _build_dial_pad() -> void:
	dial_root = CenterContainer.new()
	dial_root.name = "DialPad"
	dial_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	dial_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial_root.visible = false
	add_child(dial_root)

	var panel = PanelContainer.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.16, 0.96)
	sb.border_color = Color(0.3, 0.6, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	dial_root.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "📞 EMERGENCY PHONE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	dial_display = Label.new()
	dial_display.custom_minimum_size = Vector2(230, 44)
	dial_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dial_display.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dial_display.add_theme_font_size_override("font_size", 28)
	dial_display.add_theme_color_override("font_color", Color(0.3, 1.0, 0.4))
	var disp_sb = StyleBoxFlat.new()
	disp_sb.bg_color = Color(0.02, 0.06, 0.03)
	disp_sb.set_corner_radius_all(6)
	dial_display.add_theme_stylebox_override("normal", disp_sb)
	vbox.add_child(dial_display)

	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]:
		grid.add_child(_make_dial_button(key, _on_dial_key.bind(key)))

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)
	row.add_child(_make_dial_button("⌫", _dial_backspace))
	var call_btn = _make_dial_button("CALL", _dial_call)
	call_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(call_btn)
	row.add_child(_make_dial_button("✕", hide_dial_pad))

	var hint = Label.new()
	hint.text = "Type or click digits  •  Enter = Call  •  Esc = Close"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(1, 1, 1, 0.6)
	vbox.add_child(hint)

func _make_dial_button(text: String, callback: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(70, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(callback)
	return b

func is_dial_open() -> bool:
	return dial_root != null and dial_root.visible

func show_dial_pad() -> void:
	if _report_open():
		return
	dialed_number = ""
	_refresh_dial_display()
	dial_root.visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func hide_dial_pad() -> void:
	dial_root.visible = false
	if not _report_open():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _refresh_dial_display() -> void:
	dial_display.text = dialed_number if dialed_number != "" else "_"

func _on_dial_key(key: String) -> void:
	if dialed_number.length() < MAX_DIAL_DIGITS:
		dialed_number += key
		_refresh_dial_display()

func _dial_backspace() -> void:
	dialed_number = dialed_number.substr(0, dialed_number.length() - 1)
	_refresh_dial_display()

func _dial_call() -> void:
	var number = dialed_number
	dialed_number = ""
	_refresh_dial_display()
	emit_signal("number_dialed", number)  # main decides; anything but 101 is ignored

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		emit_signal("menu_requested")
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M and not is_dial_open():
		toggle_map()
		return
	if is_instructions_open():
		if event is InputEventKey:
			if event.pressed and not event.echo and (event.keycode == KEY_I or event.keycode == KEY_ESCAPE):
				toggle_instructions()
			get_viewport().set_input_as_handled()
		return
	if not is_dial_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
			toggle_instructions()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			var kc = event.keycode
			if kc >= KEY_0 and kc <= KEY_9:
				_on_dial_key(char(kc))
			elif kc >= KEY_KP_0 and kc <= KEY_KP_9:
				_on_dial_key(str(kc - KEY_KP_0))
			elif kc == KEY_BACKSPACE:
				_dial_backspace()
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
				_dial_call()
			elif kc == KEY_ESCAPE:
				hide_dial_pad()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------- fire truck map

func _build_truck_map() -> void:
	truck_panel = PanelContainer.new()
	truck_panel.name = "TruckMapPanel"
	truck_panel.position = Vector2(16, 44)
	truck_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	truck_panel.visible = false
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.16, 0.92)
	sb.border_color = Color(1.0, 0.3, 0.2)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	truck_panel.add_theme_stylebox_override("panel", sb)
	add_child(truck_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	truck_panel.add_child(vbox)

	var title = Label.new()
	truck_title = title
	title.text = "🗺 EMERGENCY SERVICES"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.5, 0.35))
	vbox.add_child(title)

	truck_map = TruckMapView.new()
	truck_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(truck_map)

	truck_status = Label.new()
	truck_status.add_theme_font_size_override("font_size", 14)
	truck_status.visible = false
	vbox.add_child(truck_status)

	ambulance_status = Label.new()
	ambulance_status.add_theme_font_size_override("font_size", 14)
	ambulance_status.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
	ambulance_status.visible = false
	vbox.add_child(ambulance_status)

## Both tracks are known from the start (M opens the map); vehicles appear once dispatched.
func set_map_routes(fire_route: Array, ambulance_route: Array, building_rect: Rect2, parts: Array = []) -> void:
	truck_map.parts = parts
	truck_map.route = fire_route
	truck_map.amb_route = ambulance_route
	truck_map.office_rect = building_rect

func show_map() -> void:
	truck_panel.visible = true

func toggle_map() -> void:
	truck_panel.visible = not truck_panel.visible

func show_truck_map(_route: Array, _office_rect: Rect2) -> void:
	truck_map.truck_active = true
	truck_map.truck_pos = truck_map.route[0]
	truck_map.arrived = false
	truck_status.visible = true
	truck_status.text = "Dispatching..."
	truck_panel.visible = true

func update_truck_map(truck_pos: Vector3, eta: float, distance: float) -> void:
	truck_map.truck_pos = truck_pos
	truck_status.text = "🚒 101  ETA %02d:%02d  -  %d m away" % [int(eta) / 60, int(eta) % 60, int(distance)]

func set_truck_arrived() -> void:
	truck_map.arrived = true
	truck_status.text = "✅ Fire truck has ARRIVED"

## 108 ambulance: appears on the same map on its own (cyan) track.
func show_ambulance_map(_route: Array, _office_rect: Rect2) -> void:
	truck_map.amb_pos = truck_map.amb_route[0]
	truck_map.amb_active = true
	truck_map.amb_outbound = false
	ambulance_status.visible = true
	ambulance_status.text = "Dispatching..."
	truck_panel.visible = true

func update_ambulance_map(pos: Vector3, outbound: bool, text: String) -> void:
	truck_map.amb_pos = pos
	truck_map.amb_outbound = outbound
	if text != "":
		ambulance_status.text = text

func set_ambulance_status(text: String) -> void:
	ambulance_status.text = text

func clear_ambulance_map() -> void:
	truck_map.amb_active = false
	ambulance_status.visible = false

func hide_truck_map() -> void:
	truck_panel.visible = false
	truck_map.truck_active = false
	truck_map.amb_active = false
	ambulance_status.visible = false
	truck_status.visible = false

# ------------------------------------------------------------------ P.A.S.S. panel

func _panel_style(bg: Color, border: Color, margin: int) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(margin)
	return sb

func _build_pass_panel() -> void:
	pass_panel = PanelContainer.new()
	pass_panel.name = "PassPanel"
	pass_panel.visible = false
	pass_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pass_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.05, 0.05, 0.85), Color(0.5, 0.5, 0.5), 8))
	add_child(pass_panel)

	var vbox = VBoxContainer.new()
	pass_panel.add_child(vbox)
	pass_type_label = Label.new()
	pass_type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pass_type_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(pass_type_label)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	for step in ["P  PULL PIN", "A  AIM AT BASE", "S  SQUEEZE", "S  SWEEP"]:
		var l = Label.new()
		l.text = step
		l.add_theme_font_size_override("font_size", 15)
		row.add_child(l)
		pass_labels.append(l)

	pass_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pass_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pass_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)

func set_pass_state(ext: FireExtinguisher) -> void:
	pass_panel.visible = true
	pass_type_label.text = "%s  -  %s" % [ext.get_type_name(), ext.get_type_classes()]
	var states = [ext.pin_pulled, ext.flag_aim, ext.is_spraying and ext.pin_pulled, ext.flag_sweep]
	for i in range(4):
		pass_labels[i].add_theme_color_override("font_color", PASS_ON if states[i] else PASS_OFF)

func hide_pass_state() -> void:
	if pass_panel:
		pass_panel.visible = false

# ------------------------------------------------------------ smoke / oxygen / flash

func _build_stamina_and_crosshair() -> void:
	if XRMode.active:      # VR aims with the controller
		return
	# Crosshair: a small dot with a dark outline so it reads on any background
	var dot = ColorRect.new()
	reticle = dot
	dot.color = Color(1, 1, 1, 0.85)
	dot.custom_minimum_size = Vector2(4, 4)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.offset_left = -2; dot.offset_right = 2; dot.offset_top = -2; dot.offset_bottom = 2
	dot.pivot_offset = Vector2(2, 2)
	_build_toolbar()
	# Stamina bar (Shift to sprint), shown only while it is not full
	stamina_bar = ProgressBar.new()
	stamina_bar.custom_minimum_size = Vector2(160, 8)
	stamina_bar.show_percentage = false
	stamina_bar.value = 100.0
	stamina_bar.visible = false
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stamina_bar)
	stamina_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)

## The reticle swells and turns amber while the player is looking at something usable.
func set_reticle(active: bool) -> void:
	if reticle:
		reticle.scale = Vector2(2.6, 2.6) if active else Vector2.ONE
		reticle.color = Color(1.0, 0.8, 0.2, 0.95) if active else Color(1, 1, 1, 0.85)

const TOOL_LABELS: Array = ["1  EXT", "2  CROWBAR", "3  BLANKET"]

func _build_toolbar() -> void:
	toolbar = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 6)
	toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(3):
		var slot_panel = PanelContainer.new()
		slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l = Label.new()
		l.text = TOOL_LABELS[i]
		l.add_theme_font_size_override("font_size", 14)
		slot_panel.add_child(l)
		toolbar.add_child(slot_panel)
	add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 60)
	set_active_tool(1, false, 3)

func set_active_tool(slot: int, _tic_on: bool, blankets: int) -> void:
	if toolbar == null:
		return
	var active_index := {1: 0, 3: 1, 4: 2}.get(slot, 0) as int          # internal slots 1 / 3 / 4
	for i in range(3):
		var panel: PanelContainer = toolbar.get_child(i)
		var active = i == active_index
		panel.add_theme_stylebox_override("panel", _panel_style(Color(0.85, 0.55, 0.1, 0.9) if active else Color(0.05, 0.05, 0.05, 0.75), Color(1, 1, 1, 0.8) if active else Color(0.4, 0.4, 0.4), 6))
		var label: Label = panel.get_child(0)
		label.add_theme_color_override("font_color", Color(0, 0, 0) if active else Color(0.85, 0.85, 0.85))
		var text: String = TOOL_LABELS[i]
		if i == 2:
			text += "  x%d" % blankets
		label.text = text

func set_stamina(value: float) -> void:
	if stamina_bar:
		stamina_bar.value = value
		stamina_bar.visible = value < 99.0

func _build_smoke_ui() -> void:
	smoke_overlay = ColorRect.new()
	smoke_overlay.name = "SmokeOverlay"
	smoke_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	smoke_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	smoke_overlay.color = Color(0.1, 0.09, 0.08, 0.0)
	smoke_overlay.visible = false
	add_child(smoke_overlay)
	move_child(smoke_overlay, 0)      # behind the rest of the HUD

	flash_rect = ColorRect.new()
	flash_rect.name = "FlashRect"
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1, 1, 1, 0.0)
	flash_rect.visible = false
	add_child(flash_rect)

	oxygen_panel = PanelContainer.new()
	oxygen_panel.name = "OxygenPanel"
	oxygen_panel.visible = false
	oxygen_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oxygen_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.05, 0.05, 0.85), Color(0.5, 0.5, 0.5), 8))
	add_child(oxygen_panel)
	var vbox = VBoxContainer.new()
	oxygen_panel.add_child(vbox)
	var l = Label.new()
	l.text = "OXYGEN  -  smoke! Crouch [Ctrl]"
	l.add_theme_font_size_override("font_size", 13)
	vbox.add_child(l)
	oxygen_bar = ProgressBar.new()
	oxygen_bar.custom_minimum_size = Vector2(220, 14)
	oxygen_bar.show_percentage = false
	oxygen_bar.value = 100.0
	vbox.add_child(oxygen_bar)
	oxygen_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	oxygen_panel.offset_top -= 30
	oxygen_panel.offset_bottom -= 30

func set_smoke_state(in_smoke: bool, oxygen: float) -> void:
	oxygen_panel.visible = in_smoke or oxygen < 99.5
	oxygen_bar.value = oxygen
	oxygen_bar.modulate = Color(1, 0.4, 0.4) if oxygen < 30.0 else Color(1, 1, 1)
	var a = clamp((100.0 - oxygen) / 100.0 * 0.75 + (0.18 if in_smoke else 0.0), 0.0, 0.88)
	smoke_overlay.visible = a > 0.01
	smoke_overlay.color = Color(0.1, 0.09, 0.08, a)

## Brief full-screen colour flash (electric shock, flare-up ...).
func flash_screen(color: Color) -> void:
	flash_rect.color = Color(color.r, color.g, color.b, 0.55)
	flash_rect.visible = true
	var tw = create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, 0.5)
	tw.tween_callback(func(): flash_rect.visible = false)

# ---------------------------------------------------------------- after-action report

func _report_open() -> bool:
	return victory_modal.visible or (aar_panel != null and aar_panel.visible)

func _build_report_panel() -> void:
	aar_panel = PanelContainer.new()
	aar_panel.name = "AfterActionReport"
	aar_panel.visible = false
	aar_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.07, 0.07, 0.97), Color(1, 1, 1), 16))
	add_child(aar_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	aar_panel.add_child(vbox)

	var title = Label.new()
	title.text = "AFTER-ACTION REPORT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title)

	var cols = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	vbox.add_child(cols)

	aar_left = Label.new()
	aar_left.custom_minimum_size = Vector2(340, 0)
	aar_left.add_theme_font_size_override("font_size", 14)
	cols.add_child(aar_left)

	var right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	aar_map = AarMapView.new()
	right.add_child(aar_map)
	aar_timeline = Label.new()
	aar_timeline.custom_minimum_size = Vector2(300, 0)
	aar_timeline.add_theme_font_size_override("font_size", 12)
	right.add_child(aar_timeline)

	var buttons = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vbox.add_child(buttons)
	aar_next = Button.new()
	aar_next.text = "NEXT LEVEL  >"
	aar_next.custom_minimum_size = Vector2(170, 40)
	aar_next.visible = false
	aar_next.pressed.connect(func(): emit_signal("next_level_requested"))
	buttons.add_child(aar_next)
	var restart = Button.new()
	restart.text = "RETRY SCENARIO"
	restart.custom_minimum_size = Vector2(190, 40)
	restart.pressed.connect(_on_restart_pressed)
	buttons.add_child(restart)
	var menu = Button.new()
	menu.text = "MAIN MENU"
	menu.custom_minimum_size = Vector2(150, 40)
	menu.pressed.connect(func(): emit_signal("menu_requested"))
	buttons.add_child(menu)

	aar_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	aar_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	aar_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

func show_after_action_report(report: Dictionary) -> void:
	dial_root.visible = false
	hide_pass_state()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var lines: Array = []
	lines.append("FINAL SCORE: %d PTS      GRADE: %s" % [report.final_score, report.grade])
	lines.append("Time: %s" % report.time_text)
	for extra in report.get("extra", []):
		lines.append(extra)
	aar_next.visible = str(report.get("next_scene", "")) != ""
	lines.append("")
	lines.append("SAFETY CHECKLIST")
	for it in report.items:
		var mark = "✅" if it.ok else "❌"
		var pts = ("+%d" % it.points) if it.points > 0 else "0"
		lines.append("%s %s  (%s / %d)" % [mark, it.label, pts, it.max])
		if it.note != "":
			lines.append("      %s" % it.note)
	lines.append("")
	lines.append("TECHNIQUE (P.A.S.S.)")
	lines.append("Aimed at the base: %d%%    Swept: %d%%" % [report.base_pct, report.sweep_pct])
	lines.append("Spray efficiency: %d%%    Foam used: %d%%" % [report.eff_pct, report.foam_used])
	lines.append("Wrong-extinguisher incidents: %d" % report.wrong)
	aar_left.text = "\n".join(lines)

	aar_timeline.text = "FIRE TIMELINE\n" + "\n".join(report.events)
	aar_map.building_rect = report.building_rect
	aar_map.world_rect = report.building_rect.grow(6.0)
	aar_map.path = report.path
	aar_map.hazards = report.hazards
	aar_panel.visible = true

# ------------------------------------------------------------------ instructions

const INSTRUCTION_TEXT: String = """[font_size=20][b]CONTROLS[/b][/font_size]
[b]W A S D[/b]  move        [b]Mouse[/b]  look around        [b]Ctrl[/b]  crouch (stay under the smoke)
[b]E / Q[/b]  pick up or drop the extinguisher, pull the alarm, use the phone, open the door
[b]X[/b]  silence the alarm sound
[b]E[/b] on a scared person  calm them down so they follow you
[b]R[/b]  pull the safety pin        [b]Left Click / Space[/b]  squeeze the trigger (spray)
[b]Esc[/b]  free the mouse        [b]F1[/b]  main menu        [b]I[/b]  show / hide this help

[font_size=20][b]USING THE EXTINGUISHER  -  P.A.S.S.[/b][/font_size]
[b][color=#ffd54a]1. PULL[/color][/b]  Pick it up with E, then press R to pull the yellow safety pin. The trigger does nothing until the pin is out.
[b][color=#ffd54a]2. AIM[/color][/b]  Point the nozzle at the BASE of the fire, where the fuel is, not at the flames. Spraying the flame tops is only about a third as effective.
[b][color=#ffd54a]3. SQUEEZE[/color][/b]  Hold Left Click or Space to discharge. Watch the foam bar (top right): a tank lasts about 16 seconds.
[b][color=#ffd54a]4. SWEEP[/color][/b]  Move the nozzle slowly from side to side across the base. Sweeping puts a fire out 3 times faster. Stay 2 to 3 metres back.
The P.A.S.S. panel at the bottom of the screen lights each step green as you do it.

[font_size=20][b]CHOOSE THE RIGHT EXTINGUISHER[/b][/font_size]
The fire class is shown above each fire and the type is printed on each extinguisher.
[b][color=#ff6a5a]RED  -  WATER FOAM (Class A)[/color][/b]  paper, wood, cloth.  NEVER use on electrical or grease fires.
[b][color=#b8b8b8]BLACK  -  CO2 (Class B / C)[/color][/b]  electrical equipment, cooking grease, flammable liquids.  Weak on paper and wood.
[b][color=#6aa0ff]BLUE  -  DRY POWDER (Class A / B / C)[/color][/b]  works on all three classes.
The wrong choice causes an electric shock or a grease flare-up and costs you points.

[font_size=20][b]WHAT TO DO IN A FIRE  -  STEP BY STEP[/b][/font_size]
[b]1. Raise the alarm.[/b]  The alarm sounds by itself when a fire starts (press X to silence it). Also go to the red pull station on the wall and press E to trigger the full building alarm.
[b]2. Call 101.[/b]  Use the phone (E), dial 101 and press CALL. A fire truck will be sent. If someone collapses, dial 108 for an ambulance, then [b]hold E[/b] on the casualty to drag them out to the paramedics at the triage zone before the clock runs out.
[b]3. Decide whether to fight it.[/b]  Only tackle a SMALL fire, with a clear exit behind you. If it is spreading, get out.
[b]4. Stay low.[/b]  Smoke banks down from the ceiling. Hold Ctrl to crouch under it: the oxygen bar drains while your head is in smoke.
[b]5. Fight it with P.A.S.S.[/b]  Pull, Aim at the base, Squeeze, Sweep, using the right extinguisher for the fire class.
[b]6. Keep your exit.[/b]  Use E on the door to open it and never let the fire get between you and the way out.
[b]7. Help people out.[/b]  Employees hide under desks, freeze or panic. Get within 3 m, look at them and press E: they calm down and follow your footsteps. Open the door (E), crouch under the smoke and lead them outside. Standing in smoke or near flames hurts them.
[b]8. Leave it to the firefighters.[/b]  When the truck arrives, get out of the way and let them finish."""

func _build_instructions() -> void:
	# Permanent hint in the top-left corner
	var hint = Label.new()
	hint.text = "Click 'I' for instructions"
	hint.position = Vector2(16, 10)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(1, 1, 1))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hint.add_theme_constant_override("outline_size", 5)
	add_child(hint)

	instr_panel = PanelContainer.new()
	instr_panel.name = "Instructions"
	instr_panel.visible = false
	instr_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.06, 0.06, 0.97), Color(1, 1, 1), 18))
	add_child(instr_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	instr_panel.add_child(vbox)

	var title = Label.new()
	title.text = "INSTRUCTIONS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title)

	var body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.scroll_active = true
	body.custom_minimum_size = Vector2(880, 440)
	body.add_theme_font_size_override("normal_font_size", 15)
	body.add_theme_font_size_override("bold_font_size", 15)
	body.text = INSTRUCTION_TEXT
	vbox.add_child(body)

	var footer = Label.new()
	footer.text = "Press I or Esc to close"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.modulate = Color(1, 1, 1, 0.7)
	vbox.add_child(footer)

	instr_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	instr_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	instr_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

func is_instructions_open() -> bool:
	return instr_panel != null and instr_panel.visible

## True while any full-screen UI (dial pad, instructions) should stop the player moving.
func is_menu_open() -> bool:
	return is_dial_open() or is_instructions_open()

func toggle_instructions() -> void:
	if instr_panel.visible:
		instr_panel.visible = false
		if not _report_open() and not is_dial_open():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif not _report_open() and not is_dial_open():
		instr_panel.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _build_alarm_hint() -> void:
	alarm_hint = Label.new()
	alarm_hint.name = "AlarmHint"
	alarm_hint.text = "🔔 ALARM SOUNDING — press [X] to silence it"
	alarm_hint.visible = false
	alarm_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_hint.add_theme_font_size_override("font_size", 16)
	alarm_hint.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	alarm_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	alarm_hint.add_theme_constant_override("outline_size", 5)
	add_child(alarm_hint)
	alarm_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	alarm_hint.offset_top = 92
	alarm_hint.offset_bottom = 120

func set_alarm_hint(sounding: bool) -> void:
	if alarm_hint:
		alarm_hint.visible = sounding

func _build_medical_label() -> void:
	medical_label = Label.new()
	medical_label.name = "MedicalLabel"
	medical_label.visible = false
	medical_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medical_label.add_theme_font_size_override("font_size", 17)
	medical_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	medical_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	medical_label.add_theme_constant_override("outline_size", 5)
	add_child(medical_label)
	medical_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	medical_label.offset_top = 158
	medical_label.offset_bottom = 186

## Casualty survival clocks and the ambulance ETA ("" hides the line).
func set_medical_status(text: String) -> void:
	if medical_label:
		medical_label.text = text
		medical_label.visible = text != ""

## Level-specific status panel on the left edge (incident dashboard, tactical, lab systems...).
var level_panel: PanelContainer
var level_title: Label
var level_body: Label

func _build_level_panel() -> void:
	level_panel = PanelContainer.new()
	level_panel.name = "LevelPanel"
	level_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.1, 0.72)
	sb.border_color = Color(0.2, 0.75, 1.0, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	level_panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	level_title = Label.new()
	level_title.add_theme_font_size_override("font_size", 15)
	level_title.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	level_body = Label.new()
	level_body.add_theme_font_size_override("font_size", 14)
	box.add_child(level_title)
	box.add_child(level_body)
	level_panel.add_child(box)
	level_panel.visible = false
	add_child(level_panel)
	level_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 12)

func set_level_panel(title: String, body: String) -> void:
	if level_panel == null:
		return
	level_title.text = title
	level_body.text = body
	level_panel.visible = title != ""

func _build_people_label() -> void:
	people_label = Label.new()
	people_label.name = "PeopleLabel"
	people_label.visible = false
	people_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	people_label.add_theme_font_size_override("font_size", 16)
	people_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	people_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	people_label.add_theme_constant_override("outline_size", 5)
	add_child(people_label)
	people_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	people_label.offset_top = 126
	people_label.offset_bottom = 154

func set_employee_status(safe: int, total: int, down: int, guided: int, noun: String) -> void:
	if not people_label:
		return
	var text = "Evacuated %d / %d %s" % [safe, total, noun]
	if guided > 0:
		text += "   |   following you: %d" % guided
	if down > 0:
		text += "   |   collapsed: %d" % down
	people_label.text = text
	people_label.visible = true
