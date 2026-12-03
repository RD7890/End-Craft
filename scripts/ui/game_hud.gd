class_name GameHUD
extends CanvasLayer

## Responsive End-Craft UI with Crosshair, Target Block Progress, 9-slot Hotbar,
## Resonance Crafting / Creative Palette, RTX Graphics Settings, and Virtual Touch Controls.

var player: PlayerController
var voxel_world: VoxelWorld
var rtx_env: RTXEnvironment

var _info_label: Label
var _target_label: Label
var _target_bar: ProgressBar
var _toast_label: Label
var _hp_bar: ProgressBar
var _aether_bar: ProgressBar
var _hotbar_buttons: Array[Button] = []

var _craft_panel: PanelContainer
var _craft_list: VBoxContainer
var _creative_grid: GridContainer
var _settings_panel: PanelContainer
var _touch_root: Control
var _joystick_bg: Panel
var _joystick_knob: Panel

var _toast_timer: float = 0.0
var _touch_enabled: bool = false
var _move_touch_id: int = -1
var _look_touch_id: int = -1
var _joystick_center: Vector2 = Vector2.ZERO


func setup(p_player: PlayerController, p_world: VoxelWorld, p_env: RTXEnvironment) -> void:
	player = p_player
	voxel_world = p_world
	rtx_env = p_env

	_touch_enabled = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_build_ui()

	player.inventory_changed.connect(_refresh_hotbar)
	player.hotbar_selection_changed.connect(func(_s: int) -> void: _refresh_hotbar())
	player.target_block_changed.connect(_on_target_changed)
	player.status_changed.connect(_on_status_changed)
	player.action_feedback.connect(_show_toast)

	_refresh_hotbar()
	_set_touch_visible(_touch_enabled)
	player.set_mouse_capture(not _touch_enabled)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Touch look/joystick layer underneath interactive buttons
	_touch_root = Control.new()
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_touch_root)
	_build_touch_controls(_touch_root)

	# Top Status & Quick Action Bar
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 14
	top_bar.offset_right = -14
	top_bar.offset_top = 10
	top_bar.offset_bottom = 52
	top_bar.add_theme_constant_override("separation", 8)
	root.add_child(top_bar)

	var info_panel := PanelContainer.new()
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(info_panel)

	_info_label = Label.new()
	_info_label.text = "End-Craft RTX"
	_info_label.add_theme_font_size_override("font_size", 15)
	info_panel.add_child(_info_label)

	var btn_sonar := _make_top_btn("Pulse [Q]", func() -> void: player.trigger_sonar_pulse())
	var btn_warp := _make_top_btn("Warp [V]", func() -> void: player.trigger_waystone_warp())
	var btn_craft := _make_top_btn("Forge [E]", _toggle_craft_panel)
	var btn_rtx := _make_top_btn("RTX [Esc]", _toggle_settings_panel)
	top_bar.add_child(btn_sonar)
	top_bar.add_child(btn_warp)
	top_bar.add_child(btn_craft)
	top_bar.add_child(btn_rtx)

	# Center Crosshair & Target Info
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var cross_box := VBoxContainer.new()
	cross_box.alignment = BoxContainer.ALIGNMENT_CENTER
	cross_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(cross_box)

	var cross := Label.new()
	cross.text = "+"
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.add_theme_font_size_override("font_size", 26)
	cross.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0, 0.92))
	cross_box.add_child(cross)

	_target_label = Label.new()
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.add_theme_font_size_override("font_size", 13)
	_target_label.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0))
	cross_box.add_child(_target_label)

	_target_bar = ProgressBar.new()
	_target_bar.custom_minimum_size = Vector2(110, 8)
	_target_bar.max_value = 1.0
	_target_bar.show_percentage = false
	_target_bar.visible = false
	cross_box.add_child(_target_bar)

	# Action Toast
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_top = 68
	_toast_label.offset_left = -200
	_toast_label.offset_right = 200
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_color", Color(0.42, 0.98, 1.0))
	_toast_label.visible = false
	root.add_child(_toast_label)

	# Bottom Bars + Hotbar
	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_box.offset_left = -290
	bottom_box.offset_right = 290
	bottom_box.offset_top = -108
	bottom_box.offset_bottom = -12
	bottom_box.add_theme_constant_override("separation", 6)
	root.add_child(bottom_box)

	var bars_row := HBoxContainer.new()
	bars_row.add_theme_constant_override("separation", 12)
	bottom_box.add_child(bars_row)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(260, 14)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.value = 100
	_hp_bar.modulate = Color(0.95, 0.32, 0.45)
	bars_row.add_child(_hp_bar)

	_aether_bar = ProgressBar.new()
	_aether_bar.custom_minimum_size = Vector2(260, 14)
	_aether_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aether_bar.value = 100
	_aether_bar.modulate = Color(0.28, 0.92, 1.0)
	bars_row.add_child(_aether_bar)

	var hotbar_row := HBoxContainer.new()
	hotbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_row.add_theme_constant_override("separation", 5)
	bottom_box.add_child(hotbar_row)

	for i in range(9):
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(60, 56)
		slot_btn.add_theme_font_size_override("font_size", 11)
		slot_btn.pressed.connect(func() -> void: player.select_slot(i))
		hotbar_row.add_child(slot_btn)
		_hotbar_buttons.append(slot_btn)

	_build_craft_panel(root)
	_build_settings_panel(root)


func _make_top_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(88, 38)
	b.pressed.connect(cb)
	return b


func _build_craft_panel(root: Control) -> void:
	_craft_panel = PanelContainer.new()
	_craft_panel.set_anchors_preset(Control.PRESET_CENTER)
	_craft_panel.offset_left = -300
	_craft_panel.offset_right = 300
	_craft_panel.offset_top = -220
	_craft_panel.offset_bottom = 220
	_craft_panel.visible = false
	root.add_child(_craft_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_craft_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := Label.new()
	title.text = "Resonance Forge & Block Palette"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(_toggle_craft_panel)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 10)
	scroll.add_child(inner)

	_craft_list = VBoxContainer.new()
	_craft_list.add_theme_constant_override("separation", 6)
	inner.add_child(_craft_list)

	var pal_lbl := Label.new()
	pal_lbl.text = "Creative Direct-Spawn Blocks (requires Creative Mode or crafts above):"
	pal_lbl.add_theme_font_size_override("font_size", 13)
	inner.add_child(pal_lbl)

	_creative_grid = GridContainer.new()
	_creative_grid.columns = 4
	_creative_grid.add_theme_constant_override("h_separation", 6)
	_creative_grid.add_theme_constant_override("v_separation", 6)
	inner.add_child(_creative_grid)

	for bid in BlockRegistry.get_all_placeable_ids():
		var info := BlockRegistry.get_block(bid)
		var b := Button.new()
		b.text = info["name"]
		b.custom_minimum_size = Vector2(130, 34)
		b.pressed.connect(func() -> void:
			if player.creative_mode:
				player.add_item(bid, 16)
				_show_toast("Added 16x %s" % info["name"])
			else:
				_show_toast("Enable Creative Mode in RTX menu to spawn blocks")
		)
		_creative_grid.add_child(b)


func _refresh_craft_list() -> void:
	for c in _craft_list.get_children():
		c.queue_free()

	for rec in BlockRegistry.get_recipes():
		var res_info := BlockRegistry.get_item_info(rec["result"])
		var ing_parts: Array[String] = []
		var ingredients: Dictionary = rec["ingredients"]
		for iid in ingredients.keys():
			var iname: String = BlockRegistry.get_item_info(iid).get("name", "Item")
			var owned := player.get_item_count(iid)
			ing_parts.append("%dx %s (%d)" % [ingredients[iid], iname, owned])

		var btn := Button.new()
		btn.text = "Craft %dx %s  <-  %s" % [rec["count"], res_info["name"], ", ".join(ing_parts)]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			player.craft_recipe(rec)
			_refresh_craft_list()
		)
		_craft_list.add_child(btn)


func _build_settings_panel(root: Control) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -220
	_settings_panel.offset_right = 220
	_settings_panel.offset_top = -200
	_settings_panel.offset_bottom = 200
	_settings_panel.visible = false
	root.add_child(_settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_settings_panel.add_child(vbox)

	var title := Label.new()
	title.text = "End-Craft RTX Graphics & World Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	vbox.add_child(title)

	var rtx_chk := CheckButton.new()
	rtx_chk.text = "RTX Shaders (PBR Normals, Fresnel, Bloom, Shadows)"
	rtx_chk.button_pressed = true
	rtx_chk.toggled.connect(func(on: bool) -> void:
		voxel_world.set_rtx_enabled(on)
		rtx_env.set_rtx_quality(on)
	)
	vbox.add_child(rtx_chk)

	var creative_chk := CheckButton.new()
	creative_chk.text = "Creative Mode (Instant Mine & Infinite Blocks)"
	creative_chk.button_pressed = false
	creative_chk.toggled.connect(func(on: bool) -> void:
		player.creative_mode = on
	)
	vbox.add_child(creative_chk)

	var touch_chk := CheckButton.new()
	touch_chk.text = "Virtual Touch Controls"
	touch_chk.button_pressed = _touch_enabled
	touch_chk.toggled.connect(func(on: bool) -> void:
		_set_touch_visible(on)
	)
	vbox.add_child(touch_chk)

	var sky_lbl := Label.new()
	sky_lbl.text = "Sky & Lighting Time:"
	vbox.add_child(sky_lbl)

	var sky_row := HBoxContainer.new()
	sky_row.add_theme_constant_override("separation", 6)
	vbox.add_child(sky_row)
	sky_row.add_child(_make_sky_btn("Auto", func() -> void: rtx_env.set_time_preset(rtx_env.time_of_day, true)))
	sky_row.add_child(_make_sky_btn("Noon", func() -> void: rtx_env.set_time_preset(0.50, false)))
	sky_row.add_child(_make_sky_btn("Sunset", func() -> void: rtx_env.set_time_preset(0.73, false)))
	sky_row.add_child(_make_sky_btn("Aurora", func() -> void: rtx_env.set_time_preset(0.02, false)))

	var respawn_btn := Button.new()
	respawn_btn.text = "Return to Spawn Sanctuary"
	respawn_btn.pressed.connect(func() -> void:
		player.respawn_at_sanctuary()
		_toggle_settings_panel()
	)
	vbox.add_child(respawn_btn)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Game"
	resume_btn.pressed.connect(_toggle_settings_panel)
	vbox.add_child(resume_btn)


func _make_sky_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _build_touch_controls(parent: Control) -> void:
	# Left virtual joystick indicator
	_joystick_bg = Panel.new()
	_joystick_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick_bg.offset_left = 36
	_joystick_bg.offset_right = 176
	_joystick_bg.offset_top = -250
	_joystick_bg.offset_bottom = -110
	_joystick_bg.modulate = Color(0.45, 0.92, 1.0, 0.35)
	_joystick_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_joystick_bg)

	_joystick_knob = Panel.new()
	_joystick_knob.size = Vector2(54, 54)
	_joystick_knob.position = Vector2(43, 43)
	_joystick_knob.modulate = Color(0.65, 0.98, 1.0, 0.75)
	_joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joystick_bg.add_child(_joystick_knob)

	# Right-side action buttons
	var act_grid := GridContainer.new()
	act_grid.columns = 2
	act_grid.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	act_grid.offset_left = -210
	act_grid.offset_right = -20
	act_grid.offset_top = -270
	act_grid.offset_bottom = -110
	act_grid.add_theme_constant_override("h_separation", 8)
	act_grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(act_grid)

	var btn_mine := Button.new()
	btn_mine.text = "MINE"
	btn_mine.custom_minimum_size = Vector2(88, 52)
	btn_mine.button_down.connect(func() -> void: player.touch_mine_held = true)
	btn_mine.button_up.connect(func() -> void: player.touch_mine_held = false)
	act_grid.add_child(btn_mine)

	var btn_place := Button.new()
	btn_place.text = "PLACE"
	btn_place.custom_minimum_size = Vector2(88, 52)
	btn_place.pressed.connect(func() -> void: player.trigger_secondary_action())
	act_grid.add_child(btn_place)

	var btn_jump := Button.new()
	btn_jump.text = "GLIDE"
	btn_jump.custom_minimum_size = Vector2(88, 52)
	btn_jump.button_down.connect(func() -> void:
		player.touch_jump_pressed = true
		player.touch_jump_held = true
	)
	btn_jump.button_up.connect(func() -> void: player.touch_jump_held = false)
	act_grid.add_child(btn_jump)

	var btn_grap := Button.new()
	btn_grap.text = "HOOK"
	btn_grap.custom_minimum_size = Vector2(88, 52)
	btn_grap.pressed.connect(func() -> void: player.trigger_grapple())
	act_grid.add_child(btn_grap)


func _set_touch_visible(vis: bool) -> void:
	_touch_enabled = vis
	if _touch_root:
		_touch_root.visible = vis


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_inventory"):
		_toggle_craft_panel()
	elif event.is_action_pressed("toggle_pause"):
		if _craft_panel.visible:
			_toggle_craft_panel()
		else:
			_toggle_settings_panel()
	elif event.is_action_pressed("sonar_pulse"):
		player.trigger_sonar_pulse()
	elif event.is_action_pressed("waystone_warp"):
		player.trigger_waystone_warp()
	elif event.is_action_pressed("grapple"):
		player.trigger_grapple()

	if not _touch_enabled or _craft_panel.visible or _settings_panel.visible:
		return

	var vp_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < vp_size.x * 0.42 and event.position.y > vp_size.y * 0.35 and _move_touch_id == -1:
				_move_touch_id = event.index
				_joystick_center = _joystick_bg.global_position + _joystick_bg.size * 0.5
			elif event.position.x >= vp_size.x * 0.42 and event.position.y < vp_size.y - 120.0 and _look_touch_id == -1:
				_look_touch_id = event.index
		else:
			if event.index == _move_touch_id:
				_move_touch_id = -1
				player.touch_move = Vector2.ZERO
				_joystick_knob.position = Vector2(43, 43)
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _move_touch_id:
			var delta_v: Vector2 = event.position - _joystick_center
			var max_r := 52.0
			if delta_v.length() > max_r:
				delta_v = delta_v.normalized() * max_r
			player.touch_move = delta_v / max_r
			_joystick_knob.position = Vector2(43, 43) + delta_v
		elif event.index == _look_touch_id:
			player.rotate_look(-event.relative.x * 0.0055, -event.relative.y * 0.0055)


func _toggle_craft_panel() -> void:
	_settings_panel.visible = false
	_craft_panel.visible = not _craft_panel.visible
	if _craft_panel.visible:
		_refresh_craft_list()
		player.set_mouse_capture(false)
	else:
		player.set_mouse_capture(not _touch_enabled)


func _toggle_settings_panel() -> void:
	_craft_panel.visible = false
	_settings_panel.visible = not _settings_panel.visible
	player.set_mouse_capture((not _settings_panel.visible) and (not _touch_enabled))


func _refresh_hotbar() -> void:
	for i in range(9):
		var slot: Dictionary = player.hotbar[i]
		var iid: int = slot["id"]
		var btn := _hotbar_buttons[i]
		if iid == BlockRegistry.Id.AIR or slot["count"] <= 0:
			btn.text = "%d\n-" % (i + 1)
			btn.modulate = Color(0.7, 0.7, 0.75)
		else:
			var info := BlockRegistry.get_item_info(iid)
			var short_name: String = str(info.get("name", "Item")).left(8)
			var count_str := "" if BlockRegistry.is_tool(iid) else ("\nx%d" % slot["count"])
			btn.text = "%d: %s%s" % [i + 1, short_name, count_str]
			var c: Color = info.get("color", Color.WHITE)
			btn.modulate = c.lerp(Color.WHITE, 0.55)
		if i == player.selected_slot:
			btn.self_modulate = Color(0.55, 1.0, 1.0, 1.0)
			btn.scale = Vector2(1.06, 1.06)
		else:
			btn.self_modulate = Color(0.85, 0.85, 0.92, 0.85)
			btn.scale = Vector2.ONE


func _on_target_changed(block_name: String, progress: float) -> void:
	_target_label.text = block_name
	_target_bar.visible = progress > 0.01
	_target_bar.value = progress


func _on_status_changed(p_hp: float, p_aether: float, mode_text: String) -> void:
	_hp_bar.value = p_hp
	_aether_bar.value = p_aether
	var p := player.global_position
	var fps := Engine.get_frames_per_second()
	_info_label.text = "End-Craft RTX | %s | XYZ: %d, %d, %d | %d FPS" % [mode_text, int(p.x), int(p.y), int(p.z), fps]


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_timer = 2.4


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false
