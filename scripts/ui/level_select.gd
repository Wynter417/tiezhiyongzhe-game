class_name LevelSelect
extends Control
## 闯关模式关卡选择界面：每页 4 张关卡卡片，左右按钮 / ←→ 翻页，数字键 1~8 直达对应关卡。
## 按顺序展示全部关卡（名称、说明、奖励贴纸、通关/锁定状态）；挑战关（unlock_sticker 为空）卡片显示「挑战关 · 无新贴纸」。
## 信号：level_chosen(level_id) 选定关卡；back_requested 返回开始页。

signal level_chosen(level_id: String)
signal back_requested

const INK: Color = Color(0.17, 0.14, 0.24)
const SUB: Color = Color(0.42, 0.39, 0.5)
const GREEN: Color = Color(0.2, 0.62, 0.36)
const PAGE_SIZE: int = 4

var _cards_hbox: HBoxContainer = null
var _progress_label: Label = null
var _hint_label: Label = null
var _close_button: Button = null
var _page_label: Label = null
var _prev_button: Button = null
var _next_button: Button = null
var _level_buttons: Dictionary = {}
var _first_focus_button: Button = null
var _page_index: int = 0
var _total_pages: int = 1
var _levels_cache: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	visible = false

func open_select() -> void:
	visible = true
	_page_index = _preferred_page()
	_rebuild_cards()
	focus_default.call_deferred()

func is_open() -> bool:
	return visible

func focus_default() -> void:
	if _first_focus_button != null and is_instance_valid(_first_focus_button) and _is_first_focus_visible():
		_first_focus_button.grab_focus()

func _is_first_focus_visible() -> bool:
	return _first_focus_button.is_visible_in_tree() and not _first_focus_button.disabled

## 供测试/快捷调用：若该关已解锁则直接选中，否则返回 false。
func press_level(level_id: String) -> bool:
	var progress: Node = get_node_or_null(^"/root/Progress")
	if progress != null and not bool(progress.call("is_level_unlocked", level_id)):
		return false
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data == null or game_data.call("get_level", level_id) == null:
		return false
	emit_signal("level_chosen", level_id)
	return true

func get_page_index() -> int:
	return _page_index

func get_total_pages() -> int:
	return _total_pages

func get_visible_level_ids() -> Array[String]:
	var out: Array[String] = []
	for i: int in range(_page_index * PAGE_SIZE, mini((_page_index + 1) * PAGE_SIZE, _levels_cache.size())):
		var lv: LevelDef = _levels_cache[i] as LevelDef
		if lv != null:
			out.append(lv.id)
	return out

## 翻到指定页（0 起），返回是否发生变化。
func set_page(page_index: int) -> bool:
	var clamped: int = clampi(page_index, 0, maxi(0, _total_pages - 1))
	if clamped == _page_index:
		return false
	_page_index = clamped
	_rebuild_cards()
	focus_default.call_deferred()
	return true

func turn_page(delta: int) -> bool:
	return set_page(_page_index + delta)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		var code: Key = key_event.keycode
		var phys: Key = key_event.physical_keycode
		if code == KEY_ESCAPE or phys == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()
			return
		if code == KEY_LEFT or phys == KEY_LEFT or code == KEY_A or phys == KEY_A or code == KEY_PAGEUP or phys == KEY_PAGEUP:
			turn_page(-1)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_RIGHT or phys == KEY_RIGHT or code == KEY_D or phys == KEY_D or code == KEY_PAGEDOWN or phys == KEY_PAGEDOWN:
			turn_page(1)
			get_viewport().set_input_as_handled()
			return
		var digits: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
		var game_data: Node = get_node_or_null(^"/root/GameData")
		if game_data != null and game_data.has_method("get_all_levels"):
			var levels: Array = game_data.call("get_all_levels") as Array
			for i: int in range(mini(levels.size(), digits.size())):
				if code == digits[i] or phys == digits[i]:
					var lv: LevelDef = levels[i] as LevelDef
					if lv != null:
						press_level(lv.id)
					get_viewport().set_input_as_handled()
					return

func _close() -> void:
	visible = false
	emit_signal("back_requested")

func _preferred_page() -> int:
	# 打开时优先定位到「第一个已解锁且未通关」的关卡所在页；全部通关则回到第一页。
	var progress: Node = get_node_or_null(^"/root/Progress")
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if progress == null or game_data == null or not game_data.has_method("get_all_levels"):
		return 0
	var levels: Array = game_data.call("get_all_levels") as Array
	for i: int in range(levels.size()):
		var lv: LevelDef = levels[i] as LevelDef
		if lv == null:
			continue
		var unlocked: bool = bool(progress.call("is_level_unlocked", lv.id))
		var cleared: bool = bool(progress.call("is_level_cleared", lv.id))
		if unlocked and not cleared:
			return i / PAGE_SIZE
	return 0

func _rebuild_cards() -> void:
	if _cards_hbox == null:
		return
	for child: Node in _cards_hbox.get_children():
		_cards_hbox.remove_child(child)
		child.queue_free()
	_level_buttons.clear()
	_first_focus_button = null
	_levels_cache.clear()

	var progress: Node = get_node_or_null(^"/root/Progress")
	var game_data: Node = get_node_or_null(^"/root/GameData")
	var levels: Array = []
	if game_data != null and game_data.has_method("get_all_levels"):
		levels = game_data.call("get_all_levels") as Array
	_levels_cache = levels
	_total_pages = maxi(1, int(ceil(float(levels.size()) / float(PAGE_SIZE))))
	_page_index = clampi(_page_index, 0, _total_pages - 1)
	var cleared_count: int = int(progress.call("get_cleared_count")) if progress != null else 0
	_progress_label.text = "已通关 %d / %d 关" % [cleared_count, levels.size()]

	var start_idx: int = _page_index * PAGE_SIZE
	for i: int in range(start_idx, mini(start_idx + PAGE_SIZE, levels.size())):
		var level: LevelDef = levels[i] as LevelDef
		if level == null:
			continue
		var unlocked: bool = bool(progress.call("is_level_unlocked", level.id)) if progress != null else true
		var cleared: bool = bool(progress.call("is_level_cleared", level.id)) if progress != null else false
		_cards_hbox.add_child(_build_level_card(level, unlocked, cleared))

	if _page_label != null:
		_page_label.text = "第 %d / %d 页" % [_page_index + 1, _total_pages]
	if _prev_button != null:
		_prev_button.disabled = _page_index <= 0
	if _next_button != null:
		_next_button.disabled = _page_index >= _total_pages - 1

func _build_level_card(level: LevelDef, unlocked: bool, cleared: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(246, 458)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.99, 0.96, 1.0) if unlocked else Color(0.9, 0.885, 0.86, 1.0)
	sb.border_color = level.color if unlocked else Color(0.62, 0.6, 0.64, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.08, 0.06, 0.14, 0.14)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	card.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)
	var num_lbl := _make_label(top_row, "第 %d 关" % level.order, 15, level.color.darkened(0.2) if unlocked else Color(0.45, 0.43, 0.48))
	num_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var badge_text: String = "已通关" if cleared else ("可挑战" if unlocked else "未解锁")
	var badge_color: Color = GREEN if cleared else (Color(0.2, 0.5, 0.82) if unlocked else Color(0.55, 0.53, 0.58))
	_make_label(top_row, badge_text, 13, badge_color)

	var name_lbl := _make_label(vbox, level.display_name, 20, INK if unlocked else Color(0.4, 0.38, 0.44))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var sub_lbl := _make_label(vbox, level.subtitle, 13, SUB if unlocked else Color(0.52, 0.5, 0.56))
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var desc_lbl := _make_label(vbox, level.description, 13, Color(0.3, 0.28, 0.38) if unlocked else Color(0.5, 0.48, 0.54))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.add_theme_constant_override("line_spacing", 3)

	# 通关奖励：普通关显示解锁贴纸；挑战关（无 unlock_sticker）显示「挑战关 · 无新贴纸」。
	var is_challenge: bool = level.unlock_sticker.is_empty()
	var reward_panel := PanelContainer.new()
	var rsb := StyleBoxFlat.new()
	if is_challenge:
		rsb.bg_color = Color(0.93, 0.96, 1.0, 1.0) if unlocked else Color(0.85, 0.84, 0.82, 1.0)
		rsb.border_color = Color(0.36, 0.6, 0.82, 1.0) if unlocked else Color(0.66, 0.64, 0.66, 1.0)
	else:
		rsb.bg_color = Color(1.0, 0.96, 0.86, 1.0) if unlocked else Color(0.85, 0.84, 0.82, 1.0)
		rsb.border_color = Color(0.92, 0.7, 0.24, 1.0) if unlocked else Color(0.66, 0.64, 0.66, 1.0)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(10)
	rsb.content_margin_left = 8
	rsb.content_margin_right = 8
	rsb.content_margin_top = 6
	rsb.content_margin_bottom = 6
	reward_panel.add_theme_stylebox_override("panel", rsb)
	vbox.add_child(reward_panel)

	var reward_row := HBoxContainer.new()
	reward_row.add_theme_constant_override("separation", 8)
	reward_panel.add_child(reward_row)
	var gd: Node = get_node_or_null(^"/root/GameData")
	var sticker_def: StickerDef = null
	if gd != null and gd.has_method("get_sticker") and not level.unlock_sticker.is_empty():
		sticker_def = gd.call("get_sticker", level.unlock_sticker) as StickerDef
	if is_challenge:
		var tier_lbl := _make_label(reward_row, "★", 24, Color(0.86, 0.56, 0.12) if unlocked else Color(0.6, 0.58, 0.62))
		tier_lbl.custom_minimum_size = Vector2(30, 40)
		tier_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(40, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if sticker_def != null:
			icon.texture = sticker_def.icon
			if not unlocked:
				icon.modulate = Color(0.55, 0.55, 0.6, 0.75)
		reward_row.add_child(icon)
	var reward_vbox := VBoxContainer.new()
	reward_vbox.add_theme_constant_override("separation", 0)
	reward_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reward_row.add_child(reward_vbox)
	var reward_title: String = ""
	var reward_name: String = ""
	var reward_color: Color = Color(0.55, 0.38, 0.1) if unlocked else Color(0.45, 0.43, 0.48)
	if is_challenge:
		reward_title = "挑战关"
		reward_name = "无新贴纸"
		reward_color = Color(0.2, 0.44, 0.68) if unlocked else Color(0.45, 0.43, 0.48)
	else:
		reward_title = "通关解锁贴纸" if unlocked else "通关后解锁"
		reward_name = sticker_def.display_name if sticker_def != null else "—"
	_make_label(reward_vbox, reward_title, 12, reward_color)
	_make_label(reward_vbox, reward_name, 16, INK if unlocked else Color(0.4, 0.38, 0.44))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 44)
	btn.add_theme_font_size_override("font_size", 18)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	if unlocked:
		btn.text = "再次挑战" if cleared else "开始挑战"
		btn.pressed.connect(_on_level_button_pressed.bind(level.id))
		if _first_focus_button == null or (not cleared and _first_focus_button.text == "再次挑战"):
			_first_focus_button = btn
	else:
		btn.text = "未解锁"
		btn.disabled = true
	vbox.add_child(btn)
	_level_buttons[level.id] = btn
	return card

func _on_level_button_pressed(level_id: String) -> void:
	press_level(level_id)

func _build_ui() -> void:
	var theme_res: Theme = load("res://resources/themes/sticker_theme.tres") as Theme
	if theme_res != null:
		theme = theme_res

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.11, 0.09, 0.18, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var card := PanelContainer.new()
	card.position = Vector2(90, 34)
	card.size = Vector2(1100, 652)
	card.custom_minimum_size = Vector2(1100, 652)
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
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(root_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var title := _make_label(header, "闯关模式 · 选择关卡", 30, INK)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_progress_label = _make_label(header, "已通关 0 / 8 关", 15, Color(0.24, 0.5, 0.78))
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_close_button = Button.new()
	_close_button.name = "BackButton"
	_close_button.text = "返回（Esc）"
	_close_button.custom_minimum_size = Vector2(150, 42)
	_close_button.add_theme_font_size_override("font_size", 17)
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.pressed.connect(_close)
	header.add_child(_close_button)

	_hint_label = _make_label(root_vbox, "按顺序通关：通关上一关即可解锁下一关；每关每页 5 房，第 5 房是精英或 Boss；第 5 关起为挑战关（无新贴纸）。点按钮或 ← → 翻页，数字键 1-8 直达对应关卡。", 14, SUB)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_cards_hbox = HBoxContainer.new()
	_cards_hbox.name = "LevelCards"
	_cards_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_hbox.add_theme_constant_override("separation", 14)
	root_vbox.add_child(_cards_hbox)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 18)
	root_vbox.add_child(footer)
	_prev_button = Button.new()
	_prev_button.text = "上一页（←）"
	_prev_button.custom_minimum_size = Vector2(150, 40)
	_prev_button.add_theme_font_size_override("font_size", 16)
	_prev_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_prev_button.pressed.connect(_on_page_button.bind(-1))
	footer.add_child(_prev_button)
	_page_label = _make_label(footer, "第 1 / 2 页", 16, INK)
	_page_label.custom_minimum_size = Vector2(110, 40)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_button = Button.new()
	_next_button.text = "下一页（→）"
	_next_button.custom_minimum_size = Vector2(150, 40)
	_next_button.add_theme_font_size_override("font_size", 16)
	_next_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_next_button.pressed.connect(_on_page_button.bind(1))
	footer.add_child(_next_button)

func _on_page_button(delta: int) -> void:
	turn_page(delta)

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl