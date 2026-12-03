class_name ChunkMesher
extends RefCounted

## Builds multi-surface ArrayMesh data (Opaque PBR, Crystal Glass, Aether Water)
## with per-vertex 4-corner Smooth Ambient Occlusion, Colored Voxel GI,
## tangent vectors for normal mapping, and raw collision triangles.

# Face directions: 0=+Y, 1=-Y, 2=+X, 3=-X, 4=+Z, 5=-Z
const NORMALS := [
	Vector3(0, 1, 0),
	Vector3(0, -1, 0),
	Vector3(1, 0, 0),
	Vector3(-1, 0, 0),
	Vector3(0, 0, 1),
	Vector3(0, 0, -1),
]

const TANGENTS := [
	Vector4(1, 0, 0, 1),
	Vector4(1, 0, 0, 1),
	Vector4(0, 0, -1, 1),
	Vector4(0, 0, 1, 1),
	Vector4(1, 0, 0, 1),
	Vector4(-1, 0, 0, 1),
]

# Corner offsets for each face in Clockwise winding order (looking at face from outside)
const FACE_VERTS := [
	# 0: +Y (Top)
	[Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],
	# 1: -Y (Bottom)
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],
	# 2: +X (Right)
	[Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	# 3: -X (Left)
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1), Vector3(0, 0, 0)],
	# 4: +Z (Front)
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1), Vector3(0, 0, 1)],
	# 5: -Z (Back)
	[Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)],
]

const FACE_UVS := [
	Vector2(0, 0),
	Vector2(1, 0),
	Vector2(1, 1),
	Vector2(0, 1),
]

const DIRS := [
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]

# Tangent U and V axes per face for 4-corner smooth AO sampling
const AO_AXES := [
	[Vector3i(1, 0, 0), Vector3i(0, 0, 1)],   # +Y
	[Vector3i(1, 0, 0), Vector3i(0, 0, -1)],  # -Y
	[Vector3i(0, 0, -1), Vector3i(0, -1, 0)], # +X
	[Vector3i(0, 0, 1), Vector3i(0, -1, 0)],  # -X
	[Vector3i(1, 0, 0), Vector3i(0, -1, 0)],  # +Z
	[Vector3i(-1, 0, 0), Vector3i(0, -1, 0)], # -Z
]

# Corner sign pairs matching FACE_VERTS order (0, 1, 2, 3)
const CORNER_SIGNS := [
	Vector2i(-1, -1),
	Vector2i(1, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
]


static func build_chunk_mesh_data(chunk: ChunkData, neighbors: Dictionary = {}) -> Dictionary:
	var op_buf := _make_buf()
	var gl_buf := _make_buf()
	var wa_buf := _make_buf()
	var col_faces := PackedVector3Array()

	for y in range(ChunkData.SIZE_Y):
		for z in range(ChunkData.SIZE_Z):
			for x in range(ChunkData.SIZE_X):
				var bid := chunk.blocks[x + z * ChunkData.SIZE_X + y * ChunkData.LAYER_SIZE]
				if bid == BlockRegistry.Id.AIR:
					continue

				var is_liq := BlockRegistry.is_liquid(bid)
				var is_glass := BlockRegistry.is_transparent_block(bid)

				for dir_idx in range(6):
					var d: Vector3i = DIRS[dir_idx]
					var nx := x + d.x
					var ny := y + d.y
					var nz := z + d.z
					var n_bid := _sample_block(chunk, neighbors, nx, ny, nz)

					if is_liq:
						# Only draw water surface where neighbor is air (top or sides facing air)
						if n_bid != BlockRegistry.Id.AIR:
							continue
					elif is_glass:
						if n_bid == bid or BlockRegistry.is_opaque(n_bid):
							continue
					else:
						if BlockRegistry.is_opaque(n_bid):
							continue

					var buf: Dictionary = wa_buf if is_liq else (gl_buf if is_glass else op_buf)
					var tile_idx := BlockRegistry.get_tile_index(bid, dir_idx)
					var tile_uv2 := Vector2(float(tile_idx % BlockRegistry.ATLAS_COLS), float(tile_idx / BlockRegistry.ATLAS_COLS))

					var base_pos := Vector3(x, y, z)
					var verts: Array = FACE_VERTS[dir_idx]
					var normal: Vector3 = NORMALS[dir_idx]
					var tangent: Vector4 = TANGENTS[dir_idx]

					var u_axis: Vector3i = AO_AXES[dir_idx][0]
					var v_axis: Vector3i = AO_AXES[dir_idx][1]

					var ao_vals: Array[float] = [1.0, 1.0, 1.0, 1.0]
					var col_vals: Array[Color] = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]

					var face_light := _sample_light(chunk, neighbors, nx, ny, nz)

					for c in range(4):
						if is_liq:
							ao_vals[c] = 1.0
							col_vals[c] = face_light
						else:
							var s: Vector2i = CORNER_SIGNS[c]
							var s1_pos := Vector3i(nx, ny, nz) + u_axis * s.x
							var s2_pos := Vector3i(nx, ny, nz) + v_axis * s.y
							var cr_pos := Vector3i(nx, ny, nz) + u_axis * s.x + v_axis * s.y

							var occ1 := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, s1_pos.x, s1_pos.y, s1_pos.z)) else 0
							var occ2 := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, s2_pos.x, s2_pos.y, s2_pos.z)) else 0
							var occ_c := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, cr_pos.x, cr_pos.y, cr_pos.z)) else 0

							var occ_level := 3 if (occ1 == 1 and occ2 == 1) else (occ1 + occ2 + occ_c)
							ao_vals[c] = 1.0 - float(occ_level) * 0.19

							# Smooth 4-tap colored light interpolation around the vertex
							var l0 := face_light
							var l1 := _sample_light(chunk, neighbors, s1_pos.x, s1_pos.y, s1_pos.z) if occ1 == 0 else face_light
							var l2 := _sample_light(chunk, neighbors, s2_pos.x, s2_pos.y, s2_pos.z) if occ2 == 0 else face_light
							var l3 := _sample_light(chunk, neighbors, cr_pos.x, cr_pos.y, cr_pos.z) if occ_c == 0 else face_light
							var avg_l := (l0 + l1 + l2 + l3) * 0.25
							col_vals[c] = Color(avg_l.r, avg_l.g, avg_l.b, ao_vals[c])

					var v_base: int = buf["verts"].size()
					for c in range(4):
						buf["verts"].append(base_pos + verts[c])
						buf["normals"].append(normal)
						buf["tangents"].append(tangent.x)
						buf["tangents"].append(tangent.y)
						buf["tangents"].append(tangent.z)
						buf["tangents"].append(tangent.w)
						buf["uvs"].append(FACE_UVS[c])
						buf["uv2s"].append(tile_uv2)
						buf["colors"].append(col_vals[c])

					# Flip diagonal when AO favors opposite split to eliminate shading creases
					if ao_vals[0] + ao_vals[2] > ao_vals[1] + ao_vals[3]:
						buf["indices"].append(v_base + 0)
						buf["indices"].append(v_base + 1)
						buf["indices"].append(v_base + 2)
						buf["indices"].append(v_base + 0)
						buf["indices"].append(v_base + 2)
						buf["indices"].append(v_base + 3)
					else:
						buf["indices"].append(v_base + 1)
						buf["indices"].append(v_base + 2)
						buf["indices"].append(v_base + 3)
						buf["indices"].append(v_base + 1)
						buf["indices"].append(v_base + 3)
						buf["indices"].append(v_base + 0)

					# Solid blocks contribute directly to raw trimesh collision
					if not is_liq:
						var p0: Vector3 = base_pos + verts[0]
						var p1: Vector3 = base_pos + verts[1]
						var p2: Vector3 = base_pos + verts[2]
						var p3: Vector3 = base_pos + verts[3]
						col_faces.append(p0)
						col_faces.append(p1)
						col_faces.append(p2)
						col_faces.append(p0)
						col_faces.append(p2)
						col_faces.append(p3)

	return {
		"opaque": _finalize_arrays(op_buf),
		"glass": _finalize_arrays(gl_buf),
		"water": _finalize_arrays(wa_buf),
		"collision": col_faces,
	}


static func _make_buf() -> Dictionary:
	return {
		"verts": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"tangents": PackedFloat32Array(),
		"uvs": PackedVector2Array(),
		"uv2s": PackedVector2Array(),
		"colors": PackedColorArray(),
		"indices": PackedInt32Array(),
	}


static func _finalize_arrays(buf: Dictionary) -> Array:
	if buf["verts"].is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf["verts"]
	arrays[Mesh.ARRAY_NORMAL] = buf["normals"]
	arrays[Mesh.ARRAY_TANGENT] = buf["tangents"]
	arrays[Mesh.ARRAY_TEX_UV] = buf["uvs"]
	arrays[Mesh.ARRAY_TEX_UV2] = buf["uv2s"]
	arrays[Mesh.ARRAY_COLOR] = buf["colors"]
	arrays[Mesh.ARRAY_INDEX] = buf["indices"]
	return arrays


static func _sample_block(chunk: ChunkData, neighbors: Dictionary, x: int, y: int, z: int) -> int:
	if y < 0 or y >= ChunkData.SIZE_Y:
		return BlockRegistry.Id.AIR
	if x >= 0 and x < ChunkData.SIZE_X and z >= 0 and z < ChunkData.SIZE_Z:
		return chunk.blocks[x + z * ChunkData.SIZE_X + y * ChunkData.LAYER_SIZE]

	var dx := 0
	var dz := 0
	var lx := x
	var lz := z
	if x < 0:
		dx = -1
		lx = x + ChunkData.SIZE_X
	elif x >= ChunkData.SIZE_X:
		dx = 1
		lx = x - ChunkData.SIZE_X
	if z < 0:
		dz = -1
		lz = z + ChunkData.SIZE_Z
	elif z >= ChunkData.SIZE_Z:
		dz = 1
		lz = z - ChunkData.SIZE_Z

	var key := Vector2i(dx, dz)
	if neighbors.has(key):
		var nb: ChunkData = neighbors[key]
		return nb.get_block(lx, y, lz)
	return BlockRegistry.Id.AIR


static func _sample_light(chunk: ChunkData, neighbors: Dictionary, x: int, y: int, z: int) -> Color:
	if y < 0:
		return Color(0.05, 0.08, 0.14, 1.0)
	if y >= ChunkData.SIZE_Y:
		return Color(0.42, 0.50, 0.62, 1.0)
	if x >= 0 and x < ChunkData.SIZE_X and z >= 0 and z < ChunkData.SIZE_Z:
		return chunk.get_light_color(x, y, z)

	var dx := 0
	var dz := 0
	var lx := x
	var lz := z
	if x < 0:
		dx = -1
		lx = x + ChunkData.SIZE_X
	elif x >= ChunkData.SIZE_X:
		dx = 1
		lx = x - ChunkData.SIZE_X
	if z < 0:
		dz = -1
		lz = z + ChunkData.SIZE_Z
	elif z >= ChunkData.SIZE_Z:
		dz = 1
		lz = z - ChunkData.SIZE_Z

	var key := Vector2i(dx, dz)
	if neighbors.has(key):
		var nb: ChunkData = neighbors[key]
		return nb.get_light_color(lx, y, lz)
	return Color(0.35, 0.42, 0.54, 1.0)
