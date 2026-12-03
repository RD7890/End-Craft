class_name ChunkMesher
extends RefCounted

## Fast Greedy Mesher for 16x64x16 chunks.
## Merges coplanar adjacent faces sharing identical block type, quantized light,
## and ambient occlusion signature into large tiled quads (cutting triangles by ~10x).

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

const DIRS := [
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]


static func build_chunk_mesh_data(chunk: ChunkData, neighbors: Dictionary = {}, build_collision: bool = true) -> Dictionary:
	var op_buf := _make_buf()
	var gl_buf := _make_buf()
	var wa_buf := _make_buf()
	var col_faces := PackedVector3Array()

	# Greedy pass per face direction
	for dir_idx in range(6):
		_greedy_pass_dir(chunk, neighbors, dir_idx, op_buf, gl_buf, wa_buf, col_faces, build_collision)

	return {
		"opaque": _finalize_arrays(op_buf),
		"glass": _finalize_arrays(gl_buf),
		"water": _finalize_arrays(wa_buf),
		"collision": col_faces,
	}


static func _greedy_pass_dir(
	chunk: ChunkData,
	neighbors: Dictionary,
	dir_idx: int,
	op_buf: Dictionary,
	gl_buf: Dictionary,
	wa_buf: Dictionary,
	col_faces: PackedVector3Array,
	build_collision: bool
) -> void:
	var d: Vector3i = DIRS[dir_idx]
	# Determine slice axis (s_dim) and 2D plane axes (u_dim, v_dim)
	var s_dim: int
	var u_dim: int
	var v_dim: int
	if dir_idx <= 1:
		s_dim = ChunkData.SIZE_Y
		u_dim = ChunkData.SIZE_X
		v_dim = ChunkData.SIZE_Z
	elif dir_idx <= 3:
		s_dim = ChunkData.SIZE_X
		u_dim = ChunkData.SIZE_Z
		v_dim = ChunkData.SIZE_Y
	else:
		s_dim = ChunkData.SIZE_Z
		u_dim = ChunkData.SIZE_X
		v_dim = ChunkData.SIZE_Y

	var mask := PackedInt64Array()
	mask.resize(u_dim * v_dim)
	var ao_mask := PackedInt32Array()
	ao_mask.resize(u_dim * v_dim)
	var col_mask := PackedInt32Array()
	col_mask.resize(u_dim * v_dim)

	for s in range(s_dim):
		mask.fill(0)
		var any_face := false

		for v in range(v_dim):
			for u in range(u_dim):
				var bx: int
				var by: int
				var bz: int
				if dir_idx <= 1:
					bx = u; by = s; bz = v
				elif dir_idx <= 3:
					bx = s; by = v; bz = u
				else:
					bx = u; by = v; bz = s

				var bid := chunk.blocks[bx + bz * ChunkData.SIZE_X + by * ChunkData.LAYER_SIZE]
				if bid == BlockRegistry.Id.AIR:
					continue

				var nx := bx + d.x
				var ny := by + d.y
				var nz := bz + d.z
				var n_bid := _sample_block(chunk, neighbors, nx, ny, nz)

				var is_liq := BlockRegistry.is_liquid(bid)
				var is_glass := BlockRegistry.is_transparent_block(bid)

				if is_liq:
					if n_bid != BlockRegistry.Id.AIR:
						continue
				elif is_glass:
					if n_bid == bid or BlockRegistry.is_opaque(n_bid):
						continue
				else:
					if BlockRegistry.is_opaque(n_bid):
						continue

				var l_packed := _sample_packed_light(chunk, neighbors, nx, ny, nz)
				# Quantize light slightly (3-bit per channel) so uniform sunlight merges aggressively
				var lr := (l_packed >> 1) & 7
				var lg := (l_packed >> 5) & 7
				var lb := (l_packed >> 9) & 7
				var lsky := (l_packed >> 13) & 7
				var lq := lr | (lg << 3) | (lb << 6) | (lsky << 9)

				var ao_pack := 0xFF
				if not is_liq:
					ao_pack = _compute_face_ao_packed(chunk, neighbors, dir_idx, nx, ny, nz)

				var cell := v * u_dim + u
				mask[cell] = int(bid) | (int(lq) << 8) | (int(ao_pack) << 24)
				ao_mask[cell] = ao_pack
				col_mask[cell] = l_packed
				any_face = true

		if not any_face:
			continue

		# Greedy rectangle merge over (u, v)
		for v in range(v_dim):
			var u := 0
			while u < u_dim:
				var cell := v * u_dim + u
				var key := mask[cell]
				if key == 0:
					u += 1
					continue

				var w := 1
				while u + w < u_dim and mask[v * u_dim + u + w] == key:
					w += 1

				var h := 1
				while v + h < v_dim:
					var row_ok := true
					var row_off := (v + h) * u_dim + u
					for k in range(w):
						if mask[row_off + k] != key:
							row_ok = false
							break
					if not row_ok:
						break
					h += 1

				# Clear merged cells
				for dv in range(h):
					var row_off := (v + dv) * u_dim + u
					for du in range(w):
						mask[row_off + du] = 0

				var bid := int(key & 0xFF)
				var ao_pack := ao_mask[cell]
				var l_packed := col_mask[cell]
				_emit_greedy_quad(dir_idx, s, u, v, w, h, bid, ao_pack, l_packed, op_buf, gl_buf, wa_buf, col_faces, build_collision)
				u += w


static func _emit_greedy_quad(
	dir_idx: int,
	s: int,
	u: int,
	v: int,
	w: int,
	h: int,
	bid: int,
	ao_pack: int,
	l_packed: int,
	op_buf: Dictionary,
	gl_buf: Dictionary,
	wa_buf: Dictionary,
	col_faces: PackedVector3Array,
	build_collision: bool
) -> void:
	var is_liq := BlockRegistry.is_liquid(bid)
	var is_glass := BlockRegistry.is_transparent_block(bid)
	var buf: Dictionary = wa_buf if is_liq else (gl_buf if is_glass else op_buf)

	var r := float(l_packed & 15) / 15.0
	var g := float((l_packed >> 4) & 15) / 15.0
	var b := float((l_packed >> 8) & 15) / 15.0
	var sky := float((l_packed >> 12) & 15) / 15.0
	var lcol := Color(maxf(r, sky * 0.45), maxf(g, sky * 0.48), maxf(b, sky * 0.52), 1.0)

	var ao0 := 1.0 - float(ao_pack & 3) * 0.16
	var ao1 := 1.0 - float((ao_pack >> 2) & 3) * 0.16
	var ao2 := 1.0 - float((ao_pack >> 4) & 3) * 0.16
	var ao3 := 1.0 - float((ao_pack >> 6) & 3) * 0.16

	var tile_idx := BlockRegistry.get_tile_index(bid, dir_idx)
	var tile_uv2 := Vector2(float(tile_idx % BlockRegistry.ATLAS_COLS), float(tile_idx / BlockRegistry.ATLAS_COLS))
	var normal: Vector3 = NORMALS[dir_idx]
	var tangent: Vector4 = TANGENTS[dir_idx]

	var p0 := Vector3.ZERO
	var p1 := Vector3.ZERO
	var p2 := Vector3.ZERO
	var p3 := Vector3.ZERO
	var uv0 := Vector2(0, 0)
	var uv1 := Vector2(float(w), 0)
	var uv2 := Vector2(float(w), float(h))
	var uv3 := Vector2(0, float(h))

	# Exact clockwise front-face corner positions matching FACE_VERTS orientation
	match dir_idx:
		0: # +Y (u=X, v=Z)
			var fy := float(s + 1)
			p0 = Vector3(u, fy, v)
			p1 = Vector3(u + w, fy, v)
			p2 = Vector3(u + w, fy, v + h)
			p3 = Vector3(u, fy, v + h)
		1: # -Y (u=X, v=Z)
			var fy := float(s)
			p0 = Vector3(u, fy, v + h)
			p1 = Vector3(u + w, fy, v + h)
			p2 = Vector3(u + w, fy, v)
			p3 = Vector3(u, fy, v)
		2: # +X (u=Z, v=Y)
			var fx := float(s + 1)
			p0 = Vector3(fx, v + h, u + w)
			p1 = Vector3(fx, v + h, u)
			p2 = Vector3(fx, v, u)
			p3 = Vector3(fx, v, u + w)
		3: # -X (u=Z, v=Y)
			var fx := float(s)
			p0 = Vector3(fx, v + h, u)
			p1 = Vector3(fx, v + h, u + w)
			p2 = Vector3(fx, v, u + w)
			p3 = Vector3(fx, v, u)
		4: # +Z (u=X, v=Y)
			var fz := float(s + 1)
			p0 = Vector3(u, v + h, fz)
			p1 = Vector3(u + w, v + h, fz)
			p2 = Vector3(u + w, v, fz)
			p3 = Vector3(u, v, fz)
		5: # -Z (u=X, v=Y)
			var fz := float(s)
			p0 = Vector3(u + w, v + h, fz)
			p1 = Vector3(u, v + h, fz)
			p2 = Vector3(u, v, fz)
			p3 = Vector3(u + w, v, fz)

	var v_base: int = buf["verts"].size()
	var pts := [p0, p1, p2, p3]
	var uvs := [uv0, uv1, uv2, uv3]
	var aos := [ao0, ao1, ao2, ao3]

	for c in range(4):
		buf["verts"].append(pts[c])
		buf["normals"].append(normal)
		buf["tangents"].append(tangent.x)
		buf["tangents"].append(tangent.y)
		buf["tangents"].append(tangent.z)
		buf["tangents"].append(tangent.w)
		buf["uvs"].append(uvs[c])
		buf["uv2s"].append(tile_uv2)
		buf["colors"].append(Color(lcol.r, lcol.g, lcol.b, aos[c]))

	if ao0 + ao2 > ao1 + ao3:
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

	if build_collision and not is_liq:
		col_faces.append(p0)
		col_faces.append(p1)
		col_faces.append(p2)
		col_faces.append(p0)
		col_faces.append(p2)
		col_faces.append(p3)


static func _compute_face_ao_packed(chunk: ChunkData, neighbors: Dictionary, dir_idx: int, nx: int, ny: int, nz: int) -> int:
	# Corner occlusion checks for the 4 corners of the face
	var u_ax: Vector3i
	var v_ax: Vector3i
	match dir_idx:
		0: u_ax = Vector3i(1, 0, 0); v_ax = Vector3i(0, 0, 1)
		1: u_ax = Vector3i(1, 0, 0); v_ax = Vector3i(0, 0, -1)
		2: u_ax = Vector3i(0, 0, -1); v_ax = Vector3i(0, -1, 0)
		3: u_ax = Vector3i(0, 0, 1); v_ax = Vector3i(0, -1, 0)
		4: u_ax = Vector3i(1, 0, 0); v_ax = Vector3i(0, -1, 0)
		_: u_ax = Vector3i(-1, 0, 0); v_ax = Vector3i(0, -1, 0)

	var signs := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
	var packed := 0
	for c in range(4):
		var s: Vector2i = signs[c]
		var p1 := Vector3i(nx, ny, nz) + u_ax * s.x
		var p2 := Vector3i(nx, ny, nz) + v_ax * s.y
		var pc := Vector3i(nx, ny, nz) + u_ax * s.x + v_ax * s.y
		var o1 := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, p1.x, p1.y, p1.z)) else 0
		var o2 := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, p2.x, p2.y, p2.z)) else 0
		var oc := 1 if BlockRegistry.is_opaque(_sample_block(chunk, neighbors, pc.x, pc.y, pc.z)) else 0
		var lvl := 3 if (o1 == 1 and o2 == 1) else (o1 + o2 + oc)
		packed |= (lvl & 3) << (c * 2)
	return packed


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
		dx = -1; lx = x + ChunkData.SIZE_X
	elif x >= ChunkData.SIZE_X:
		dx = 1; lx = x - ChunkData.SIZE_X
	if z < 0:
		dz = -1; lz = z + ChunkData.SIZE_Z
	elif z >= ChunkData.SIZE_Z:
		dz = 1; lz = z - ChunkData.SIZE_Z

	var key := Vector2i(dx, dz)
	if neighbors.has(key):
		var nb: ChunkData = neighbors[key]
		return nb.get_block(lx, y, lz)
	return BlockRegistry.Id.AIR


static func _sample_packed_light(chunk: ChunkData, neighbors: Dictionary, x: int, y: int, z: int) -> int:
	if y < 0:
		return 0
	if y >= ChunkData.SIZE_Y:
		return 15 << 12
	if x >= 0 and x < ChunkData.SIZE_X and z >= 0 and z < ChunkData.SIZE_Z:
		return chunk.get_packed_light(x, y, z)

	var dx := 0
	var dz := 0
	var lx := x
	var lz := z
	if x < 0:
		dx = -1; lx = x + ChunkData.SIZE_X
	elif x >= ChunkData.SIZE_X:
		dx = 1; lx = x - ChunkData.SIZE_X
	if z < 0:
		dz = -1; lz = z + ChunkData.SIZE_Z
	elif z >= ChunkData.SIZE_Z:
		dz = 1; lz = z - ChunkData.SIZE_Z

	var key := Vector2i(dx, dz)
	if neighbors.has(key):
		var nb: ChunkData = neighbors[key]
		return nb.get_packed_light(lx, y, lz)
	return 14 << 12
