class_name PlayerController
extends CharacterBody3D

## First-person End-Craft explorer with Aether Glide, Grapple Beam, Resonance Sonar,
## Gravity Pad boosts, block mining/placement, and hybrid Mouse+Keyboard + Touch inputs.

signal inventory_changed()
signal hotbar_selection_changed(slot: int)
signal target_block_changed(block_name: String, progress: float)
signal status_changed(hp: float, aether: float, mode_text: String)
signal action_feedback(msg: String)

const WALK_SPEED := 6.6
const SPRINT_SPEED := 10.2
const JUMP_VEL := 8.6
const GRAVITY := 22.0
const REACH := 6.8
const GRAPPLE_MAX_DIST := 44.0

var voxel_world: VoxelWorld
var creature_manager: CreatureManager
var synth_audio: SynthAudio

var camera_pivot: Node3D
var camera: Camera3D
var hand_pivot: Node3D
var held_model_node: Node3D
var block_outline: MeshInstance3D
var grapple_beam: MeshInstance3D
var player_light: OmniLight3D

var yaw: float = 0.0
var pitch: float = -0.15
var mouse_sensitivity: float = 0.0024
var base_fov: float = 78.0

var creative_mode: bool = false
var hp: float = 100.0
var aether_energy: float = 100.0
var is_gliding: bool = false
var jumps_left: int = 2

# Grapple state
var is_grappling: bool = false
var grapple_point: Vector3 = Vector3.ZERO
var grapple_timer: float = 0.0

# Mining state
var is_mining_held: bool = false
var mining_target: Vector3i = Vector3i(999999, 999999, 999999)
var mining_progress: float = 0.0
var _place_cooldown: float = 0.0
var _swing_timer: float = 0.0
var _bob_phase: float = 0.0

# Inventory: 9 hotbar slots + reserve dictionary
var hotbar: Array[Dictionary] = []
var selected_slot: int = 0
var reserve_inventory: Dictionary = {}

# Touch input injection from HUD
var touch_move: Vector2 = Vector2.ZERO
var touch_jump_pressed: bool = false
var touch_jump_held: bool = false
var touch_mine_held: bool = false

var mouse_captured: bool = false


func _ready() -> void:
	BlockRegistry.ensure_init()
	_build_player_rig()
	_init_starting_inventory()


func _build_player_rig() -> void:
	# Collision capsule for Jolt Physics
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0, 0.88, 0)
	add_child(col)

	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(0, 1.54, 0)
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.fov = base_fov
	camera.far = 260.0
	camera.near = 0.08
	camera_pivot.add_child(camera)

	# Subtle player lantern aura so caves & held crystals cast nearby light
	player_light = OmniLight3D.new()
	player_light.light_color = Color(0.45, 0.90, 1.0)
	player_light.light_energy = 1.15
	player_light.omni_range = 9.0
	camera_pivot.add_child(player_light)

	hand_pivot = Node3D.new()
	hand_pivot.position = Vector3(0.36, -0.30, -0.52)
	camera.add_child(hand_pivot)

	block_outline = ProceduralModels.create_block_outline()
	block_outline.visible = false

	grapple_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.04
	cyl.height = 1.0
	grapple_beam.mesh = cyl
	grapple_beam.visible = false
	grapple_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func setup_world(world: VoxelWorld, creatures: CreatureManager, audio: SynthAudio) -> void:
	voxel_world = world
	creature_manager = creatures
	synth_audio = audio
	if block_outline and not block_outline.is_inside_tree():
		voxel_world.add_child(block_outline)
	if grapple_beam:
		if not grapple_beam.is_inside_tree():
			voxel_world.add_child(grapple_beam)
		if voxel_world.holo_material:
			grapple_beam.material_override = voxel_world.holo_material
	respawn_at_sanctuary()
	_refresh_held_model()


func respawn_at_sanctuary() -> void:
	var sy := voxel_world.get_surface_y_near(0, 0)
	global_position = Vector3(0.5, float(sy) + 0.5, 0.5)
	velocity = Vector3.ZERO
	hp = 100.0
	aether_energy = 100.0
	is_grappling = false


func _init_starting_inventory() -> void:
	hotbar = [
		{"id": BlockRegistry.ITEM_PRISM_PICKAXE, "count": 1},
		{"id": BlockRegistry.ITEM_GRAPPLE_CANNON, "count": 1},
		{"id": BlockRegistry.ITEM_STAR_BLADE, "count": 1},
		{"id": BlockRegistry.Id.PRISM_TORCH, "count": 16},
		{"id": BlockRegistry.Id.ENDSTONE, "count": 32},
		{"id": BlockRegistry.Id.CRYSTAL_GLASS, "count": 16},
		{"id": BlockRegistry.Id.GRAVITY_PAD, "count": 4},
		{"id": BlockRegistry.Id.WAYSTONE_BEACON, "count": 2},
		{"id": BlockRegistry.Id.PRISM_CRYSTAL, "count": 8},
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
				trigger_secondary_action()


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

	if iid == BlockRegistry.ITEM_PRISM_PICKAXE:
		held_model_node = ProceduralModels.create_prism_pickaxe()
	elif iid == BlockRegistry.ITEM_GRAPPLE_CANNON:
		held_model_node = ProceduralModels.create_grapple_cannon()
	elif iid == BlockRegistry.ITEM_STAR_BLADE:
		held_model_node = ProceduralModels.create_star_blade()
	else:
		held_model_node = ProceduralModels.create_held_block(iid)

	hand_pivot.add_child(held_model_node)
	held_model_node.rotation_degrees = Vector3(-12, -20, 8)

	# Adjust held lantern light tint
	var light := BlockRegistry.get_light_emission(iid)
	if maxf(light.r, maxf(light.g, light.b)) > 0.1:
		player_light.light_color = light.lerp(Color.WHITE, 0.35)
		player_light.light_energy = 1.85
	else:
		player_light.light_color = Color(0.45, 0.90, 1.0)
		player_light.light_energy = 1.05


func add_item(item_id: int, count: int = 1) -> void:
	# Stack in existing hotbar slot first
	for i in range(hotbar.size()):
		if hotbar[i]["id"] == item_id:
			hotbar[i]["count"] += count
			inventory_changed.emit()
			return
	# Empty hotbar slot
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
				action_feedback.emit("Missing materials!")
				return false
		for ing_id in ingredients.keys():
			consume_item(ing_id, ingredients[ing_id])

	add_item(recipe["result"], recipe["count"])
	if synth_audio:
		synth_audio.play_chime()
	var item_name: String = str(BlockRegistry.get_item_info(recipe["result"]).get("name", "Item"))
	action_feedback.emit("Crafted %dx %s" % [recipe["count"], item_name])
	return true


func trigger_sonar_pulse() -> void:
	if aether_energy < 15.0 and not creative_mode:
		action_feedback.emit("Low Aether Energy!")
		return
	if not creative_mode:
		aether_energy -= 15.0
	voxel_world.trigger_sonar_pulse(global_position)
	if synth_audio:
		synth_audio.play_sonar()
	action_feedback.emit("Resonance Pulse!")


func trigger_waystone_warp() -> void:
	global_position = voxel_world.last_waystone_pos
	velocity = Vector3.ZERO
	if synth_audio:
		synth_audio.play_warp()
	action_feedback.emit("Warped to Waystone Beacon")


func trigger_grapple() -> void:
	if is_grappling:
		is_grappling = false
		return
	if aether_energy < 18.0 and not creative_mode:
		action_feedback.emit("Low Aether Energy!")
		return
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := voxel_world.raycast_voxel(origin, dir, GRAPPLE_MAX_DIST)
	if hit["hit"]:
		if not creative_mode:
			aether_energy -= 18.0
		is_grappling = true
		grapple_point = hit["hit_point"]
		grapple_timer = 1.6
		_swing_timer = 0.25
		if synth_audio:
			synth_audio.play_grapple()
	else:
		action_feedback.emit("No grapple surface in range")


func trigger_secondary_action() -> void:
	var sel := get_selected_item()
	var iid: int = sel["id"]
	if iid == BlockRegistry.ITEM_GRAPPLE_CANNON:
		trigger_grapple()
		return
	if iid == BlockRegistry.ITEM_PRISM_PICKAXE or iid == BlockRegistry.ITEM_STAR_BLADE:
		trigger_grapple()
		return

	# Place selected block
	if iid == BlockRegistry.Id.AIR or sel["count"] <= 0:
		return
	if _place_cooldown > 0.0:
		return

	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := voxel_world.raycast_voxel(origin, dir, REACH)
	if hit["hit"]:
		var place_pos: Vector3i = hit["place_pos"]
		# Prevent placing inside player's own bounding box
		var p_box_min := global_position + Vector3(-0.32, 0.05, -0.32)
		var p_box_max := global_position + Vector3(0.32, 1.75, 0.32)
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
			_swing_timer = 0.22
			if synth_audio:
				synth_audio.play_place()


func _physics_process(delta: float) -> void:
	if not voxel_world:
		return

	_place_cooldown = maxf(0.0, _place_cooldown - delta)
	voxel_world.update_around_player(global_position)

	# Collect magnetic 3D drops
	var picked := voxel_world.collect_nearby_pickups(global_position + Vector3(0, 0.9, 0), delta)
	for pid in picked:
		add_item(pid, 1)
		if synth_audio:
			synth_audio.play_pickup()

	# Hotbar number keys 1-9
	for k in range(9):
		if Input.is_key_pressed(KEY_1 + k):
			select_slot(k)

	# Movement input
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

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	forward.y = 0.0
	right.y = 0.0
	forward = forward.normalized()
	right = right.normalized()
	var wish_dir := (right * move_vec.x + forward * (-move_vec.y))

	# Check Gravity Pad & Aether Water at player's feet
	var feet_voxel := Vector3i(floori(global_position.x), floori(global_position.y - 0.15), floori(global_position.z))
	var body_voxel := Vector3i(floori(global_position.x), floori(global_position.y + 0.5), floori(global_position.z))
	var feet_block := voxel_world.get_block_at(feet_voxel)
	var in_water := voxel_world.get_block_at(body_voxel) == BlockRegistry.Id.AETHER_WATER

	if feet_block == BlockRegistry.Id.GRAVITY_PAD and velocity.y < 14.0:
		velocity.y = 20.5
		jumps_left = 1
		if synth_audio:
			synth_audio.play_jump_pad()
		action_feedback.emit("Gravity Launch!")

	var jump_just := Input.is_action_just_pressed("jump") or touch_jump_pressed
	touch_jump_pressed = false
	var jump_held := Input.is_action_pressed("jump") or touch_jump_held
	var sprinting := Input.is_action_pressed("sprint")

	if is_on_floor():
		jumps_left = 2
		is_gliding = false
		if not is_grappling:
			aether_energy = minf(100.0, aether_energy + delta * 26.0)
	else:
		aether_energy = minf(100.0, aether_energy + delta * 8.0)

	# Grapple Pull Physics
	if is_grappling:
		grapple_timer -= delta
		var to_hook := grapple_point - (global_position + Vector3(0, 1.0, 0))
		var dist := to_hook.length()
		if dist < 2.2 or grapple_timer <= 0.0:
			is_grappling = false
			velocity.y = maxf(velocity.y, 4.0)
		else:
			velocity = to_hook.normalized() * 24.0
	elif in_water:
		is_gliding = false
		var speed := WALK_SPEED * 0.72
		velocity.x = lerpf(velocity.x, wish_dir.x * speed, delta * 6.0)
		velocity.z = lerpf(velocity.z, wish_dir.z * speed, delta * 6.0)
		if jump_held:
			velocity.y = lerpf(velocity.y, 5.2, delta * 6.0)
		else:
			velocity.y = lerpf(velocity.y, -1.8, delta * 4.0)
	else:
		var target_speed := SPRINT_SPEED if (sprinting or is_gliding) else WALK_SPEED
		var accel := 12.0 if is_on_floor() else 5.5
		velocity.x = lerpf(velocity.x, wish_dir.x * target_speed, delta * accel)
		velocity.z = lerpf(velocity.z, wish_dir.z * target_speed, delta * accel)

		if jump_just and (is_on_floor() or jumps_left > 0):
			velocity.y = JUMP_VEL
			jumps_left -= 1
			if synth_audio:
				synth_audio.play_step()

		# Aether Glide when holding jump while falling
		if not is_on_floor() and jump_held and velocity.y < -1.0 and (aether_energy > 2.0 or creative_mode):
			is_gliding = true
			if not creative_mode:
				aether_energy = maxf(0.0, aether_energy - delta * 14.0)
			velocity.y = maxf(velocity.y, -2.6)
			if wish_dir.length_squared() > 0.01:
				velocity.x = lerpf(velocity.x, wish_dir.x * 12.5, delta * 4.0)
				velocity.z = lerpf(velocity.z, wish_dir.z * 12.5, delta * 4.0)
		else:
			is_gliding = false
			velocity.y -= GRAVITY * delta

	move_and_slide()

	# Respawn safely if falling deep below Abyssal Void Sea
	if global_position.y < -14.0:
		respawn_at_sanctuary()
		action_feedback.emit("Returned from the Void!")

	_update_visual_fx(delta, wish_dir)
	_handle_mining_and_targeting(delta)

	var mode_str := "GLIDING" if is_gliding else ("GRAPPLE" if is_grappling else ("CREATIVE" if creative_mode else "SURVIVAL"))
	status_changed.emit(hp, aether_energy, mode_str)


func _update_visual_fx(delta: float, wish_dir: Vector3) -> void:
	# Dynamic FOV for glide/grapple speed sense
	var target_fov := base_fov + (10.0 if (is_gliding or is_grappling) else (4.0 if Input.is_action_pressed("sprint") else 0.0))
	camera.fov = lerpf(camera.fov, target_fov, delta * 7.0)

	# Viewmodel bob & swing
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.5:
		_bob_phase += delta * horiz_speed * 1.4
	var bob_x := cos(_bob_phase) * 0.018
	var bob_y := absf(sin(_bob_phase)) * 0.022

	_swing_timer = maxf(0.0, _swing_timer - delta)
	var swing_ang := sin((_swing_timer / 0.25) * PI) * 0.75 if _swing_timer > 0.0 else 0.0
	hand_pivot.position = Vector3(0.36 + bob_x, -0.30 - bob_y, -0.52)
	hand_pivot.rotation = Vector3(-swing_ang, swing_ang * 0.35, 0.0)

	# Holographic Grapple Beam alignment
	if is_grappling and grapple_beam and grapple_beam.is_inside_tree():
		grapple_beam.visible = true
		var start_p := hand_pivot.global_position
		var mid := (start_p + grapple_point) * 0.5
		var dist := start_p.distance_to(grapple_point)
		grapple_beam.global_position = mid
		grapple_beam.scale = Vector3(1.0, maxf(0.1, dist), 1.0)
		if dist > 0.05:
			var g_dir := (grapple_point - start_p).normalized()
			var up_v := Vector3.FORWARD if absf(g_dir.y) > 0.98 else Vector3.UP
			grapple_beam.look_at(grapple_point, up_v)
			grapple_beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	elif grapple_beam:
		grapple_beam.visible = false


func _handle_mining_and_targeting(delta: float) -> void:
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := voxel_world.raycast_voxel(origin, dir, REACH)

	if hit["hit"]:
		var bpos: Vector3i = hit["pos"]
		block_outline.visible = true
		block_outline.global_position = Vector3(bpos)
		var bname: String = BlockRegistry.get_block(hit["block_id"]).get("name", "Block")

		var mine_active := (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and mouse_captured) or touch_mine_held
		if mine_active:
			# Check if swinging at a Void Golem first
			if creature_manager and creature_manager.try_hit_golem(origin, dir, 4.5):
				_swing_timer = 0.25
				if synth_audio:
					synth_audio.play_mine()
				touch_mine_held = false
				return

			if bpos != mining_target:
				mining_target = bpos
				mining_progress = 0.0

			var sel := get_selected_item()
			var tool_speed: float = BlockRegistry.get_item_info(sel["id"]).get("mine_speed", 1.0)
			if creative_mode:
				tool_speed = 99.0
			var hardness: float = maxf(0.15, BlockRegistry.get_block(hit["block_id"]).get("hardness", 1.0))
			mining_progress += (delta * tool_speed) / hardness
			if _swing_timer <= 0.02:
				_swing_timer = 0.22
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
		block_outline.visible = false
		mining_progress = 0.0
		var mine_active := (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and mouse_captured) or touch_mine_held
		if mine_active and creature_manager:
			if creature_manager.try_hit_golem(origin, dir, 4.5):
				_swing_timer = 0.25
				if synth_audio:
					synth_audio.play_mine()
				touch_mine_held = false
		target_block_changed.emit("", 0.0)
