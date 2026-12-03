class_name BlockRegistry
extends RefCounted

## Classic Minecraft-style block and item registry with PBR surface traits,
## warm block lighting, and crafting recipes.

enum Id {
	AIR = 0,
	GRASS = 1,
	DIRT = 2,
	STONE = 3,
	COBBLESTONE = 4,
	WOOD_LOG = 5,
	LEAVES = 6,
	PLANKS = 7,
	SAND = 8,
	GLASS = 9,
	GLOWSTONE = 10,
	COAL_ORE = 11,
	IRON_ORE = 12,
	GOLD_ORE = 13,
	DIAMOND_ORE = 14,
	WATER = 15,
	BEDROCK = 16,
}

const ITEM_PICKAXE := 100
const ITEM_SWORD := 101
const ITEM_SHOVEL := 102

const ATLAS_COLS := 8
const ATLAS_ROWS := 4

enum Tile {
	GRASS_TOP = 0,
	GRASS_SIDE = 1,
	DIRT = 2,
	STONE = 3,
	COBBLESTONE = 4,
	LOG_SIDE = 5,
	LOG_TOP = 6,
	LEAVES = 7,
	PLANKS = 8,
	SAND = 9,
	GLASS = 10,
	GLOWSTONE = 11,
	COAL_ORE = 12,
	IRON_ORE = 13,
	GOLD_ORE = 14,
	DIAMOND_ORE = 15,
	BEDROCK = 16,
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

	_register_block(Id.GRASS, {
		"name": "Grass Block",
		"solid": true,
		"opaque": true,
		"hardness": 0.6,
		"light": Color(0, 0, 0),
		"tiles": [Tile.GRASS_TOP, Tile.GRASS_SIDE, Tile.DIRT],
		"color": Color(0.38, 0.72, 0.25),
		"drop": Id.DIRT,
	})

	_register_block(Id.DIRT, {
		"name": "Dirt",
		"solid": true,
		"opaque": true,
		"hardness": 0.55,
		"light": Color(0, 0, 0),
		"tiles": [Tile.DIRT, Tile.DIRT, Tile.DIRT],
		"color": Color(0.52, 0.36, 0.24),
		"drop": Id.DIRT,
	})

	_register_block(Id.STONE, {
		"name": "Stone",
		"solid": true,
		"opaque": true,
		"hardness": 1.35,
		"light": Color(0, 0, 0),
		"tiles": [Tile.STONE, Tile.STONE, Tile.STONE],
		"color": Color(0.52, 0.54, 0.56),
		"drop": Id.COBBLESTONE,
	})

	_register_block(Id.COBBLESTONE, {
		"name": "Cobblestone",
		"solid": true,
		"opaque": true,
		"hardness": 1.45,
		"light": Color(0, 0, 0),
		"tiles": [Tile.COBBLESTONE, Tile.COBBLESTONE, Tile.COBBLESTONE],
		"color": Color(0.46, 0.47, 0.49),
		"drop": Id.COBBLESTONE,
	})

	_register_block(Id.WOOD_LOG, {
		"name": "Oak Log",
		"solid": true,
		"opaque": true,
		"hardness": 1.0,
		"light": Color(0, 0, 0),
		"tiles": [Tile.LOG_TOP, Tile.LOG_SIDE, Tile.LOG_TOP],
		"color": Color(0.42, 0.30, 0.18),
		"drop": Id.WOOD_LOG,
	})

	_register_block(Id.LEAVES, {
		"name": "Oak Leaves",
		"solid": true,
		"opaque": false,
		"hardness": 0.28,
		"light": Color(0, 0, 0),
		"tiles": [Tile.LEAVES, Tile.LEAVES, Tile.LEAVES],
		"color": Color(0.24, 0.56, 0.18),
		"drop": Id.LEAVES,
	})

	_register_block(Id.PLANKS, {
		"name": "Oak Planks",
		"solid": true,
		"opaque": true,
		"hardness": 0.9,
		"light": Color(0, 0, 0),
		"tiles": [Tile.PLANKS, Tile.PLANKS, Tile.PLANKS],
		"color": Color(0.68, 0.52, 0.32),
		"drop": Id.PLANKS,
	})

	_register_block(Id.SAND, {
		"name": "Sand",
		"solid": true,
		"opaque": true,
		"hardness": 0.5,
		"light": Color(0, 0, 0),
		"tiles": [Tile.SAND, Tile.SAND, Tile.SAND],
		"color": Color(0.86, 0.80, 0.58),
		"drop": Id.SAND,
	})

	_register_block(Id.GLASS, {
		"name": "Glass",
		"solid": true,
		"opaque": false,
		"transparent": true,
		"hardness": 0.4,
		"light": Color(0, 0, 0),
		"tiles": [Tile.GLASS, Tile.GLASS, Tile.GLASS],
		"color": Color(0.75, 0.92, 1.0, 0.45),
		"drop": Id.GLASS,
	})

	_register_block(Id.GLOWSTONE, {
		"name": "Glowstone",
		"solid": true,
		"opaque": true,
		"hardness": 0.55,
		"light": Color(1.0, 0.82, 0.42),
		"tiles": [Tile.GLOWSTONE, Tile.GLOWSTONE, Tile.GLOWSTONE],
		"color": Color(0.98, 0.82, 0.40),
		"drop": Id.GLOWSTONE,
	})

	_register_block(Id.COAL_ORE, {
		"name": "Coal Ore",
		"solid": true,
		"opaque": true,
		"hardness": 1.6,
		"light": Color(0, 0, 0),
		"tiles": [Tile.COAL_ORE, Tile.COAL_ORE, Tile.COAL_ORE],
		"color": Color(0.30, 0.31, 0.33),
		"drop": Id.COAL_ORE,
	})

	_register_block(Id.IRON_ORE, {
		"name": "Iron Ore",
		"solid": true,
		"opaque": true,
		"hardness": 1.8,
		"light": Color(0, 0, 0),
		"tiles": [Tile.IRON_ORE, Tile.IRON_ORE, Tile.IRON_ORE],
		"color": Color(0.74, 0.62, 0.52),
		"drop": Id.IRON_ORE,
	})

	_register_block(Id.GOLD_ORE, {
		"name": "Gold Ore",
		"solid": true,
		"opaque": true,
		"hardness": 2.0,
		"light": Color(0.15, 0.12, 0.02),
		"tiles": [Tile.GOLD_ORE, Tile.GOLD_ORE, Tile.GOLD_ORE],
		"color": Color(0.95, 0.80, 0.24),
		"drop": Id.GOLD_ORE,
	})

	_register_block(Id.DIAMOND_ORE, {
		"name": "Diamond Ore",
		"solid": true,
		"opaque": true,
		"hardness": 2.4,
		"light": Color(0.10, 0.35, 0.42),
		"tiles": [Tile.DIAMOND_ORE, Tile.DIAMOND_ORE, Tile.DIAMOND_ORE],
		"color": Color(0.32, 0.88, 0.94),
		"drop": Id.DIAMOND_ORE,
	})

	_register_block(Id.WATER, {
		"name": "Water",
		"solid": false,
		"opaque": false,
		"liquid": true,
		"hardness": 0.0,
		"light": Color(0, 0, 0),
		"tiles": [0, 0, 0],
		"color": Color(0.16, 0.50, 0.88, 0.72),
	})

	_register_block(Id.BEDROCK, {
		"name": "Bedrock",
		"solid": true,
		"opaque": true,
		"hardness": 9999.0,
		"unbreakable": true,
		"light": Color(0, 0, 0),
		"tiles": [Tile.BEDROCK, Tile.BEDROCK, Tile.BEDROCK],
		"color": Color(0.18, 0.18, 0.20),
		"drop": Id.AIR,
	})

	_items[ITEM_PICKAXE] = {
		"name": "Diamond Pickaxe",
		"is_tool": true,
		"mine_speed": 2.8,
		"color": Color(0.32, 0.88, 0.94),
	}
	_items[ITEM_SWORD] = {
		"name": "Diamond Sword",
		"is_tool": true,
		"mine_speed": 1.4,
		"color": Color(0.45, 0.92, 0.98),
	}
	_items[ITEM_SHOVEL] = {
		"name": "Iron Shovel",
		"is_tool": true,
		"mine_speed": 2.4,
		"color": Color(0.84, 0.86, 0.90),
	}

	_recipes.assign([
		{
			"result": Id.PLANKS,
			"count": 4,
			"ingredients": {Id.WOOD_LOG: 1},
		},
		{
			"result": Id.GLASS,
			"count": 4,
			"ingredients": {Id.SAND: 2, Id.COAL_ORE: 1},
		},
		{
			"result": Id.GLOWSTONE,
			"count": 2,
			"ingredients": {Id.COBBLESTONE: 2, Id.GOLD_ORE: 1},
		},
		{
			"result": Id.COBBLESTONE,
			"count": 2,
			"ingredients": {Id.DIRT: 2, Id.SAND: 1},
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
		Id.GRASS,
		Id.DIRT,
		Id.STONE,
		Id.COBBLESTONE,
		Id.WOOD_LOG,
		Id.LEAVES,
		Id.PLANKS,
		Id.SAND,
		Id.GLASS,
		Id.GLOWSTONE,
		Id.COAL_ORE,
		Id.IRON_ORE,
		Id.GOLD_ORE,
		Id.DIAMOND_ORE,
	]
	return ids
