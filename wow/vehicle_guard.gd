class_name VehicleGuard
extends RefCounted

# Lets the fire truck and the ambulance stop for anything solid in front of them (people, the player, the
# stretcher, the canopy, other vehicles, walls) instead of driving through it.

## True when something solid is within ~1.8 m ahead of the vehicle's front bumper.
## `front` is the distance from the vehicle origin to its front bumper, `width` the vehicle width.
static func blocked_ahead(v: Node3D, front: float, width: float) -> bool:
	if not v.is_inside_tree():
		return false
	var forward: Vector3 = -v.global_transform.basis.z
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 1.8, 1.8)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(v.global_transform.basis.orthonormalized(), v.global_position + forward * (front + 0.9) + Vector3(0, 1.3, 0))
	q.collision_mask = 1 | NpcBlocker.LAYER
	q.collide_with_areas = false
	var exclude: Array[RID] = []
	for c in v.get_children():
		if c is CollisionObject3D:
			exclude.append(c.get_rid())
	q.exclude = exclude
	var space := v.get_world_3d().direct_space_state
	return not space.intersect_shape(q, 4).is_empty()
