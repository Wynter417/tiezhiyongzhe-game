class_name StickerCodex
extends Control
## 贴纸图鉴：展示全部 StickerDef 的图标、槽位、资源参数、顶层主动、底层被动、解锁状态与敌人 3 层组合配方。
## 可从开始页面或暂停菜单打开，关闭时通过 closed 信号交还上层界面。

signal closed

const SHAPE_NAMES: Dictionary = {
	"round": "圆形",
	"spike": "尖角星形",
	"long": "长条形",
	"fold": "折角形",
	"square": "方形",
}

const FLAVOR_TEXT: Dictionary = {
	"fire": "热情似火的攻击贴纸。放在手槽顶层拍击能点燃敌人（每秒 240 点灼烧），投出去叠满三层还能炸翻一片。",
	"spike": "锋利边缘强化近战爆发。放在手槽顶层拍击最痛，投出后还能自动弹射一次。",
	"tape": "粘性十足的多功能背贴。压顶时边拍边射胶带弹（附带减速），垫底时敌人打你还会被反粘。",
	"board": "厚实可靠的防御贴纸。放在背槽顶层提供周期护盾（5 秒充能），压在底层提供稳定减伤。",
	"heavy": "分量十足的压制贴纸。震地击退控制与高额减伤兼备，也是混贴组合的优质佐料。",
	"dot": "轻巧密集的速攻贴纸。手槽顶层强化连拍，垫底缩短冷却，越拍越顺手。",
	"staple": "贯穿一排敌人的弹药流贴纸。压顶时每次拍击都射出穿透钉弹，垫底时所有投掷弹都更痛。",
	"magnet": "吸力惊人的聚怪贴纸。压顶时拍击把周围敌人拉向自己，垫底时胶水磁吸更远、每颗胶水还双倍。",
}

const TOP_ACTIVE_DESC: Dictionary = {
	"fireball": "火焰拍击：你的拍击命中敌人时附加灼烧，每秒造成 240 点伤害，持续 2 秒。",
	"thrust": "尖刺突刺：拍击伤害 ×1.5、击退力度 ×1.45，近战单挑与清怪爆发力极强。",
	"tape_shot": "胶带射击：每次拍击时，额外朝瞄准方向射出 1 枚胶带弹（造成 70% 投掷伤害并减速 30%），命中敌人贴上 1 层胶带。",
	"shield": "纸板护盾：每 5 秒自动充能一次，可完全抵挡一次受到的伤害；触发后获得 0.35 秒短暂无敌。",
	"ground_slam": "震地重击：每次拍击附带半径 110 的震地脉冲（70% 基础伤害 + 击退）；闪避路径上也会震击周围敌人。",
	"triple_slap": "三连拍：拍击伤害提升 20%，并在 0.14 秒后追加一次半径 95 的余震（造成 50% 拍击伤害）。",
	"staple_shot": "穿透钉弹：每次拍击时，额外朝瞄准方向射出一枚订书钉弹（70% 投掷伤害、弹速更快），最多穿透 3 个敌人，命中贴上 1 层订书钉。",
	"magnet_pull": "磁力脉冲：每次拍击时把半径 190 内的敌人拉向自己（造成 45% 基础伤害），把散开的敌人聚成一团再拍。",
}

const BOTTOM_PASSIVE_DESC: Dictionary = {
	"burn": "余烬之触：即使火焰贴纸被压在下面，你的所有拍击命中时依然附加灼烧（每秒 200 伤害，持续 2 秒）。",
	"edge_up": "开刃磨锋：所有拍击伤害额外 ×1.25（即使被压在底层也持续生效）。",
	"stick_attacker": "反粘背胶：受到敌人攻击时，给周围 75 像素内的敌人贴上 1 层胶带并减速 50%（持续 2 秒）；你的拍击也会使敌人移速降至 70%（持续 1.2 秒）。",
	"thick_armor": "厚甲缓冲：受到的所有伤害降低 20%（重复叠乘最低保留 50% 承伤倍率）。",
	"heavy_armor": "重装护体：受到的所有伤害降低 30%（重复叠乘最低保留 45% 承伤倍率）。",
	"fire_rate_up": "快手连拍：拍击冷却缩短约 18%（基础冷却 0.34 秒降至约 0.28 秒），手速更快。",
	"staple_mark": "钉痕：所有投掷 / 撕出 / 钉弹的伤害额外 +25%（即使订书钉被压在底层也持续生效）。",
	"glue_magnet": "胶水磁铁：胶水拾取磁吸范围 ×2.2，并且每拾取 1 颗胶水额外 +1（双倍胶水）。",
}

const COMBO_DESC: Dictionary = {
	"fire": "• 火焰 × 3（全是火焰）：爆炸造成 320 点范围伤害（半径 110），并灼烧 2 秒（160 伤害/秒）。\n• 火焰底 + 胶带顶（中间层任意）：粘住敌人 2 秒，并附加灼烧（160 伤害/秒，持续 2 秒）。\n• 若 3 层中混有「重物」，在上述效果之外额外击退并眩晕 0.5 秒。",
	"spike": "• 尖刺 × 3（全是尖刺）：破甲，使敌人受到的所有伤害提高 50%。\n• 尖刺底 + 胶带顶（中间层任意）：定身敌人并破甲（受伤 +50%）。\n• 若 3 层中混有「重物」，额外触发重物击退与眩晕。",
	"tape": "• 胶带 × 3（全是胶带）：定身 2 秒，并把定身传染给半径 140 内的周围敌人。\n• 火焰底 + 胶带顶：粘住 2 秒 + 灼烧。\n• 尖刺底 + 胶带顶：定身 + 破甲（受伤 +50%）。\n• 混有重物时额外击退 + 眩晕。",
	"board": "• 纸板暂无专属 3 层配方：敌人贴满 3 层时层数会清空并结算，未命中火/刺/胶配方则不触发额外特效。\n• 推荐贴在自己身上当护盾与减伤甲；投掷或撕出纸板可用于给敌人补层，配合重物触发击退眩晕。",
	"heavy": "• 重物万能混搭：敌人身上 3 层里只要含有 1 层「重物」，就额外触发强力击退（力度 320）与 0.5 秒眩晕！\n• 可与火、刺、胶、订书钉、磁铁配方同时触发。例如「火焰底 + 重物 + 胶带顶」会同时引爆火胶组合并击退眩晕。",
	"dot": "• 点点暂无专属 3 层配方：敌人贴满 3 层时层数会清空并结算，未命中火/刺/胶等配方则不触发额外特效。\n• 点点真正的舞台是自己身上的手槽；撕出或投掷时同样可以补充敌人层数、配合重物打控制。",
	"staple": "• 订书钉 × 3（全是订书钉）：把敌人钉死在原地 2.5 秒，并立即造成 480 点伤害。\n• 混有重物时额外击退 + 眩晕 0.5 秒。\n• 订书钉本身自带穿透：普通投掷可再穿透 2 个敌人，拍击射出的钉弹可穿透 3 个敌人。",
	"magnet": "• 磁铁 × 3（全是磁铁）：以目标为中心产生磁力漩涡，把半径 220 内的其他敌人拉向中心，并对范围内所有敌人造成 240 点伤害。\n• 混有重物时额外击退 + 眩晕 0.5 秒。\n• 磁铁真正的舞台是自己背槽：顶层拍击聚怪，底层双倍胶水。",
}

const ROLE_TEXT: Dictionary = {
	"fire": "手槽贴纸 · 近战点燃 / 投掷爆炸",
	"spike": "手槽贴纸 · 近战爆发 / 弹射叠层",
	"tape": "背槽贴纸 · 控场束缚 / 组合核心",
	"board": "背槽贴纸 · 护盾防御 / 减伤护甲",
	"heavy": "背槽贴纸 · 范围震击 / 控制混搭",
	"dot": "手槽贴纸 · 快速连拍 / 攻速被动",
	"staple": "手槽贴纸 · 穿透钉弹 / 投掷增伤",
	"magnet": "背槽贴纸 · 磁力聚怪 / 双倍胶水",
}

const RULE_NOTE_TEXT: String = "满 3 层即清空层数结算；未命中配方的混贴无特殊特效。贴纸固定贴在所属槽位（手槽或背槽），通用叠层收益为每层伤害 +8%、移速 -4%、体型 +12%。"

var _stickers: Array[StickerDef] = []
var _item_buttons: Array[Button] = []
var _selected_index: int = 0
var _unlock_signature: String = ""

var _list_container: VBoxContainer = null
var _detail_icon_frame: PanelContainer = null
var _detail_icon: TextureRect = null
var _detail_name: Label = null
var _detail_role: Label = null
var _detail_flavor: Label = null
var _stat_values: Array[Label] = []
var _stat_note: Label = null
var _top_card: PanelContainer = null
var _top_title: Label = null
var _top_body: Label = null
var _passive_body: Label = null
var _combo_body: Label = null
var _close_button: Button = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_load_stickers()
	_rebuild_item_buttons()
	select_index(0)

func open_codex(sticker_id: String = "") -> void:
	visible = true
	if _stickers.is_empty():
		_load_stickers()
	# 解锁状态可能在图鉴关闭期间变化（通关解锁贴纸），签名不一致时重建左侧列表文案。
	if _item_buttons.is_empty() or _get_unlock_signature() != _unlock_signature:
		_rebuild_item_buttons()
	if not sticker_id.is_empty():
		select_sticker(sticker_id)
	else:
		select_index(_selected_index)
	focus_current_item.call_deferred()

func _get_unlock_signature() -> String:
	var sig: String = ""
	for def: StickerDef in _stickers:
		sig += "1" if _is_sticker_unlocked(def.id) else "0"
	return sig

func focus_current_item() -> void:
	if _item_buttons.size() > _selected_index and is_visible_in_tree():
		_item_buttons[_selected_index].grab_focus()

func is_open() -> bool:
	return visible

func get_selected_id() -> String:
	if _selected_index >= 0 and _selected_index < _stickers.size():
		return _stickers[_selected_index].id
	return ""

func select_sticker(sticker_id: String) -> bool:
	_ensure_items()
	for i: int in range(_stickers.size()):
		if _stickers[i].id == sticker_id:
			select_index(i)
			return true
	return false

func select_index(index: int) -> void:
	_ensure_items()
	if _stickers.is_empty():
		return
	_selected_index = clampi(index, 0, _stickers.size() - 1)
	_refresh_list_styles()
	_refresh_detail(_stickers[_selected_index])

func _ensure_items() -> void:
	if _stickers.is_empty():
		_load_stickers()
	if _list_container != null and _item_buttons.is_empty() and not _stickers.is_empty():
		_rebuild_item_buttons()

func _load_stickers() -> void:
	_stickers.clear()
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data != null and game_data.has_method("get_all_stickers"):
		for item: Variant in game_data.call("get_all_stickers"):
			if item is StickerDef:
				_stickers.append(item as StickerDef)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		var code: Key = key_event.keycode
		var phys: Key = key_event.physical_keycode
		if code == KEY_ESCAPE or phys == KEY_ESCAPE:
			_close_codex()
			get_viewport().set_input_as_handled()
			return
		if code == KEY_UP or code == KEY_LEFT or phys == KEY_W or phys == KEY_A:
			select_index((_selected_index - 1 + maxi(1, _stickers.size())) % maxi(1, _stickers.size()))
			get_viewport().set_input_as_handled()
			return
		if code == KEY_DOWN or code == KEY_RIGHT or phys == KEY_S or phys == KEY_D:
			select_index((_selected_index + 1) % maxi(1, _stickers.size()))
			get_viewport().set_input_as_handled()
			return

func _close_codex() -> void:
	visible = false
	emit_signal("closed")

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
	card.position = Vector2(44, 32)
	card.size = Vector2(1192, 656)
	card.custom_minimum_size = Vector2(1192, 656)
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
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(root_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_vbox.add_child(header)

	var title := _make_label(header, "贴纸图鉴", 32, Color(0.17, 0.14, 0.24))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var hint := _make_label(header, "8 张贴纸 · 通关闯关模式逐步解锁 · 鼠标点击或方向键 / WASD 切换", 15, Color(0.42, 0.39, 0.5))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "返回（Esc）"
	_close_button.custom_minimum_size = Vector2(156, 44)
	_close_button.add_theme_font_size_override("font_size", 18)
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.pressed.connect(_close_codex)
	header.add_child(_close_button)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root_vbox.add_child(body)

	_list_container = VBoxContainer.new()
	_list_container.name = "ListColumn"
	_list_container.custom_minimum_size = Vector2(298, 0)
	_list_container.add_theme_constant_override("separation", 6)
	body.add_child(_list_container)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rp_sb := StyleBoxFlat.new()
	rp_sb.bg_color = Color(0.975, 0.962, 0.93, 1.0)
	rp_sb.border_color = Color(0.82, 0.78, 0.7, 1.0)
	rp_sb.set_border_width_all(2)
	rp_sb.set_corner_radius_all(16)
	right_panel.add_theme_stylebox_override("panel", rp_sb)
	body.add_child(right_panel)

	var right_margin := MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 20)
	right_margin.add_theme_constant_override("margin_right", 20)
	right_margin.add_theme_constant_override("margin_top", 14)
	right_margin.add_theme_constant_override("margin_bottom", 14)
	right_panel.add_child(right_margin)

	var detail_vbox := VBoxContainer.new()
	detail_vbox.add_theme_constant_override("separation", 9)
	right_margin.add_child(detail_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	detail_vbox.add_child(top_row)

	_detail_icon_frame = PanelContainer.new()
	_detail_icon_frame.custom_minimum_size = Vector2(98, 98)
	_detail_icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(_detail_icon_frame)

	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.custom_minimum_size = Vector2(88, 88)
	_detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_icon_frame.add_child(_detail_icon)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_vbox.add_theme_constant_override("separation", 4)
	top_row.add_child(title_vbox)

	_detail_name = _make_label(title_vbox, "", 28, Color(0.17, 0.14, 0.24))
	_detail_role = _make_label(title_vbox, "", 15, Color(0.24, 0.5, 0.8))
	_detail_flavor = _make_label(title_vbox, "", 14, Color(0.36, 0.33, 0.43))
	_detail_flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var stats_panel := PanelContainer.new()
	var st_sb := StyleBoxFlat.new()
	st_sb.bg_color = Color(1.0, 0.99, 0.955, 1.0)
	st_sb.set_corner_radius_all(10)
	st_sb.content_margin_left = 14
	st_sb.content_margin_right = 14
	st_sb.content_margin_top = 7
	st_sb.content_margin_bottom = 7
	stats_panel.add_theme_stylebox_override("panel", st_sb)
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_vbox.add_child(stats_panel)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 3)
	stats_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(stats_vbox)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 3
	stats_grid.add_theme_constant_override("h_separation", 28)
	stats_grid.add_theme_constant_override("v_separation", 4)
	stats_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_vbox.add_child(stats_grid)

	for i: int in range(6):
		var lbl := _make_label(stats_grid, "", 14, Color(0.24, 0.21, 0.3))
		lbl.custom_minimum_size = Vector2(212, 22)
		_stat_values.append(lbl)

	_stat_note = _make_label(stats_vbox, "槽位按贴纸张数计算：默认每槽最多 2 张、总上限 4 层（与“厚度值”字段无关）。", 12, Color(0.46, 0.42, 0.52))

	var effect_row := HBoxContainer.new()
	effect_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	effect_row.add_theme_constant_override("separation", 14)
	detail_vbox.add_child(effect_row)

	var top_wrap: Dictionary = _make_effect_card(effect_row, "顶层主动", "放在所属槽最上面时生效", Color(0.9, 0.36, 0.32))
	_top_card = top_wrap["panel"] as PanelContainer
	_top_title = top_wrap["title"] as Label
	_top_body = top_wrap["body"] as Label

	var passive_wrap: Dictionary = _make_effect_card(effect_row, "底层被动", "被其他贴纸压在下面时持续生效", Color(0.26, 0.56, 0.84))
	_passive_body = passive_wrap["body"] as Label

	var combo_panel := PanelContainer.new()
	combo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cb_sb := StyleBoxFlat.new()
	cb_sb.bg_color = Color(1.0, 0.96, 0.86, 1.0)
	cb_sb.border_color = Color(0.92, 0.7, 0.24, 1.0)
	cb_sb.set_border_width_all(2)
	cb_sb.set_corner_radius_all(12)
	cb_sb.content_margin_left = 14
	cb_sb.content_margin_right = 14
	cb_sb.content_margin_top = 7
	cb_sb.content_margin_bottom = 7
	combo_panel.add_theme_stylebox_override("panel", cb_sb)
	detail_vbox.add_child(combo_panel)

	var combo_vbox := VBoxContainer.new()
	combo_vbox.add_theme_constant_override("separation", 3)
	combo_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_panel.add_child(combo_vbox)
	_make_label(combo_vbox, "敌人满 3 层组合（配方内顺序 = 底层 → 顶层）", 15, Color(0.62, 0.36, 0.06))
	_combo_body = _make_label(combo_vbox, "", 13, Color(0.26, 0.22, 0.3))
	_combo_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combo_body.add_theme_constant_override("line_spacing", 2)

func _make_effect_card(parent: Node, title_text: String, sub_text: String, accent: Color) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.99, 0.96, 1.0)
	sb.border_color = accent
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	var title_lbl := _make_label(vb, title_text, 19, accent.darkened(0.22))
	_make_label(vb, sub_text, 12, Color(0.48, 0.44, 0.54))
	var body_lbl := _make_label(vb, "", 14, Color(0.2, 0.18, 0.27))
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_lbl.add_theme_constant_override("line_spacing", 4)
	return {"panel": panel, "title": title_lbl, "body": body_lbl}

func _rebuild_item_buttons() -> void:
	if _list_container == null:
		return
	for child: Node in _list_container.get_children():
		_list_container.remove_child(child)
		child.queue_free()
	_item_buttons.clear()
	for i: int in range(_stickers.size()):
		var def: StickerDef = _stickers[i]
		var unlocked: bool = _is_sticker_unlocked(def.id)
		var btn := Button.new()
		btn.name = "StickerButton_%s" % def.id
		btn.text = ""
		btn.custom_minimum_size = Vector2(0, 60)
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx: int = i
		btn.pressed.connect(func() -> void: select_index(idx))
		_list_container.add_child(btn)

		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.add_theme_constant_override("margin_left", 12)
		m.add_theme_constant_override("margin_right", 10)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(m)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(hb)

		var tr := TextureRect.new()
		tr.texture = def.icon
		tr.custom_minimum_size = Vector2(36, 36)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not unlocked:
			tr.modulate = Color(0.5, 0.5, 0.55, 0.7)
		hb.add_child(tr)

		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 1)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(vb)

		var slot_label: String = "手槽" if def.slot == "hand" else "背槽"
		_make_label(vb, def.display_name, 17, Color(0.18, 0.15, 0.25) if unlocked else Color(0.45, 0.43, 0.48))
		if unlocked:
			_make_label(vb, "%s · 胶水 %d · 耐久 %d" % [slot_label, def.glue_cost, def.durability], 12, Color(0.44, 0.4, 0.5))
		else:
			_make_label(vb, "未解锁 · %s" % _unlock_text(def.id), 12, Color(0.62, 0.42, 0.26))
		_item_buttons.append(btn)
	_unlock_signature = _get_unlock_signature()
	_refresh_list_styles()

func _refresh_list_styles() -> void:
	for i: int in range(_item_buttons.size()):
		var btn: Button = _item_buttons[i]
		if btn == null or not is_instance_valid(btn) or i >= _stickers.size():
			continue
		var accent: Color = _stickers[i].color
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			if i == _selected_index:
				sb.bg_color = accent.lightened(0.72)
				sb.border_color = accent.darkened(0.25)
				sb.set_border_width_all(3)
			else:
				sb.bg_color = Color(1.0, 0.985, 0.95, 1.0) if state != "hover" else Color(0.95, 0.97, 1.0, 1.0)
				sb.border_color = Color(0.42, 0.64, 0.84, 1.0)
				sb.set_border_width_all(2)
			sb.set_corner_radius_all(12)
			btn.add_theme_stylebox_override(state, sb)

func _refresh_detail(def: StickerDef) -> void:
	if def == null or _detail_name == null:
		return
	var unlocked: bool = _is_sticker_unlocked(def.id)
	_detail_icon.texture = def.icon
	_detail_icon.modulate = Color(1, 1, 1, 1) if unlocked else Color(0.6, 0.6, 0.65, 0.8)
	_detail_name.text = def.display_name
	var accent: Color = def.color.darkened(0.22)
	var role_text: String = str(ROLE_TEXT.get(def.id, "%s槽贴纸" % ("手" if def.slot == "hand" else "背")))
	if unlocked:
		_detail_role.text = "%s · 已解锁（开局自选后对应 U / I / O / P 之一）" % role_text
		_detail_role.add_theme_color_override("font_color", accent)
	else:
		_detail_role.text = "未解锁 · %s 后可在开局自选时携带" % _unlock_text(def.id)
		_detail_role.add_theme_color_override("font_color", Color(0.62, 0.42, 0.26))
	_detail_flavor.text = str(FLAVOR_TEXT.get(def.id, "贴纸勇者的可靠伙伴。"))

	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = accent.lightened(0.8) if unlocked else Color(0.88, 0.87, 0.85, 1.0)
	frame_sb.border_color = accent if unlocked else Color(0.62, 0.6, 0.62, 1.0)
	frame_sb.set_border_width_all(3)
	frame_sb.set_corner_radius_all(16)
	_detail_icon_frame.add_theme_stylebox_override("panel", frame_sb)

	_top_card.add_theme_stylebox_override("panel", _make_border_box(accent, Color(1.0, 0.99, 0.96, 1.0)))
	_top_title.add_theme_color_override("font_color", accent.darkened(0.18))
	_top_title.text = "顶层主动 · %s" % _effect_code_label(def.top_active)
	_top_body.text = str(TOP_ACTIVE_DESC.get(def.top_active, def.top_active))
	_passive_body.text = str(BOTTOM_PASSIVE_DESC.get(def.bottom_passive, def.bottom_passive))

	var slot_cn: String = "手槽" if def.slot == "hand" else "背槽"
	var values: Array[String] = [
		"所属槽位：%s" % slot_cn,
		"胶水消耗：%d" % def.glue_cost,
		"耐久：%d 次投掷" % def.durability,
		"形状：%s" % str(SHAPE_NAMES.get(def.shape, def.shape)),
		"厚度值：%d" % def.thickness,
		"粘性 / 边缘：%d / %d" % [def.stickiness, def.edge],
	]
	for i: int in range(mini(values.size(), _stat_values.size())):
		_stat_values[i].text = values[i]

	_combo_body.text = "%s\n通用规则：%s" % [str(COMBO_DESC.get(def.id, "")), RULE_NOTE_TEXT]

func _make_border_box(border_col: Color, bg_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _effect_code_label(code: String) -> String:
	match code:
		"fireball": return "火焰拍击"
		"thrust": return "尖刺突刺"
		"tape_shot": return "胶带射击"
		"shield": return "纸板护盾"
		"ground_slam": return "震地重击"
		"triple_slap": return "三连拍"
		"staple_shot": return "穿透钉弹"
		"magnet_pull": return "磁力脉冲"
		_: return code

func _is_sticker_unlocked(sticker_id: String) -> bool:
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

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl
