class_name GameHUD
extends CanvasLayer

## Clean Minecraft-style HUD with crisp ImageTexture block/tool icons,
## minimal top icon buttons, and Bedrock-style D-Pad + Sneak + Jump + Mine + Place touch controls.

var player: PlayerController
var voxel_world: VoxelWorld
var rtx_env: RTXEnvironment

var _fps_label: Label
var _target_bar: ProgressBar
var _hotbar_slots: Array[Dictionary] = []

var _craft_panel: PanelContainer
var _craft_list: VBoxContainer
var _creative_grid: GridContainer
var _settings_panel: PanelContainer
var _touch_root: Control

var _dpad_rect: Control
var _dpad_btns: Dictionary = {}
var _sneak_btn: Button
var _jump_btn: Button
var _mine_btn: Button
var _place_btn: Button

var _touch_enabled: bool = false
var _dpad_touch_id: int = -1
var _look_touch_id: int = -1


func setup(p_player: PlayerController, p_world: VoxelWorld, p_env: RTXEnvironment) -> void:
	player = p_player
	voxel_world = p_world
	rtx_env = p_env
	PBRAtlasGenerator.ensure_generated()

	_touch_enabled = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_build_ui()

	player.inventory_changed.connect(_refresh_hotbar)
	player.hotbar_selection_changed.connect(func(_s: int) -> void: _refresh_hotbar())
	player.target_block_changed.connect(_on_target_changed)

	_refresh_hotbar()
	_set_touch_visible(_touch_enabled)
	player.set_mouse_capture(not _touch_enabled)


func _make_slot_style(bg_col: Color, border_col: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	return sb


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_touch_root = Control.new()
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_touch_root)
	_build_touch_controls(_touch_root)

	# Discreet FPS badge top-left
	_fps_label = Label.new()
	_fps_label.position = Vector2(14, 10)
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_fps_label.add_theme_constant_override("shadow_offset_x", 1)
	_fps_label.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(_fps_label)

	# Minimal icon-only top-right buttons (Bag & Pause)
	var top_right := HBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -108
	top_right.offset_right = -12
	top_right.offset_top = 10
	top_right.offset_bottom = 52
	top_right.add_theme_constant_override("separation", 8)
	root.add_child(top_right)

	top_right.add_child(_make_icon_btn(PBRAtlasGenerator.get_ui_icon("bag"), Vector2(42, 42), _toggle_craft_panel))
	top_right.add_child(_make_icon_btn(PBRAtlasGenerator.get_ui_icon("pause"), Vector2(42, 42), _toggle_settings_panel))

	# Center crosshair + clean mining bar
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
	cross.add_theme_font_size_override("font_size", 24)
	cross.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	cross_box.add_child(cross)

	_target_bar = ProgressBar.new()
	_target_bar.custom_minimum_size = Vector2(72, 6)
	_target_bar.max_value = 1.0
	_target_bar.show_percentage = false
	_target_bar.visible = false
	cross_box.add_child(_target_bar)

	# Bottom 9-slot image hotbar
	var hotbar_bg := PanelContainer.new()
	hotbar_bg.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_bg.offset_left = -252
	hotbar_bg.offset_right = 252
	hotbar_bg.offset_top = -68
	hotbar_bg.offset_bottom = -10
	hotbar_bg.add_theme_stylebox_override("panel", _make_slot_style(Color(0.08, 0.09, 0.11, 0.72), Color(0.25, 0.27, 0.32, 0.8), 2))
	root.add_child(hotbar_bg)

	var hotbar_row := HBoxContainer.new()
	hotbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_row.add_theme_constant_override("separation", 4)
	hotbar_bg.add_child(hotbar_row)

	for i in range(9):
		var slot_btn := Button.new()
		slot_btn.custom_minimum_size = Vector2(50, 50)
		slot_btn.flat = false
		slot_btn.pressed.connect(func() -> void: player.select_slot(i))

		var icon_rect := TextureRect.new()
		icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 7
		icon_rect.offset_right = -7
		icon_rect.offset_top = 7
		icon_rect.offset_bottom = -7
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(icon_rect)

		var count_lbl := Label.new()
		count_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count_lbl.offset_left = -28
		count_lbl.offset_top = -18
		count_lbl.offset_right = -3
		count_lbl.offset_bottom = -1
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count_lbl.add_theme_font_size_override("font_size", 11)
		count_lbl.add_theme_color_override("font_color", Color.WHITE)
		count_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
		count_lbl.add_theme_constant_override("shadow_offset_x", 1)
		count_lbl.add_theme_constant_override("shadow_offset_y", 1)
		count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_btn.add_child(count_lbl)

		hotbar_row.add_child(slot_btn)
		_hotbar_slots.append({"btn": slot_btn, "icon": icon_rect, "count": count_lbl})

	_build_craft_panel(root)
	_build_settings_panel(root)


func _make_icon_btn(tex: Texture2D, sz: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = sz
	b.add_theme_stylebox_override("normal", _make_slot_style(Color(0.08, 0.09, 0.12, 0.52), Color(1, 1, 1, 0.25), 1))
	b.add_theme_stylebox_override("pressed", _make_slot_style(Color(0.22, 0.25, 0.30, 0.72), Color(1, 1, 1, 0.55), 2))
	b.add_theme_stylebox_override("hover", _make_slot_style(Color(0.14, 0.16, 0.20, 0.62), Color(1, 1, 1, 0.4), 1))
	var tr := TextureRect.new()
	tr.texture = tex
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 7
	tr.offset_right = -7
	tr.offset_top = 7
	tr.offset_bottom = -7
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tr)
	b.pressed.connect(cb)
	return b


func _build_touch_controls(parent: Control) -> void:
	# Left Bedrock-style 3x3 D-Pad (Up, Down, Left, Right + Center Sneak)
	_dpad_rect = Control.new()
	_dpad_rect.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_dpad_rect.offset_left = 20
	_dpad_rect.offset_right = 206
	_dpad_rect.offset_top = -256
	_dpad_rect.offset_bottom = -70
	_dpad_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_dpad_rect)

	var cell := 58
	var gap := 4
	var step := cell + gap
	var normal_sb := _make_slot_style(Color(0.08, 0.09, 0.12, 0.48), Color(1, 1, 1, 0.24), 1)
	var active_sb := _make_slot_style(Color(0.32, 0.68, 0.95, 0.65), Color(1, 1, 1, 0.7), 2)

	var dirs := {
		"up": {"pos": Vector2(step, 0), "icon": "up"},
		"down": {"pos": Vector2(step, step * 2), "icon": "down"},
		"left": {"pos": Vector2(0, step), "icon": "left"},
		"right": {"pos": Vector2(step * 2, step), "icon": "right"},
	}
	for k in dirs.keys():
		var d: Dictionary = dirs[k]
		var pad := Panel.new()
		pad.position = d["pos"]
		pad.size = Vector2(cell, cell)
		pad.add_theme_stylebox_override("panel", normal_sb)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = PBRAtlasGenerator.get_ui_icon(d["icon"])
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 10; ic.offset_right = -10; ic.offset_top = 10; ic.offset_bottom = -10
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_child(ic)
		_dpad_rect.add_child(pad)
		_dpad_btns[k] = {"panel": pad, "normal": normal_sb, "active": active_sb}

	# Center Sneak Toggle inside D-Pad
	_sneak_btn = _make_icon_btn(PBRAtlasGenerator.get_ui_icon("sneak"), Vector2(cell, cell), func() -> void:
		player.touch_sneak_toggle = not player.touch_sneak_toggle
		_update_sneak_visual()
	)
	_sneak_btn.position = Vector2(step, step)
	_sneak_btn.size = Vector2(cell, cell)
	_dpad_rect.add_child(_sneak_btn)

	# Right-side action buttons: JUMP, MINE, PLACE
	var right_box := Control.new()
	right_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_box.offset_left = -210
	right_box.offset_right = -18
	right_box.offset_top = -256
	right_box.offset_bottom = -70
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(right_box)

	_jump_btn = _make_icon_btn(PBRAtlasGenerator.get_ui_icon("jump"), Vector2(68, 68), func() -> void: pass)
	_jump_btn.position = Vector2(118, 108)
	_jump_btn.size = Vector2(68, 68)
	_jump_btn.button_down.connect(func() -> void: player.touch_jump_held = true)
	_jump_btn.button_up.connect(func() -> void: player.touch_jump_held = false)
	right_box.add_child(_jump_btn)

	_mine_btn = _make_icon_btn(PBRAtlasGenerator.get_ui_icon("mine"), Vector2(62, 62), func() -> void: pass)
	_mine_btn.position = Vector2(34, 112)
	_mine_btn.size = Vector2(62, 62)
	_mine_btn.button_down.connect(func() -> void: player.touch_mine_held = true)
	_mine_btn.button_up.connect(func() -> void: player.touch_mine_held = false)
	right_box.add_child(_mine_btn)

	_place_btn = _make_icon_btn(PBRAtlasGenerator.get_ui_icon("place"), Vector2(62, 62), func() -> void: player.trigger_place_action())
	_place_btn.position = Vector2(121, 28)
	_place_btn.size = Vector2(62, 62)
	right_box.add_child(_place_btn)


func _update_sneak_visual() -> void:
	if not _sneak_btn:
		return
	var sb := _make_slot_style(
		Color(0.28, 0.72, 0.96, 0.75) if player.touch_sneak_toggle else Color(0.08, 0.09, 0.12, 0.48),
		Color(1, 1, 1, 0.75) if player.touch_sneak_toggle else Color(1, 1, 1, 0.24),
		2 if player.touch_sneak_toggle else 1
	)
	_sneak_btn.add_theme_stylebox_override("normal", sb)


func _build_craft_panel(root: Control) -> void:
	_craft_panel = PanelContainer.new()
	_craft_panel.set_anchors_preset(Control.PRESET_CENTER)
	_craft_panel.offset_left = -290
	_craft_panel.offset_right = 290
	_craft_panel.offset_top = -205
	_craft_panel.offset_bottom = 205
	_craft_panel.visible = false
	root.add_child(_craft_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_craft_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := Label.new()
	title.text = "Crafting & Blocks"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(38, 32)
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
	pal_lbl.text = "Blocks (Creative Mode):"
	pal_lbl.add_theme_font_size_override("font_size", 13)
	inner.add_child(pal_lbl)

	_creative_grid = GridContainer.new()
	_creative_grid.columns = 7
	_creative_grid.add_theme_constant_override("h_separation", 6)
	_creative_grid.add_theme_constant_override("v_separation", 6)
	inner.add_child(_creative_grid)

	for bid in BlockRegistry.get_all_placeable_ids():
		var info := BlockRegistry.get_block(bid)
		var b := _make_icon_btn(PBRAtlasGenerator.get_item_icon(bid), Vector2(54, 54), func() -> void:
			if player.creative_mode:
				player.add_item(bid, 16)
		)
		b.tooltip_text = str(info.get("name", "Block"))
		_creative_grid.add_child(b)


func _refresh_craft_list() -> void:
	for c in _craft_list.get_children():
		c.queue_free()

	for rec in BlockRegistry.get_recipes():
		var res_info := BlockRegistry.get_item_info(rec["result"])
		var ing_parts: Array[String] = []
		var ingredients: Dictionary = rec["ingredients"]
		for iid in ingredients.keys():
			var iname: String = str(BlockRegistry.get_item_info(iid).get("name", "Item"))
			ing_parts.append("%dx %s" % [ingredients[iid], iname])

		var btn := Button.new()
		btn.icon = PBRAtlasGenerator.get_item_icon(rec["result"])
		btn.text = "%dx %s  (%s)" % [rec["count"], res_info["name"], ", ".join(ing_parts)]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			player.craft_recipe(rec)
			_refresh_craft_list()
		)
		_craft_list.add_child(btn)


func _build_settings_panel(root: Control) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -210
	_settings_panel.offset_right = 210
	_settings_panel.offset_top = -190
	_settings_panel.offset_bottom = 190
	_settings_panel.visible = false
	root.add_child(_settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_settings_panel.add_child(vbox)

	var title := Label.new()
	title.text = "End-Craft Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	vbox.add_child(title)

	var rtx_chk := CheckButton.new()
	rtx_chk.text = "Vibrant Shaders (PBR + Shadows)"
	rtx_chk.button_pressed = true
	rtx_chk.toggled.connect(func(on: bool) -> void:
		voxel_world.set_rtx_enabled(on)
		rtx_env.set_rtx_quality(on)
	)
	vbox.add_child(rtx_chk)

	var bloom_chk := CheckButton.new()
	bloom_chk.text = "HDR Bloom (Extra GPU Cost)"
	bloom_chk.button_pressed = false
	bloom_chk.toggled.connect(func(on: bool) -> void:
		rtx_env.set_bloom_enabled(on)
	)
	vbox.add_child(bloom_chk)

	var creative_chk := CheckButton.new()
	creative_chk.text = "Creative Mode"
	creative_chk.button_pressed = false
	creative_chk.toggled.connect(func(on: bool) -> void:
		player.creative_mode = on
	)
	vbox.add_child(creative_chk)

	var touch_chk := CheckButton.new()
	touch_chk.text = "Touch Controls"
	touch_chk.button_pressed = _touch_enabled
	touch_chk.toggled.connect(func(on: bool) -> void:
		_set_touch_visible(on)
	)
	vbox.add_child(touch_chk)

	var sky_row := HBoxContainer.new()
	sky_row.add_theme_constant_override("separation", 6)
	vbox.add_child(sky_row)
	sky_row.add_child(_make_sky_btn("Day", func() -> void: rtx_env.set_time_preset(0.42, false)))
	sky_row.add_child(_make_sky_btn("Sunset", func() -> void: rtx_env.set_time_preset(0.73, false)))
	sky_row.add_child(_make_sky_btn("Night", func() -> void: rtx_env.set_time_preset(0.02, false)))
	sky_row.add_child(_make_sky_btn("Cycle", func() -> void: rtx_env.set_time_preset(rtx_env.time_of_day, true)))

	var resume_btn := Button.new()
	resume_btn.text = "Resume"
	resume_btn.pressed.connect(_toggle_settings_panel)
	vbox.add_child(resume_btn)


func _make_sky_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _set_touch_visible(vis: bool) -> void:
	_touch_enabled = vis
	if _touch_root:
		_touch_root.visible = vis


func _update_dpad_from_pos(pos: Vector2) -> void:
	var rect := _dpad_rect.get_global_rect()
	var center := rect.position + rect.size * 0.5
	var rel := pos - center
	var mv := Vector2.ZERO
	if absf(rel.x) > 16.0:
		mv.x = 1.0 if rel.x > 0.0 else -1.0
	if absf(rel.y) > 16.0:
		mv.y = 1.0 if rel.y > 0.0 else -1.0
	player.touch_move = mv.normalized() if mv.length() > 1.0 else mv

	_set_dpad_highlight("left", mv.x < -0.2)
	_set_dpad_highlight("right", mv.x > 0.2)
	_set_dpad_highlight("up", mv.y < -0.2)
	_set_dpad_highlight("down", mv.y > 0.2)


func _clear_dpad() -> void:
	player.touch_move = Vector2.ZERO
	for k in _dpad_btns.keys():
		_set_dpad_highlight(k, false)


func _set_dpad_highlight(k: String, active: bool) -> void:
	if not _dpad_btns.has(k):
		return
	var d: Dictionary = _dpad_btns[k]
	d["panel"].add_theme_stylebox_override("panel", d["active"] if active else d["normal"])


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_inventory"):
		_toggle_craft_panel()
	elif event.is_action_pressed("toggle_pause"):
		if _craft_panel.visible:
			_toggle_craft_panel()
		else:
			_toggle_settings_panel()

	if not _touch_enabled or _craft_panel.visible or _settings_panel.visible:
		return

	var dpad_rect := _dpad_rect.get_global_rect()
	var sneak_rect := _sneak_btn.get_global_rect()
	var jump_rect := _jump_btn.get_global_rect()
	var mine_rect := _mine_btn.get_global_rect()
	var place_rect := _place_btn.get_global_rect()

	if event is InputEventScreenTouch:
		if event.pressed:
			var p: Vector2 = event.position
			if dpad_rect.has_point(p) and not sneak_rect.has_point(p) and _dpad_touch_id == -1:
				_dpad_touch_id = event.index
				_update_dpad_from_pos(p)
			elif not dpad_rect.has_point(p) and not jump_rect.has_point(p) and not mine_rect.has_point(p) and not place_rect.has_point(p) and p.y > 60.0 and p.y < get_viewport().get_visible_rect().size.y - 78.0 and _look_touch_id == -1:
				_look_touch_id = event.index
		else:
			if event.index == _dpad_touch_id:
				_dpad_touch_id = -1
				_clear_dpad()
			elif event.index == _look_touch_id:
				_look_touch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _dpad_touch_id:
			_update_dpad_from_pos(event.position)
		elif event.index == _look_touch_id:
			player.rotate_look(-event.relative.x * 0.0052, -event.relative.y * 0.0052)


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
		var ui: Dictionary = _hotbar_slots[i]
		var btn: Button = ui["btn"]
		var ic: TextureRect = ui["icon"]
		var cnt: Label = ui["count"]

		if iid == BlockRegistry.Id.AIR or slot["count"] <= 0:
			ic.texture = null
			cnt.text = ""
		else:
			ic.texture = PBRAtlasGenerator.get_item_icon(iid)
			cnt.text = "" if BlockRegistry.is_tool(iid) else str(slot["count"])

		if i == player.selected_slot:
			btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.24, 0.27, 0.34, 0.85), Color(1, 1, 1, 0.95), 2))
		else:
			btn.add_theme_stylebox_override("normal", _make_slot_style(Color(0.10, 0.11, 0.14, 0.72), Color(0.32, 0.35, 0.40, 0.7), 1))


func _on_target_changed(_block_name: String, progress: float) -> void:
	_target_bar.visible = progress > 0.01
	_target_bar.value = progress


func _process(_delta: float) -> void:
	_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
