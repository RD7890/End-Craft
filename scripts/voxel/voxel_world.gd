class_name VoxelWorld
extends Node3D

## Manages chunk streaming around the player using WorkerThreadPool,
## applies custom RTX shaders, handles voxel edits, DDA raycasting,
## waystone beacons, and 3D block drops/debris.

signal waystone_registered(world_pos: Vector3)
signal block_broken(world_pos: Vector3i, block_id: int)
signal block_placed(world_pos: Vector3i, block_id: int)

@export var render_distance: int = 4

var generator: WorldGenerator
var chunks: Dictionary = {} # Vector2i -> ChunkData
var chunk_nodes: Dictionary = {} # Vector2i -> Node3D
var pending_tasks: Dictionary = {} # Vector2i -> int (WorkerThreadPool task id)
var completed_results: Array[Dictionary] = []
var _results_mutex := Mutex.new()

var opaque_material: ShaderMaterial
var glass_material: ShaderMaterial
var water_material: ShaderMaterial
var holo_material: ShaderMaterial

var waystone_nodes: Dictionary = {} # Vector3i -> Node3D
var last_waystone_pos: Vector3 = Vector3(5.5, 40.0, 4.5)
var active_drops: Array[Dictionary] = []
var active_debris: Array[Dictionary] = []

var _drop_container: Node3D
var _beacon_container: Node3D
var _player_chunk := Vector2i(999999, 999999)

# Sonar pulse state
var _pulse_active: bool = false
var _pulse_radius: float = 0.0
var _pulse_intensity: float = 0.0


func _ready() -> void:
	BlockRegistry.ensure_init()
	PBRAtlasGenerator.ensure_generated()
	generator = WorldGenerator.new(202607)

	_setup_materials()

	_beacon_container = Node3D.new()
	_beacon_container.name = "WaystoneBeacons"
	add_child(_beacon_container)

	_drop_container = Node3D.new()
	_drop_container.name = "WorldDropsAndDebris"
	add_child(_drop_container)

	# Synchronously build immediate 3x3 spawn chunks so the player starts on solid ground immediately
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			_build_chunk_sync(Vector2i(dx, dz))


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
	glass_material.set_shader_parameter("normal_atlas", PBRAtlasGenerator.normal_tex)

	var water_shader := load("res://shaders/liquid_rtx.gdshader") as Shader
	water_material = ShaderMaterial.new()
	water_material.shader = water_shader

	var holo_shader := load("res://shaders/holo_beam.gdshader") as Shader
	holo_material = ShaderMaterial.new()
	holo_material.shader = holo_shader


func set_rtx_enabled(enabled: bool) -> void:
	var val := 1.0 if enabled else 0.0
	if opaque_material:
		opaque_material.set_shader_parameter("rtx_enabled", val)
	if water_material:
		water_material.set_shader_parameter("rtx_enabled", val)


func trigger_sonar_pulse(origin: Vector3) -> void:
	_pulse_active = true
	_pulse_radius = 0.0
	_pulse_intensity = 1.0
	if opaque_material:
		opaque_material.set_shader_parameter("pulse_origin", origin)
		opaque_material.set_shader_parameter("pulse_radius", 0.0)
		opaque_material.set_shader_parameter("pulse_intensity", 1.0)


func update_around_player(player_pos: Vector3) -> void:
	var pc := Vector2i(floori(player_pos.x / ChunkData.SIZE_X), floori(player_pos.z / ChunkData.SIZE_Z))
	if pc != _player_chunk:
		_player_chunk = pc
		_stream_chunks(pc)


func _process(delta: float) -> void:
	_drain_completed_meshes()
	_update_sonar_pulse(delta)
	_update_drops_and_debris(delta)


func _update_sonar_pulse(delta: float) -> void:
	if not _pulse_active:
		return
	_pulse_radius += delta * 34.0
	_pulse_intensity = maxf(0.0, 1.0 - _pulse_radius / 58.0)
	if opaque_material:
		opaque_material.set_shader_parameter("pulse_radius", _pulse_radius)
		opaque_material.set_shader_parameter("pulse_intensity", _pulse_intensity)
	if _pulse_intensity <= 0.01:
		_pulse_active = false
		if opaque_material:
			opaque_material.set_shader_parameter("pulse_intensity", 0.0)


func _stream_chunks(center: Vector2i) -> void:
	# Unload far chunks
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

	# Queue missing chunks in spiral / distance order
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
		_queue_chunk_async(cp)


func _exit_tree() -> void:
	for cp in pending_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(pending_tasks[cp])
	pending_tasks.clear()


func _build_chunk_sync(cp: Vector2i) -> void:
	var chunk := _get_or_create_chunk_data(cp)
	if not chunk.is_generated:
		generator.generate_chunk(chunk)
	var neighbors := _collect_neighbors(cp)
	var mesh_data := ChunkMesher.build_chunk_mesh_data(chunk, neighbors)
	_apply_chunk_mesh(cp, mesh_data)
	_scan_waystones_in_chunk(chunk)


func _queue_chunk_async(cp: Vector2i) -> void:
	var chunk := _get_or_create_chunk_data(cp)
	var neighbors := _collect_neighbors(cp)
	var gen := generator
	var task_id := WorkerThreadPool.add_task(func() -> void:
		if not chunk.is_generated:
			gen.generate_chunk(chunk)
		var mesh_data := ChunkMesher.build_chunk_mesh_data(chunk, neighbors)
		_results_mutex.lock()
		completed_results.append({"cp": cp, "mesh_data": mesh_data, "chunk": chunk})
		_results_mutex.unlock()
	)
	pending_tasks[cp] = task_id


func _drain_completed_meshes() -> void:
	var processed := 0
	while processed < 3:
		_results_mutex.lock()
		if completed_results.is_empty():
			_results_mutex.unlock()
			break
		var item: Dictionary = completed_results.pop_front()
		_results_mutex.unlock()

		var cp: Vector2i = item["cp"]
		if pending_tasks.has(cp):
			WorkerThreadPool.wait_for_task_completion(pending_tasks[cp])
			pending_tasks.erase(cp)

		_apply_chunk_mesh(cp, item["mesh_data"])
		_scan_waystones_in_chunk(item["chunk"])
		processed += 1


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
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		cs.shape = shape
		sb.add_child(cs)
		root.add_child(sb)


func _scan_waystones_in_chunk(chunk: ChunkData) -> void:
	for y in range(ChunkData.SIZE_Y):
		for z in range(ChunkData.SIZE_Z):
			for x in range(ChunkData.SIZE_X):
				if chunk.blocks[x + z * ChunkData.SIZE_X + y * ChunkData.LAYER_SIZE] == BlockRegistry.Id.WAYSTONE_BEACON:
					var wp := Vector3i(chunk.chunk_pos.x * ChunkData.SIZE_X + x, y, chunk.chunk_pos.y * ChunkData.SIZE_Z + z)
					_ensure_waystone_beacon(wp)


func _ensure_waystone_beacon(wp: Vector3i) -> void:
	if waystone_nodes.has(wp):
		return
	var node := Node3D.new()
	node.position = Vector3(wp.x + 0.5, float(wp.y) + 1.0, wp.z + 0.5)

	var cyl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 0.38
	cm.height = 36.0
	cyl.mesh = cm
	cyl.position.y = 18.0
	cyl.material_override = holo_material
	cyl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(cyl)

	var omni := OmniLight3D.new()
	omni.light_color = Color(0.45, 0.90, 1.0)
	omni.light_energy = 2.4
	omni.omni_range = 14.0
	omni.position.y = 1.2
	node.add_child(omni)

	_beacon_container.add_child(node)
	waystone_nodes[wp] = node
	last_waystone_pos = Vector3(wp.x + 0.5, float(wp.y) + 1.6, wp.z + 0.5)
	waystone_registered.emit(last_waystone_pos)


func _remove_waystone_beacon(wp: Vector3i) -> void:
	if waystone_nodes.has(wp):
		waystone_nodes[wp].queue_free()
		waystone_nodes.erase(wp)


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

	chunk.set_block(lx, wp.y, lz, block_id)
	chunk.recompute_lighting()

	if old_id == BlockRegistry.Id.WAYSTONE_BEACON and block_id != BlockRegistry.Id.WAYSTONE_BEACON:
		_remove_waystone_beacon(wp)
	if block_id == BlockRegistry.Id.WAYSTONE_BEACON:
		_ensure_waystone_beacon(wp)

	# Remesh affected chunk and adjacent edge chunks immediately
	_remesh_chunk_now(cp)
	if lx == 0:
		_remesh_chunk_now(cp + Vector2i(-1, 0))
	elif lx == ChunkData.SIZE_X - 1:
		_remesh_chunk_now(cp + Vector2i(1, 0))
	if lz == 0:
		_remesh_chunk_now(cp + Vector2i(0, -1))
	elif lz == ChunkData.SIZE_Z - 1:
		_remesh_chunk_now(cp + Vector2i(0, 1))

	if spawn_fx:
		if block_id == BlockRegistry.Id.AIR and old_id != BlockRegistry.Id.AIR:
			spawn_break_debris(Vector3(wp.x + 0.5, wp.y + 0.5, wp.z + 0.5), old_id)
			var drop_id: int = BlockRegistry.get_block(old_id).get("drop", old_id)
			if drop_id != BlockRegistry.Id.AIR:
				spawn_pickup(Vector3(wp.x + 0.5, wp.y + 0.5, wp.z + 0.5), drop_id)
			block_broken.emit(wp, old_id)
		elif block_id != BlockRegistry.Id.AIR:
			block_placed.emit(wp, block_id)


func _remesh_chunk_now(cp: Vector2i) -> void:
	if not chunks.has(cp) or not chunks[cp].is_generated:
		return
	var neighbors := _collect_neighbors(cp)
	var mesh_data := ChunkMesher.build_chunk_mesh_data(chunks[cp], neighbors)
	_apply_chunk_mesh(cp, mesh_data)


func get_surface_y_near(wx: int, wz: int) -> int:
	for y in range(ChunkData.SIZE_Y - 2, 1, -1):
		var bid := get_block_at(Vector3i(wx, y, wz))
		if BlockRegistry.is_solid(bid):
			return y + 1
	return 42


func raycast_voxel(origin: Vector3, dir: Vector3, max_dist: float = 7.0) -> Dictionary:
	# Exact 3D DDA traversal across voxel grid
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
				"hit_point": origin + d * dist,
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
	var light: Color = bdata.get("light", Color.BLACK)
	if maxf(light.r, maxf(light.g, light.b)) > 0.15:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.6

	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.16, 0.16)

	for i in range(8):
		var m := MeshInstance3D.new()
		m.mesh = box
		m.material_override = mat
		m.position = pos + Vector3(randf_range(-0.25, 0.25), randf_range(-0.25, 0.25), randf_range(-0.25, 0.25))
		_drop_container.add_child(m)
		active_debris.append({
			"node": m,
			"vel": Vector3(randf_range(-3.2, 3.2), randf_range(2.2, 5.2), randf_range(-3.2, 3.2)),
			"rot": Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8)),
			"life": 0.65 + randf() * 0.35,
		})


func spawn_pickup(pos: Vector3, block_id: int) -> void:
	var node := ProceduralModels.create_pickup_mesh(block_id)
	node.position = pos + Vector3(0, 0.15, 0)
	_drop_container.add_child(node)
	active_drops.append({
		"node": node,
		"block_id": block_id,
		"base_y": pos.y + 0.25,
		"age": 0.0,
		"vel": Vector3(randf_range(-1.4, 1.4), 3.0, randf_range(-1.4, 1.4)),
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
		d["node"].rotation += d["rot"] * delta
		var s: float = clampf(d["life"] * 1.5, 0.05, 1.0)
		d["node"].scale = Vector3.ONE * s

	for d in active_drops:
		d["age"] += delta
		d["vel"].y -= 12.0 * delta
		var np: Vector3 = d["node"].position + d["vel"] * delta
		var below := get_block_at(Vector3i(floori(np.x), floori(np.y - 0.22), floori(np.z)))
		if BlockRegistry.is_solid(below) and d["vel"].y < 0.0:
			d["vel"].y = 0.0
			d["vel"].x *= 0.85
			d["vel"].z *= 0.85
			np.y = floorf(np.y - 0.22) + 1.25
		d["node"].position = np
		d["node"].rotation.y += delta * 2.2


func collect_nearby_pickups(target_pos: Vector3, delta: float, pull_radius: float = 4.2, pickup_radius: float = 1.1) -> Array[int]:
	var collected: Array[int] = []
	for i in range(active_drops.size() - 1, -1, -1):
		var d: Dictionary = active_drops[i]
		if d["age"] < 0.25:
			continue
		var node: Node3D = d["node"]
		var to_player := target_pos - node.position
		var dist := to_player.length()
		if dist <= pickup_radius:
			collected.append(d["block_id"])
			node.queue_free()
			active_drops.remove_at(i)
		elif dist <= pull_radius:
			node.position += to_player.normalized() * (11.0 * delta)
	return collected
