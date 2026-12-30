extends Control
## 角色选择页（无 class_name，供 main.gd preload 实例化）。
## 左侧四张角色卡展示立绘、武器、定位与精确属性；右侧提供实时动作演示台。
## 信号：confirmed(character_id: String) 确认选择；back_requested 取消并返回来源菜单。

signal confirmed(character_id: String)
signal back_requested

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const PreviewSpriteScript = preload("res://scripts/ui/char_preview_sprite.gd")

const INK: Color = Color(0.17, 0.14, 0.24)
const SUB: Color = Color(0.42, 0.39, 0.5)

var _selected_id: String = CharacterCatalog.DEFAULT_CHARACTER_ID
var _grid: GridContainer = null
var _card_buttons: Dictionary = {}
var _card_tags: Dictionary = {}
var _selected_label: Label = null
var _footer_hint: Label = null
var _confirm_button: Button = null
var _back_button: Button = null

# 右侧实时预览
var _preview_panel: PanelContainer = null
var _preview_panel_sb: StyleBoxFlat = null
var _preview_name_label: Label = null
var _preview_weapon_label: Label = null
var _preview_trait_label: Label = null
var _preview_stats_label: Label = null
var _stage_holder: Control = null
var _preview_actor_root: Node2D = null
var _preview_visual: Node2D = null
var _preview_loaded_id: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	visible = false

func _process(_delta: float) -> void:
	if visible and _stage_holder != null and _preview_actor_root != null:
		_layout_preview_actor()

func open_select(initial_id: String = "") -> void:
	visible = true
	if CharacterCatalog.is_valid_id(initial_id):
		_selected_id = initial_id
	else:
		var rs: Node = get_node_or_null(^"/root/RunState")
		if rs != null and rs.has_method("get_character_id"):
			_selected_id = CharacterCatalog.normalize_id(str(rs.call("get_character_id")))
		else:
			_selected_id = CharacterCatalog.DEFAULT_CHARACTER_ID
	_refresh_all()
	_focus_selected_card.call_deferred()

func is_open() -> bool:
	return visible

func select_character(id: String) -> bool:
	if not CharacterCatalog.is_valid_id(id):
		return false
	_selected_id = id
	_refresh_all()
	return true

func press_card(id: String) -> bool:
	return select_character(id)

func get_selected_character() -> String:
	return _selected_id

func get_card_button(id: String) -> Button:
	return _card_buttons.get(id, null) as Button

func get_preview_visual() -> Node:
	return _preview_visual

func confirm() -> bool:
	if not CharacterCatalog.is_valid_id(_selected_id):
		_selected_id = CharacterCatalog.DEFAULT_CHARACTER_ID
	visible = false
	confirmed.emit(_selected_id)
	return true

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke: InputEventKey = event as InputEventKey
		if ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()

func _close() -> void:
	visible = false
	back_requested.emit()

func _focus_selected_card() -> void:
	if not is_visible_in_tree():
		return
	var btn: Button = get_card_button(_selected_id)
	if btn != null and is_instance_valid(btn):
		btn.grab_focus()

# =====================================================================
# UI 构建
# =====================================================================

func _build_ui() -> void:
	var theme_res: Theme = load("res://resources/themes/sticker_theme.tres") as Theme
	if theme_res != null:
		theme = theme_res

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.11, 0.09, 0.18, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var card := PanelContainer.new()
	card.name = "Card"
	card.position = Vector2(36, 20)
	card.size = Vector2(1208, 678)
	card.custom_minimum_size = Vector2(1208, 678)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(1.0, 0.99, 0.96, 1.0)
	card_sb.border_color = Color(0.24, 0.58, 0.84, 1.0)
	card_sb.set_border_width_all(5)
	card_sb.set_corner_radius_all(20)
	card_sb.shadow_color = Color(0, 0, 0, 0.32)
	card_sb.shadow_size = 16
	card_sb.shadow_offset = Vector2(0, 6)
	card.add_theme_stylebox_override("panel", card_sb)
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 7)
	margin.add_child(root_vbox)

	# 顶部标题栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var title := _make_label(header, "选择你的小书勇者", 26, INK)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sub_title := _make_label(header, "4 把笔做成的刀 · 4 套专属动作 · 4 组基础属性", 14, Color(0.24, 0.5, 0.78))
	sub_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_selected_label = _make_label(header, "已选：白手套小剑客", 15, Color(0.78, 0.36, 0.16))
	_selected_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "返回（Esc）"
	_back_button.custom_minimum_size = Vector2(132, 38)
	_back_button.add_theme_font_size_override("font_size", 16)
	_back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_back_button.pressed.connect(_close)
	header.add_child(_back_button)

	var sub := _make_label(root_vbox, "点击左侧卡片切换预览；右侧会自动演示动作，也可点击下方按钮单独查看挥刀、投掷、撕出和冲刺。按「确认这个角色」保存并返回。", 13, SUB)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 中部：左 2×2 角色卡 + 右实时演示面板
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(middle)

	_grid = GridContainer.new()
	_grid.name = "CharacterGrid"
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.custom_minimum_size = Vector2(800, 0)
	middle.add_child(_grid)

	for item: Dictionary in CharacterCatalog.get_all():
		_build_character_card(str(item["id"]))

	_build_preview_panel(middle)

	# 底部确认栏
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	root_vbox.add_child(footer)

	_footer_hint = _make_label(footer, "", 14, SUB)
	_footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_confirm_button = Button.new()
	_confirm_button.name = "ConfirmButton"
	_confirm_button.text = "确认这个角色"
	_confirm_button.custom_minimum_size = Vector2(236, 46)
	_confirm_button.add_theme_font_size_override("font_size", 20)
	_confirm_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_confirm_button.pressed.connect(confirm)
	footer.add_child(_confirm_button)
	_apply_confirm_style(_confirm_button)

	_refresh_all()

func _build_character_card(cid: String) -> void:
	var def: Dictionary = CharacterCatalog.get_def(cid)
	var btn := Button.new()
	btn.name = "CharacterCard_" + cid
	btn.text = ""
	btn.custom_minimum_size = Vector2(396, 232)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(select_character.bind(cid))
	_grid.add_child(btn)

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 7)
	m.add_theme_constant_override("margin_bottom", 7)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(m)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_row)

	var icon := TextureRect.new()
	icon.texture = load(str(def["portrait_path"])) as Texture2D
	icon.custom_minimum_size = Vector2(92, 100)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(icon)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 2)
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(info_vb)

	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vb.add_child(name_row)
	var name_lbl := _make_label(name_row, str(def["name"]), 19, INK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag_lbl := _make_label(name_row, "点击选择", 12, SUB)
	tag_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_tags[cid] = tag_lbl

	_make_label(info_vb, "%s · %s" % [str(def["role_title"]), str(def["weapon_name"])], 13, (def["accent_color"] as Color).darkened(0.2))
	var tagline := _make_label(info_vb, str(def["tagline"]), 12, SUB)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 2×2 小能力条
	var bars_grid := GridContainer.new()
	bars_grid.columns = 2
	bars_grid.add_theme_constant_override("h_separation", 12)
	bars_grid.add_theme_constant_override("v_separation", 2)
	bars_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bars_grid)

	for bar_item: Dictionary in CharacterCatalog.stat_bars(cid):
		var bar_row := HBoxContainer.new()
		bar_row.add_theme_constant_override("separation", 5)
		bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bars_grid.add_child(bar_row)
		var lbl := _make_label(bar_row, str(bar_item["label"]), 11, SUB)
		lbl.custom_minimum_size = Vector2(26, 0)
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = float(bar_item["ratio"]) * 100.0
		pb.custom_minimum_size = Vector2(40, 10)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.87, 0.86, 0.88, 1.0)
		bg_sb.set_corner_radius_all(4)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = bar_item["color"]
		fill_sb.set_corner_radius_all(4)
		pb.add_theme_stylebox_override("background", bg_sb)
		pb.add_theme_stylebox_override("fill", fill_sb)
		bar_row.add_child(pb)
		var val_lbl := _make_label(bar_row, str(bar_item["value"]), 11, INK)
		val_lbl.custom_minimum_size = Vector2(40, 0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# 精确数值两行
	var stats: Dictionary = CharacterCatalog.get_stats(cid)
	var line_a: String = "挥刀 %d伤/%.2fs  ·  投掷 %d伤" % [int(round(float(stats["base_damage"]))), float(stats["attack_cooldown"]), int(round(float(stats["throw_damage"])))]
	var line_b: String = "生命 %d♥  移速 %d  冲刺CD %.2fs" % [int(stats["max_hearts"]), int(round(float(stats["base_speed"]))), float(stats["dash_cooldown"])]
	var stats_lbl := _make_label(vb, line_a + "\n" + line_b, 11, INK)
	stats_lbl.add_theme_constant_override("line_spacing", 0)
	_card_buttons[cid] = btn

func _build_preview_panel(parent: Node) -> void:
	_preview_panel = PanelContainer.new()
	_preview_panel.name = "PreviewPanel"
	_preview_panel.custom_minimum_size = Vector2(312, 0)
	_preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_panel_sb = StyleBoxFlat.new()
	_preview_panel_sb.bg_color = Color(0.93, 0.97, 1.0, 1.0)
	_preview_panel_sb.border_color = Color(0.25, 0.62, 0.92, 1.0)
	_preview_panel_sb.set_border_width_all(3)
	_preview_panel_sb.set_corner_radius_all(16)
	_preview_panel.add_theme_stylebox_override("panel", _preview_panel_sb)
	parent.add_child(_preview_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vb)

	var cap := _make_label(vb, "实时动作预览（自动轮播）", 12, SUB)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_preview_name_label = _make_label(vb, "", 21, INK)
	_preview_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# 本子纸纹理演示舞台（Node2D 挂在其下继承 Control 画布变换）
	_stage_holder = Control.new()
	_stage_holder.name = "PreviewStage"
	_stage_holder.custom_minimum_size = Vector2(0, 204)
	_stage_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_holder.clip_contents = true
	_stage_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_stage_holder)
	_stage_holder.draw.connect(_on_stage_draw)
	_stage_holder.resized.connect(_layout_preview_actor)

	_preview_actor_root = Node2D.new()
	_preview_actor_root.name = "PreviewActorRoot"
	_stage_holder.add_child(_preview_actor_root)

	_preview_visual = PreviewSpriteScript.new()
	_preview_visual.name = "PreviewCharacterVisual"
	_preview_actor_root.add_child(_preview_visual)
	_preview_visual.call("setup_character", _selected_id, null, true)
	_preview_loaded_id = _selected_id
	_layout_preview_actor()

	# 4 个手动动作演示按钮
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 5)
	btn_row.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_child(btn_row)
	for pair: Array in [["slash", "挥刀 J"], ["throw", "投掷 K"], ["peel", "撕出 E"], ["dash", "冲刺 L"]]:
		var b := Button.new()
		b.name = "DemoButton_" + str(pair[0])
		b.text = str(pair[1])
		b.custom_minimum_size = Vector2(0, 30)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 12)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(_on_demo_pressed.bind(str(pair[0])))
		btn_row.add_child(b)

	_preview_weapon_label = _make_label(vb, "", 13, Color(0.2, 0.46, 0.74))
	_preview_trait_label = _make_label(vb, "", 12, INK)
	_preview_trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_stats_label = _make_label(vb, "", 12, SUB)
	_preview_stats_label.add_theme_constant_override("line_spacing", 1)

func _on_stage_draw() -> void:
	if _stage_holder == null:
		return
	var w: float = _stage_holder.size.x
	var h: float = _stage_holder.size.y
	_stage_holder.draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.995, 0.975, 1.0))
	# 笔记本横线 + 左侧红线
	var y: float = 16.0
	while y < h - 2.0:
		_stage_holder.draw_line(Vector2(4, y), Vector2(w - 4, y), Color(0.80, 0.88, 0.96, 0.55), 1.0)
		y += 20.0
	_stage_holder.draw_line(Vector2(24, 2), Vector2(24, h - 2), Color(0.95, 0.55, 0.55, 0.5), 1.4)
	# 边框
	_stage_holder.draw_rect(Rect2(0.5, 0.5, w - 1, h - 1), Color(0.66, 0.78, 0.90, 1.0), false, 2.0)

func _layout_preview_actor() -> void:
	if _stage_holder == null or _preview_actor_root == null:
		return
	var sz: Vector2 = _stage_holder.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	_preview_actor_root.position = Vector2(sz.x * 0.5, sz.y * 0.56)
	if _preview_visual != null:
		_preview_visual.scale = Vector2(1.28, 1.28)
	if _stage_holder.is_inside_tree():
		_stage_holder.queue_redraw()

func _on_demo_pressed(action_name: String) -> void:
	if _preview_visual != null and is_instance_valid(_preview_visual) and _preview_visual.has_method("play_demo_action"):
		_preview_visual.call("play_demo_action", action_name)

# =====================================================================
# 刷新选中态、预览与按钮样式
# =====================================================================

func _refresh_all() -> void:
	_refresh_card_styles()
	var def: Dictionary = CharacterCatalog.get_def(_selected_id)
	var name_s: String = str(def["name"])
	if _selected_label != null:
		_selected_label.text = "已选：%s" % name_s
	if _footer_hint != null:
		var st: Dictionary = CharacterCatalog.get_stats(_selected_id)
		_footer_hint.text = "当前选择：%s（%s） · 生命 %d · 移速 %d · 挥刀 %d · 确认后自动保存" % [name_s, str(def["weapon_name"]), int(st["max_hearts"]), int(round(float(st["base_speed"]))), int(round(float(st["base_damage"])))]
	if _preview_name_label != null:
		_preview_name_label.text = name_s
		_preview_name_label.add_theme_color_override("font_color", (def["accent_color"] as Color).darkened(0.28))
	if _preview_weapon_label != null:
		_preview_weapon_label.text = "专属笔刀：%s" % str(def["weapon_name"])
	if _preview_trait_label != null:
		_preview_trait_label.text = str(def["trait_text"])
	if _preview_stats_label != null:
		var lines: Array[String] = CharacterCatalog.stat_text_lines(_selected_id)
		_preview_stats_label.text = "\n".join(lines)
	if _preview_panel_sb != null:
		_preview_panel_sb.bg_color = (def["card_tint"] as Color).lightened(0.45)
		_preview_panel_sb.border_color = def["accent_color"]
	if _preview_visual != null and is_instance_valid(_preview_visual):
		if _preview_loaded_id != _selected_id:
			_preview_visual.call("setup_character", _selected_id, null, true)
			_preview_loaded_id = _selected_id

func _refresh_card_styles() -> void:
	for item: Dictionary in CharacterCatalog.get_all():
		var cid: String = str(item["id"])
		if not _card_buttons.has(cid):
			continue
		var btn: Button = _card_buttons[cid] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var is_sel: bool = cid == _selected_id
		var accent: Color = item["accent_color"]
		var tint: Color = item["card_tint"]
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(14)
			if is_sel:
				sb.bg_color = tint.lightened(0.25) if state != "pressed" else tint
				sb.border_color = accent.darkened(0.12)
				sb.set_border_width_all(4)
				sb.shadow_color = Color(0.08, 0.06, 0.14, 0.16)
				sb.shadow_size = 5
			else:
				sb.bg_color = Color(1.0, 0.99, 0.96, 1.0)
				if state == "hover" or state == "focus":
					sb.bg_color = Color(0.94, 0.98, 1.0, 1.0)
					sb.border_color = accent.lightened(0.1)
					sb.set_border_width_all(3)
				elif state == "pressed":
					sb.bg_color = tint.lightened(0.45)
					sb.border_color = accent
					sb.set_border_width_all(3)
				else:
					sb.border_color = Color(0.62, 0.74, 0.86, 1.0)
					sb.set_border_width_all(2)
			btn.add_theme_stylebox_override(state, sb)
		if _card_tags.has(cid):
			var tag_lbl: Label = _card_tags[cid] as Label
			if tag_lbl != null and is_instance_valid(tag_lbl):
				if is_sel:
					tag_lbl.text = "✓ 当前选择"
					tag_lbl.add_theme_color_override("font_color", accent.darkened(0.15))
				else:
					tag_lbl.text = "点击选择"
					tag_lbl.add_theme_color_override("font_color", SUB)

func _apply_confirm_style(btn: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.86, 0.4, 1.0) if state != "pressed" else Color(0.98, 0.76, 0.28, 1.0)
		if state == "hover" or state == "focus":
			sb.bg_color = Color(1.0, 0.91, 0.5, 1.0)
		sb.border_color = Color(0.88, 0.46, 0.14, 1.0)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_color_override("font_color", Color(0.2, 0.14, 0.2))
	btn.add_theme_color_override("font_hover_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_pressed_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_focus_color", Color(0.14, 0.1, 0.18))

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl
