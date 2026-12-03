class_name BlockRegistry
extends RefCounted

## Defines all block and item types in End-Craft, including PBR material traits,
## colored voxel light emission, and functional world behaviors.

enum Id {
	AIR = 0,
	ENDSTONE = 1,
	ABYSSAL_BASALT = 2,
	AETHER_MOSS = 3,
	CRYSTAL_GLASS = 4,
	PRISM_CRYSTAL = 5,
	VOID_SHARD_ORE = 6,
	STAR_GOLD_ORE = 7,
	AETHER_LOG = 8,
	AETHER_LEAVES = 9,
	MAGMA_CORE = 10,
	PRISM_TORCH = 11,
	RUNE_STONE = 12,
	GRAVITY_PAD = 13,
	WAYSTONE_BEACON = 14,
	AETHER_WATER = 15,
}

# Tool item IDs (negative or >= 100 so they don't collide with voxel IDs)
const ITEM_PRISM_PICKAXE := 100
const ITEM_GRAPPLE_CANNON := 101
const ITEM_STAR_BLADE := 102

const ATLAS_COLS := 8
const ATLAS_ROWS := 4

# Tile indices inside the 8x4 PBR texture atlas
enum Tile {
	ENDSTONE = 0,
	BASALT = 1,
	AETHER_MOSS_TOP = 2,
	AETHER_MOSS_SIDE = 3,
	CRYSTAL_GLASS = 4,
	PRISM_CRYSTAL = 5,
	VOID_SHARD_ORE = 6,
	STAR_GOLD_ORE = 7,
	AETHER_LOG_SIDE = 8,
	AETHER_LOG_TOP = 9,
	AETHER_LEAVES = 10,
	MAGMA_CORE = 11,
	PRISM_TORCH = 12,
	RUNE_STONE = 13,
	GRAVITY_PAD_TOP = 14,
	GRAVITY_PAD_SIDE = 15,
	WAYSTONE_TOP = 16,
	WAYSTONE_SIDE = 17,
}

static var _blocks: Dictionary = {}
static var _items: Dictionary = {}
static var _recipes: Array[Dictionary] = []
static var _initialized: bool = false


static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_register_block(Id.AIR, {
		"name": "Air",
		"solid": false,
		"opaque": false,
		"liquid": false,
		"hardness": 0.0,
		"light": Color(0, 0, 0),
		"tiles": [0, 0, 0],
		"color": Color(0, 0, 0, 0),
	})

	_register_block(Id.ENDSTONE, {
		"name": "Endstone",
		"solid": true,
		"opaque": true,
		"hardness": 1.1,
		"light": Color(0, 0, 0),
		"tiles": [Tile.ENDSTONE, Tile.ENDSTONE, Tile.ENDSTONE],
		"color": Color(0.86, 0.82, 0.64),
		"drop": Id.ENDSTONE,
	})

	_register_block(Id.ABYSSAL_BASALT, {
		"name": "Abyssal Basalt",
		"solid": true,
		"opaque": true,
		"hardness": 1.6,
		"light": Color(0, 0, 0),
		"tiles": [Tile.BASALT, Tile.BASALT, Tile.BASALT],
		"color": Color(0.20, 0.22, 0.28),
		"drop": Id.ABYSSAL_BASALT,
	})

	_register_block(Id.AETHER_MOSS, {
		"name": "Aether Turf",
		"solid": true,
		"opaque": true,
		"hardness": 0.7,
		"light": Color(0.05, 0.25, 0.28),
		"tiles": [Tile.AETHER_MOSS_TOP, Tile.AETHER_MOSS_SIDE, Tile.ENDSTONE],
		"color": Color(0.18, 0.82, 0.76),
		"drop": Id.AETHER_MOSS,
	})

	_register_block(Id.CRYSTAL_GLASS, {
		"name": "Crystal Glass",
		"solid": true,
		"opaque": false,
		"transparent": true,
		"hardness": 0.5,
		"light": Color(0.12, 0.22, 0.30),
		"tiles": [Tile.CRYSTAL_GLASS, Tile.CRYSTAL_GLASS, Tile.CRYSTAL_GLASS],
		"color": Color(0.65, 0.90, 1.0, 0.45),
		"drop": Id.CRYSTAL_GLASS,
	})

	_register_block(Id.PRISM_CRYSTAL, {
		"name": "Prism Crystal",
		"solid": true,
		"opaque": true,
		"hardness": 1.4,
		"light": Color(0.25, 0.95, 1.0),
		"tiles": [Tile.PRISM_CRYSTAL, Tile.PRISM_CRYSTAL, Tile.PRISM_CRYSTAL],
		"color": Color(0.25, 0.92, 1.0),
		"drop": Id.PRISM_CRYSTAL,
	})

	_register_block(Id.VOID_SHARD_ORE, {
		"name": "Void Shard Ore",
		"solid": true,
		"opaque": true,
		"hardness": 2.2,
		"light": Color(0.75, 0.22, 1.0),
		"tiles": [Tile.VOID_SHARD_ORE, Tile.VOID_SHARD_ORE, Tile.VOID_SHARD_ORE],
		"color": Color(0.68, 0.24, 0.98),
		"drop": Id.VOID_SHARD_ORE,
	})

	_register_block(Id.STAR_GOLD_ORE, {
		"name": "Star Gold Ore",
		"solid": true,
		"opaque": true,
		"hardness": 2.0,
		"light": Color(0.45, 0.35, 0.08),
		"tiles": [Tile.STAR_GOLD_ORE, Tile.STAR_GOLD_ORE, Tile.STAR_GOLD_ORE],
		"color": Color(1.0, 0.80, 0.24),
		"drop": Id.STAR_GOLD_ORE,
	})

	_register_block(Id.AETHER_LOG, {
		"name": "Aether Timber",
		"solid": true,
		"opaque": true,
		"hardness": 1.0,
		"light": Color(0, 0, 0),
		"tiles": [Tile.AETHER_LOG_TOP, Tile.AETHER_LOG_SIDE, Tile.AETHER_LOG_TOP],
		"color": Color(0.46, 0.40, 0.56),
		"drop": Id.AETHER_LOG,
	})

	_register_block(Id.AETHER_LEAVES, {
		"name": "Aether Canopy",
		"solid": true,
		"opaque": false,
		"transparent": false,
		"hardness": 0.35,
		"light": Color(0.10, 0.48, 0.42),
		"tiles": [Tile.AETHER_LEAVES, Tile.AETHER_LEAVES, Tile.AETHER_LEAVES],
		"color": Color(0.22, 0.92, 0.78),
		"drop": Id.AETHER_LEAVES,
	})

	_register_block(Id.MAGMA_CORE, {
		"name": "Magma Core",
		"solid": true,
		"opaque": true,
		"hardness": 1.8,
		"light": Color(1.0, 0.42, 0.12),
		"tiles": [Tile.MAGMA_CORE, Tile.MAGMA_CORE, Tile.MAGMA_CORE],
		"color": Color(1.0, 0.38, 0.12),
		"drop": Id.MAGMA_CORE,
	})

	_register_block(Id.PRISM_TORCH, {
		"name": "Prism Lantern",
		"solid": true,
		"opaque": true,
		"hardness": 0.4,
		"light": Color(0.95, 0.92, 0.72),
		"tiles": [Tile.PRISM_TORCH, Tile.PRISM_TORCH, Tile.PRISM_TORCH],
		"color": Color(1.0, 0.94, 0.70),
		"drop": Id.PRISM_TORCH,
	})

	_register_block(Id.RUNE_STONE, {
		"name": "Monolith Rune",
		"solid": true,
		"opaque": true,
		"hardness": 2.4,
		"light": Color(0.22, 0.68, 1.0),
		"tiles": [Tile.RUNE_STONE, Tile.RUNE_STONE, Tile.RUNE_STONE],
		"color": Color(0.32, 0.74, 0.98),
		"drop": Id.RUNE_STONE,
	})

	_register_block(Id.GRAVITY_PAD, {
		"name": "Gravity Pad",
		"solid": true,
		"opaque": true,
		"hardness": 0.9,
		"light": Color(0.20, 1.0, 0.65),
		"tiles": [Tile.GRAVITY_PAD_TOP, Tile.GRAVITY_PAD_SIDE, Tile.BASALT],
		"color": Color(0.25, 0.98, 0.68),
		"drop": Id.GRAVITY_PAD,
	})

	_register_block(Id.WAYSTONE_BEACON, {
		"name": "Waystone Beacon",
		"solid": true,
		"opaque": true,
		"hardness": 1.2,
		"light": Color(0.55, 0.85, 1.0),
		"tiles": [Tile.WAYSTONE_TOP, Tile.WAYSTONE_SIDE, Tile.BASALT],
		"color": Color(0.55, 0.85, 1.0),
		"drop": Id.WAYSTONE_BEACON,
	})

	_register_block(Id.AETHER_WATER, {
		"name": "Aether Liquid",
		"solid": false,
		"opaque": false,
		"liquid": true,
		"hardness": 0.0,
		"light": Color(0.08, 0.25, 0.35),
		"tiles": [0, 0, 0],
		"color": Color(0.12, 0.65, 0.85, 0.75),
	})

	_items[ITEM_PRISM_PICKAXE] = {
		"name": "Prism Pickaxe",
		"is_tool": true,
		"mine_speed": 2.6,
		"color": Color(0.30, 0.95, 1.0),
	}
	_items[ITEM_GRAPPLE_CANNON] = {
		"name": "Aether Grapple",
		"is_tool": true,
		"mine_speed": 1.0,
		"color": Color(0.75, 0.40, 1.0),
	}
	_items[ITEM_STAR_BLADE] = {
		"name": "Starlight Blade",
		"is_tool": true,
		"mine_speed": 1.4,
		"color": Color(1.0, 0.82, 0.30),
	}

	_recipes.assign([
		{
			"result": Id.PRISM_TORCH,
			"count": 4,
			"ingredients": {Id.PRISM_CRYSTAL: 1, Id.AETHER_LOG: 1},
		},
		{
			"result": Id.CRYSTAL_GLASS,
			"count": 4,
			"ingredients": {Id.ENDSTONE: 2, Id.PRISM_CRYSTAL: 1},
		},
		{
			"result": Id.GRAVITY_PAD,
			"count": 2,
			"ingredients": {Id.ABYSSAL_BASALT: 2, Id.VOID_SHARD_ORE: 1, Id.PRISM_CRYSTAL: 1},
		},
		{
			"result": Id.WAYSTONE_BEACON,
			"count": 1,
			"ingredients": {Id.RUNE_STONE: 2, Id.STAR_GOLD_ORE: 1, Id.PRISM_CRYSTAL: 1},
		},
		{
			"result": Id.RUNE_STONE,
			"count": 4,
			"ingredients": {Id.ABYSSAL_BASALT: 2, Id.PRISM_CRYSTAL: 1},
		},
		{
			"result": Id.MAGMA_CORE,
			"count": 2,
			"ingredients": {Id.ABYSSAL_BASALT: 2, Id.STAR_GOLD_ORE: 1},
		},
	])


static func _register_block(id: int, data: Dictionary) -> void:
	_blocks[id] = data


static func get_block(id: int) -> Dictionary:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR])


static func is_solid(id: int) -> bool:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR]).get("solid", false)


static func is_opaque(id: int) -> bool:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR]).get("opaque", false)


static func is_liquid(id: int) -> bool:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR]).get("liquid", false)


static func is_transparent_block(id: int) -> bool:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR]).get("transparent", false)


static func get_light_emission(id: int) -> Color:
	ensure_init()
	return _blocks.get(id, _blocks[Id.AIR]).get("light", Color(0, 0, 0))


static func get_tile_index(id: int, face_dir: int) -> int:
	# face_dir: 0=+Y(top), 1=-Y(bottom), 2..5=sides
	ensure_init()
	var tiles: Array = _blocks.get(id, _blocks[Id.AIR]).get("tiles", [0, 0, 0])
	if face_dir == 0:
		return tiles[0]
	if face_dir == 1:
		return tiles[2]
	return tiles[1]


static func get_item_info(id: int) -> Dictionary:
	ensure_init()
	if _items.has(id):
		return _items[id]
	return get_block(id)


static func is_tool(id: int) -> bool:
	ensure_init()
	return _items.has(id)


static func get_recipes() -> Array[Dictionary]:
	ensure_init()
	return _recipes


static func get_all_placeable_ids() -> Array[int]:
	ensure_init()
	var ids: Array[int] = [
		Id.ENDSTONE,
		Id.ABYSSAL_BASALT,
		Id.AETHER_MOSS,
		Id.CRYSTAL_GLASS,
		Id.PRISM_CRYSTAL,
		Id.VOID_SHARD_ORE,
		Id.STAR_GOLD_ORE,
		Id.AETHER_LOG,
		Id.AETHER_LEAVES,
		Id.MAGMA_CORE,
		Id.PRISM_TORCH,
		Id.RUNE_STONE,
		Id.GRAVITY_PAD,
		Id.WAYSTONE_BEACON,
	]
	return ids
