extends Node

# Autoload "XRMode": decides once at startup whether the game runs in VR or on the desktop.
#   - a live OpenXR session (Quest via Link/AirLink, SteamVR, Vive, Pico ...) -> VR
#   - the bundled XR Simulator, only when asked for with `--xr-sim` (or FIRE_XR_SIM=1) -> VR on the PC
#   - anything else -> the normal keyboard & mouse first-person mode
# Must stay below XrSimulator in the autoload list so it can switch the simulator off.

var active: bool = false
var using_simulator: bool = false
var interface: XRInterface = null

func _ready() -> void:
	SaveSystem.load_settings()            # sensitivity, volume, difficulty from the last session
	var headset := _try_start_openxr()

	var sim := get_node_or_null("/root/XrSimulator")
	var want_sim := ("--xr-sim" in OS.get_cmdline_user_args() or "--xr-sim" in OS.get_cmdline_args()
			or OS.get_environment("FIRE_XR_SIM") == "1")
	var sim_running: bool = sim != null and bool(sim.get("enabled"))

	if headset:
		active = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # the headset paces the frames
		get_viewport().use_xr = true
		var hz: float = float(interface.call("get_display_refresh_rate"))    # OpenXR only; 0 when unknown
		if hz > 0.0:
			Engine.physics_ticks_per_second = int(round(hz))                 # physics in step with the headset
		Engine.max_fps = 0
		print("XRMode: OpenXR headset detected - VR mode")
	elif want_sim and sim_running:
		active = true
		using_simulator = true
		print("XRMode: XR Simulator - VR mode on the desktop")
	else:
		print("XRMode: no headset - desktop first-person mode")

	# The simulator hijacks mouse & keys, so it only stays on when it is the one driving VR.
	if sim != null and not using_simulator:
		_disable_simulator(sim)

## True when a live OpenXR session (headset + runtime) is running. Any failure just means desktop mode.
func _try_start_openxr() -> bool:
	if not bool(ProjectSettings.get_setting("xr/openxr/enabled", false)):
		print("XRMode: OpenXR is disabled in the project settings")
		return false
	interface = XRServer.find_interface("OpenXR")
	if interface == null:
		print("XRMode: OpenXR interface not available in this build")
		return false
	if not interface.is_initialized():
		interface.initialize()            # the engine normally does this at startup; retry once if it did not
	if not interface.is_initialized():
		print("XRMode: no OpenXR runtime or headset found")
		return false
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _disable_simulator(sim: Node) -> void:
	var was_running: bool = bool(sim.get("enabled"))
	sim.set("enabled", false)
	sim.set_process(false)
	var handler := Callable(sim, "_on_node_added")
	if get_tree().node_added.is_connected(handler):
		get_tree().node_added.disconnect(handler)
	if was_running:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
