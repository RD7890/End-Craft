class_name ChunkData
extends RefCounted

## Stores voxel block IDs and packed 4-channel (R, G, B, Sky) voxel lighting
## for a 16 x 80 x 16 world column.

const SIZE_X := 16
const SIZE_Y := 80
const SIZE_Z := 16
const LAYER_SIZE := SIZE_X * SIZE_Z
const TOTAL_VOXELS := SIZE_X * SIZE_Y * SIZE_Z

var chunk_pos: Vector2i
var blocks: PackedByteArray
var light_data: PackedInt32Array
var is_generated: bool = false
var is_dirty: bool = true


func _init(p_chunk_pos: Vector2i = Vector2i.ZERO) -> void:
	chunk_pos = p_chunk_pos
	blocks = PackedByteArray()
	blocks.resize(TOTAL_VOXELS)
	light_data = PackedInt32Array()
	light_data.resize(TOTAL_VOXELS)


static func idx(x: int, y: int, z: int) -> int:
	return x + z * SIZE_X + y * LAYER_SIZE


func get_block(x: int, y: int, z: int) -> int:
	if x < 0 or x >= SIZE_X or y < 0 or y >= SIZE_Y or z < 0 or z >= SIZE_Z:
		return BlockRegistry.Id.AIR
	return blocks[x + z * SIZE_X + y * LAYER_SIZE]


func set_block(x: int, y: int, z: int, block_id: int) -> void:
	if x < 0 or x >= SIZE_X or y < 0 or y >= SIZE_Y or z < 0 or z >= SIZE_Z:
		return
	blocks[x + z * SIZE_X + y * LAYER_SIZE] = block_id
	is_dirty = true


func get_packed_light(x: int, y: int, z: int) -> int:
	if y < 0:
		return 0
	if y >= SIZE_Y:
		return 15 << 12 # Full sky light above world ceiling
	if x < 0 or x >= SIZE_X or z < 0 or z >= SIZE_Z:
		return 10 << 12
	return light_data[x + z * SIZE_X + y * LAYER_SIZE]


func get_light_color(x: int, y: int, z: int) -> Color:
	var packed := get_packed_light(x, y, z)
	var r := float(packed & 15) / 15.0
	var g := float((packed >> 4) & 15) / 15.0
	var b := float((packed >> 8) & 15) / 15.0
	var sky := float((packed >> 12) & 15) / 15.0
	# Sky light carries subtle cool daylight bounce; block light carries full RGB
	return Color(
		maxf(r, sky * 0.42),
		maxf(g, sky * 0.50),
		maxf(b, sky * 0.62),
		1.0
	)


func recompute_lighting() -> void:
	BlockRegistry.ensure_init()
	light_data.fill(0)

	var sky_queue := PackedInt32Array()
	var rgb_queue := PackedInt32Array()

	# 1. Vertical sunlight column pass + emissive seed collection
	for z in range(SIZE_Z):
		for x in range(SIZE_X):
			var sky_val := 15
			for y in range(SIZE_Y - 1, -1, -1):
				var i := x + z * SIZE_X + y * LAYER_SIZE
				var bid := blocks[i]
				if BlockRegistry.is_opaque(bid):
					sky_val = 0
				elif bid == BlockRegistry.Id.AETHER_LEAVES or bid == BlockRegistry.Id.AETHER_WATER:
					sky_val = maxi(0, sky_val - 2)
				elif bid == BlockRegistry.Id.CRYSTAL_GLASS:
					sky_val = maxi(0, sky_val - 1)

				if sky_val > 0:
					light_data[i] = sky_val << 12
					if sky_val >= 2:
						sky_queue.append(i)

				var emit: Color = BlockRegistry.get_light_emission(bid)
				if emit.r > 0.01 or emit.g > 0.01 or emit.b > 0.01:
					var lr := clampi(int(round(emit.r * 15.0)), 0, 15)
					var lg := clampi(int(round(emit.g * 15.0)), 0, 15)
					var lb := clampi(int(round(emit.b * 15.0)), 0, 15)
					light_data[i] = (light_data[i] & (15 << 12)) | lr | (lg << 4) | (lb << 8)
					rgb_queue.append(i)

	# 2. Horizontal/vertical skylight spread under overhangs
	var head := 0
	while head < sky_queue.size():
		var curr_idx := sky_queue[head]
		head += 1
		var curr_sky := (light_data[curr_idx] >> 12) & 15
		if curr_sky <= 1:
			continue

		var cy := curr_idx / LAYER_SIZE
		var rem := curr_idx % LAYER_SIZE
		var cz := rem / SIZE_X
		var cx := rem % SIZE_X
		var next_sky := curr_sky - 2

		# 6 neighbors
		if cx + 1 < SIZE_X:
			_spread_sky(curr_idx + 1, next_sky, sky_queue)
		if cx - 1 >= 0:
			_spread_sky(curr_idx - 1, next_sky, sky_queue)
		if cz + 1 < SIZE_Z:
			_spread_sky(curr_idx + SIZE_X, next_sky, sky_queue)
		if cz - 1 >= 0:
			_spread_sky(curr_idx - SIZE_X, next_sky, sky_queue)
		if cy + 1 < SIZE_Y:
			_spread_sky(curr_idx + LAYER_SIZE, next_sky, sky_queue)
		if cy - 1 >= 0:
			_spread_sky(curr_idx - LAYER_SIZE, next_sky, sky_queue)

	# 3. Colored RGB block-light BFS flood fill
	head = 0
	while head < rgb_queue.size():
		var curr_idx := rgb_queue[head]
		head += 1
		var p := light_data[curr_idx]
		var r := p & 15
		var g := (p >> 4) & 15
		var b := (p >> 8) & 15
		if r <= 1 and g <= 1 and b <= 1:
			continue

		var nr := maxi(0, r - 1)
		var ng := maxi(0, g - 1)
		var nb := maxi(0, b - 1)

		var cy := curr_idx / LAYER_SIZE
		var rem := curr_idx % LAYER_SIZE
		var cz := rem / SIZE_X
		var cx := rem % SIZE_X

		if cx + 1 < SIZE_X:
			_spread_rgb(curr_idx + 1, nr, ng, nb, rgb_queue)
		if cx - 1 >= 0:
			_spread_rgb(curr_idx - 1, nr, ng, nb, rgb_queue)
		if cz + 1 < SIZE_Z:
			_spread_rgb(curr_idx + SIZE_X, nr, ng, nb, rgb_queue)
		if cz - 1 >= 0:
			_spread_rgb(curr_idx - SIZE_X, nr, ng, nb, rgb_queue)
		if cy + 1 < SIZE_Y:
			_spread_rgb(curr_idx + LAYER_SIZE, nr, ng, nb, rgb_queue)
		if cy - 1 >= 0:
			_spread_rgb(curr_idx - LAYER_SIZE, nr, ng, nb, rgb_queue)


func _spread_sky(n_idx: int, next_sky: int, queue: PackedInt32Array) -> void:
	if BlockRegistry.is_opaque(blocks[n_idx]):
		return
	var cur := light_data[n_idx]
	var cur_sky := (cur >> 12) & 15
	if next_sky > cur_sky:
		light_data[n_idx] = (cur & 0x0FFF) | (next_sky << 12)
		queue.append(n_idx)


func _spread_rgb(n_idx: int, nr: int, ng: int, nb: int, queue: PackedInt32Array) -> void:
	if BlockRegistry.is_opaque(blocks[n_idx]):
		return
	var cur := light_data[n_idx]
	var cr := cur & 15
	var cg := (cur >> 4) & 15
	var cb := (cur >> 8) & 15
	if nr > cr or ng > cg or nb > cb:
		var r := maxi(cr, nr)
		var g := maxi(cg, ng)
		var b := maxi(cb, nb)
		light_data[n_idx] = (cur & (15 << 12)) | r | (g << 4) | (b << 8)
		queue.append(n_idx)
