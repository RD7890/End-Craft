class_name PlayerController
extends CharacterBody3D

## Classic Minecraft-style first-person player controller with Jump, Sneak
## (camera crouch + ledge edge-guard), Sprint, Swimming, Mining & Building.

signal inventory_changed()
signal hotbar_selection_changed(slot: int)
signal target_block_changed(block_name: String, progress: float)

const WALK_SPEED := 5.4
const SPRINT_SPEED := 7.6
const SNEAK_SPEED := 2.4
const JUMP_VEL := 8.4
const GRAVITY := 24.0
const REACH := 5.6

var voxel_world: VoxelWorld
var synth_audio: SynthAudio

var camera_pivot: Node3D
var camera: Camera3D
var hand_pivot: Node3D
var held_model_node: Node3D
var block_outline: MeshInstance3D

var yaw: float = 0.0
var pitch: float = -0.1
var mouse_sensitivity: float = 0.0024
var base_fov: float = 75.0

var creative_mode: bool = false
var hp: float = 20.0
var is_sneaking: bool = false

var mining_target: Vector3i = Vector3i(999999, 999999, 999999)
var mining_progress: float = 0.0
var _place_cooldown: float = 0.0
var _swing_timer: float = 0.0
var _bob_phase: float = 0.0

var hotbar: Array[Dictionary] = []
var selected_slot: int = 0
var reserve_inventory: Dictionary = {}

# Touch input injection from HUD
var touch_move: Vector2 = Vector2.ZERO
var touch_jump_held: bool = false
var touch_sneak_toggle: bool = false
var touch_mine_held: bool = false

var mouse_captured: bool = false


func _ready() -> void:
	BlockRegistry.ensure_init()
	_build_player_rig()
	_init_starting_inventory()


func _build_player_rig() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.70
	col.shape = cap
	col.position = Vector3(0, 0.86, 0)
	add_child(col)

	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0, 1.56, 0)
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.fov = base_fov
	camera.far = 140.0
	camera.near = 0.08
	camera_pivot.add_child(camera)

	hand_pivot = Node3D.new()
	hand_pivot.position = Vector3(0.36, -0.30, -0.52)
	camera.add_child(hand_pivot)

	block_outline = ProceduralModels.create_block_outline()
	block_outline.visible = false


func setup_world(world: VoxelWorld, audio: SynthAudio) -> void:
	voxel_world = world
	synth_audio = audio
	if block_outline and not block_outline.is_inside_tree():
		voxel_world.add_child(block_outline)
	respawn_at_spawn()
	_refresh_held_model()


func respawn_at_spawn() -> void:
	var sy := voxel_world.get_surface_y_near(0, 0)
	global_position = Vector3(0.5, float(sy) + 0.2, 0.5)
	velocity = Vector3.ZERO
	hp = 20.0


func _init_starting_inventory() -> void:
	hotbar = [
		{"id": BlockRegistry.ITEM_PICKAXE, "count": 1},
		{"id": BlockRegistry.ITEM_SWORD, "count": 1},
		{"id": BlockRegistry.ITEM_SHOVEL, "count": 1},
		{"id": BlockRegistry.Id.PLANKS, "count": 32},
		{"id": BlockRegistry.Id.COBBLESTONE, "count": 32},
		{"id": BlockRegistry.Id.DIRT, "count": 32},
		{"id": BlockRegistry.Id.WOOD_LOG, "count": 16},
		{"id": BlockRegistry.Id.GLASS, "count": 16},
		{"id": BlockRegistry.Id.GLOWSTONE, "count": 8},
	]
	selected_slot = 0


func set_mouse_capture(captured: bool) -> void:
	mouse_captured = captured
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and mouse_captured:
		rotate_look(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			select_slot((selected_slot + 8) % 9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			select_slot((selected_slot + 1) % 9)
		elif event.pressed:
			if not mouse_captured and not (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()):
				set_mouse_capture(true)
			elif mouse_captured and event.button_index == MOUSE_BUTTON_RIGHT:
				trigger_place_action()


func rotate_look(dyaw: float, dpitch: float) -> void:
	yaw += dyaw
	pitch = clampf(pitch + dpitch, -1.52, 1.52)
	rotation.y = yaw
	camera_pivot.rotation.x = pitch


func select_slot(slot: int) -> void:
	selected_slot = clampi(slot, 0, 8)
	_refresh_held_model()
	hotbar_selection_changed.emit(selected_slot)


func get_selected_item() -> Dictionary:
	return hotbar[selected_slot]


func _refresh_held_model() -> void:
	if held_model_node:
		held_model_node.queue_free()
		held_model_node = null

	var item := get_selected_item()
	var iid: int = item["id"]
	if iid == BlockRegistry.Id.AIR or item["count"] <= 0:
		return

	if iid == BlockRegistry.ITEM_PICKAXE:
		held_model_node = ProceduralModels.create_pickaxe()
	elif iid == BlockRegistry.ITEM_SWORD:
		held_model_node = ProceduralModels.create_sword()
	elif iid == BlockRegistry.ITEM_SHOVEL:
		held_model_node = ProceduralModels.create_shovel()
	else:
		held_model_node = ProceduralModels.create_held_block(iid)

	hand_pivot.add_child(held_model_node)
	held_model_node.rotation_degrees = Vector3(-12, -20, 8)


func add_item(item_id: int, count: int = 1) -> void:
	for i in range(hotbar.size()):
		if hotbar[i]["id"] == item_id:
			hotbar[i]["count"] += count
			inventory_changed.emit()
			return
	for i in range(hotbar.size()):
		if hotbar[i]["id"] == BlockRegistry.Id.AIR or hotbar[i]["count"] <= 0:
			hotbar[i]["id"] = item_id
			hotbar[i]["count"] = count
			if i == selected_slot:
				_refresh_held_model()
			inventory_changed.emit()
			return
	reserve_inventory[item_id] = reserve_inventory.get(item_id, 0) + count
	inventory_changed.emit()


func get_item_count(item_id: int) -> int:
	var total := 0
	for s in hotbar:
		if s["id"] == item_id:
			total += s["count"]
	total += reserve_inventory.get(item_id, 0)
	return total


func consume_item(item_id: int, count: int = 1) -> bool:
	if creative_mode:
		return true
	if get_item_count(item_id) < count:
		return false
	var left := count
	for i in range(hotbar.size()):
		if hotbar[i]["id"] == item_id and hotbar[i]["count"] > 0:
			var take := mini(left, hotbar[i]["count"])
			hotbar[i]["count"] -= take
			left -= take
			if hotbar[i]["count"] <= 0:
				hotbar[i]["id"] = BlockRegistry.Id.AIR
			if left <= 0:
				_refresh_held_model()
				inventory_changed.emit()
				return true
	if reserve_inventory.has(item_id):
		reserve_inventory[item_id] = maxi(0, reserve_inventory[item_id] - left)
	_refresh_held_model()
	inventory_changed.emit()
	return true


func craft_recipe(recipe: Dictionary) -> bool:
	var ingredients: Dictionary = recipe["ingredients"]
	if not creative_mode:
		for ing_id in ingredients.keys():
			if get_item_count(ing_id) < ingredients[ing_id]:
				return false
		for ing_id in ingredients.keys():
			consume_item(ing_id, ingredients[ing_id])

	add_item(recipe["result"], recipe["count"])
	if synth_audio:
		synth_audio.play_chime()
	return true


func trigger_place_action() -> void:
	var sel := get_selected_item()
	var iid: int = sel["id"]
	if iid == BlockRegistry.Id.AIR or sel["count"] <= 0 or BlockRegistry.is_tool(iid):
		return
	if _place_cooldown > 0.0:
		return

	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := voxel_world.raycast_voxel(origin, dir, REACH)
	if hit["hit"]:
		var place_pos: Vector3i = hit["place_pos"]
		var p_box_min := global_position + Vector3(-0.28, 0.05, -0.28)
		var p_box_max := global_position + Vector3(0.28, 1.72, 0.28)
		var b_min := Vector3(place_pos)
		var b_max := b_min + Vector3.ONE
		var overlaps := (p_box_min.x < b_max.x and p_box_max.x > b_min.x) and \
						(p_box_min.y < b_max.y and p_box_max.y > b_min.y) and \
						(p_box_min.z < b_max.z and p_box_max.z > b_min.z)
		if overlaps:
			return
		if consume_item(iid, 1):
			voxel_world.set_block_at(place_pos, iid, true)
			_place_cooldown = 0.16
			_swing_timer = 0.20
			if synth_audio:
				synth_audio.play_place()


func _physics_process(delta: float) -> void:
	if not voxel_world:
		return

	_place_cooldown = maxf(0.0, _place_cooldown - delta)
	voxel_world.update_around_player(global_position)

	var picked := voxel_world.collect_nearby_pickups(global_position + Vector3(0, 0.9, 0), delta)
	for pid in picked:
		add_item(pid, 1)
		if synth_audio:
			synth_audio.play_pickup()

	for k in range(9):
		if Input.is_key_pressed(KEY_1 + k):
			select_slot(k)

	var move_vec := Vector2.ZERO
	if Input.is_action_pressed("move_forward"):
		move_vec.y -= 1.0
	if Input.is_action_pressed("move_backward"):
		move_vec.y += 1.0
	if Input.is_action_pressed("move_left"):
		move_vec.x -= 1.0
	if Input.is_action_pressed("move_right"):
		move_vec.x += 1.0
	move_vec += touch_move
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()

	is_sneaking = Input.is_action_pressed("sneak") or touch_sneak_toggle
	var target_eye_y := 1.24 if is_sneaking else 1.56
	camera_pivot.position.y = lerpf(camera_pivot.position.y, target_eye_y, delta * 12.0)

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()
	var wish_dir := (right * move_vec.x + forward * (-move_vec.y))

	var body_voxel := Vector3i(floori(global_position.x), floori(global_position.y + 0.4), floori(global_position.z))
	var in_water := voxel_world.get_block_at(body_voxel) == BlockRegistry.Id.WATER

	var jump_held := Input.is_action_pressed("jump") or touch_jump_held
	var sprinting := Input.is_action_pressed("sprint") and not is_sneaking

	if in_water:
		var speed := WALK_SPEED * 0.70
		velocity.x = lerpf(velocity.x, wish_dir.x * speed, delta * 6.0)
		velocity.z = lerpf(velocity.z, wish_dir.z * speed, delta * 6.0)
		velocity.y = lerpf(velocity.y, 4.8 if jump_held else -1.8, delta * 5.0)
	else:
		var target_speed := SNEAK_SPEED if is_sneaking else (SPRINT_SPEED if sprinting else WALK_SPEED)
		var accel := 14.0 if is_on_floor() else 6.0
		velocity.x = lerpf(velocity.x, wish_dir.x * target_speed, delta * accel)
		velocity.z = lerpf(velocity.z, wish_dir.z * target_speed, delta * accel)

		# Classic Minecraft Sneak edge-guard: keep feet from slipping off ledges
		if is_sneaking and is_on_floor():
			var next_x := global_position.x + velocity.x * delta
			var next_z := global_position.z + velocity.z * delta
			var foot_y := floori(global_position.y - 0.15)
			if not BlockRegistry.is_solid(voxel_world.get_block_at(Vector3i(floori(next_x), foot_y, floori(global_position.z)))):
				velocity.x = 0.0
			if not BlockRegistry.is_solid(voxel_world.get_block_at(Vector3i(floori(global_position.x), foot_y, floori(next_z)))):
				velocity.z = 0.0

		if jump_held and is_on_floor():
			velocity.y = JUMP_VEL
			if synth_audio:
				synth_audio.play_step()
		else:
			velocity.y -= GRAVITY * delta

	move_and_slide()

	if global_position.y < -8.0:
		respawn_at_spawn()

	_update_visual_fx(delta)
	_handle_mining_and_targeting(delta)


func _update_visual_fx(delta: float) -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.5:
		_bob_phase += delta * horiz_speed * 1.5
	var bob_x := cos(_bob_phase) * 0.015
	var bob_y := absf(sin(_bob_phase)) * 0.018

	_swing_timer = maxf(0.0, _swing_timer - delta)
	var swing_ang := sin((_swing_timer / 0.22) * PI) * 0.72 if _swing_timer > 0.0 else 0.0
	hand_pivot.position = Vector3(0.36 + bob_x, -0.30 - bob_y, -0.52)
	hand_pivot.rotation = Vector3(-swing_ang, swing_ang * 0.35, 0.0)


func _handle_mining_and_targeting(delta: float) -> void:
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := voxel_world.raycast_voxel(origin, dir, REACH)

	if hit["hit"]:
		var bpos: Vector3i = hit["pos"]
		if block_outline and block_outline.is_inside_tree():
			block_outline.visible = true
			block_outline.global_position = Vector3(bpos)
		var bname: String = str(BlockRegistry.get_block(hit["block_id"]).get("name", "Block"))

		var mine_active := (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and mouse_captured) or touch_mine_held
		if mine_active:
			if bpos != mining_target:
				mining_target = bpos
				mining_progress = 0.0

			var sel := get_selected_item()
			var tool_speed: float = BlockRegistry.get_item_info(sel["id"]).get("mine_speed", 1.0)
			if creative_mode:
				tool_speed = 99.0
			var hardness: float = maxf(0.15, BlockRegistry.get_block(hit["block_id"]).get("hardness", 1.0))
			if BlockRegistry.get_block(hit["block_id"]).get("unbreakable", false) and not creative_mode:
				mining_progress = 0.0
			else:
				mining_progress += (delta * tool_speed) / hardness
			if _swing_timer <= 0.02:
				_swing_timer = 0.20
				if synth_audio:
					synth_audio.play_mine()

			target_block_changed.emit(bname, clampf(mining_progress, 0.0, 1.0))

			if mining_progress >= 1.0:
				voxel_world.set_block_at(bpos, BlockRegistry.Id.AIR, true)
				mining_progress = 0.0
				if synth_audio:
					synth_audio.play_break()
		else:
			mining_progress = 0.0
			target_block_changed.emit(bname, 0.0)
	else:
		if block_outline:
			block_outline.visible = false
		mining_progress = 0.0
		target_block_changed.emit("", 0.0)
