class_name WorldGenerator
extends RefCounted

## Generates classic Minecraft-style terrain: rolling Grass Plains, Oak Forests,
## Sandy Beaches, Lakes/Oceans, Hills, Underground Caves, Coal/Iron/Gold/Diamond Ores,
## and Bedrock at y=0.

const SEA_LEVEL := 20

var seed_val: int = 202607
var _continent_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _cave_noise: FastNoiseLite
var _ore_noise: FastNoiseLite


func _init(p_seed: int = 202607) -> void:
	seed_val = p_seed
	BlockRegistry.ensure_init()

	_continent_noise = FastNoiseLite.new()
	_continent_noise.seed = seed_val
	_continent_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_continent_noise.frequency = 0.011
	_continent_noise.fractal_octaves = 3

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = seed_val + 101
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail_noise.frequency = 0.036
	_detail_noise.fractal_octaves = 2

	_cave_noise = FastNoiseLite.new()
	_cave_noise.seed = seed_val + 202
	_cave_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_cave_noise.frequency = 0.065
	_cave_noise.fractal_octaves = 2

	_ore_noise = FastNoiseLite.new()
	_ore_noise.seed = seed_val + 303
	_ore_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_ore_noise.frequency = 0.16


func _hash2(x: int, z: int, salt: int) -> float:
	var n := (x * 374761393 + z * 668265263 + seed_val + salt * 1274126177) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


func generate_chunk(chunk: ChunkData) -> void:
	var cx := chunk.chunk_pos.x
	var cz := chunk.chunk_pos.y

	var heights := PackedInt32Array()
	heights.resize(ChunkData.LAYER_SIZE)

	for lz in range(ChunkData.SIZE_Z):
		for lx in range(ChunkData.SIZE_X):
			var wx := cx * ChunkData.SIZE_X + lx
			var wz := cz * ChunkData.SIZE_Z + lz

			var c_val := _continent_noise.get_noise_2d(wx, wz)
			var d_val := _detail_noise.get_noise_2d(wx, wz)
			var h := 24 + int(c_val * 13.0 + d_val * 5.0)
			if abs(wx) < 10 and abs(wz) < 10:
				h = maxi(h, 23)
			h = clampi(h, 8, ChunkData.SIZE_Y - 12)
			heights[lx + lz * ChunkData.SIZE_X] = h

			chunk.blocks[ChunkData.idx(lx, 0, lz)] = BlockRegistry.Id.BEDROCK

			for y in range(1, h + 1):
				# Simple shallow caves below surface
				if y >= 3 and y <= h - 4:
					var cave := absf(_cave_noise.get_noise_3d(wx, y * 1.4, wz))
					if cave < 0.11:
						continue

				var bid := BlockRegistry.Id.STONE
				if y == h:
					bid = BlockRegistry.Id.SAND if h <= SEA_LEVEL + 1 else BlockRegistry.Id.GRASS
				elif y >= h - 3:
					bid = BlockRegistry.Id.SAND if h <= SEA_LEVEL + 1 else BlockRegistry.Id.DIRT
				else:
					var ore := _ore_noise.get_noise_3d(wx, y, wz)
					if y <= 12 and ore > 0.58:
						bid = BlockRegistry.Id.DIAMOND_ORE
					elif y <= 18 and ore > 0.50:
						bid = BlockRegistry.Id.GOLD_ORE
					elif y <= 32 and ore > 0.42:
						bid = BlockRegistry.Id.IRON_ORE
					elif ore < -0.46:
						bid = BlockRegistry.Id.COAL_ORE

				chunk.blocks[ChunkData.idx(lx, y, lz)] = bid

			if h < SEA_LEVEL:
				for y in range(h + 1, SEA_LEVEL + 1):
					chunk.blocks[ChunkData.idx(lx, y, lz)] = BlockRegistry.Id.WATER

	# Oak Trees inside chunk safe margin (2..13)
	for lz in range(2, ChunkData.SIZE_Z - 2):
		for lx in range(2, ChunkData.SIZE_X - 2):
			var h := heights[lx + lz * ChunkData.SIZE_X]
			if h <= SEA_LEVEL + 1 or h >= ChunkData.SIZE_Y - 9:
				continue
			var wx := cx * ChunkData.SIZE_X + lx
			var wz := cz * ChunkData.SIZE_Z + lz
			if absi(wx) <= 4 and absi(wz) <= 4:
				continue
			var r := _hash2(wx, wz, 77)
			if r > 0.980:
				_place_oak_tree(chunk, lx, h + 1, lz)

	# Helpful starter Glowstone pillar near spawn so warm lighting is visible at night
	if cx == 0 and cz == 0:
		var sy := heights[4 + 4 * ChunkData.SIZE_X]
		if sy + 4 < ChunkData.SIZE_Y:
			chunk.blocks[ChunkData.idx(4, sy + 1, 4)] = BlockRegistry.Id.WOOD_LOG
			chunk.blocks[ChunkData.idx(4, sy + 2, 4)] = BlockRegistry.Id.WOOD_LOG
			chunk.blocks[ChunkData.idx(4, sy + 3, 4)] = BlockRegistry.Id.GLOWSTONE

	chunk.recompute_lighting()
	chunk.is_generated = true
	chunk.is_dirty = true


func _place_oak_tree(chunk: ChunkData, x: int, y: int, z: int) -> void:
	var h: int = 4 + (absi(x * 7 + z * 13) % 2)
	if y + h + 2 >= ChunkData.SIZE_Y:
		return
	for dy in range(h):
		chunk.blocks[ChunkData.idx(x, y + dy, z)] = BlockRegistry.Id.WOOD_LOG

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
						chunk.blocks[ChunkData.idx(nx, y + dy, nz)] = BlockRegistry.Id.LEAVES
