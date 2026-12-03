class_name PBRAtlasGenerator
extends RefCounted

## Generates crisp procedural PBR atlases (Albedo, Tangent Normal, and RME:
## Roughness / Metallic / Emission / Height) at runtime for End-Craft blocks.

const TILE_SIZE := 32
const COLS := BlockRegistry.ATLAS_COLS
const ROWS := BlockRegistry.ATLAS_ROWS

static var albedo_tex: ImageTexture
static var normal_tex: ImageTexture
static var rme_tex: ImageTexture
static var _generated: bool = false


static func ensure_generated() -> void:
	if _generated:
		return
	_generated = true

	var width := COLS * TILE_SIZE
	var height := ROWS * TILE_SIZE

	var albedo_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var normal_img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var rme_img := Image.create(width, height, false, Image.FORMAT_RGBA8)

	# Build each tile independently so height-to-normal Sobel stays tile-local
	for tile_idx in range(18):
		var tx := tile_idx % COLS
		var ty := tile_idx / COLS
		var ox := tx * TILE_SIZE
		var oy := ty * TILE_SIZE

		var hmap: PackedFloat32Array = PackedFloat32Array()
		hmap.resize(TILE_SIZE * TILE_SIZE)

		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				var p := _eval_tile_pixel(tile_idx, x, y)
				albedo_img.set_pixel(ox + x, oy + y, p["albedo"])
				rme_img.set_pixel(ox + x, oy + y, Color(p["rough"], p["metal"], p["emit"], p["height"]))
				hmap[y * TILE_SIZE + x] = p["height"]

		# Compute tangent-space normal from tile heightmap (wrapping within tile)
		var strength := _get_normal_strength(tile_idx)
		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				var xm := (x - 1 + TILE_SIZE) % TILE_SIZE
				var xp := (x + 1) % TILE_SIZE
				var ym := (y - 1 + TILE_SIZE) % TILE_SIZE
				var yp := (y + 1) % TILE_SIZE

				var h_l := hmap[y * TILE_SIZE + xm]
				var h_r := hmap[y * TILE_SIZE + xp]
				var h_u := hmap[ym * TILE_SIZE + x]
				var h_d := hmap[yp * TILE_SIZE + x]

				var dx := (h_l - h_r) * strength
				var dy := (h_u - h_d) * strength
				var n := Vector3(dx, dy, 1.0).normalized()
				normal_img.set_pixel(ox + x, oy + y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	albedo_tex = ImageTexture.create_from_image(albedo_img)
	normal_tex = ImageTexture.create_from_image(normal_img)
	rme_tex = ImageTexture.create_from_image(rme_img)


static func _get_normal_strength(tile_idx: int) -> float:
	match tile_idx:
		BlockRegistry.Tile.PRISM_CRYSTAL, BlockRegistry.Tile.VOID_SHARD_ORE, BlockRegistry.Tile.STAR_GOLD_ORE:
			return 4.2
		BlockRegistry.Tile.RUNE_STONE, BlockRegistry.Tile.GRAVITY_PAD_TOP, BlockRegistry.Tile.WAYSTONE_TOP, BlockRegistry.Tile.WAYSTONE_SIDE:
			return 4.5
		BlockRegistry.Tile.CRYSTAL_GLASS:
			return 2.0
		_:
			return 3.0


static func _hash(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


static func _value_noise(x: int, y: int, scale: int, seed_val: int) -> float:
	var gx := x / scale
	var gy := y / scale
	var fx := float(x % scale) / float(scale)
	var fy := float(y % scale) / float(scale)
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fy * fy * (3.0 - 2.0 * fy)

	var m := TILE_SIZE / scale
	var x0 := gx % m
	var x1 := (gx + 1) % m
	var y0 := gy % m
	var y1 := (gy + 1) % m

	var a := _hash(x0, y0, seed_val)
	var b := _hash(x1, y0, seed_val)
	var c := _hash(x0, y1, seed_val)
	var d := _hash(x1, y1, seed_val)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


static func _eval_tile_pixel(tile_idx: int, x: int, y: int) -> Dictionary:
	var u := float(x) / float(TILE_SIZE)
	var v := float(y) / float(TILE_SIZE)
	var n1 := _value_noise(x, y, 4, tile_idx * 17 + 1)
	var n2 := _value_noise(x, y, 2, tile_idx * 31 + 7)
	var fine := _hash(x, y, tile_idx * 53 + 13)
	var border := x == 0 or y == 0 or x == TILE_SIZE - 1 or y == TILE_SIZE - 1
	var inner_border := x == 1 or y == 1 or x == TILE_SIZE - 2 or y == TILE_SIZE - 2

	var albedo := Color(0.5, 0.5, 0.5, 1.0)
	var rough := 0.8
	var metal := 0.0
	var emit := 0.0
	var h := 0.5

	match tile_idx:
		BlockRegistry.Tile.ENDSTONE:
			var crater := smoothstep(0.55, 0.85, n1)
			var speck := 1.0 if fine > 0.92 else 0.0
			var base := Color(0.84, 0.80, 0.60).lerp(Color(0.70, 0.65, 0.46), crater)
			albedo = base.darkened(0.10 if speck > 0.5 else 0.0)
			h = 0.65 - crater * 0.35 - speck * 0.12
			rough = 0.84 - (0.08 if not border else 0.0)

		BlockRegistry.Tile.BASALT:
			var strata := absf(sin((u * 3.0 + n1 * 0.8) * PI))
			var col := Color(0.15, 0.17, 0.23).lerp(Color(0.24, 0.27, 0.35), strata * 0.6 + n2 * 0.4)
			if border:
				col = col.darkened(0.22)
			albedo = col
			h = 0.45 + strata * 0.30 + fine * 0.10 - (0.15 if border else 0.0)
			rough = 0.55 - strata * 0.18
			metal = 0.18

		BlockRegistry.Tile.AETHER_MOSS_TOP:
			var swirl := _value_noise(x, y, 4, 901)
			var glow_dot := 1.0 if (n2 > 0.78 and fine > 0.65) else 0.0
			albedo = Color(0.08, 0.36, 0.44).lerp(Color(0.22, 0.86, 0.78), swirl)
			if glow_dot > 0.5:
				albedo = Color(0.45, 1.0, 0.94)
				emit = 0.85
			else:
				emit = swirl * 0.18
			h = 0.55 + swirl * 0.35 + glow_dot * 0.1
			rough = 0.42 - swirl * 0.15

		BlockRegistry.Tile.AETHER_MOSS_SIDE:
			if y < 7 + int(n1 * 4.0):
				var t := _eval_tile_pixel(BlockRegistry.Tile.AETHER_MOSS_TOP, x, y)
				return t
			else:
				var e := _eval_tile_pixel(BlockRegistry.Tile.ENDSTONE, x, y)
				return e

		BlockRegistry.Tile.CRYSTAL_GLASS:
			var edge := x <= 1 or y <= 1 or x >= TILE_SIZE - 2 or y >= TILE_SIZE - 2
			var streak := absf((x - y) % 16) <= 1 and x > 4 and x < 26
			albedo = Color(0.55, 0.88, 1.0, 0.42)
			if edge:
				albedo = Color(0.82, 0.96, 1.0, 0.85)
				emit = 0.35
				h = 0.9
			elif streak:
				albedo = Color(0.92, 0.99, 1.0, 0.65)
				emit = 0.20
				h = 0.7
			else:
				h = 0.5
			rough = 0.08
			metal = 0.15

		BlockRegistry.Tile.PRISM_CRYSTAL:
			var facet := absf(u - 0.5) + absf(v - 0.5)
			var diag := sin((u + v) * 9.0 + n1 * 2.5) * 0.5 + 0.5
			albedo = Color(0.12, 0.78, 0.98).lerp(Color(0.75, 0.96, 1.0), diag * 0.65)
			if facet < 0.28:
				albedo = albedo.lerp(Color(0.95, 0.65, 1.0), 0.35)
			rough = 0.09
			metal = 0.35
			emit = 0.65 + diag * 0.35
			h = 0.4 + diag * 0.55

		BlockRegistry.Tile.VOID_SHARD_ORE:
			var base_b := _eval_tile_pixel(BlockRegistry.Tile.BASALT, x, y)
			var vein := n1 * 0.6 + n2 * 0.4
			if vein > 0.67:
				albedo = Color(0.74, 0.25, 1.0).lerp(Color(0.98, 0.65, 1.0), (vein - 0.67) * 3.0)
				rough = 0.14
				metal = 0.45
				emit = 0.90
				h = 0.92
			else:
				return base_b

		BlockRegistry.Tile.STAR_GOLD_ORE:
			var base_e := _eval_tile_pixel(BlockRegistry.Tile.BASALT, x, y)
			var nugget := n2 > 0.66 and n1 > 0.45
			if nugget:
				albedo = Color(1.0, 0.78, 0.20).lerp(Color(1.0, 0.95, 0.65), fine)
				rough = 0.14
				metal = 0.94
				emit = 0.28
				h = 0.95
			else:
				return base_e

		BlockRegistry.Tile.AETHER_LOG_SIDE:
			var bark := absf(sin((u * 6.0 + n1 * 0.7) * PI))
			var glow_vein := sin(u * 12.0 + v * 4.0) > 0.93
			albedo = Color(0.28, 0.24, 0.38).lerp(Color(0.46, 0.40, 0.58), bark)
			rough = 0.72
			h = 0.35 + bark * 0.5
			if glow_vein:
				albedo = Color(0.32, 0.92, 0.96)
				emit = 0.45
				rough = 0.25

		BlockRegistry.Tile.AETHER_LOG_TOP:
			var dist := Vector2(u - 0.5, v - 0.5).length()
			var ring := sin(dist * 34.0) * 0.5 + 0.5
			albedo = Color(0.32, 0.28, 0.44).lerp(Color(0.60, 0.52, 0.72), ring)
			if dist < 0.14:
				albedo = Color(0.35, 0.95, 0.96)
				emit = 0.55
			h = 0.45 + ring * 0.35
			rough = 0.65

		BlockRegistry.Tile.AETHER_LEAVES:
			var cluster := n1 * 0.55 + n2 * 0.45
			var highlight := fine > 0.80 and cluster > 0.55
			albedo = Color(0.06, 0.42, 0.40).lerp(Color(0.20, 0.88, 0.74), cluster)
			if highlight:
				albedo = Color(0.65, 1.0, 0.92)
				emit = 0.65
			else:
				emit = cluster * 0.22
			rough = 0.35
			h = 0.30 + cluster * 0.65

		BlockRegistry.Tile.MAGMA_CORE:
			var crack := n1 * 0.55 + n2 * 0.45
			if crack > 0.52:
				var heat := clampf((crack - 0.52) * 2.5, 0.0, 1.0)
				albedo = Color(0.95, 0.22, 0.05).lerp(Color(1.0, 0.88, 0.28), heat)
				emit = 0.65 + heat * 0.35
				rough = 0.28
				h = 0.35
			else:
				albedo = Color(0.12, 0.09, 0.10).lerp(Color(0.22, 0.14, 0.14), fine)
				rough = 0.82
				h = 0.85

		BlockRegistry.Tile.PRISM_TORCH:
			var frame := x <= 3 or y <= 3 or x >= TILE_SIZE - 4 or y >= TILE_SIZE - 4
			var cross := absf(u - 0.5) < 0.07 or absf(v - 0.5) < 0.07
			if frame or cross:
				albedo = Color(0.82, 0.68, 0.30) if not border else Color(0.25, 0.22, 0.28)
				metal = 0.85
				rough = 0.22
				h = 0.85
			else:
				var core := 1.0 - Vector2(u - 0.5, v - 0.5).length() * 1.8
				albedo = Color(0.45, 0.98, 1.0).lerp(Color(1.0, 0.96, 0.78), clampf(core, 0.0, 1.0))
				emit = 1.0
				rough = 0.12
				h = 0.55

		BlockRegistry.Tile.RUNE_STONE:
			var dx := absf(u - 0.5)
			var dy := absf(v - 0.5)
			var ring_rune := (absf(dx - 0.32) < 0.045 and dy < 0.34) or (absf(dy - 0.32) < 0.045 and dx < 0.34)
			var center_diamond := absf(dx + dy - 0.20) < 0.045
			if ring_rune or center_diamond:
				albedo = Color(0.32, 0.92, 1.0)
				emit = 0.95
				rough = 0.15
				metal = 0.3
				h = 0.35
			else:
				albedo = Color(0.20, 0.23, 0.30).lerp(Color(0.30, 0.34, 0.42), n2)
				if border or inner_border:
					albedo = albedo.darkened(0.22)
				rough = 0.52
				metal = 0.25
				h = 0.78 - (0.2 if border else 0.0)

		BlockRegistry.Tile.GRAVITY_PAD_TOP:
			var dist_g := Vector2(u - 0.5, v - 0.5).length()
			var ring_g := absf(dist_g - 0.34) < 0.06 or dist_g < 0.14
			if ring_g:
				albedo = Color(0.22, 1.0, 0.68)
				emit = 1.0
				rough = 0.15
				h = 0.92
			elif border:
				albedo = Color(0.18, 0.22, 0.28)
				metal = 0.85
				rough = 0.25
				h = 0.85
			else:
				albedo = Color(0.12, 0.26, 0.28)
				metal = 0.6
				rough = 0.3
				h = 0.55

		BlockRegistry.Tile.GRAVITY_PAD_SIDE:
			if y < 6:
				albedo = Color(0.25, 1.0, 0.70)
				emit = 0.90
				rough = 0.18
				h = 0.90
			else:
				albedo = Color(0.18, 0.20, 0.27)
				metal = 0.65
				rough = 0.38
				h = 0.65

		BlockRegistry.Tile.WAYSTONE_TOP:
			var d_w := Vector2(u - 0.5, v - 0.5).length()
			if d_w < 0.26:
				albedo = Color(0.65, 0.95, 1.0)
				emit = 1.0
				rough = 0.10
				h = 0.95
			elif absf(d_w - 0.38) < 0.045:
				albedo = Color(0.95, 0.78, 0.28)
				metal = 0.92
				rough = 0.18
				emit = 0.35
				h = 0.90
			else:
				albedo = Color(0.20, 0.22, 0.30)
				metal = 0.45
				rough = 0.42
				h = 0.60

		BlockRegistry.Tile.WAYSTONE_SIDE:
			var stripe := absf(u - 0.5) < 0.09
			if stripe:
				albedo = Color(0.45, 0.92, 1.0)
				emit = 0.95
				rough = 0.15
				h = 0.45
			elif y < 5 or y > TILE_SIZE - 6:
				albedo = Color(0.94, 0.76, 0.28)
				metal = 0.90
				rough = 0.20
				h = 0.88
			else:
				albedo = Color(0.18, 0.20, 0.28)
				metal = 0.35
				rough = 0.50
				h = 0.72

	return {
		"albedo": albedo,
		"rough": rough,
		"metal": metal,
		"emit": emit,
		"height": h,
	}
