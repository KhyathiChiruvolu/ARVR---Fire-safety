extends Node3D

func _ready():
	create_room()
	
	# Layout desks
	place_desk_setup(Vector3(-6, 0, -4))
	place_desk_setup(Vector3(-2, 0, -4))
	place_desk_setup(Vector3(2, 0, -4))
	place_desk_setup(Vector3(6, 0, -4))
	
	# Big shared desk in middle
	place_big_table(Vector3(-1, 0, 0))
	
	# Bottom desks
	place_desk_setup(Vector3(-2, 0, 4))
	place_desk_setup(Vector3(2, 0, 4))
	
	# Place Fire Alarm
	place_fire_alarm(Vector3(0, 3.2, -5.7))
	
	# Place Fire Hazards (Fire Triggering Objects)
	place_fire_hazard("Flammable Trash Can", Vector3(-5.2, 0.3, -3.2), true)
	place_fire_hazard("Overheated Workstation", Vector3(2.0, 0.8, -4.0), true)
	place_fire_hazard("Overloaded Power Strip", Vector3(9.2, 0.3, 2.5), true)
	place_fire_hazard("Sparking Coffee Machine", Vector3(-2.0, 0.8, 4.0), false)

func create_room():
	var floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.90, 0.86, 0.78)
	
	var wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.92, 0.89, 0.84)
	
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

	# Walls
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
	var table = generate_table()
	table.position = pos
	add_child(table)
	
	var chair = generate_chair()
	chair.position = pos + Vector3(0, 0.5, 0.8)
	chair.rotation.y = PI
	add_child(chair)

func place_big_table(pos: Vector3):
	var table = generate_table(Vector3(6.0, 0.05, 1.5))
	table.position = pos
	add_child(table)
	
	for i in range(4):
		var chair = generate_chair()
		chair.position = pos + Vector3(-2 + i * 1.3, 0.5, 1.2)
		chair.rotation.y = PI
		add_child(chair)
		
		var chair2 = generate_chair()
		chair2.position = pos + Vector3(-2 + i * 1.3, 0.5, -1.2)
		chair2.rotation.y = 0
		add_child(chair2)

func place_fire_alarm(pos: Vector3):
	var alarm = generate_fire_alarm()
	alarm.position = pos
	add_child(alarm)

func place_fire_hazard(hname: String, pos: Vector3, start_burning: bool):
	var hazard = FireHazard.new()
	hazard.hazard_name = hname
	hazard.is_burning = start_burning
	hazard.position = pos
	
	# Base object visual mesh
	var base_mesh = MeshInstance3D.new()
	var mat = StandardMaterial3D.new()
	if "Trash" in hname:
		var mesh = CylinderMesh.new()
		mesh.bottom_radius = 0.2
		mesh.top_radius = 0.25
		mesh.height = 0.5
		base_mesh.mesh = mesh
		mat.albedo_color = Color(0.2, 0.2, 0.22)
	elif "Power" in hname:
		var mesh = BoxMesh.new()
		mesh.size = Vector3(0.4, 0.1, 0.15)
		base_mesh.mesh = mesh
		mat.albedo_color = Color(0.9, 0.1, 0.1)
	else:
		var mesh = BoxMesh.new()
		mesh.size = Vector3(0.45, 0.35, 0.4)
		base_mesh.mesh = mesh
		mat.albedo_color = Color(0.15, 0.15, 0.18)
		
	base_mesh.set_surface_override_material(0, mat)
	hazard.add_child(base_mesh)
	
	add_child(hazard)

# Procedural Generators

func generate_table(size: Vector3 = Vector3(2.0, 0.05, 1.0)) -> RigidBody3D:
	var root = RigidBody3D.new()
	var wood_mat = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.08, 0.08, 0.10)
	var metal_mat = StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.2, 0.2, 0.2)
	metal_mat.metallic = 0.8
	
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


func generate_fire_alarm() -> StaticBody3D:
	var root = StaticBody3D.new()
	root.name = "FireAlarm"
	
	var red_mat = StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.85, 0.08, 0.08)
	red_mat.roughness = 0.4
	
	var white_mat = StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.95, 0.95, 0.95)
	white_mat.roughness = 0.3
	
	var strobe_mat = StandardMaterial3D.new()
	strobe_mat.albedo_color = Color(1.0, 0.95, 0.6)
	strobe_mat.emission_enabled = true
	strobe_mat.emission = Color(1.0, 0.85, 0.3)
	strobe_mat.emission_energy_multiplier = 2.0
	
	var led_mat = StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.1, 0.9, 0.1)
	led_mat.emission_enabled = true
	led_mat.emission = Color(0.1, 1.0, 0.1)
	led_mat.emission_energy_multiplier = 1.5
	
	var plate = MeshInstance3D.new()
	var plate_mesh = BoxMesh.new()
	plate_mesh.size = Vector3(0.22, 0.28, 0.02)
	plate.mesh = plate_mesh
	plate.position = Vector3(0, 0, 0.01)
	plate.set_surface_override_material(0, white_mat)
	root.add_child(plate)
	
	var body = MeshInstance3D.new()
	var body_mesh = BoxMesh.new()
	body_mesh.size = Vector3(0.18, 0.22, 0.05)
	body.mesh = body_mesh
	body.position = Vector3(0, -0.01, 0.045)
	body.set_surface_override_material(0, red_mat)
	root.add_child(body)
	
	var strobe = MeshInstance3D.new()
	var strobe_mesh = CylinderMesh.new()
	strobe_mesh.bottom_radius = 0.045
	strobe_mesh.top_radius = 0.025
	strobe_mesh.height = 0.06
	strobe.mesh = strobe_mesh
	strobe.position = Vector3(0, 0.13, 0.045)
	strobe.set_surface_override_material(0, strobe_mat)
	root.add_child(strobe)
	
	var grille_mat = StandardMaterial3D.new()
	grille_mat.albedo_color = Color(0.15, 0.05, 0.05)
	for i in range(4):
		var slot = MeshInstance3D.new()
		var slot_mesh = BoxMesh.new()
		slot_mesh.size = Vector3(0.12, 0.008, 0.012)
		slot.mesh = slot_mesh
		slot.position = Vector3(0, 0.02 - i * 0.018, 0.072)
		slot.set_surface_override_material(0, grille_mat)
		root.add_child(slot)
	
	var led = MeshInstance3D.new()
	var led_mesh = CylinderMesh.new()
	led_mesh.bottom_radius = 0.008
	led_mesh.top_radius = 0.008
	led_mesh.height = 0.012
	led.mesh = led_mesh
	led.rotation.x = PI / 2
	led.position = Vector3(0.06, -0.08, 0.072)
	led.set_surface_override_material(0, led_mat)
	root.add_child(led)
	
	var col = CollisionShape3D.new()
	var col_shape = BoxShape3D.new()
	col_shape.size = Vector3(0.22, 0.30, 0.08)
	col.shape = col_shape
	col.position = Vector3(0, 0, 0.04)
	root.add_child(col)
	
	return root
