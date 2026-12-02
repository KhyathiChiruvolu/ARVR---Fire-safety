class_name NpcBlocker
extends RefCounted

# Solid body for people and vehicles so the player cannot walk through them. It lives on collision layer 7
# (value 64), which only the player collides with; the interaction ray does not see it.

const LAYER: int = 64

static func add_box(parent: Node3D, size: Vector3, center: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Blocker"
	body.collision_layer = LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = center
	body.add_child(col)
	parent.add_child(body)
	return body

static func add_person(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Blocker"
	body.collision_layer = LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	col.shape = shape
	col.position = Vector3(0, 0.85, 0)
	body.add_child(col)
	parent.add_child(body)
	return body
