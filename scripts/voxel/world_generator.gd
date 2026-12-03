class_name WorldGenerator
extends RefCounted

## Generates End-Craft's unique multi-tier Floating Skylands, Abyssal Void Sea,
## Crystal Spires, Bioluminescent Aether Trees, Geodes, and Monolith Ruins.

const SEA_LEVEL := 10

var seed_val: int = 202607
var _island_noise: FastNoiseLite
var _height_noise: FastNoiseLite
var _cave_noise: FastNoiseLite
var _ore_noise: FastNoiseLite
var _biome_noise: FastNoiseLite


func _init(p_seed: int = 202607) -> void:
	seed_val = p_seed
	BlockRegistry.ensure_init()

	_island_noise = FastNoiseLite.new()
	_island_noise.seed = seed_val
	_island_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_island_noise.frequency = 0.014
	_island_noise.fractal_octaves = 4

	_height_noise = FastNoiseLite.new()
	_height_noise.seed = seed_val + 101
	_height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_height_noise.frequency = 0.032
	_height_noise.fractal_octaves = 3

	_cave_noise = FastNoiseLite.new()
	_cave_noise.seed = seed_val + 202
	_cave_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_cave_noise.frequency = 0.055
	_cave_noise.fractal_octaves = 2

	_ore_noise = FastNoiseLite.new()
	_ore_noise.seed = seed_val + 303
	_ore_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_ore_noise.frequency = 0.14

	_biome_noise = FastNoiseLite.new()
	_biome_noise.seed = seed_val + 404
	_biome_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_biome_noise.frequency = 0.009


func _hash2(x: int, z: int, salt: int) -> float:
	var n := (x * 374761393 + z * 668265263 + seed_val + salt * 1274126177) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


func generate_chunk(chunk: ChunkData) -> void:
	var cx := chunk.chunk_pos.x
	var cz := chunk.chunk_pos.y

	var surface_tops := PackedInt32Array()
	surface_tops.resize(ChunkData.LAYER_SIZE)
	surface_tops.fill(-1)

	for lx in range(ChunkData.SIZE_X):
		for lz in range(ChunkData.SIZE_Z):
			var wx := cx * ChunkData.SIZE_X + lx
			var wz := cz * ChunkData.SIZE_Z + lz

			var dist_origin := Vector2(float(wx), float(wz)).length()
			var biome_val := _biome_noise.get_noise_2d(wx, wz)
			var is_crystal_biome := biome_val > 0.22
			var is_magma_biome := biome_val < -0.28

			# 1. Abyssal Void Seafloor (y = 0..7) + Reflective Aether Water up to SEA_LEVEL
			var floor_h := 2 + int((_height_noise.get_noise_2d(wx * 1.4, wz * 1.4) * 0.5 + 0.5) * 5.0)
			for y in range(floor_h):
				var b := BlockRegistry.Id.ABYSSAL_BASALT
				if y == floor_h - 1 and _ore_noise.get_noise_3d(wx, y, wz) > 0.45:
					b = BlockRegistry.Id.MAGMA_CORE if is_magma_biome else BlockRegistry.Id.PRISM_CRYSTAL
				chunk.blocks[ChunkData.idx(lx, y, lz)] = b

			for y in range(floor_h, SEA_LEVEL + 1):
				chunk.blocks[ChunkData.idx(lx, y, lz)] = BlockRegistry.Id.AETHER_WATER

			# 2. Floating Skylands + Spawn Sanctuary Island near (0, 0)
			var isl := _island_noise.get_noise_2d(wx, wz)
			# Guarantee a large scenic Spawn Sanctuary Island around origin
			if dist_origin < 26.0:
				var spawn_boost := (1.0 - dist_origin / 26.0) * 0.72
				isl = maxf(isl, spawn_boost - 0.05)

			if isl > 0.06:
				var mask := clampf((isl - 0.06) / 0.55, 0.0, 1.0)
				var h_var := _height_noise.get_noise_2d(wx, wz)
				var base_y := 34.0 + h_var * 8.0 + (sin(wx * 0.04) * cos(wz * 0.04)) * 5.0
				if dist_origin < 24.0:
					base_y = lerpf(36.0 + h_var * 2.5, base_y, dist_origin / 24.0)

				var thickness_top := 3.0 + mask * 7.0
				var thickness_bot := 4.0 + mask * 14.0 + absf(h_var) * 6.0

				var top_y := mini(ChunkData.SIZE_Y - 12, int(base_y + thickness_top))
				var bot_y := maxi(SEA_LEVEL + 4, int(base_y - thickness_bot))

				var actual_top := -1
				for y in range(bot_y, top_y + 1):
					# Carve subterranean geode caverns inside thicker islands
					var cave := absf(_cave_noise.get_noise_3d(wx, y * 1.3, wz))
					var edge_dist := mini(y - bot_y, top_y - y)
					if edge_dist >= 2 and cave < 0.14 and dist_origin > 12.0:
						# Line geode cave ceilings/walls occasionally with glowing crystals
						if cave > 0.115:
							chunk.blocks[ChunkData.idx(lx, y, lz)] = BlockRegistry.Id.PRISM_CRYSTAL
						continue

					var block_id := BlockRegistry.Id.ENDSTONE
					if y == top_y:
						if is_magma_biome and h_var < -0.1:
							block_id = BlockRegistry.Id.ABYSSAL_BASALT
						else:
							block_id = BlockRegistry.Id.AETHER_MOSS
					elif y >= top_y - 2:
						block_id = BlockRegistry.Id.ENDSTONE
					elif y <= bot_y + 2 or is_magma_biome:
						block_id = BlockRegistry.Id.ABYSSAL_BASALT

					# Embedded rare ores & magma veins
					if y < top_y - 1:
						var ore := _ore_noise.get_noise_3d(wx * 1.1, y * 1.1, wz * 1.1)
						if ore > 0.56:
							block_id = BlockRegistry.Id.VOID_SHARD_ORE
						elif ore > 0.42:
							block_id = BlockRegistry.Id.STAR_GOLD_ORE
						elif is_magma_biome and ore < -0.45:
							block_id = BlockRegistry.Id.MAGMA_CORE
						elif is_crystal_biome and ore < -0.35:
							block_id = BlockRegistry.Id.PRISM_CRYSTAL

					chunk.blocks[ChunkData.idx(lx, y, lz)] = block_id
					actual_top = y

				surface_tops[lx + lz * ChunkData.SIZE_X] = actual_top

			# 3. High Upper Sky Reefs (floating miniature crystal islets at y = 58..68)
			var upper := _island_noise.get_noise_2d(wx + 500, wz - 500)
			if upper > 0.34 and dist_origin > 18.0:
				var umask := clampf((upper - 0.34) / 0.30, 0.0, 1.0)
				var u_top := mini(ChunkData.SIZE_Y - 8, 60 + int(umask * 5.0))
				var u_bot := 58 - int(umask * 5.0)
				for y in range(u_bot, u_top + 1):
					var ub := BlockRegistry.Id.ABYSSAL_BASALT
					if y == u_top:
						ub = BlockRegistry.Id.PRISM_CRYSTAL if is_crystal_biome else BlockRegistry.Id.AETHER_MOSS
					elif y == u_top - 1:
						ub = BlockRegistry.Id.STAR_GOLD_ORE if umask > 0.5 else BlockRegistry.Id.ENDSTONE
					chunk.blocks[ChunkData.idx(lx, y, lz)] = ub

	# 4. Surface Features: Aether Trees, Crystal Spires, Ancient Monoliths
	for lx in range(2, ChunkData.SIZE_X - 2):
		for lz in range(2, ChunkData.SIZE_Z - 2):
			var top_y := surface_tops[lx + lz * ChunkData.SIZE_X]
			if top_y < 18 or top_y >= ChunkData.SIZE_Y - 12:
				continue
			var wx := cx * ChunkData.SIZE_X + lx
			var wz := cz * ChunkData.SIZE_Z + lz
			var r := _hash2(wx, wz, 77)
			var biome_val := _biome_noise.get_noise_2d(wx, wz)

			# Don't block exact spawn point (0, 0)
			if abs(wx) <= 3 and abs(wz) <= 3:
				continue

			if biome_val > 0.22 and r > 0.965:
				_place_crystal_spire(chunk, lx, top_y + 1, lz, 4 + int(r * 100.0) % 5)
			elif r > 0.978:
				_place_aether_tree(chunk, lx, top_y + 1, lz)
			elif r < 0.008 and lx >= 3 and lx <= ChunkData.SIZE_X - 4 and lz >= 3 and lz <= ChunkData.SIZE_Z - 4:
				_place_monolith(chunk, lx, top_y + 1, lz)
			elif r > 0.92 and r < 0.928:
				chunk.blocks[ChunkData.idx(lx, top_y + 1, lz)] = BlockRegistry.Id.PRISM_CRYSTAL

	# 5. Spawn Sanctuary Landmarks in chunk (0, 0)
	if cx == 0 and cz == 0:
		_place_spawn_sanctuary(chunk, surface_tops)

	chunk.recompute_lighting()
	chunk.is_generated = true
	chunk.is_dirty = true


func _place_aether_tree(chunk: ChunkData, x: int, y: int, z: int) -> void:
	var h: int = 4 + (absi(x * 7 + z * 13) % 3)
	if y + h + 3 >= ChunkData.SIZE_Y:
		return
	for dy in range(h):
		chunk.blocks[ChunkData.idx(x, y + dy, z)] = BlockRegistry.Id.AETHER_LOG

	for dy in range(h - 1, h + 3):
		var rad := 2 if dy < h + 1 else 1
		for dx in range(-rad, rad + 1):
			for dz in range(-rad, rad + 1):
				if absi(dx) == rad and absi(dz) == rad and dy == h + 2:
					continue
				var nx := x + dx
				var nz := z + dz
				if nx >= 0 and nx < ChunkData.SIZE_X and nz >= 0 and nz < ChunkData.SIZE_Z:
					if chunk.get_block(nx, y + dy, nz) == BlockRegistry.Id.AIR:
						chunk.blocks[ChunkData.idx(nx, y + dy, nz)] = BlockRegistry.Id.AETHER_LEAVES


func _place_crystal_spire(chunk: ChunkData, x: int, y: int, z: int, height: int) -> void:
	for dy in range(height):
		if y + dy >= ChunkData.SIZE_Y:
			break
		chunk.blocks[ChunkData.idx(x, y + dy, z)] = BlockRegistry.Id.PRISM_CRYSTAL
		if dy < height / 2:
			for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + dir.x
				var nz: int = z + dir.y
				if nx >= 0 and nx < ChunkData.SIZE_X and nz >= 0 and nz < ChunkData.SIZE_Z:
					if chunk.get_block(nx, y + dy, nz) == BlockRegistry.Id.AIR:
						chunk.blocks[ChunkData.idx(nx, y + dy, nz)] = BlockRegistry.Id.CRYSTAL_GLASS if dy > 0 else BlockRegistry.Id.PRISM_CRYSTAL


func _place_monolith(chunk: ChunkData, x: int, y: int, z: int) -> void:
	if y + 7 >= ChunkData.SIZE_Y:
		return
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			chunk.blocks[ChunkData.idx(x + dx, y - 1, z + dz)] = BlockRegistry.Id.ABYSSAL_BASALT
	for dy in range(5):
		var b := BlockRegistry.Id.RUNE_STONE if (dy % 2 == 1) else BlockRegistry.Id.ABYSSAL_BASALT
		chunk.blocks[ChunkData.idx(x, y + dy, z)] = b
	chunk.blocks[ChunkData.idx(x, y + 5, z)] = BlockRegistry.Id.PRISM_CRYSTAL


func _place_spawn_sanctuary(chunk: ChunkData, surface_tops: PackedInt32Array) -> void:
	# Place a welcoming Waystone Beacon + Gravity Pad + Prism Lanterns near spawn
	var wx := 5
	var wz := 4
	var wy := surface_tops[wx + wz * ChunkData.SIZE_X]
	if wy > 0 and wy + 6 < ChunkData.SIZE_Y:
		chunk.blocks[ChunkData.idx(wx, wy, wz)] = BlockRegistry.Id.RUNE_STONE
		chunk.blocks[ChunkData.idx(wx, wy + 1, wz)] = BlockRegistry.Id.WAYSTONE_BEACON
		chunk.blocks[ChunkData.idx(wx - 2, wy + 1, wz)] = BlockRegistry.Id.PRISM_TORCH
		chunk.blocks[ChunkData.idx(wx + 2, wy + 1, wz)] = BlockRegistry.Id.PRISM_TORCH

	var gx := 9
	var gz := 8
	var gy := surface_tops[gx + gz * ChunkData.SIZE_X]
	if gy > 0 and gy + 2 < ChunkData.SIZE_Y:
		chunk.blocks[ChunkData.idx(gx, gy, gz)] = BlockRegistry.Id.GRAVITY_PAD

	# Small Crystal Glass gazebo arch
	var ax := 4
	var az := 11
	var ay := surface_tops[ax + az * ChunkData.SIZE_X]
	if ay > 0 and ay + 5 < ChunkData.SIZE_Y:
		for dy in range(1, 4):
			chunk.blocks[ChunkData.idx(ax, ay + dy, az)] = BlockRegistry.Id.RUNE_STONE
			chunk.blocks[ChunkData.idx(ax + 3, ay + dy, az)] = BlockRegistry.Id.RUNE_STONE
		for dx in range(4):
			chunk.blocks[ChunkData.idx(ax + dx, ay + 4, az)] = BlockRegistry.Id.CRYSTAL_GLASS
		chunk.blocks[ChunkData.idx(ax + 1, ay + 1, az)] = BlockRegistry.Id.MAGMA_CORE
