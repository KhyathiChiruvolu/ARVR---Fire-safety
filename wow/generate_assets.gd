@tool
extends EditorScript

func _run():
	var models_dir = "res://models/"
	var dir = DirAccess.open("res://")
	if not dir.dir_exists(models_dir):
		dir.make_dir(models_dir)

	create_table(models_dir)
	create_chair(models_dir)
	create_fire_extinguisher(models_dir)
	print("Assets generated.")

func create_table(path: String):
	var root = RigidBody3D.new()
	root.name = "Table"
	
	var wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.08, 0.08, 0.10)
	
	var metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.2, 0.2, 0.2)
	metal_mat.metallic = 0.8
	metal_mat.roughness = 0.2
	
	# Top
	var top = MeshInstance3D.new()
	var top_mesh = BoxMesh.new()
	top_mesh.size = Vector3(2.0, 0.05, 1.0)
	top.mesh = top_mesh
	top.position = Vector3(0, 0.75, 0)
	top.set_surface_override_material(0, wood_mat)
	root.add_child(top)
	top.owner = root
	
	var top_col = CollisionShape3D.new()
	var top_shape = BoxShape3D.new()
	top_shape.size = Vector3(2.0, 0.05, 1.0)
	top_col.shape = top_shape
	top_col.position = Vector3(0, 0.75, 0)
	root.add_child(top_col)
	top_col.owner = root

	# Legs
	for i in range(4):
		var leg = MeshInstance3D.new()
		var leg_mesh = BoxMesh.new()
		leg_mesh.size = Vector3(0.05, 0.75, 0.05)
		leg.mesh = leg_mesh
		leg.set_surface_override_material(0, metal_mat)
		var x = 0.95 if i % 2 == 0 else -0.95
		var z = 0.45 if i < 2 else -0.45
		leg.position = Vector3(x, 0.375, z)
		root.add_child(leg)
		leg.owner = root
		
		var leg_col = CollisionShape3D.new()
		var leg_shape = BoxShape3D.new()
		leg_shape.size = Vector3(0.05, 0.75, 0.05)
		leg_col.shape = leg_shape
		leg_col.position = Vector3(x, 0.375, z)
		root.add_child(leg_col)
		leg_col.owner = root

	var scene = PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, path + "table.tscn")
	root.free()

func create_chair(path: String):
	var root = RigidBody3D.new()
	root.name = "Chair"
	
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
	seat.owner = root
	
	var seat_col = CollisionShape3D.new()
	var seat_shape = BoxShape3D.new()
	seat_shape.size = Vector3(0.5, 0.1, 0.5)
	seat_col.shape = seat_shape
	seat_col.position = Vector3(0, 0.45, 0)
	root.add_child(seat_col)
	seat_col.owner = root

	# Back
	var back = MeshInstance3D.new()
	var back_mesh = BoxMesh.new()
	back_mesh.size = Vector3(0.5, 0.5, 0.1)
	back.mesh = back_mesh
	back.position = Vector3(0, 0.75, -0.2)
	back.set_surface_override_material(0, black_mat)
	root.add_child(back)
	back.owner = root
	
	var back_col = CollisionShape3D.new()
	var back_shape = BoxShape3D.new()
	back_shape.size = Vector3(0.5, 0.5, 0.1)
	back_col.shape = back_shape
	back_col.position = Vector3(0, 0.75, -0.2)
	root.add_child(back_col)
	back_col.owner = root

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
	base_mesh_inst.owner = root

	var base_col = CollisionShape3D.new()
	var base_shape = CylinderShape3D.new()
	base_shape.radius = 0.05
	base_shape.height = 0.4
	base_col.shape = base_shape
	base_col.position = Vector3(0, 0.2, 0)
	root.add_child(base_col)
	base_col.owner = root

	var scene = PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, path + "chair.tscn")
	root.free()

func create_fire_extinguisher(path: String):
	var root = RigidBody3D.new()
	root.name = "FireExtinguisher"
	root.freeze = true # Stick to wall
	
	var red_mat = StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.9, 0.1, 0.1)
	red_mat.metallic = 0.3
	red_mat.roughness = 0.2
	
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
	body.owner = root
	
	var body_col = CollisionShape3D.new()
	var body_shape = CylinderShape3D.new()
	body_shape.radius = 0.1
	body_shape.height = 0.5
	body_col.shape = body_shape
	root.add_child(body_col)
	body_col.owner = root

	# Nozzle
	var nozzle = MeshInstance3D.new()
	var nozzle_mesh = BoxMesh.new()
	nozzle_mesh.size = Vector3(0.05, 0.05, 0.15)
	nozzle.mesh = nozzle_mesh
	nozzle.position = Vector3(0, 0.2, 0.05)
	nozzle.set_surface_override_material(0, black_mat)
	root.add_child(nozzle)
	nozzle.owner = root
	
	var nozzle_col = CollisionShape3D.new()
	var nozzle_shape = BoxShape3D.new()
	nozzle_shape.size = Vector3(0.05, 0.05, 0.15)
	nozzle_col.shape = nozzle_shape
	nozzle_col.position = Vector3(0, 0.2, 0.05)
	root.add_child(nozzle_col)
	nozzle_col.owner = root

	var scene = PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, path + "fire_extinguisher.tscn")
	root.free()
