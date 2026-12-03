class_name VoxelWorld
extends Node3D

## High-FPS Chunk Manager: greedy-meshed ArrayMesh chunks streamed via WorkerThreadPool,
## near-player physics collision only, DDA raycasting, and lightweight 3D drops.

signal block_broken(world_pos: Vector3i, block_id: int)
signal block_placed(world_pos: Vector3i, block_id: int)

@export var render_distance: int = 3

var generator: WorldGenerator
var chunks: Dictionary = {} # Vector2i -> ChunkData
var chunk_nodes: Dictionary = {} # Vector2i -> Node3D
var pending_tasks: Dictionary = {} # Vector2i -> int
var completed_results: Array[Dictionary] = []
var _results_mutex := Mutex.new()

var opaque_material: ShaderMaterial
var glass_material: ShaderMaterial
var water_material: ShaderMaterial

var active_drops: Array[Dictionary] = []
var active_debris: Array[Dictionary] = []
var _drop_container: Node3D
var _player_chunk := Vector2i(999999, 999999)


func _ready() -> void:
	BlockRegistry.ensure_init()
	PBRAtlasGenerator.ensure_generated()
	generator = WorldGenerator.new(202607)

	_setup_materials()

	_drop_container = Node3D.new()
	_drop_container.name = "WorldDropsAndDebris"
	add_child(_drop_container)

	for dx in range(-1, 2):
		for dz in range(-1, 2):
			_build_chunk_sync(Vector2i(dx, dz), true)


func _setup_materials() -> void:
	var voxel_shader := load("res://shaders/voxel_rtx.gdshader") as Shader
	opaque_material = ShaderMaterial.new()
	opaque_material.shader = voxel_shader
	opaque_material.set_shader_parameter("albedo_atlas", PBRAtlasGenerator.albedo_tex)
	opaque_material.set_shader_parameter("normal_atlas", PBRAtlasGenerator.normal_tex)
	opaque_material.set_shader_parameter("rme_atlas", PBRAtlasGenerator.rme_tex)

	var glass_shader := load("res://shaders/voxel_glass_rtx.gdshader") as Shader
	glass_material = ShaderMaterial.new()
	glass_material.shader = glass_shader
	glass_material.set_shader_parameter("albedo_atlas", PBRAtlasGenerator.albedo_tex)

	var water_shader := load("res://shaders/liquid_rtx.gdshader") as Shader
	water_material = ShaderMaterial.new()
	water_material.shader = water_shader


func set_rtx_enabled(enabled: bool) -> void:
	var val := 1.0 if enabled else 0.0
	if opaque_material:
		opaque_material.set_shader_parameter("rtx_enabled", val)
	if water_material:
		water_material.set_shader_parameter("rtx_enabled", val)


func update_around_player(player_pos: Vector3) -> void:
	var pc := Vector2i(floori(player_pos.x / ChunkData.SIZE_X), floori(player_pos.z / ChunkData.SIZE_Z))
	if pc != _player_chunk:
		_player_chunk = pc
		_stream_chunks(pc)


func _process(delta: float) -> void:
	_drain_completed_meshes()
	_update_drops_and_debris(delta)


func _stream_chunks(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for cp in chunk_nodes.keys():
		if maxi(absi(cp.x - center.x), absi(cp.y - center.y)) > render_distance + 1:
			to_remove.append(cp)

	for cp in to_remove:
		if pending_tasks.has(cp):
			WorkerThreadPool.wait_for_task_completion(pending_tasks[cp])
			pending_tasks.erase(cp)
		var node: Node3D = chunk_nodes[cp]
		node.queue_free()
		chunk_nodes.erase(cp)

	# Ensure near chunks (<=1) always have collision attached when player moves
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var ncp := Vector2i(center.x + dx, center.y + dz)
			if chunk_nodes.has(ncp) and not chunk_nodes[ncp].has_node("ChunkCollision"):
				_remesh_chunk_now(ncp, true)

	var targets: Array[Vector2i] = []
	for dx in range(-render_distance, render_distance + 1):
		for dz in range(-render_distance, render_distance + 1):
			var cp := Vector2i(center.x + dx, center.y + dz)
			if not chunk_nodes.has(cp) and not pending_tasks.has(cp):
				targets.append(cp)

	targets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(center) < b.distance_squared_to(center)
	)

	for cp in targets:
		var need_col := maxi(absi(cp.x - center.x), absi(cp.y - center.y)) <= 1
		_queue_chunk_async(cp, need_col)


func _exit_tree() -> void:
	for cp in pending_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(pending_tasks[cp])
	pending_tasks.clear()


func _build_chunk_sync(cp: Vector2i, build_col: bool) -> void:
	var chunk := _get_or_create_chunk_data(cp)
	if not chunk.is_generated:
		generator.generate_chunk(chunk)
	var neighbors := _collect_neighbors(cp)
	var mesh_data := ChunkMesher.build_chunk_mesh_data(chunk, neighbors, build_col)
	_apply_chunk_mesh(cp, mesh_data)


func _queue_chunk_async(cp: Vector2i, build_col: bool) -> void:
	var chunk := _get_or_create_chunk_data(cp)
	var neighbors := _collect_neighbors(cp)
	var gen := generator
	var task_id := WorkerThreadPool.add_task(func() -> void:
		if not chunk.is_generated:
			gen.generate_chunk(chunk)
		var mesh_data := ChunkMesher.build_chunk_mesh_data(chunk, neighbors, build_col)
		_results_mutex.lock()
		completed_results.append({"cp": cp, "mesh_data": mesh_data})
		_results_mutex.unlock()
	)
	pending_tasks[cp] = task_id


func _drain_completed_meshes() -> void:
	# Commit max 1 chunk per frame to eliminate frame hitches on mobile
	_results_mutex.lock()
	if completed_results.is_empty():
		_results_mutex.unlock()
		return
	var item: Dictionary = completed_results.pop_front()
	_results_mutex.unlock()

	var cp: Vector2i = item["cp"]
	if pending_tasks.has(cp):
		WorkerThreadPool.wait_for_task_completion(pending_tasks[cp])
		pending_tasks.erase(cp)
	_apply_chunk_mesh(cp, item["mesh_data"])


func _get_or_create_chunk_data(cp: Vector2i) -> ChunkData:
	if chunks.has(cp):
		return chunks[cp]
	var c := ChunkData.new(cp)
	chunks[cp] = c
	return c


func _collect_neighbors(cp: Vector2i) -> Dictionary:
	var out: Dictionary = {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var ncp := Vector2i(cp.x + dx, cp.y + dz)
			if chunks.has(ncp) and chunks[ncp].is_generated:
				out[Vector2i(dx, dz)] = chunks[ncp]
	return out


func _apply_chunk_mesh(cp: Vector2i, mesh_data: Dictionary) -> void:
	var root: Node3D
	if chunk_nodes.has(cp):
		root = chunk_nodes[cp]
		for child in root.get_children():
			child.queue_free()
	else:
		root = Node3D.new()
		root.name = "Chunk_%d_%d" % [cp.x, cp.y]
		root.position = Vector3(cp.x * ChunkData.SIZE_X, 0.0, cp.y * ChunkData.SIZE_Z)
		add_child(root)
		chunk_nodes[cp] = root

	var opaque_arr: Array = mesh_data["opaque"]
	if not opaque_arr.is_empty():
		var mi := MeshInstance3D.new()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, opaque_arr)
		mi.mesh = am
		mi.material_override = opaque_material
		root.add_child(mi)

	var glass_arr: Array = mesh_data["glass"]
	if not glass_arr.is_empty():
		var gi := MeshInstance3D.new()
		var gm := ArrayMesh.new()
		gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass_arr)
		gi.mesh = gm
		gi.material_override = glass_material
		root.add_child(gi)

	var water_arr: Array = mesh_data["water"]
	if not water_arr.is_empty():
		var wi := MeshInstance3D.new()
		var wm := ArrayMesh.new()
		wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arr)
		wi.mesh = wm
		wi.material_override = water_material
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wi)

	var col_faces: PackedVector3Array = mesh_data["collision"]
	if not col_faces.is_empty():
		var sb := StaticBody3D.new()
		sb.name = "ChunkCollision"
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		cs.shape = shape
		sb.add_child(cs)
		root.add_child(sb)


func get_block_at(wp: Vector3i) -> int:
	if wp.y < 0 or wp.y >= ChunkData.SIZE_Y:
		return BlockRegistry.Id.AIR
	var cp := Vector2i(floori(float(wp.x) / ChunkData.SIZE_X), floori(float(wp.z) / ChunkData.SIZE_Z))
	if not chunks.has(cp):
		return BlockRegistry.Id.AIR
	var lx := posmod(wp.x, ChunkData.SIZE_X)
	var lz := posmod(wp.z, ChunkData.SIZE_Z)
	return chunks[cp].get_block(lx, wp.y, lz)


func set_block_at(wp: Vector3i, block_id: int, spawn_fx: bool = true) -> void:
	if wp.y < 1 or wp.y >= ChunkData.SIZE_Y - 1:
		return
	var cp := Vector2i(floori(float(wp.x) / ChunkData.SIZE_X), floori(float(wp.z) / ChunkData.SIZE_Z))
	if not chunks.has(cp):
		return
	var chunk: ChunkData = chunks[cp]
	var lx := posmod(wp.x, ChunkData.SIZE_X)
	var lz := posmod(wp.z, ChunkData.SIZE_Z)

	var old_id := chunk.get_block(lx, wp.y, lz)
	if old_id == block_id:
		return
	if block_id == BlockRegistry.Id.AIR and BlockRegistry.get_block(old_id).get("unbreakable", false):
		return

	chunk.set_block(lx, wp.y, lz, block_id)
	chunk.recompute_lighting()

	_remesh_chunk_now(cp, true)
	if lx == 0:
		_remesh_chunk_now(cp + Vector2i(-1, 0), false)
	elif lx == ChunkData.SIZE_X - 1:
		_remesh_chunk_now(cp + Vector2i(1, 0), false)
	if lz == 0:
		_remesh_chunk_now(cp + Vector2i(0, -1), false)
	elif lz == ChunkData.SIZE_Z - 1:
		_remesh_chunk_now(cp + Vector2i(0, 1), false)

	if spawn_fx:
		if block_id == BlockRegistry.Id.AIR and old_id != BlockRegistry.Id.AIR:
			spawn_break_debris(Vector3(wp.x + 0.5, wp.y + 0.5, wp.z + 0.5), old_id)
			var drop_id: int = BlockRegistry.get_block(old_id).get("drop", old_id)
			if drop_id != BlockRegistry.Id.AIR:
				spawn_pickup(Vector3(wp.x + 0.5, wp.y + 0.5, wp.z + 0.5), drop_id)
			block_broken.emit(wp, old_id)
		elif block_id != BlockRegistry.Id.AIR:
			block_placed.emit(wp, block_id)


func _remesh_chunk_now(cp: Vector2i, build_col: bool) -> void:
	if not chunks.has(cp) or not chunks[cp].is_generated:
		return
	var need_col := build_col or (maxi(absi(cp.x - _player_chunk.x), absi(cp.y - _player_chunk.y)) <= 1)
	var neighbors := _collect_neighbors(cp)
	var mesh_data := ChunkMesher.build_chunk_mesh_data(chunks[cp], neighbors, need_col)
	_apply_chunk_mesh(cp, mesh_data)


func get_surface_y_near(wx: int, wz: int) -> int:
	for y in range(ChunkData.SIZE_Y - 2, 1, -1):
		var bid := get_block_at(Vector3i(wx, y, wz))
		if BlockRegistry.is_solid(bid):
			return y + 1
	return 26


func raycast_voxel(origin: Vector3, dir: Vector3, max_dist: float = 6.0) -> Dictionary:
	var d := dir.normalized()
	if d.length_squared() < 0.0001:
		return {"hit": false}

	var voxel := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := Vector3i(
		1 if d.x > 0.0 else -1,
		1 if d.y > 0.0 else -1,
		1 if d.z > 0.0 else -1
	)

	var t_delta := Vector3(
		absf(1.0 / d.x) if absf(d.x) > 1e-6 else 1e9,
		absf(1.0 / d.y) if absf(d.y) > 1e-6 else 1e9,
		absf(1.0 / d.z) if absf(d.z) > 1e-6 else 1e9
	)

	var t_max := Vector3(
		((float(voxel.x) + (1.0 if step.x > 0 else 0.0)) - origin.x) / d.x if absf(d.x) > 1e-6 else 1e9,
		((float(voxel.y) + (1.0 if step.y > 0 else 0.0)) - origin.y) / d.y if absf(d.y) > 1e-6 else 1e9,
		((float(voxel.z) + (1.0 if step.z > 0 else 0.0)) - origin.z) / d.z if absf(d.z) > 1e-6 else 1e9
	)

	var dist := 0.0
	var normal := Vector3i.ZERO
	while dist <= max_dist:
		var bid := get_block_at(voxel)
		if BlockRegistry.is_solid(bid):
			return {
				"hit": true,
				"pos": voxel,
				"normal": normal,
				"place_pos": voxel + normal,
				"block_id": bid,
				"distance": dist,
			}

		if t_max.x < t_max.y:
			if t_max.x < t_max.z:
				voxel.x += step.x
				dist = t_max.x
				t_max.x += t_delta.x
				normal = Vector3i(-step.x, 0, 0)
			else:
				voxel.z += step.z
				dist = t_max.z
				t_max.z += t_delta.z
				normal = Vector3i(0, 0, -step.z)
		else:
			if t_max.y < t_max.z:
				voxel.y += step.y
				dist = t_max.y
				t_max.y += t_delta.y
				normal = Vector3i(0, -step.y, 0)
			else:
				voxel.z += step.z
				dist = t_max.z
				t_max.z += t_delta.z
				normal = Vector3i(0, 0, -step.z)

	return {"hit": false}


func spawn_break_debris(pos: Vector3, block_id: int) -> void:
	var bdata := BlockRegistry.get_block(block_id)
	var col: Color = bdata.get("color", Color.WHITE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col

	var box := BoxMesh.new()
	box.size = Vector3(0.15, 0.15, 0.15)

	for i in range(5):
		var m := MeshInstance3D.new()
		m.mesh = box
		m.material_override = mat
		m.position = pos + Vector3(randf_range(-0.22, 0.22), randf_range(-0.22, 0.22), randf_range(-0.22, 0.22))
		_drop_container.add_child(m)
		active_debris.append({
			"node": m,
			"vel": Vector3(randf_range(-2.6, 2.6), randf_range(2.0, 4.4), randf_range(-2.6, 2.6)),
			"life": 0.48,
		})


func spawn_pickup(pos: Vector3, block_id: int) -> void:
	var node := ProceduralModels.create_pickup_mesh(block_id)
	node.position = pos + Vector3(0, 0.12, 0)
	_drop_container.add_child(node)
	active_drops.append({
		"node": node,
		"block_id": block_id,
		"age": 0.0,
		"vel": Vector3(randf_range(-1.1, 1.1), 2.8, randf_range(-1.1, 1.1)),
	})


func _update_drops_and_debris(delta: float) -> void:
	for i in range(active_debris.size() - 1, -1, -1):
		var d: Dictionary = active_debris[i]
		d["life"] -= delta
		if d["life"] <= 0.0:
			d["node"].queue_free()
			active_debris.remove_at(i)
			continue
		d["vel"].y -= 16.0 * delta
		d["node"].position += d["vel"] * delta
		d["node"].scale = Vector3.ONE * clampf(d["life"] * 2.0, 0.05, 1.0)

	for d in active_drops:
		d["age"] += delta
		d["vel"].y -= 12.0 * delta
		var np: Vector3 = d["node"].position + d["vel"] * delta
		var below := get_block_at(Vector3i(floori(np.x), floori(np.y - 0.22), floori(np.z)))
		if BlockRegistry.is_solid(below) and d["vel"].y < 0.0:
			d["vel"].y = 0.0
			d["vel"].x *= 0.8
			d["vel"].z *= 0.8
			np.y = floorf(np.y - 0.22) + 1.25
		d["node"].position = np
		d["node"].rotation.y += delta * 2.0


func collect_nearby_pickups(target_pos: Vector3, delta: float, pull_radius: float = 3.5, pickup_radius: float = 1.1) -> Array[int]:
	var collected: Array[int] = []
	for i in range(active_drops.size() - 1, -1, -1):
		var d: Dictionary = active_drops[i]
		if d["age"] < 0.22:
			continue
		var node: Node3D = d["node"]
		var to_player := target_pos - node.position
		var dist := to_player.length()
		if dist <= pickup_radius:
			collected.append(d["block_id"])
			node.queue_free()
			active_drops.remove_at(i)
		elif dist <= pull_radius:
			node.position += to_player.normalized() * (10.0 * delta)
	return collected
