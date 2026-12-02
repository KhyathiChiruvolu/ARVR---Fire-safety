class_name XRButton3D
extends Area3D

# A 3D button that works three ways: poked by a fingertip (see XRPlayer's PokeArea),
# clicked with the laser pointer's trigger (FunctionPointer -> pointer_event), or
# called directly with press().

signal pressed
signal pointer_event(event)

const POINTABLE_LAYER := 1 << 20          # layer 21 = XR Tools "pointable"

@export var label_text: String = ""
@export var button_size: Vector3 = Vector3(0.055, 0.055, 0.02)
@export var base_color: Color = Color(0.16, 0.17, 0.2)
@export var hover_color: Color = Color(0.35, 0.4, 0.5)
@export var press_color: Color = Color(0.2, 0.9, 0.35)
@export var font_size: int = 56
@export var visible_body: bool = true
@export var cooldown: float = 0.35

var _mat: StandardMaterial3D
var _body: MeshInstance3D
var _cool: float = 0.0
var _hover: bool = false

func _init() -> void:
	collision_layer = POINTABLE_LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true

func _ready() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = button_size + Vector3(0.01, 0.01, 0.0)
	col.shape = box
	add_child(col)
	if visible_body:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = base_color
		_mat.roughness = 0.35
		_body = MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = button_size
		_body.mesh = mesh
		_body.material_override = _mat
		add_child(_body)
		if label_text != "":
			var label := Label3D.new()
			label.text = label_text
			label.font_size = font_size
			label.pixel_size = 0.0008
			label.outline_size = 4
			label.position = Vector3(0, 0, button_size.z * 0.5 + 0.002)
			add_child(label)
	pointer_event.connect(_on_pointer_event)

func _process(delta: float) -> void:
	if _cool > 0.0:
		_cool -= delta
		if _cool <= 0.0:
			_refresh_color()

## Returns true if the press registered (false while cooling down).
func press() -> bool:
	if _cool > 0.0:
		return false
	_cool = cooldown
	if _mat:
		_mat.albedo_color = press_color
		_mat.emission_enabled = true
		_mat.emission = press_color
		_mat.emission_energy_multiplier = 0.6
	pressed.emit()
	return true

func _refresh_color() -> void:
	if _mat:
		_mat.albedo_color = hover_color if _hover else base_color
		_mat.emission_enabled = false

func _on_pointer_event(event) -> void:
	match event.event_type:
		XRToolsPointerEvent.Type.ENTERED:
			_hover = true
			if _cool <= 0.0:
				_refresh_color()
		XRToolsPointerEvent.Type.EXITED:
			_hover = false
			if _cool <= 0.0:
				_refresh_color()
		XRToolsPointerEvent.Type.PRESSED:
			press()
