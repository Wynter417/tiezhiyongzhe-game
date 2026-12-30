class_name LoadoutSelect
extends Control
## 开局前贴纸自选界面：从已解锁贴纸中按顺序选择 4 张（依次对应键位 U、I、O、P），未解锁贴纸灰显并标注解锁条件。
## 信号：confirmed(loadout: Array) 确认携带 4 张；back_requested 返回上一级。

signal confirmed(loadout: Array)
signal back_requested
signal change_character_requested

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")

const INK: Color = Color(0.17, 0.14, 0.24)
const SUB: Color = Color(0.42, 0.39, 0.5)
const HOTKEY_LABELS: Array[String] = ["U", "I", "O", "P"]
const LOADOUT_SIZE: int = 4

const TOP_ACTIVE_NAMES: Dictionary = {
	"fireball": "火焰拍击",
	"thrust": "尖刺突刺",
	"tape_shot": "胶带射击",
	"shield": "纸板护盾",
	"ground_slam": "震地重击",
	"triple_slap": "三连拍",
	"staple_shot": "穿透钉弹",
	"magnet_pull": "磁力脉冲",
}

const BOTTOM_PASSIVE_NAMES: Dictionary = {
	"burn": "余烬之触",
	"edge_up": "开刃磨锋",
	"stick_attacker": "反粘背胶",
	"thick_armor": "厚甲缓冲",
	"heavy_armor": "重装护体",
	"fire_rate_up": "快手连拍",
	"staple_mark": "钉痕",
	"glue_magnet": "胶水磁铁",
}

var _grid: GridContainer = null
var _slot_row: HBoxContainer = null
var _slot_labels: Array[Label] = []
var _slot_panels: Array[PanelContainer] = []
var _count_label: Label = null
var _hint_label: Label = null
var _confirm_button: Button = null
var _back_button: Button = null
var _character_bar_label: Label = null

var _selected: Array[String] = []
var _stickers: Array[StickerDef] = []
var _card_buttons: Dictionary = {}
var _key_labels: Dictionary = {}
var _unlocked_cache: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	visible = false

func open_select(initial_loadout: Array = []) -> void:
	visible = true
	_reload_stickers()
	_refresh_unlocked_cache()
	_selected.clear()
	var progress: Node = get_node_or_null(^"/root/Progress")
	var candidate: Array = initial_loadout
	if candidate.is_empty() and progress != null and progress.has_method("get_last_loadout"):
		candidate = progress.call("get_last_loadout") as Array
	for item: Variant in candidate:
		var id: String = str(item)
		if _selected.size() >= LOADOUT_SIZE:
			break
		if _is_unlocked(id) and _get_sticker_def(id) != null and not _selected.has(id):
			_selected.append(id)
	_rebuild_grid()
	_refresh_selection_ui()
	refresh_character_bar()
	focus_default.call_deferred()

func is_open() -> bool:
	return visible

func focus_default() -> void:
	if _confirm_button != null and is_instance_valid(_confirm_button) and is_visible_in_tree() and not _confirm_button.disabled:
		_confirm_button.grab_focus()
	elif _back_button != null and is_instance_valid(_back_button) and is_visible_in_tree():
		_back_button.grab_focus()

func get_selected() -> Array[String]:
	var copy: Array[String] = []
	for id: String in _selected:
		copy.append(id)
	return copy

func get_selected_count() -> int:
	return _selected.size()

## 点击/测试用：切换某张贴纸的选中状态。未解锁或已选满 4 张时拒绝并返回 false。
func toggle_sticker(sticker_id: String) -> bool:
	if _get_sticker_def(sticker_id) == null:
		return false
	if not _is_unlocked(sticker_id):
		_set_hint("这张贴纸尚未解锁：%s 后即可携带" % _unlock_text(sticker_id), Color(0.85, 0.3, 0.3))
		return false
	if _selected.has(sticker_id):
		_selected.remove_at(_selected.find(sticker_id))
		_refresh_selection_ui()
		return true
	if _selected.size() >= LOADOUT_SIZE:
		_set_hint("最多携带 4 张贴纸，先取消一张再选", Color(0.85, 0.42, 0.2))
		return false
	_selected.append(sticker_id)
	_refresh_selection_ui()
	return true

func clear_selection() -> void:
	_selected.clear()
	_refresh_selection_ui()

## 确认：必须恰好选满 4 张才发出 confirmed(loadout)。
func confirm() -> bool:
	if _selected.size() != LOADOUT_SIZE:
		_set_hint("还需再选 %d 张才能出发" % (LOADOUT_SIZE - _selected.size()), Color(0.85, 0.42, 0.2))
		return false
	emit_signal("confirmed", get_selected())
	return true

## 供测试调用：模拟点击某张卡片。
func press_sticker(sticker_id: String) -> bool:
	return toggle_sticker(sticker_id)

func press_confirm() -> bool:
	return confirm()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()

func _close() -> void:
	visible = false
	emit_signal("back_requested")

func _get_sticker_def(sticker_id: String) -> StickerDef:
	var gd: Node = get_node_or_null(^"/root/GameData")
	if gd != null and gd.has_method("get_sticker"):
		return gd.call("get_sticker", sticker_id) as StickerDef
	return null

func _reload_stickers() -> void:
	_stickers.clear()
	var gd: Node = get_node_or_null(^"/root/GameData")
	if gd != null and gd.has_method("get_all_stickers"):
		for item: Variant in gd.call("get_all_stickers"):
			if item is StickerDef:
				_stickers.append(item as StickerDef)

func _refresh_unlocked_cache() -> void:
	_unlocked_cache.clear()
	var progress: Node = get_node_or_null(^"/root/Progress")
	for def: StickerDef in _stickers:
		var unlocked: bool = true
		if progress != null and progress.has_method("is_sticker_unlocked"):
			unlocked = bool(progress.call("is_sticker_unlocked", def.id))
		_unlocked_cache[def.id] = unlocked

func _is_unlocked(sticker_id: String) -> bool:
	if _unlocked_cache.has(sticker_id):
		return bool(_unlocked_cache[sticker_id])
	var progress: Node = get_node_or_null(^"/root/Progress")
	if progress != null and progress.has_method("is_sticker_unlocked"):
		return bool(progress.call("is_sticker_unlocked", sticker_id))
	return true

func _unlock_text(sticker_id: String) -> String:
	var progress: Node = get_node_or_null(^"/root/Progress")
	if progress != null and progress.has_method("get_unlock_requirement_text"):
		var text: String = str(progress.call("get_unlock_requirement_text", sticker_id))
		if not text.is_empty():
			return text
	return "通关对应关卡"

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
	card.position = Vector2(44, 20)
	card.size = Vector2(1192, 676)
	card.custom_minimum_size = Vector2(1192, 676)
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
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 11)
	margin.add_theme_constant_override("margin_bottom", 11)
	card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 7)
	margin.add_child(root_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var title := _make_label(header, "选择开局携带的 4 张贴纸", 28, INK)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_count_label = _make_label(header, "已选 0 / 4", 17, Color(0.24, 0.5, 0.78))
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "返回（Esc）"
	_back_button.custom_minimum_size = Vector2(140, 40)
	_back_button.add_theme_font_size_override("font_size", 17)
	_back_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_back_button.pressed.connect(_close)
	header.add_child(_back_button)

	var sub := _make_label(root_vbox, "点击卡片选择 / 取消；选择顺序依次对应键位 U、I、O、P。灰显的贴纸需先在闯关模式中通关解锁。", 14, SUB)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 当前出战角色栏 + 更换角色入口
	var char_bar := HBoxContainer.new()
	char_bar.name = "CharacterBar"
	char_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(char_bar)

	_character_bar_label = _make_label(char_bar, "", 13, Color(0.2, 0.46, 0.76))
	_character_bar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_bar_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var change_char_btn := Button.new()
	change_char_btn.name = "ChangeCharacterButton"
	change_char_btn.text = "更换角色"
	change_char_btn.custom_minimum_size = Vector2(112, 30)
	change_char_btn.add_theme_font_size_override("font_size", 14)
	change_char_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	change_char_btn.pressed.connect(_on_change_character_pressed)
	char_bar.add_child(change_char_btn)
	refresh_character_bar()

	_slot_row = HBoxContainer.new()
	_slot_row.name = "SlotRow"
	_slot_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_slot_row)
	for i: int in range(LOADOUT_SIZE):
		var slot_panel := PanelContainer.new()
		slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_panel.custom_minimum_size = Vector2(0, 35)
		slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slot_lbl := _make_label(slot_panel, "键 %s：未选择" % HOTKEY_LABELS[i], 15, SUB)
		slot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_slot_row.add_child(slot_panel)
		_slot_panels.append(slot_panel)
		_slot_labels.append(slot_lbl)

	_grid = GridContainer.new()
	_grid.name = "StickerGrid"
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_grid)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	root_vbox.add_child(footer)

	_hint_label = _make_label(footer, "选满 4 张贴纸后即可开始冒险", 15, SUB)
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_confirm_button = Button.new()
	_confirm_button.name = "ConfirmButton"
	_confirm_button.text = "开始冒险"
	_confirm_button.custom_minimum_size = Vector2(220, 48)
	_confirm_button.add_theme_font_size_override("font_size", 21)
	_confirm_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_confirm_button.pressed.connect(confirm)
	footer.add_child(_confirm_button)
	_apply_confirm_style(_confirm_button)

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
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.46, 0.44, 1.0))

func _rebuild_grid() -> void:
	if _grid == null:
		return
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_card_buttons.clear()
	_key_labels.clear()

	for def: StickerDef in _stickers:
		var unlocked: bool = _is_unlocked(def.id)
		var btn := Button.new()
		btn.name = "LoadoutCard_%s" % def.id
		btn.text = ""
		btn.custom_minimum_size = Vector2(276, 158)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
		btn.pressed.connect(_on_card_pressed.bind(def.id))
		_grid.add_child(btn)

		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.add_theme_constant_override("margin_left", 12)
		m.add_theme_constant_override("margin_right", 12)
		m.add_theme_constant_override("margin_top", 8)
		m.add_theme_constant_override("margin_bottom", 8)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(m)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(vb)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(top_row)

		var icon := TextureRect.new()
		icon.texture = def.icon
		icon.custom_minimum_size = Vector2(40, 40)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not unlocked:
			icon.modulate = Color(0.5, 0.5, 0.55, 0.7)
		top_row.add_child(icon)

		var name_vb := VBoxContainer.new()
		name_vb.add_theme_constant_override("separation", 0)
		name_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(name_vb)
		_make_label(name_vb, def.display_name, 17, INK if unlocked else Color(0.42, 0.4, 0.46))
		var slot_text: String = "手槽" if def.slot == "hand" else "背槽"
		_make_label(name_vb, "%s · 胶水 %d · 耐久 %d" % [slot_text, def.glue_cost, def.durability], 12, SUB if unlocked else Color(0.52, 0.5, 0.56))

		var key_lbl := _make_label(top_row, "", 14, Color(0.24, 0.5, 0.78))
		key_lbl.custom_minimum_size = Vector2(52, 0)
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_key_labels[def.id] = key_lbl

		if unlocked:
			var top_name: String = str(TOP_ACTIVE_NAMES.get(def.top_active, def.top_active))
			var bottom_name: String = str(BOTTOM_PASSIVE_NAMES.get(def.bottom_passive, def.bottom_passive))
			var top_lbl := _make_label(vb, "顶层主动：%s" % top_name, 13, Color(0.72, 0.28, 0.22))
			top_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var bottom_lbl := _make_label(vb, "底层被动：%s" % bottom_name, 13, Color(0.18, 0.44, 0.72))
			bottom_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			var lock_lbl := _make_label(vb, "未解锁", 14, Color(0.56, 0.42, 0.3))
			var req_lbl := _make_label(vb, "%s 后解锁" % _unlock_text(def.id), 12, Color(0.52, 0.5, 0.56))
			req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_card_buttons[def.id] = btn
	_refresh_card_styles()

func _on_card_pressed(sticker_id: String) -> void:
	toggle_sticker(sticker_id)

func _refresh_selection_ui() -> void:
	_refresh_card_styles()
	var selected_count: int = _selected.size()
	if _count_label != null:
		_count_label.text = "已选 %d / %d" % [selected_count, LOADOUT_SIZE]
		_count_label.add_theme_color_override("font_color", Color(0.2, 0.62, 0.36) if selected_count == LOADOUT_SIZE else Color(0.24, 0.5, 0.78))
	if _confirm_button != null:
		_confirm_button.disabled = selected_count != LOADOUT_SIZE
		_confirm_button.modulate = Color(1, 1, 1, 1.0) if selected_count == LOADOUT_SIZE else Color(0.82, 0.82, 0.84, 0.9)

	for i: int in range(LOADOUT_SIZE):
		if i >= _slot_labels.size() or i >= _slot_panels.size():
			continue
		var lbl: Label = _slot_labels[i]
		var panel: PanelContainer = _slot_panels[i]
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(2)
		if i < _selected.size():
			var def: StickerDef = _get_sticker_def(_selected[i])
			var display: String = def.display_name.trim_suffix("贴纸") if def != null else _selected[i]
			lbl.text = "键 %s：%s" % [HOTKEY_LABELS[i], display]
			lbl.add_theme_color_override("font_color", INK)
			var accent: Color = def.color if def != null else Color(0.24, 0.58, 0.84)
			sb.bg_color = accent.lightened(0.72)
			sb.border_color = accent.darkened(0.2)
		else:
			lbl.text = "键 %s：未选择" % HOTKEY_LABELS[i]
			lbl.add_theme_color_override("font_color", SUB)
			sb.bg_color = Color(0.96, 0.95, 0.92, 1.0)
			sb.border_color = Color(0.8, 0.78, 0.74, 1.0)
		panel.add_theme_stylebox_override("panel", sb)

	if _hint_label != null:
		if selected_count == LOADOUT_SIZE:
			_hint_label.text = "已选满 4 张：按 U、I、O、P 的顺序对应上方 4 张贴纸。点击「开始冒险」出发！"
			_hint_label.add_theme_color_override("font_color", Color(0.2, 0.55, 0.36))
		else:
			_hint_label.text = "还需再选 %d 张（点击卡片选择，再次点击可取消）" % (LOADOUT_SIZE - selected_count)
			_hint_label.add_theme_color_override("font_color", SUB)

func _refresh_card_styles() -> void:
	for def: StickerDef in _stickers:
		if not _card_buttons.has(def.id):
			continue
		var btn: Button = _card_buttons[def.id] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var unlocked: bool = _is_unlocked(def.id)
		var idx: int = _selected.find(def.id)
		var is_selected: bool = idx >= 0
		var accent: Color = def.color
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(14)
			if not unlocked:
				sb.bg_color = Color(0.89, 0.88, 0.86, 1.0)
				sb.border_color = Color(0.68, 0.66, 0.68, 1.0)
				sb.set_border_width_all(2)
			elif is_selected:
				sb.bg_color = accent.lightened(0.74) if state != "hover" else accent.lightened(0.68)
				sb.border_color = accent.darkened(0.25)
				sb.set_border_width_all(4)
				sb.shadow_color = Color(0.08, 0.06, 0.14, 0.16)
				sb.shadow_size = 4
			else:
				sb.bg_color = Color(1.0, 0.99, 0.96, 1.0) if state != "hover" else Color(0.95, 0.97, 1.0, 1.0)
				sb.border_color = Color(0.55, 0.7, 0.86, 1.0)
				sb.set_border_width_all(2)
			btn.add_theme_stylebox_override(state, sb)
		if _key_labels.has(def.id):
			var key_lbl: Label = _key_labels[def.id] as Label
			if key_lbl != null and is_instance_valid(key_lbl):
				if is_selected and idx < HOTKEY_LABELS.size():
					key_lbl.text = "键 %s" % HOTKEY_LABELS[idx]
					key_lbl.add_theme_color_override("font_color", accent.darkened(0.3))
				elif unlocked:
					key_lbl.text = "点击选择"
					key_lbl.add_theme_color_override("font_color", Color(0.5, 0.48, 0.56))
				else:
					key_lbl.text = "未解锁"
					key_lbl.add_theme_color_override("font_color", Color(0.56, 0.52, 0.56))

func _set_hint(text: String, color: Color) -> void:
	if _hint_label != null:
		_hint_label.text = text
		_hint_label.add_theme_color_override("font_color", color)

func refresh_character_bar() -> void:
	if _character_bar_label == null:
		return
	var cid: String = CharacterCatalog.DEFAULT_CHARACTER_ID
	var rs: Node = get_node_or_null(^"/root/RunState")
	if rs != null and rs.has_method("get_character_id"):
		cid = CharacterCatalog.normalize_id(str(rs.call("get_character_id")))
	var def: Dictionary = CharacterCatalog.get_def(cid)
	var st: Dictionary = CharacterCatalog.get_stats(cid)
	_character_bar_label.text = "当前出战角色：%s（%s · %s）  生命 %d♥ 移速 %d 挥刀 %d 投掷 %d" % [
		str(def["name"]), str(def["role_title"]), str(def["weapon_name"]),
		int(st["max_hearts"]), int(round(float(st["base_speed"]))), int(round(float(st["base_damage"]))), int(round(float(st["throw_damage"])))
	]

func _on_change_character_pressed() -> void:
	emit_signal("change_character_requested")

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl
