class_name CreatureManager
extends Node3D

## Spawns and animates procedural 3D Aether Wisps (flying dynamic colored lights)
## and articulated Void Golems across the floating islands.

var voxel_world: VoxelWorld
var player: Node3D
var wisps: Array[Dictionary] = []
var golems: Array[Dictionary] = []


func setup(world: VoxelWorld, p_player: Node3D) -> void:
	voxel_world = world
	player = p_player
	_spawn_initial_creatures()


func _spawn_initial_creatures() -> void:
	for i in range(6):
		var ang := float(i) * TAU / 6.0
		var rad := 10.0 + float(i % 3) * 8.0
		var wx := int(cos(ang) * rad)
		var wz := int(sin(ang) * rad)
		var wy := voxel_world.get_surface_y_near(wx, wz)
		var wisp := ProceduralModels.create_aether_wisp()
		wisp.position = Vector3(wx + 0.5, float(wy) + 2.8, wz + 0.5)
		add_child(wisp)
		wisps.append({
			"node": wisp,
			"anchor": wisp.position,
			"phase": randf() * TAU,
			"radius": 2.5 + randf() * 2.0,
		})

	for i in range(4):
		var ang := float(i) * TAU / 4.0 + 0.6
		var rad := 14.0 + float(i) * 7.0
		var gx := int(cos(ang) * rad)
		var gz := int(sin(ang) * rad)
		var gy := voxel_world.get_surface_y_near(gx, gz)
		if gy > 14:
			var golem := ProceduralModels.create_void_golem()
			golem.position = Vector3(gx + 0.5, float(gy), gz + 0.5)
			add_child(golem)
			golems.append({
				"node": golem,
				"home": golem.position,
				"hp": 4,
				"phase": randf() * TAU,
				"dir": Vector3(cos(ang), 0, sin(ang)),
				"hurt_timer": 0.0,
			})


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001

	# Animate floating Aether Wisps
	for w in wisps:
		var n: Node3D = w["node"]
		var a: Vector3 = w["anchor"]
		var p: float = w["phase"]
		var r: float = w["radius"]
		n.position = a + Vector3(cos(t * 0.8 + p) * r, sin(t * 1.9 + p) * 0.7, sin(t * 0.8 + p) * r)
		var r1 := n.get_node_or_null("Ring1")
		var r2 := n.get_node_or_null("Ring2")
		if r1:
			r1.rotation.y += delta * 2.4
			r1.rotation.x += delta * 1.1
		if r2:
			r2.rotation.z -= delta * 2.8

	# Animate patrolling Void Golems with voxel surface snapping
	for g in golems:
		var gn: Node3D = g["node"]
		if g["hurt_timer"] > 0.0:
			g["hurt_timer"] -= delta
		var pos := gn.position
		var dir: Vector3 = g["dir"]
		var next_pos := pos + dir * delta * 1.4

		var dist_home := Vector2(next_pos.x - g["home"].x, next_pos.z - g["home"].z).length()
		var ahead_wx := floori(next_pos.x + dir.x * 0.6)
		var ahead_wz := floori(next_pos.z + dir.z * 0.6)
		var foot_y := floori(pos.y)

		var wall_ahead := BlockRegistry.is_solid(voxel_world.get_block_at(Vector3i(ahead_wx, foot_y, ahead_wz)))
		var ground_ahead := BlockRegistry.is_solid(voxel_world.get_block_at(Vector3i(ahead_wx, foot_y - 1, ahead_wz)))

		if dist_home > 7.5 or wall_ahead or not ground_ahead:
			g["dir"] = dir.rotated(Vector3.UP, randf_range(1.6, 2.8)).normalized()
		else:
			gn.position = next_pos
			gn.look_at(gn.position + dir, Vector3.UP)
			gn.rotate_y(PI)

		var swing := sin(t * 5.5 + g["phase"]) * 0.45
		var la := gn.get_node_or_null("LeftArm")
		var ra := gn.get_node_or_null("RightArm")
		var ll := gn.get_node_or_null("LeftLeg")
		var rl := gn.get_node_or_null("RightLeg")
		if la:
			la.rotation.x = swing
		if ra:
			ra.rotation.x = -swing
		if ll:
			ll.rotation.x = -swing * 0.8
		if rl:
			rl.rotation.x = swing * 0.8


func try_hit_golem(origin: Vector3, dir: Vector3, max_dist: float = 4.5) -> bool:
	var best_idx := -1
	var best_d := max_dist
	for i in range(golems.size()):
		var gn: Node3D = golems[i]["node"]
		var center := gn.position + Vector3(0, 1.1, 0)
		var to_c := center - origin
		var proj := to_c.dot(dir)
		if proj > 0.0 and proj < best_d:
			var perp := (origin + dir * proj - center).length()
			if perp < 0.85:
				best_d = proj
				best_idx = i

	if best_idx == -1:
		return false

	var g: Dictionary = golems[best_idx]
	g["hp"] -= 1
	g["hurt_timer"] = 0.25
	var gn: Node3D = g["node"]
	gn.position += dir * 0.45
	voxel_world.spawn_break_debris(gn.position + Vector3(0, 1.1, 0), BlockRegistry.Id.VOID_SHARD_ORE)

	if g["hp"] <= 0:
		voxel_world.spawn_pickup(gn.position + Vector3(0, 1.0, 0), BlockRegistry.Id.VOID_SHARD_ORE)
		voxel_world.spawn_pickup(gn.position + Vector3(0.4, 1.0, 0), BlockRegistry.Id.STAR_GOLD_ORE)
		gn.queue_free()
		golems.remove_at(best_idx)
	return true
