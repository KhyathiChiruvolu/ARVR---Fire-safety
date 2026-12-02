extends Node3D

func _ready():
	create_room()
	
	# Layout 4 desks in the top area
	place_desk_setup(Vector3(-6, 0, -4))
	place_desk_setup(Vector3(-2, 0, -4))
	place_desk_setup(Vector3(2, 0, -4))
	place_desk_setup(Vector3(6, 0, -4))
	
	# Big shared desk in the middle
	place_big_table(Vector3(-1, 0, 0))
	
	# Desks at the bottom
	place_desk_setup(Vector3(-2, 0, 4))
	place_desk_setup(Vector3(2, 0, 4))
	
	# Fire extinguisher stuck to the right wall
	place_fire_extinguisher(Vector3(9.5, 1.5, 0))

func create_room():
	var floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.90, 0.86, 0.78) # Warm beige floor
	
	var wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.92, 0.89, 0.84) # Soft warm beige wall
	
	# Floor
	var floor_mesh = BoxMesh.new()
	floor_mesh.size = Vector3(20, 0.2, 12)
	var floor_inst = MeshInstance3D.new()
	floor_inst.mesh = floor_mesh
	floor_inst.position = Vector3(0, -0.1, 0)
	floor_inst.set_surface_override_material(0, floor_mat)
	add_child(floor_inst)
	
	var floor_col = CollisionShape3D.new()
	var floor_shape = BoxShape3D.new()
	floor_shape.size = Vector3(20, 0.2, 12)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0, -0.1, 0)
	var floor_body = StaticBody3D.new()
	floor_body.add_child(floor_col)
	add_child(floor_body)

	# Walls (simple boxes)
	var walls = [
		{"pos": Vector3(0, 2, -6), "size": Vector3(20, 4, 0.5)}, # Back
		{"pos": Vector3(0, 2, 6), "size": Vector3(20, 4, 0.5)},  # Front
		{"pos": Vector3(-10, 2, 0), "size": Vector3(0.5, 4, 12)},# Left
		{"pos": Vector3(10, 2, 0), "size": Vector3(0.5, 4, 12)}  # Right
	]
	
	for w in walls:
		var w_mesh = BoxMesh.new()
		w_mesh.size = w["size"]
		var w_inst = MeshInstance3D.new()
		w_inst.mesh = w_mesh
		w_inst.position = w["pos"]
		w_inst.set_surface_override_material(0, wall_mat)
		add_child(w_inst)
		
		var w_col = CollisionShape3D.new()
		var w_shape = BoxShape3D.new()
		w_shape.size = w["size"]
		w_col.shape = w_shape
		w_col.position = w["pos"]
		var w_body = StaticBody3D.new()
		w_body.add_child(w_col)
		add_child(w_body)

func place_desk_setup(pos: Vector3):
	# Places a table and a chair
	var table = generate_table()
	table.position = pos
	add_child(table)
	
	var chair = generate_chair()
	chair.position = pos + Vector3(0, 0.5, 0.8) # Slightly behind the table
	chair.rotation.y = PI # Face the table
	add_child(chair)

func place_big_table(pos: Vector3):
	var table = generate_table(Vector3(6.0, 0.05, 1.5))
	table.position = pos
	add_child(table)
	
	for i in range(4):
		var chair = generate_chair()
		chair.position = pos + Vector3(-2 + i * 1.3, 0.5, 1.2)
		chair.rotation.y = PI # Face table (-Z)
		add_child(chair)
		
		var chair2 = generate_chair()
		chair2.position = pos + Vector3(-2 + i * 1.3, 0.5, -1.2)
		chair2.rotation.y = 0 # Face table (+Z)
		add_child(chair2)

func place_fire_extinguisher(pos: Vector3):
	var ext = generate_fire_extinguisher()
	ext.position = pos
	add_child(ext)

# Procedural Generators

func generate_table(size: Vector3 = Vector3(2.0, 0.05, 1.0)) -> RigidBody3D:
	var root = RigidBody3D.new()
	var wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.08, 0.08, 0.10)
	var metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.2, 0.2, 0.2)
	metal_mat.metallic = 0.8
	
	# Top
	var top = MeshInstance3D.new()
	var top_mesh = BoxMesh.new()
	top_mesh.size = size
	top.mesh = top_mesh
	top.position = Vector3(0, 0.75, 0)
	top.set_surface_override_material(0, wood_mat)
	root.add_child(top)
	
	var top_col = CollisionShape3D.new()
	var top_shape = BoxShape3D.new()
	top_shape.size = size
	top_col.shape = top_shape
	top_col.position = Vector3(0, 0.75, 0)
	root.add_child(top_col)

	# Legs
	for i in range(4):
		var leg = MeshInstance3D.new()
		var leg_mesh = BoxMesh.new()
		leg_mesh.size = Vector3(0.05, 0.75, 0.05)
		leg.mesh = leg_mesh
		leg.set_surface_override_material(0, metal_mat)
		var x = (size.x / 2.0 - 0.05) if i % 2 == 0 else -(size.x / 2.0 - 0.05)
		var z = (size.z / 2.0 - 0.05) if i < 2 else -(size.z / 2.0 - 0.05)
		leg.position = Vector3(x, 0.375, z)
		root.add_child(leg)
		
		var leg_col = CollisionShape3D.new()
		var leg_shape = BoxShape3D.new()
		leg_shape.size = Vector3(0.05, 0.75, 0.05)
		leg_col.shape = leg_shape
		leg_col.position = Vector3(x, 0.375, z)
		root.add_child(leg_col)
	return root

func generate_chair() -> RigidBody3D:
	var root = RigidBody3D.new()
	var black_mat = StandardMaterial3D.new()
	black_mat.albedo_color = Color(0.10, 0.10, 0.12)
	black_mat.roughness = 0.75
	var metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.18, 0.18, 0.20)
	metal_mat.metallic = 0.9
	
	# Seat
	var seat = MeshInstance3D.new()
	var seat_mesh = BoxMesh.new()
	seat_mesh.size = Vector3(0.5, 0.1, 0.5)
	seat.mesh = seat_mesh
	seat.position = Vector3(0, 0.45, 0)
	seat.set_surface_override_material(0, black_mat)
	root.add_child(seat)
	
	var seat_col = CollisionShape3D.new()
	var seat_shape = BoxShape3D.new()
	seat_shape.size = Vector3(0.5, 0.1, 0.5)
	seat_col.shape = seat_shape
	seat_col.position = Vector3(0, 0.45, 0)
	root.add_child(seat_col)

	# Back
	var back = MeshInstance3D.new()
	var back_mesh = BoxMesh.new()
	back_mesh.size = Vector3(0.5, 0.5, 0.1)
	back.mesh = back_mesh
	back.position = Vector3(0, 0.75, -0.2)
	back.set_surface_override_material(0, black_mat)
	root.add_child(back)
	
	var back_col = CollisionShape3D.new()
	var back_shape = BoxShape3D.new()
	back_shape.size = Vector3(0.5, 0.5, 0.1)
	back_col.shape = back_shape
	back_col.position = Vector3(0, 0.75, -0.2)
	root.add_child(back_col)

	# Base
	var base_mesh_inst = MeshInstance3D.new()
	var base_mesh = CylinderMesh.new()
	base_mesh.bottom_radius = 0.05
	base_mesh.top_radius = 0.05
	base_mesh.height = 0.4
	base_mesh_inst.mesh = base_mesh
	base_mesh_inst.position = Vector3(0, 0.2, 0)
	base_mesh_inst.set_surface_override_material(0, metal_mat)
	root.add_child(base_mesh_inst)

	var base_col = CollisionShape3D.new()
	var base_shape = CylinderShape3D.new()
	base_shape.radius = 0.05
	base_shape.height = 0.4
	base_col.shape = base_shape
	base_col.position = Vector3(0, 0.2, 0)
	root.add_child(base_col)
	return root

func generate_fire_extinguisher() -> RigidBody3D:
	var root = RigidBody3D.new()
	root.freeze = true # Stick to wall
	
	var red_mat = StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.9, 0.1, 0.1)
	var black_mat = StandardMaterial3D.new()
	black_mat.albedo_color = Color(0.1, 0.1, 0.1)
	
	# Body
	var body = MeshInstance3D.new()
	var body_mesh = CylinderMesh.new()
	body_mesh.bottom_radius = 0.1
	body_mesh.top_radius = 0.1
	body_mesh.height = 0.5
	body.mesh = body_mesh
	body.set_surface_override_material(0, red_mat)
	root.add_child(body)
	
	var body_col = CollisionShape3D.new()
	var body_shape = CylinderShape3D.new()
	body_shape.radius = 0.1
	body_shape.height = 0.5
	body_col.shape = body_shape
	root.add_child(body_col)

	# Nozzle
	var nozzle = MeshInstance3D.new()
	var nozzle_mesh = BoxMesh.new()
	nozzle_mesh.size = Vector3(0.05, 0.05, 0.15)
	nozzle.mesh = nozzle_mesh
	nozzle.position = Vector3(0, 0.2, 0.05)
	nozzle.set_surface_override_material(0, black_mat)
	root.add_child(nozzle)
	
	var nozzle_col = CollisionShape3D.new()
	var nozzle_shape = BoxShape3D.new()
	nozzle_shape.size = Vector3(0.05, 0.05, 0.15)
	nozzle_col.shape = nozzle_shape
	nozzle_col.position = Vector3(0, 0.2, 0.05)
	root.add_child(nozzle_col)
	
	return root
