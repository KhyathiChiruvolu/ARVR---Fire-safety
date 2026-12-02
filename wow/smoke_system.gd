extends Node3D
class_name SmokeSystem

# Toxic smoke layer that banks down from the ceiling while fires burn and lifts slowly
# once they are out. Standing with your head above the bottom of the layer is dangerous;
# crouching keeps you underneath it.

const DESCEND_PER_FIRE: float = 0.03      # metres per second per burning hazard
const RISE_RATE: float = 0.06

var rect: Rect2 = Rect2()                 # interior floor area (world XZ)
var ceiling: float = 2.8
var floor_limit: float = 1.15             # the layer never gets lower than this (crouching stays clear)
var level: float = 2.8                    # height of the bottom of the smoke layer

var layer: MeshInstance3D
var box_mesh: BoxMesh
var thermal_clear: bool = false           # thermal camera on: the layer is not drawn
var mat: StandardMaterial3D

func setup(interior: Rect2, ceiling_height: float) -> void:
	rect = interior.grow(-0.06)
	ceiling = ceiling_height - 0.02
	level = ceiling
	mat = StandardMaterial3D.new()
	mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.12, 0.11, 0.1, 0.4)
	mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	layer = MeshInstance3D.new()
	box_mesh = BoxMesh.new()
	layer.mesh = box_mesh
	layer.material_override = mat
	layer.visible = false
	add_child(layer)

func reset() -> void:
	level = ceiling
	if layer:
		layer.visible = false

func _process(delta: float) -> void:
	var burning := 0
	for h in get_tree().get_nodes_in_group("fire_hazards"):
		if h is FireHazard and h.is_burning:
			burning += 1
	if burning > 0:
		level = max(floor_limit, level - DESCEND_PER_FIRE * burning * delta)
	else:
		level = min(ceiling, level + RISE_RATE * delta)

	var thickness = ceiling - level
	layer.visible = thickness > 0.03 and not thermal_clear
	if layer.visible:
		box_mesh.size = Vector3(rect.size.x, thickness, rect.size.y)
		var c = rect.get_center()
		layer.position = Vector3(c.x, level + thickness * 0.5, c.y)
		mat.albedo_color.a = clamp(0.18 + thickness * 0.3, 0.0, 0.65)

func is_in_smoke(p: Vector3) -> bool:
	return level < ceiling - 0.05 and p.y >= level and rect.has_point(Vector2(p.x, p.z))
