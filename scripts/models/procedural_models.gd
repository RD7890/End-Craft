class_name ProceduralModels
extends RefCounted

## Builds procedural 3D models (tools, creatures, pickups, selection outline)
## using SurfaceTool and PBR materials with HDR emission.


static func _make_pbr_mat(col: Color, rough: float = 0.4, metal: float = 0.2, emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_energy > 0.01:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_energy
	return m


static func _add_box_to_st(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var corners := [
		center + Vector3(-h.x, -h.y, -h.z), # 0
		center + Vector3(h.x, -h.y, -h.z),  # 1
		center + Vector3(h.x, h.y, -h.z),   # 2
		center + Vector3(-h.x, h.y, -h.z),  # 3
		center + Vector3(-h.x, -h.y, h.z),  # 4
		center + Vector3(h.x, -h.y, h.z),   # 5
		center + Vector3(h.x, h.y, h.z),    # 6
		center + Vector3(-h.x, h.y, h.z),   # 7
	]
	var faces := [
		[3, 2, 6, 7, Vector3(0, 1, 0)],   # +Y
		[4, 5, 1, 0, Vector3(0, -1, 0)],  # -Y
		[6, 2, 1, 5, Vector3(1, 0, 0)],   # +X
		[3, 7, 4, 0, Vector3(-1, 0, 0)],  # -X
		[7, 6, 5, 4, Vector3(0, 0, 1)],   # +Z
		[2, 3, 0, 1, Vector3(0, 0, -1)],  # -Z
	]
	for f in faces:
		st.set_normal(f[4])
		st.set_color(color)
		st.add_vertex(corners[f[0]])
		st.add_vertex(corners[f[1]])
		st.add_vertex(corners[f[2]])
		st.add_vertex(corners[f[0]])
		st.add_vertex(corners[f[2]])
		st.add_vertex(corners[f[3]])


static func create_prism_pickaxe() -> Node3D:
	var root := Node3D.new()
	root.name = "PrismPickaxe"

	# Obsidian / Star-Gold Handle
	var handle_st := SurfaceTool.new()
	handle_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(handle_st, Vector3(0, -0.05, 0), Vector3(0.055, 0.56, 0.055), Color(0.18, 0.16, 0.24))
	_add_box_to_st(handle_st, Vector3(0, -0.28, 0), Vector3(0.075, 0.08, 0.075), Color(0.95, 0.78, 0.25))
	_add_box_to_st(handle_st, Vector3(0, 0.22, 0), Vector3(0.09, 0.09, 0.09), Color(0.95, 0.78, 0.25))
	var handle_mi := MeshInstance3D.new()
	handle_mi.mesh = handle_st.commit()
	var h_mat := _make_pbr_mat(Color.WHITE, 0.3, 0.7)
	h_mat.vertex_color_use_as_albedo = true
	handle_mi.material_override = h_mat
	root.add_child(handle_mi)

	# Glowing Crystal Pick Head
	var head_st := SurfaceTool.new()
	head_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(head_st, Vector3(0, 0.24, 0), Vector3(0.07, 0.08, 0.36), Color(0.25, 0.94, 1.0))
	_add_box_to_st(head_st, Vector3(0, 0.20, 0.21), Vector3(0.05, 0.06, 0.12), Color(0.55, 0.98, 1.0))
	_add_box_to_st(head_st, Vector3(0, 0.20, -0.21), Vector3(0.05, 0.06, 0.12), Color(0.55, 0.98, 1.0))
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = head_st.commit()
	var c_mat := _make_pbr_mat(Color(0.32, 0.95, 1.0), 0.12, 0.35, 2.2)
	head_mi.material_override = c_mat
	root.add_child(head_mi)

	return root


static func create_grapple_cannon() -> Node3D:
	var root := Node3D.new()
	root.name = "GrappleCannon"

	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(body_st, Vector3(0, 0, -0.10), Vector3(0.11, 0.12, 0.42), Color(0.20, 0.22, 0.30))
	_add_box_to_st(body_st, Vector3(0, -0.10, 0.04), Vector3(0.07, 0.16, 0.08), Color(0.15, 0.14, 0.20))
	_add_box_to_st(body_st, Vector3(0.06, 0.03, -0.18), Vector3(0.03, 0.05, 0.26), Color(0.85, 0.72, 0.28))
	_add_box_to_st(body_st, Vector3(-0.06, 0.03, -0.18), Vector3(0.03, 0.05, 0.26), Color(0.85, 0.72, 0.28))
	var body_mi := MeshInstance3D.new()
	body_mi.mesh = body_st.commit()
	var b_mat := _make_pbr_mat(Color.WHITE, 0.28, 0.85)
	b_mat.vertex_color_use_as_albedo = true
	body_mi.material_override = b_mat
	root.add_child(body_mi)

	# Floating violet Aether core inside rails
	var core := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.07, 0.07, 0.14)
	core.mesh = pm
	core.position = Vector3(0, 0.04, -0.22)
	core.rotation_degrees.x = 90
	core.material_override = _make_pbr_mat(Color(0.76, 0.36, 1.0), 0.1, 0.3, 2.8)
	root.add_child(core)

	return root


static func create_star_blade() -> Node3D:
	var root := Node3D.new()
	root.name = "StarBlade"

	var hilt_st := SurfaceTool.new()
	hilt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(hilt_st, Vector3(0, -0.16, 0), Vector3(0.05, 0.20, 0.05), Color(0.22, 0.18, 0.28))
	_add_box_to_st(hilt_st, Vector3(0, -0.05, 0), Vector3(0.20, 0.045, 0.07), Color(1.0, 0.80, 0.25))
	var hilt_mi := MeshInstance3D.new()
	hilt_mi.mesh = hilt_st.commit()
	var h_mat := _make_pbr_mat(Color.WHITE, 0.22, 0.88)
	h_mat.vertex_color_use_as_albedo = true
	hilt_mi.material_override = h_mat
	root.add_child(hilt_mi)

	var blade_st := SurfaceTool.new()
	blade_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(blade_st, Vector3(0, 0.24, 0), Vector3(0.075, 0.54, 0.028), Color(1.0, 0.86, 0.38))
	_add_box_to_st(blade_st, Vector3(0, 0.54, 0), Vector3(0.045, 0.09, 0.022), Color(1.0, 0.96, 0.72))
	var blade_mi := MeshInstance3D.new()
	blade_mi.mesh = blade_st.commit()
	blade_mi.material_override = _make_pbr_mat(Color(1.0, 0.86, 0.35), 0.12, 0.75, 2.0)
	root.add_child(blade_mi)

	return root


static func create_held_block(block_id: int) -> Node3D:
	var root := Node3D.new()
	var bdata := BlockRegistry.get_block(block_id)
	var col: Color = bdata.get("color", Color.WHITE)
	var light: Color = bdata.get("light", Color.BLACK)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.28, 0.28)
	mi.mesh = box
	var emit := 1.8 if maxf(light.r, maxf(light.g, light.b)) > 0.1 else 0.0
	mi.material_override = _make_pbr_mat(col, 0.32, 0.25, emit)
	root.add_child(mi)
	return root


static func create_pickup_mesh(block_id: int) -> Node3D:
	var root := Node3D.new()
	var bdata := BlockRegistry.get_block(block_id)
	var col: Color = bdata.get("color", Color.WHITE)
	var light: Color = bdata.get("light", Color.BLACK)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.30, 0.30, 0.30)
	mi.mesh = box
	var emit := 1.6 if maxf(light.r, maxf(light.g, light.b)) > 0.1 else 0.15
	mi.material_override = _make_pbr_mat(col, 0.25, 0.35, emit)
	root.add_child(mi)
	return root


static func create_aether_wisp() -> Node3D:
	var root := Node3D.new()
	root.name = "AetherWisp"

	var core := MeshInstance3D.new()
	core.name = "Core"
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 10
	sphere.rings = 6
	core.mesh = sphere
	core.material_override = _make_pbr_mat(Color(0.35, 0.96, 1.0), 0.1, 0.2, 3.2)
	root.add_child(core)

	var ring1 := MeshInstance3D.new()
	ring1.name = "Ring1"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.40
	torus.rings = 16
	torus.ring_segments = 6
	ring1.mesh = torus
	ring1.material_override = _make_pbr_mat(Color(0.72, 0.42, 1.0), 0.2, 0.6, 1.8)
	root.add_child(ring1)

	var ring2 := MeshInstance3D.new()
	ring2.name = "Ring2"
	ring2.mesh = torus
	ring2.rotation_degrees = Vector3(65, 35, 0)
	ring2.material_override = _make_pbr_mat(Color(0.30, 0.95, 0.85), 0.2, 0.6, 1.8)
	root.add_child(ring2)

	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 0.92, 1.0)
	light.light_energy = 1.8
	light.omni_range = 10.0
	root.add_child(light)

	return root


static func create_void_golem() -> Node3D:
	var root := Node3D.new()
	root.name = "VoidGolem"

	# Torso & Armor
	var torso_st := SurfaceTool.new()
	torso_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(torso_st, Vector3(0, 1.25, 0), Vector3(0.85, 0.90, 0.50), Color(0.18, 0.19, 0.26))
	_add_box_to_st(torso_st, Vector3(0, 1.28, 0.26), Vector3(0.28, 0.28, 0.06), Color(0.75, 0.28, 1.0))
	var torso := MeshInstance3D.new()
	torso.name = "Torso"
	torso.mesh = torso_st.commit()
	var armor_mat := _make_pbr_mat(Color.WHITE, 0.38, 0.65)
	armor_mat.vertex_color_use_as_albedo = true
	torso.material_override = armor_mat
	root.add_child(torso)

	# Glowing chest core
	var core := MeshInstance3D.new()
	core.name = "Core"
	var cm := BoxMesh.new()
	cm.size = Vector3(0.24, 0.24, 0.56)
	core.mesh = cm
	core.position = Vector3(0, 1.28, 0)
	core.material_override = _make_pbr_mat(Color(0.85, 0.35, 1.0), 0.1, 0.2, 2.8)
	root.add_child(core)

	# Head + Visor
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.92, 0)
	var head_mi := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.50, 0.46, 0.46)
	head_mi.mesh = hm
	head_mi.material_override = _make_pbr_mat(Color(0.20, 0.22, 0.30), 0.35, 0.6)
	head.add_child(head_mi)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.38, 0.10, 0.06)
	visor.mesh = vm
	visor.position = Vector3(0, 0.02, 0.24)
	visor.material_override = _make_pbr_mat(Color(0.25, 0.95, 1.0), 0.1, 0.2, 3.0)
	head.add_child(visor)
	root.add_child(head)

	# Articulated Arms & Legs
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.28, 0.85, 0.28)
	var limb_mat := _make_pbr_mat(Color(0.22, 0.24, 0.32), 0.42, 0.55)

	var left_arm := MeshInstance3D.new()
	left_arm.name = "LeftArm"
	left_arm.mesh = arm_mesh
	left_arm.position = Vector3(-0.62, 1.22, 0)
	left_arm.material_override = limb_mat
	root.add_child(left_arm)

	var right_arm := MeshInstance3D.new()
	right_arm.name = "RightArm"
	right_arm.mesh = arm_mesh
	right_arm.position = Vector3(0.62, 1.22, 0)
	right_arm.material_override = limb_mat
	root.add_child(right_arm)

	var leg_mesh := BoxMesh.new()
	leg_mesh.size = Vector3(0.30, 0.72, 0.32)

	var left_leg := MeshInstance3D.new()
	left_leg.name = "LeftLeg"
	left_leg.mesh = leg_mesh
	left_leg.position = Vector3(-0.22, 0.38, 0)
	left_leg.material_override = limb_mat
	root.add_child(left_leg)

	var right_leg := MeshInstance3D.new()
	right_leg.name = "RightLeg"
	right_leg.mesh = leg_mesh
	right_leg.position = Vector3(0.22, 0.38, 0)
	right_leg.material_override = limb_mat
	root.add_child(right_leg)

	return root


static func create_block_outline() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var s := 0.506
	var c := Vector3(0.5, 0.5, 0.5)
	var corners := [
		c + Vector3(-s, -s, -s), c + Vector3(s, -s, -s),
		c + Vector3(s, s, -s), c + Vector3(-s, s, -s),
		c + Vector3(-s, -s, s), c + Vector3(s, -s, s),
		c + Vector3(s, s, s), c + Vector3(-s, s, s),
	]
	var edges := [
		[0, 1], [1, 2], [2, 3], [3, 0],
		[4, 5], [5, 6], [6, 7], [7, 4],
		[0, 4], [1, 5], [2, 6], [3, 7],
	]
	for e in edges:
		st.add_vertex(corners[e[0]])
		st.add_vertex(corners[e[1]])

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.96, 1.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
