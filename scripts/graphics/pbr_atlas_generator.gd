class_name PBRAtlasGenerator
extends RefCounted

## Generates crisp 16x16 Minecraft-style PBR texture atlases (Albedo, Tangent Normal,
## Roughness/Metallic/Emission) plus 32x32 isometric block & tool icons for the HUD.

const TILE_SIZE := 16
const COLS := BlockRegistry.ATLAS_COLS
const ROWS := BlockRegistry.ATLAS_ROWS

static var albedo_tex: ImageTexture
static var normal_tex: ImageTexture
static var rme_tex: ImageTexture
static var _albedo_img: Image
static var _item_icons: Dictionary = {}
static var _ui_icons: Dictionary = {}
static var _generated: bool = false


static func ensure_generated() -> void:
	if _generated:
		return
	_generated = true

	var width := COLS * TILE_SIZE
	var height := ROWS * TILE_SIZE

	_albedo_img = Image.create(width, height, false, Image.FORMAT_RGBA8)
	var normal_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var rme_img := Image.create(width, height, false, Image.FORMAT_RGBA8)

	for tile_idx in range(17):
		var tx := tile_idx % COLS
		var ty := tile_idx / COLS
		var ox := tx * TILE_SIZE
		var oy := ty * TILE_SIZE

		var hmap := PackedFloat32Array()
		hmap.resize(TILE_SIZE * TILE_SIZE)

		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				var p := _eval_tile_pixel(tile_idx, x, y)
				_albedo_img.set_pixel(ox + x, oy + y, p["albedo"])
				rme_img.set_pixel(ox + x, oy + y, Color(p["rough"], p["metal"], p["emit"], p["height"]))
				hmap[y * TILE_SIZE + x] = p["height"]

		var strength := 2.6
		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				var xm := (x - 1 + TILE_SIZE) % TILE_SIZE
				var xp := (x + 1) % TILE_SIZE
				var ym := (y - 1 + TILE_SIZE) % TILE_SIZE
				var yp := (y + 1) % TILE_SIZE

				var dx := (hmap[y * TILE_SIZE + xm] - hmap[y * TILE_SIZE + xp]) * strength
				var dy := (hmap[ym * TILE_SIZE + x] - hmap[yp * TILE_SIZE + x]) * strength
				var n := Vector3(dx, dy, 1.0).normalized()
				normal_img.set_pixel(ox + x, oy + y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	albedo_tex = ImageTexture.create_from_image(_albedo_img)
	normal_tex = ImageTexture.create_from_image(normal_img)
	rme_tex = ImageTexture.create_from_image(rme_img)

	_generate_all_icons()


static func get_item_icon(item_id: int) -> ImageTexture:
	ensure_generated()
	return _item_icons.get(item_id, null)


static func get_ui_icon(name: String) -> ImageTexture:
	ensure_generated()
	return _ui_icons.get(name, null)


static func _generate_all_icons() -> void:
	for bid in BlockRegistry.get_all_placeable_ids():
		_item_icons[bid] = _make_iso_block_icon(bid)

	_item_icons[BlockRegistry.ITEM_PICKAXE] = _make_pickaxe_icon(Color(0.32, 0.90, 0.96))
	_item_icons[BlockRegistry.ITEM_SWORD] = _make_sword_icon(Color(0.38, 0.92, 0.98))
	_item_icons[BlockRegistry.ITEM_SHOVEL] = _make_shovel_icon(Color(0.84, 0.86, 0.90))

	_ui_icons["up"] = _make_arrow_icon(Vector2i(0, -1))
	_ui_icons["down"] = _make_arrow_icon(Vector2i(0, 1))
	_ui_icons["left"] = _make_arrow_icon(Vector2i(-1, 0))
	_ui_icons["right"] = _make_arrow_icon(Vector2i(1, 0))
	_ui_icons["jump"] = _make_jump_icon()
	_ui_icons["sneak"] = _make_sneak_icon()
	_ui_icons["mine"] = _make_pickaxe_icon(Color(0.95, 0.85, 0.45))
	_ui_icons["place"] = _make_iso_block_icon(BlockRegistry.Id.COBBLESTONE)
	_ui_icons["bag"] = _make_bag_icon()
	_ui_icons["pause"] = _make_pause_icon()


static func _sample_tile(tile_idx: int, u: float, v: float) -> Color:
	var tx := (tile_idx % COLS) * TILE_SIZE
	var ty := (tile_idx / COLS) * TILE_SIZE
	var px := clampi(int(u * TILE_SIZE), 0, TILE_SIZE - 1)
	var py := clampi(int(v * TILE_SIZE), 0, TILE_SIZE - 1)
	return _albedo_img.get_pixel(tx + px, ty + py)


static func _make_iso_block_icon(block_id: int) -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var top_tile := BlockRegistry.get_tile_index(block_id, 0)
	var side_tile := BlockRegistry.get_tile_index(block_id, 2)

	# Simple isometric projection inside 32x32
	for py in range(size):
		for px in range(size):
			var nx := (float(px) - 15.5) / 13.0
			var ny := (float(py) - 15.5) / 13.0
			# Top diamond: |nx| + |ny * 2 + 1| <= 1
			var ty_top := ny * 2.0 + 1.0
			if absf(nx) + absf(ty_top) <= 1.0:
				var u := (nx + ty_top) * 0.5 + 0.5
				var v := (ty_top - nx) * 0.5 + 0.5
				var c := _sample_tile(top_tile, clampf(u, 0.0, 0.99), clampf(v, 0.0, 0.99))
				img.set_pixel(px, py, c)
			# Left face
			elif nx >= -1.0 and nx < 0.0:
				var y_top := -0.5 + (nx + 1.0) * 0.5
				var y_bot := y_top + 0.95
				if ny >= y_top and ny <= y_bot:
					var u := nx + 1.0
					var v := (ny - y_top) / 0.95
					var c := _sample_tile(side_tile, clampf(u, 0.0, 0.99), clampf(v, 0.0, 0.99))
					c = Color(c.r * 0.82, c.g * 0.82, c.b * 0.82, c.a)
					img.set_pixel(px, py, c)
			# Right face
			elif nx >= 0.0 and nx <= 1.0:
				var y_top := 0.0 - nx * 0.5
				var y_bot := y_top + 0.95
				if ny >= y_top and ny <= y_bot:
					var u := nx
					var v := (ny - y_top) / 0.95
					var c := _sample_tile(side_tile, clampf(u, 0.0, 0.99), clampf(v, 0.0, 0.99))
					c = Color(c.r * 0.65, c.g * 0.65, c.b * 0.65, c.a)
					img.set_pixel(px, py, c)

	return ImageTexture.create_from_image(img)


static func _make_pickaxe_icon(head_col: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var wood := Color(0.55, 0.36, 0.18)
	for i in range(6, 25):
		for w in range(-1, 2):
			img.set_pixel(i, 31 - i + w if (31 - i + w >= 0 and 31 - i + w < 32) else 15, wood)
	for x in range(11, 27):
		for y in range(5, 11):
			if abs((x - 19) + (y - 8)) <= 4 and (x >= 17 or y <= 9):
				img.set_pixel(x, y, head_col)
	for x in range(19, 27):
		img.set_pixel(x, 6, head_col.lightened(0.3))
		img.set_pixel(x, 7, head_col)
		img.set_pixel(25, x - 12, head_col)
		img.set_pixel(24, x - 12, head_col)
	return ImageTexture.create_from_image(img)


static func _make_sword_icon(blade_col: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var wood := Color(0.48, 0.30, 0.15)
	var guard := Color(0.88, 0.72, 0.25)
	for i in range(5, 11):
		img.set_pixel(i, 31 - i, wood)
		img.set_pixel(i + 1, 31 - i, wood)
	for d in range(-4, 5):
		img.set_pixel(11 + d, 20 + d, guard)
		img.set_pixel(12 + d, 20 + d, guard)
	for i in range(12, 27):
		img.set_pixel(i, 31 - i, blade_col)
		img.set_pixel(i + 1, 31 - i, blade_col.lightened(0.25))
		img.set_pixel(i, 30 - i, blade_col)
	return ImageTexture.create_from_image(img)


static func _make_shovel_icon(head_col: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var wood := Color(0.55, 0.36, 0.18)
	for i in range(6, 20):
		img.set_pixel(i, 31 - i, wood)
		img.set_pixel(i + 1, 31 - i, wood)
	for x in range(19, 27):
		for y in range(5, 13):
			if (x - 19) + (12 - y) <= 11:
				img.set_pixel(x, y, head_col)
	return ImageTexture.create_from_image(img)


static func _make_arrow_icon(dir: Vector2i) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := Color(1, 1, 1, 0.92)
	for y in range(32):
		for x in range(32):
			var dx := x - 16
			var dy := y - 16
			var hit := false
			if dir.y < 0:
				hit = (dy >= -9 and dy <= 8 and abs(dx) <= (dy + 10) * 0.75 and (dy <= 1 or abs(dx) <= 3))
			elif dir.y > 0:
				hit = (dy <= 9 and dy >= -8 and abs(dx) <= (10 - dy) * 0.75 and (dy >= -1 or abs(dx) <= 3))
			elif dir.x < 0:
				hit = (dx >= -9 and dx <= 8 and abs(dy) <= (dx + 10) * 0.75 and (dx <= 1 or abs(dy) <= 3))
			elif dir.x > 0:
				hit = (dx <= 9 and dx >= -8 and abs(dy) <= (10 - dx) * 0.75 and (dx >= -1 or abs(dy) <= 3))
			if hit:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _make_jump_icon() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := Color(1, 1, 1, 0.95)
	# Upward chevron + bar
	for y in range(6, 25):
		for x in range(6, 26):
			var dx := absi(x - 16)
			if y >= 7 and y <= 16 and dx <= (y - 6) and dx >= (y - 10):
				img.set_pixel(x, y, col)
			elif y >= 15 and y <= 24 and dx <= 2:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _make_sneak_icon() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := Color(1, 1, 1, 0.95)
	# Downward crouch diamond / arrows
	for y in range(6, 26):
		for x in range(6, 26):
			var dx := absi(x - 16)
			var dy := absi(y - 16)
			if dx + dy <= 8 and dx + dy >= 5:
				img.set_pixel(x, y, col)
			elif y >= 21 and y <= 24 and dx <= 6:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _make_bag_icon() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := Color(1, 1, 1, 0.92)
	for dx in [-8, 0, 8]:
		for y in range(14, 19):
			for x in range(14 + dx, 19 + dx):
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _make_pause_icon() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var col := Color(1, 1, 1, 0.92)
	for y in range(8, 24):
		for x in range(10, 14):
			img.set_pixel(x, y, col)
		for x in range(18, 22):
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _hash(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


static func _eval_tile_pixel(tile_idx: int, x: int, y: int) -> Dictionary:
	var n := _hash(x, y, tile_idx * 41 + 7)
	var n2 := _hash(x / 2, y / 2, tile_idx * 19 + 3)
	var border := x == 0 or y == 0 or x == TILE_SIZE - 1 or y == TILE_SIZE - 1

	var albedo := Color(0.5, 0.5, 0.5, 1.0)
	var rough := 0.82
	var metal := 0.0
	var emit := 0.0
	var h := 0.5

	match tile_idx:
		BlockRegistry.Tile.GRASS_TOP:
			albedo = Color(0.30, 0.64, 0.20).lerp(Color(0.46, 0.78, 0.28), n * 0.6 + n2 * 0.4)
			h = 0.5 + n * 0.35
			rough = 0.85

		BlockRegistry.Tile.GRASS_SIDE:
			var edge := 3 + int(n2 * 3.0)
			if y < edge:
				return _eval_tile_pixel(BlockRegistry.Tile.GRASS_TOP, x, y)
			else:
				return _eval_tile_pixel(BlockRegistry.Tile.DIRT, x, y)

		BlockRegistry.Tile.DIRT:
			albedo = Color(0.44, 0.30, 0.19).lerp(Color(0.60, 0.42, 0.27), n * 0.7 + n2 * 0.3)
			if n > 0.88:
				albedo = Color(0.36, 0.36, 0.36)
			h = 0.45 + n * 0.4
			rough = 0.90

		BlockRegistry.Tile.STONE:
			var band := _hash(x / 3, y, 51)
			albedo = Color(0.44, 0.46, 0.48).lerp(Color(0.58, 0.60, 0.62), band * 0.55 + n * 0.45)
			h = 0.5 + band * 0.35
			rough = 0.78

		BlockRegistry.Tile.COBBLESTONE:
			var cx := x % 5
			var cy := y % 4
			var seam := (cx == 0) or (cy == 0)
			albedo = Color(0.34, 0.35, 0.37) if seam else Color(0.45, 0.46, 0.48).lerp(Color(0.58, 0.59, 0.61), n2)
			h = 0.25 if seam else 0.75 + n * 0.2
			rough = 0.76

		BlockRegistry.Tile.LOG_SIDE:
			var bark := _hash(x, y / 3, 88)
			albedo = Color(0.32, 0.22, 0.12).lerp(Color(0.48, 0.34, 0.20), bark)
			h = 0.35 + bark * 0.55
			rough = 0.84

		BlockRegistry.Tile.LOG_TOP:
			var dx := absi(x - 7)
			var dy := absi(y - 7)
			var ring := maxi(dx, dy)
			if ring >= 6:
				albedo = Color(0.36, 0.25, 0.14)
			elif ring % 2 == 0:
				albedo = Color(0.66, 0.50, 0.30)
			else:
				albedo = Color(0.55, 0.40, 0.22)
			h = 0.55 + (0.2 if ring % 2 == 0 else 0.0)
			rough = 0.75

		BlockRegistry.Tile.LEAVES:
			var dense := n * 0.6 + n2 * 0.4
			albedo = Color(0.14, 0.42, 0.12).lerp(Color(0.32, 0.68, 0.22), dense)
			if dense < 0.25:
				albedo = Color(0.08, 0.25, 0.08)
			h = 0.3 + dense * 0.6
			rough = 0.78

		BlockRegistry.Tile.PLANKS:
			var plank_seam := (y % 4 == 0) or (x == 0 and (y / 4) % 2 == 0) or (x == 8 and (y / 4) % 2 == 1)
			albedo = Color(0.48, 0.34, 0.18) if plank_seam else Color(0.66, 0.50, 0.28).lerp(Color(0.76, 0.60, 0.36), n * 0.4 + n2 * 0.3)
			h = 0.30 if plank_seam else 0.70 + n * 0.15
			rough = 0.68

		BlockRegistry.Tile.SAND:
			albedo = Color(0.80, 0.74, 0.52).lerp(Color(0.92, 0.87, 0.66), n * 0.6 + n2 * 0.4)
			h = 0.45 + n * 0.25
			rough = 0.88

		BlockRegistry.Tile.GLASS:
			if border:
				albedo = Color(0.76, 0.92, 0.98, 0.92)
				h = 0.85
			elif (x + y == 7 or x + y == 8) and x >= 3 and x <= 6:
				albedo = Color(0.95, 0.99, 1.0, 0.78)
				h = 0.6
			else:
				albedo = Color(0.68, 0.88, 0.98, 0.24)
				h = 0.5
			rough = 0.08
			metal = 0.15

		BlockRegistry.Tile.GLOWSTONE:
			var cell := _hash(x / 2, y / 2, 131)
			if cell > 0.45:
				albedo = Color(0.98, 0.84, 0.42).lerp(Color(1.0, 0.96, 0.75), n)
				emit = 0.92
				h = 0.8
			else:
				albedo = Color(0.62, 0.45, 0.20)
				emit = 0.25
				h = 0.45
			rough = 0.35

		BlockRegistry.Tile.COAL_ORE:
			var st := _eval_tile_pixel(BlockRegistry.Tile.STONE, x, y)
			if n2 > 0.72 and n > 0.45:
				albedo = Color(0.12, 0.12, 0.14)
				rough = 0.45
				h = 0.85
			else:
				return st

		BlockRegistry.Tile.IRON_ORE:
			var st := _eval_tile_pixel(BlockRegistry.Tile.STONE, x, y)
			if n2 > 0.72 and n > 0.45:
				albedo = Color(0.84, 0.68, 0.56)
				metal = 0.75
				rough = 0.30
				h = 0.88
			else:
				return st

		BlockRegistry.Tile.GOLD_ORE:
			var st := _eval_tile_pixel(BlockRegistry.Tile.STONE, x, y)
			if n2 > 0.72 and n > 0.45:
				albedo = Color(0.98, 0.82, 0.22)
				metal = 0.92
				rough = 0.18
				emit = 0.15
				h = 0.92
			else:
				return st

		BlockRegistry.Tile.DIAMOND_ORE:
			var st := _eval_tile_pixel(BlockRegistry.Tile.STONE, x, y)
			if n2 > 0.72 and n > 0.45:
				albedo = Color(0.28, 0.92, 0.98)
				metal = 0.40
				rough = 0.12
				emit = 0.55
				h = 0.94
			else:
				return st

		BlockRegistry.Tile.BEDROCK:
			albedo = Color(0.10, 0.10, 0.12).lerp(Color(0.28, 0.28, 0.32), n * 0.5 + n2 * 0.5)
			h = 0.3 + n * 0.6
			rough = 0.92

	return {
		"albedo": albedo,
		"rough": rough,
		"metal": metal,
		"emit": emit,
		"height": h,
	}
