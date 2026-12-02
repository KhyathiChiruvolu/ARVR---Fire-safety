class_name VRPanel
extends RefCounted

# Builds a 2D scene (menu, HUD ...) as a laser-clickable panel floating in the 3D world.

const VIEWPORT_2D_IN_3D := preload("res://addons/godot-xr-tools/objects/viewport_2d_in_3d.tscn")

## `overlay` draws the panel on top of the world (no depth test) so walls can never hide the HUD.
static func create(scene: PackedScene, viewport_size: Vector2, screen_size: Vector2, overlay: bool = false) -> Node3D:
	var panel: Node3D = VIEWPORT_2D_IN_3D.instantiate()
	panel.set("screen_size", screen_size)
	panel.set("viewport_size", viewport_size)
	panel.set("scene", scene)
	panel.set("unshaded", true)
	if overlay:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = true
		mat.render_priority = 10
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		panel.set("material", mat)
	return panel
