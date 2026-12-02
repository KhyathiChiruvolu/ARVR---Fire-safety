extends Node

enum ControllerSelectionMode { Hold, Toggle }

@export var enabled: bool = true
@export var controller_selection_mode: ControllerSelectionMode = ControllerSelectionMode.Hold

@export var device_x_sensitivity: float = 1.0
@export var device_y_sensitivity: float = 1.0
@export var scroll_sensitivity: float = 1.0

# Speed of both hands moving up/down with arrow keys
@export var vertical_hand_speed: float = 1.0


var camera: XRCamera3D

var left_controller: XRController3D
var right_controller: XRController3D

var left_tracker: XRPositionalTracker
var right_tracker: XRPositionalTracker

var toggle_left_controller: bool = false
var toggle_right_controller: bool = false


var key_map = {
	KEY_1: "by_button",
	KEY_2: "ax_button",
	KEY_3: "by_touch",
	KEY_4: "ax_touch",
	KEY_5: "trigger_touch",
	KEY_6: "grip_touch",
	KEY_7: "secondary_click",
	KEY_8: "secondary_touch",
	KEY_9: "",
	KEY_0: "",
	KEY_MINUS: "primary_click",
	KEY_EQUAL: "primary_touch",
	KEY_BACKSPACE: "",
	KEY_ENTER: "menu_button"
}


func _ready():
	if not enabled or not OS.has_feature("editor"):
		enabled = false
		return

	# -----------------------------------
	# CREATE / GET LEFT TRACKER
	# -----------------------------------

	var left_hand = XRServer.get_tracker("left_hand")

	if left_hand == null:
		left_tracker = XRPositionalTracker.new()
		left_tracker.type = XRServer.TRACKER_CONTROLLER
		left_tracker.hand = XRPositionalTracker.TRACKER_HAND_LEFT
		left_tracker.name = "left_hand"
	else:
		left_tracker = left_hand


	# -----------------------------------
	# CREATE / GET RIGHT TRACKER
	# -----------------------------------

	var right_hand = XRServer.get_tracker("right_hand")

	if right_hand == null:
		right_tracker = XRPositionalTracker.new()
		right_tracker.type = XRServer.TRACKER_CONTROLLER
		right_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
		right_tracker.name = "right_hand"
	else:
		right_tracker = right_hand


	# Detect XR nodes
	get_tree().node_added.connect(_on_node_added)

	# Search existing scene
	_search_first_xr_nodes(get_tree().root)

	# Capture mouse
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta):
	if not enabled:
		return

	if not left_tracker or not right_tracker:
		return

	# WASD movement
	simulate_joysticks()

	# Arrow keys move BOTH hands vertically
	move_hands_vertical(delta)


# ==================================================
# FIND XR NODES
# ==================================================

func _on_node_added(node: Node):

	if node is XRCamera3D:
		camera = node

	elif node is XRController3D:

		var pose = node.pose

		# -----------------------------
		# LEFT HAND
		# -----------------------------

		if node.tracker == "left_hand":

			left_controller = node

			# Initial hand offset
			node.position.x -= 0.1

			left_tracker.set_pose(
				pose,
				node.transform,
				Vector3.ZERO,
				Vector3.ZERO,
				XRPose.XR_TRACKING_CONFIDENCE_HIGH
			)

			XRServer.add_tracker(left_tracker)


		# -----------------------------
		# RIGHT HAND
		# -----------------------------

		elif node.tracker == "right_hand":

			right_controller = node

			# Initial hand offset
			node.position.x += 0.1

			right_tracker.set_pose(
				pose,
				node.transform,
				Vector3.ZERO,
				Vector3.ZERO,
				XRPose.XR_TRACKING_CONFIDENCE_HIGH
			)

			XRServer.add_tracker(right_tracker)


func _search_first_xr_nodes(node: Node):

	for child in node.get_children():

		_search_first_xr_nodes(child)

		_on_node_added(child)


# ==================================================
# KEYBOARD MOVEMENT
# ==================================================

func simulate_joysticks():

	# WASD simulates LEFT controller joystick.
	# XR Tools MovementDirect uses this.

	var vec_left = vector_key_mapping(
		KEY_D,
		KEY_A,
		KEY_W,
		KEY_S
	)

	left_tracker.set_input(
		"primary",
		vec_left
	)


	# Disable right joystick because
	# mouse is used for looking/turning.

	right_tracker.set_input(
		"primary",
		Vector2.ZERO
	)


# ==================================================
# UP / DOWN ARROWS
# MOVE BOTH HANDS VERTICALLY
# ==================================================

func move_hands_vertical(delta):

	var direction: float = 0.0


	# UP ARROW
	if Input.is_physical_key_pressed(KEY_UP):
		direction += 1.0


	# DOWN ARROW
	if Input.is_physical_key_pressed(KEY_DOWN):
		direction -= 1.0


	if direction == 0.0:
		return


	var movement = Vector3(
		0.0,
		direction * vertical_hand_speed * delta,
		0.0
	)


	# Move left hand
	if left_controller:
		left_controller.global_translate(movement)


	# Move right hand
	if right_controller:
		right_controller.global_translate(movement)


# ==================================================
# INPUT
# ==================================================

func _input(event):

	if not enabled or not OS.has_feature("editor"):
		return


	if not left_tracker or not right_tracker or not camera:
		return


	# ESC = release mouse
	if Input.is_key_pressed(KEY_ESCAPE):

		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


	# Click window to capture mouse again
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:

		if event is InputEventMouseButton:

			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return


	# ==================================================
	# MOUSE MOVEMENT
	# ==================================================

	if event is InputEventMouseMotion:


		# -----------------------------------
		# Q + MOUSE = MOVE LEFT HAND
		# -----------------------------------

		if Input.is_physical_key_pressed(KEY_Q) \
		or toggle_left_controller:

			if Input.is_key_pressed(KEY_SHIFT):

				rotate_device(
					event,
					left_controller
				)

			else:

				move_controller(
					event,
					left_controller
				)


		# -----------------------------------
		# E + MOUSE = MOVE RIGHT HAND
		# -----------------------------------

		elif Input.is_physical_key_pressed(KEY_E) \
		or toggle_right_controller:

			if Input.is_key_pressed(KEY_SHIFT):

				rotate_device(
					event,
					right_controller
				)

			else:

				move_controller(
					event,
					right_controller
				)


		# -----------------------------------
		# NORMAL MOUSE = LOOK / TURN
		# -----------------------------------

		else:

			rotate_device(
				event,
				camera
			)


	# ==================================================
	# MOUSE BUTTONS
	# ==================================================

	elif event is InputEventMouseButton:


		# -----------------------------------
		# Q + MOUSE WHEEL
		# MOVE LEFT HAND FORWARD / BACK
		# -----------------------------------

		if Input.is_physical_key_pressed(KEY_Q) \
		or toggle_left_controller:

			if event.button_index == MOUSE_BUTTON_WHEEL_UP \
			or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:

				attract_controller(
					event,
					left_controller
				)

				return


		# -----------------------------------
		# E + MOUSE WHEEL
		# MOVE RIGHT HAND FORWARD / BACK
		# -----------------------------------

		if Input.is_physical_key_pressed(KEY_E) \
		or toggle_right_controller:

			if event.button_index == MOUSE_BUTTON_WHEEL_UP \
			or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:

				attract_controller(
					event,
					right_controller
				)

				return


		# -----------------------------------
		# LEFT CLICK = LEFT HAND PICKUP
		# -----------------------------------

		if event.button_index == MOUSE_BUTTON_LEFT:

			left_tracker.set_input(
				"grip",
				float(event.pressed)
			)

			left_tracker.set_input(
				"grip_click",
				event.pressed
			)


		# -----------------------------------
		# RIGHT CLICK = RIGHT HAND PICKUP
		# -----------------------------------

		elif event.button_index == MOUSE_BUTTON_RIGHT:

			right_tracker.set_input(
				"grip",
				float(event.pressed)
			)

			right_tracker.set_input(
				"grip_click",
				event.pressed
			)


	# ==================================================
	# OTHER KEYBOARD BUTTONS
	# ==================================================

	elif event is InputEventKey:


		# Toggle controller selection
		if controller_selection_mode \
		== ControllerSelectionMode.Toggle \
		and event.pressed:


			if event.keycode == KEY_Q:

				toggle_left_controller = \
					not toggle_left_controller


			elif event.keycode == KEY_E:

				toggle_right_controller = \
					not toggle_right_controller


		# Send keyboard buttons to left hand
		if Input.is_physical_key_pressed(KEY_Q) \
		or toggle_left_controller:

			simulate_buttons(
				event,
				left_controller
			)


		# Send keyboard buttons to right hand
		if Input.is_physical_key_pressed(KEY_E) \
		or toggle_right_controller:

			simulate_buttons(
				event,
				right_controller
			)


# ==================================================
# OTHER XR BUTTONS
# ==================================================

func simulate_buttons(
	event: InputEventKey,
	controller: XRController3D
):

	if not controller:
		return


	if key_map.has(event.keycode):

		var button = key_map[event.keycode]


		if button == "":
			return


		if controller.tracker == "left_hand":

			left_tracker.set_input(
				button,
				event.pressed
			)


		else:

			right_tracker.set_input(
				button,
				event.pressed
			)


# ==================================================
# MOVE SELECTED HAND WITH MOUSE
# ==================================================

func move_controller(
	event: InputEventMouseMotion,
	controller: XRController3D
):

	if not camera or not controller:
		return


	var movement = Vector3.ZERO


	# Mouse left / right
	movement += (
		camera.global_transform.basis.x
		* event.relative.x
		* device_x_sensitivity
		/ 1000.0
	)


	# Mouse up / down
	movement += (
		camera.global_transform.basis.y
		* event.relative.y
		* -device_y_sensitivity
		/ 1000.0
	)


	controller.global_translate(
		movement
	)


# ==================================================
# MOVE SELECTED HAND FORWARD / BACK
# ==================================================

func attract_controller(
	event: InputEventMouseButton,
	controller: XRController3D
):

	if not camera or not controller:
		return


	var direction = -1


	if not event.pressed:
		return


	if event.button_index == MOUSE_BUTTON_WHEEL_UP:

		direction = 1


	elif event.button_index != MOUSE_BUTTON_WHEEL_DOWN:

		return


	var distance_vector = (
		controller.global_transform.origin
		- camera.global_transform.origin
	)


	var forward = (
		distance_vector.normalized()
		* direction
	)


	var movement = (
		distance_vector
		+ forward
		* (scroll_sensitivity / 20.0)
	)


	if distance_vector.length() > 0.1 \
	and movement.length() > 0.1:

		controller.global_translate(
			forward
			* (scroll_sensitivity / 20.0)
		)


# ==================================================
# ROTATE CAMERA / HAND
# ==================================================

func rotate_device(
	event: InputEventMouseMotion,
	device: Node3D
):

	if not device:
		return


	var motion = event.relative


	# Horizontal rotation
	device.rotate_y(
		motion.x
		* -device_x_sensitivity
		/ 1000.0
	)


	# Vertical rotation
	device.rotate(
		device.transform.basis.x,
		motion.y
		* -device_y_sensitivity
		/ 1000.0
	)


# ==================================================
# KEYBOARD TO VIRTUAL JOYSTICK
# ==================================================

func vector_key_mapping(
	key_positive_x: int,
	key_negative_x: int,
	key_positive_y: int,
	key_negative_y: int
):

	var x = 0
	var y = 0


	if Input.is_physical_key_pressed(
		key_positive_y
	):

		y = 1


	elif Input.is_physical_key_pressed(
		key_negative_y
	):

		y = -1


	if Input.is_physical_key_pressed(
		key_positive_x
	):

		x = 1


	elif Input.is_physical_key_pressed(
		key_negative_x
	):

		x = -1


	var vec = Vector2(
		x,
		y
	)


	if vec != Vector2.ZERO:

		vec = vec.normalized()


	return vec
