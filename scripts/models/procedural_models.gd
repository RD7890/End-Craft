class_name ProceduralModels
extends RefCounted

## Builds clean Minecraft-style 3D held tools (Pickaxe, Sword, Shovel),
## held blocks, 3D drops, and block selection outline.


static func _make_mat(col: Color, rough: float = 0.5, metal: float = 0.1, emit_energy: float = 0.0) -> StandardMaterial3D:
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
		center + Vector3(-h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z),
		center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z),
		center + Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[3, 2, 6, 7, Vector3(0, 1, 0)],
		[4, 5, 1, 0, Vector3(0, -1, 0)],
		[6, 2, 1, 5, Vector3(1, 0, 0)],
		[3, 7, 4, 0, Vector3(-1, 0, 0)],
		[7, 6, 5, 4, Vector3(0, 0, 1)],
		[2, 3, 0, 1, Vector3(0, 0, -1)],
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


static func create_pickaxe() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(st, Vector3(0, -0.04, 0), Vector3(0.05, 0.52, 0.05), Color(0.48, 0.30, 0.15))
	_add_box_to_st(st, Vector3(0, 0.22, 0), Vector3(0.06, 0.07, 0.34), Color(0.28, 0.88, 0.94))
	_add_box_to_st(st, Vector3(0, 0.18, 0.19), Vector3(0.05, 0.06, 0.10), Color(0.24, 0.78, 0.86))
	_add_box_to_st(st, Vector3(0, 0.18, -0.19), Vector3(0.05, 0.06, 0.10), Color(0.24, 0.78, 0.86))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _make_mat(Color.WHITE, 0.4, 0.2)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	root.add_child(mi)
	return root


static func create_sword() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(st, Vector3(0, -0.16, 0), Vector3(0.05, 0.18, 0.05), Color(0.45, 0.28, 0.14))
	_add_box_to_st(st, Vector3(0, -0.06, 0), Vector3(0.18, 0.045, 0.065), Color(0.22, 0.65, 0.72))
	_add_box_to_st(st, Vector3(0, 0.22, 0), Vector3(0.07, 0.50, 0.028), Color(0.32, 0.90, 0.96))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _make_mat(Color.WHITE, 0.3, 0.35)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	root.add_child(mi)
	return root


static func create_shovel() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_to_st(st, Vector3(0, -0.06, 0), Vector3(0.05, 0.46, 0.05), Color(0.48, 0.30, 0.15))
	_add_box_to_st(st, Vector3(0, 0.22, 0), Vector3(0.14, 0.16, 0.04), Color(0.82, 0.84, 0.88))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _make_mat(Color.WHITE, 0.35, 0.6)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	root.add_child(mi)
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
	var emit := 1.4 if maxf(light.r, maxf(light.g, light.b)) > 0.1 else 0.0
	mi.material_override = _make_mat(col, 0.65, 0.05, emit)
	root.add_child(mi)
	return root


static func create_pickup_mesh(block_id: int) -> Node3D:
	var root := Node3D.new()
	var bdata := BlockRegistry.get_block(block_id)
	var col: Color = bdata.get("color", Color.WHITE)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.28, 0.28)
	mi.mesh = box
	mi.material_override = _make_mat(col, 0.7, 0.0, 0.0)
	root.add_child(mi)
	return root


static func create_block_outline() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var s := 0.504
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
	mat.albedo_color = Color(0.1, 0.1, 0.1, 0.9)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
