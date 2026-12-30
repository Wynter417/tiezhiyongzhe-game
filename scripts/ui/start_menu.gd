class_name StartMenu
extends Control
## 游戏开始页面：标题、动态贴纸装饰、模式分流（闯关模式 / 无限模式）、贴纸图鉴、退出游戏与闯关进度。

signal campaign_requested
signal endless_requested
signal codex_requested
signal quit_requested
signal character_select_requested

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")

var _campaign_button: Button = null
var _endless_button: Button = null
var _codex_button: Button = null
var _quit_button: Button = null
var _progress_label: Label = null
var _character_name_label: Label = null
var _character_sub_label: Label = null
var _character_portrait: TextureRect = null
var _character_button: Button = null
var _decor_icons: Array[TextureRect] = []
var _decor_base_positions: Array[Vector2] = []
var _elapsed: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_load_theme_if_needed()
	_refresh_progress()

func _load_theme_if_needed() -> void:
	if theme == null:
		var t: Theme = load("res://resources/themes/sticker_theme.tres") as Theme
		if t != null:
			theme = t

func _process(delta: float) -> void:
	_elapsed += delta
	for i: int in range(_decor_icons.size()):
		var icon_rect: TextureRect = _decor_icons[i]
		if icon_rect == null or not is_instance_valid(icon_rect) or i >= _decor_base_positions.size():
			continue
		var phase: float = float(i) * 1.1
		icon_rect.position = _decor_base_positions[i] + Vector2(sin(_elapsed * 1.1 + phase) * 7.0, cos(_elapsed * 1.5 + phase) * 10.0)
		icon_rect.rotation = sin(_elapsed * 1.3 + phase) * 0.14

func show_menu() -> void:
	visible = true
	_refresh_progress()
	refresh_character_bar()
	focus_default.call_deferred()

func focus_default() -> void:
	if _campaign_button != null and is_instance_valid(_campaign_button) and is_visible_in_tree():
		_campaign_button.grab_focus()

func _refresh_progress() -> void:
	if _progress_label == null:
		return
	var progress: Node = get_node_or_null(^"/root/Progress")
	var game_data: Node = get_node_or_null(^"/root/GameData")
	var cleared: int = 0
	var unlocked: int = 0
	if progress != null:
		cleared = int(progress.call("get_cleared_count"))
		unlocked = int(progress.call("get_unlocked_count"))
	var total_levels: int = 4
	var total_stickers: int = 8
	if game_data != null and game_data.has_method("get_all_levels"):
		total_levels = (game_data.call("get_all_levels") as Array).size()
	if game_data != null and game_data.has_method("get_all_stickers"):
		total_stickers = (game_data.call("get_all_stickers") as Array).size()
	_progress_label.text = "闯关进度：已通关 %d / %d 关  ·  已解锁贴纸 %d / %d 张" % [cleared, total_levels, unlocked, total_stickers]
	refresh_character_bar()

func refresh_character_bar() -> void:
	if _character_name_label == null:
		return
	var cid: String = CharacterCatalog.DEFAULT_CHARACTER_ID
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("get_character_id"):
		cid = CharacterCatalog.normalize_id(str(run_state.call("get_character_id")))
	var def: Dictionary = CharacterCatalog.get_def(cid)
	if _character_name_label != null:
		_character_name_label.text = "%s（%s）" % [str(def["name"]), str(def["role_title"])]
	if _character_sub_label != null:
		_character_sub_label.text = "笔刀：%s · 已记住选择" % str(def["weapon_name"])
	if _character_portrait != null:
		_character_portrait.texture = load(str(def["portrait_path"])) as Texture2D

func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(1.0, 0.97, 0.9, 0.3)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	_build_floating_decor()

	var card := PanelContainer.new()
	card.position = Vector2(344, 42)
	card.size = Vector2(592, 630)
	card.custom_minimum_size = Vector2(592, 630)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.988, 0.955, 1.0)
	sb.border_color = Color(0.22, 0.56, 0.84, 1.0)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(24)
	sb.shadow_color = Color(0.1, 0.08, 0.2, 0.32)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var eyebrow := _make_label(vbox, "—— 笔记本页上的肉鸽冒险 ——", 14, Color(0.28, 0.52, 0.74))
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var title := _make_label(vbox, "贴纸勇者", 46, Color(0.19, 0.14, 0.25))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color(0.99, 0.8, 0.32, 1.0))
	title.add_theme_constant_override("outline_size", 12)

	var tagline := _make_label(vbox, "贴  ·  撕  ·  叠  ·  擦", 17, Color(0.9, 0.34, 0.31))
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var icon_strip := HBoxContainer.new()
	icon_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	icon_strip.add_theme_constant_override("separation", 12)
	icon_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(icon_strip)

	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data != null and game_data.has_method("get_all_stickers"):
		for item: Variant in game_data.call("get_all_stickers"):
			if item is StickerDef and (item as StickerDef).icon != null:
				var tr := TextureRect.new()
				tr.texture = (item as StickerDef).icon
				tr.custom_minimum_size = Vector2(30, 30)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				icon_strip.add_child(tr)

	_progress_label = _make_label(vbox, "闯关进度：已通关 0 / 4 关  ·  已解锁贴纸 4 / 8 张", 13, Color(0.32, 0.46, 0.6))
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# 当前角色展示栏 + 角色选择入口
	var char_panel := PanelContainer.new()
	char_panel.name = "CharacterPanel"
	char_panel.custom_minimum_size = Vector2(0, 56)
	char_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var char_sb := StyleBoxFlat.new()
	char_sb.bg_color = Color(0.92, 0.96, 1.0, 1.0)
	char_sb.border_color = Color(0.32, 0.64, 0.90, 1.0)
	char_sb.set_border_width_all(2)
	char_sb.set_corner_radius_all(12)
	char_sb.content_margin_left = 10
	char_sb.content_margin_right = 10
	char_sb.content_margin_top = 5
	char_sb.content_margin_bottom = 5
	char_panel.add_theme_stylebox_override("panel", char_sb)
	vbox.add_child(char_panel)

	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 10)
	char_panel.add_child(char_row)

	_character_portrait = TextureRect.new()
	_character_portrait.custom_minimum_size = Vector2(44, 44)
	_character_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_character_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_character_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_character_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	char_row.add_child(_character_portrait)

	var char_info := VBoxContainer.new()
	char_info.add_theme_constant_override("separation", 0)
	char_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	char_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	char_row.add_child(char_info)
	_character_name_label = _make_label(char_info, "白手套小剑客（均衡近战）", 15, Color(0.19, 0.14, 0.25))
	_character_sub_label = _make_label(char_info, "笔刀：中性笔武士刀 · 已记住选择", 11, Color(0.42, 0.39, 0.5))

	_character_button = Button.new()
	_character_button.name = "CharacterButton"
	_character_button.text = "角色选择"
	_character_button.custom_minimum_size = Vector2(106, 36)
	_character_button.add_theme_font_size_override("font_size", 14)
	_character_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_character_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_character_button.pressed.connect(func() -> void: emit_signal("character_select_requested"))
	char_row.add_child(_character_button)

	_campaign_button = _make_button(vbox, "闯关模式（含新手引导）", 50, 22)
	_apply_primary_style(_campaign_button)
	_campaign_button.pressed.connect(func() -> void: emit_signal("campaign_requested"))

	var campaign_hint := _make_label(vbox, "逐关挑战：通关解锁新贴纸，开局前从已解锁贴纸中自选 4 张", 12, Color(0.42, 0.4, 0.5))
	campaign_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_endless_button = _make_button(vbox, "无限模式", 44, 20)
	_endless_button.pressed.connect(func() -> void: emit_signal("endless_requested"))

	var endless_hint := _make_label(vbox, "一页接一页无尽挑战，同样可自选 4 张贴纸", 12, Color(0.42, 0.4, 0.5))
	endless_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_codex_button = _make_button(vbox, "贴纸图鉴", 36, 16)
	_codex_button.pressed.connect(func() -> void: emit_signal("codex_requested"))

	_quit_button = _make_button(vbox, "退出游戏", 34, 16)
	_quit_button.pressed.connect(func() -> void: emit_signal("quit_requested"))

	var footer := _make_label(vbox, "WASD 移动 · 鼠标瞄准 · J 挥刀(拍击/长按投掷) · K 投掷 · L 闪避 · E 撕出\nU I O P 贴贴纸（开局自选 4 张） · H 查看玩法与组合配方", 12, Color(0.38, 0.35, 0.46))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_constant_override("line_spacing", 2)
	refresh_character_bar()

func _build_floating_decor() -> void:
	var spots: Array[Vector2] = [
		Vector2(140, 96), Vector2(226, 300), Vector2(132, 506), Vector2(232, 610),
		Vector2(1044, 96), Vector2(958, 300), Vector2(1052, 506), Vector2(952, 610),
	]
	var icons: Array[Texture2D] = []
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data != null and game_data.has_method("get_all_stickers"):
		for item: Variant in game_data.call("get_all_stickers"):
			if item is StickerDef and (item as StickerDef).icon != null:
				icons.append((item as StickerDef).icon)
	for i: int in range(mini(spots.size(), icons.size())):
		var tr := TextureRect.new()
		tr.texture = icons[i]
		tr.size = Vector2(88, 88)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.pivot_offset = Vector2(44, 44)
		tr.position = spots[i]
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)
		_decor_icons.append(tr)
		_decor_base_positions.append(spots[i])

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl

func _make_button(parent: Node, text_value: String, min_height: float, font_size: int) -> Button:
	var btn := Button.new()
	btn.text = text_value
	btn.custom_minimum_size = Vector2(0, min_height)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(btn)
	return btn

func _apply_primary_style(btn: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.86, 0.4, 1.0) if state != "pressed" else Color(0.98, 0.76, 0.28, 1.0)
		if state == "hover" or state == "focus":
			sb.bg_color = Color(1.0, 0.91, 0.5, 1.0)
		sb.border_color = Color(0.88, 0.46, 0.14, 1.0)
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(14)
		sb.shadow_color = Color(0.5, 0.3, 0.05, 0.22)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 3)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_color_override("font_color", Color(0.2, 0.14, 0.2))
	btn.add_theme_color_override("font_hover_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_pressed_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_focus_color", Color(0.14, 0.1, 0.18))
