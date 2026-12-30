extends Control
## HUD：生命、胶水、页码/房间/存活敌数、页面规则、手/背槽贴纸叠放、Boss 血条、底部贴纸贴附栏、公告与帮助面板。

const PANEL_BG: Color = Color(1.0, 0.992, 0.96, 0.94)
const INK: Color = Color(0.15, 0.13, 0.21, 1.0)
const CORAL: Color = Color(0.94, 0.36, 0.35, 1.0)
const BLUE: Color = Color(0.2, 0.58, 0.85, 1.0)
## 4 个贴纸热键的显示文本（开局前自选的 4 张贴纸依次对应 U I O P）。
const STICKER_HOTKEY_LABELS: Array[String] = ["U", "I", "O", "P"]
const FALLBACK_LOADOUT: Array[String] = ["fire", "spike", "tape", "board"]
## 遮挡自动淡出：玩家/怪物/敌方弹幕贴到面板矩形时，面板快速淡到 FADE_ALPHA；移开后缓慢恢复。
const FADE_ALPHA: float = 0.14
const FADE_OUT_SPEED: float = 10.0
const FADE_IN_SPEED: float = 5.0
const PLAYER_BLOCK_RADIUS: float = 32.0
const ENEMY_BLOCK_PAD: float = 8.0
const ATTACK_BLOCK_RADIUS: float = 16.0

var _glue_label: Label = null
var _hp_label: Label = null
var _page_label: Label = null
var _rule_label: Label = null
var _hp_bar_fill: ColorRect = null
var _hand_label: Label = null
var _back_label: Label = null
var _stat_label: Label = null
var _stack_label_legacy: Label = null

var _top_left_panel: PanelContainer = null
var _top_right_panel: PanelContainer = null
var _attach_panel: PanelContainer = null
var _fade_panels: Array[PanelContainer] = []
var _fade_alphas: Array[float] = []

var _boss_panel: PanelContainer = null
var _boss_label: Label = null
var _boss_bar_fill: ColorRect = null

var _notice_label: Label = null
var _notice_timer: float = 0.0
var _notice_duration: float = 1.8
var _big_banner_label: Label = null
var _big_banner_timer: float = 0.0

var _hurt_flash: ColorRect = null
var _hurt_alpha: float = 0.0

var _attach_buttons: Array[Button] = []
var _attach_cost_labels: Array[Label] = []
var _sticker_defs: Array[StickerDef] = []
var _attach_hbox: HBoxContainer = null
var _attach_title: Label = null
var _loadout_signature: String = ""

var _help_panel: PanelContainer = null
var _hint_label: Label = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_top_left()
	_build_top_right()
	_build_boss_panel()
	_build_attach_bar()
	_build_banners_and_flash()
	_build_help_panel()
	_fade_panels = [_top_left_panel, _top_right_panel, _boss_panel, _attach_panel]
	for _p: PanelContainer in _fade_panels:
		_fade_alphas.append(1.0)
	_connect_events()
	_refresh_all()

func _process(delta: float) -> void:
	_sync_loadout_bar()
	_refresh_vitals_and_stacks()
	_refresh_boss_bar()
	_refresh_attach_buttons()
	_update_panel_fades(delta)

	if _notice_timer > 0.0:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		_notice_label.modulate.a = clampf(_notice_timer / 0.4, 0.0, 1.0)
		_notice_label.visible = _notice_timer > 0.0
	if _big_banner_timer > 0.0:
		_big_banner_timer = maxf(0.0, _big_banner_timer - delta)
		_big_banner_label.modulate.a = clampf(_big_banner_timer / 0.5, 0.0, 1.0)
		_big_banner_label.visible = _big_banner_timer > 0.0
	if _hurt_alpha > 0.0:
		_hurt_alpha = maxf(0.0, _hurt_alpha - delta * 2.2)
		_hurt_flash.color = Color(0.95, 0.15, 0.2, _hurt_alpha)
		_hurt_flash.visible = _hurt_alpha > 0.01

func show_notice(text: String, color: Color = Color(1.0, 0.99, 0.92)) -> void:
	if _notice_label == null:
		return
	_notice_label.text = text
	_notice_label.add_theme_color_override("font_color", color)
	_notice_duration = 1.8
	_notice_timer = _notice_duration
	_notice_label.modulate.a = 1.0
	_notice_label.visible = true

func show_big_banner(text: String, duration: float = 2.2, color: Color = Color(1.0, 0.88, 0.42)) -> void:
	if _big_banner_label == null:
		return
	_big_banner_label.text = text
	_big_banner_label.add_theme_color_override("font_color", color)
	_big_banner_timer = duration
	_big_banner_label.modulate.a = 1.0
	_big_banner_label.visible = true

func flash_hurt() -> void:
	_hurt_alpha = 0.28

func toggle_help() -> void:
	if _help_panel != null:
		_help_panel.visible = not _help_panel.visible

func is_help_visible() -> bool:
	return _help_panel != null and _help_panel.visible

func _connect_events() -> void:
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	_connect_if(events_node, "glue_changed", Callable(self, "_on_glue_changed"))
	_connect_if(events_node, "player_hp_changed", Callable(self, "_on_hp_changed"))
	_connect_if(events_node, "layers_changed", Callable(self, "_on_layers_changed"))

func _connect_if(events_node: Node, signal_name: String, cb: Callable) -> void:
	if events_node.has_signal(signal_name) and not events_node.is_connected(signal_name, cb):
		events_node.connect(signal_name, cb)

func _on_glue_changed(_current: int, _delta: int) -> void:
	_refresh_vitals_and_stacks()

func _on_hp_changed(_current: float, _maximum: float) -> void:
	_refresh_vitals_and_stacks()

func _on_layers_changed(_total: int) -> void:
	_refresh_vitals_and_stacks()

func _refresh_all() -> void:
	_sync_loadout_bar(true)
	_refresh_vitals_and_stacks()
	_refresh_attach_buttons()

func _find_player() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")

func _find_room_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.find_child("RoomManager", true, false)

## 每帧检测玩家/怪物/敌方弹幕是否贴到面板矩形；被挡住的面板淡出，移开后恢复。
func _update_panel_fades(delta: float) -> void:
	if _fade_panels.is_empty():
		return
	var blockers: Array[Vector3] = _collect_hud_blockers()
	for i: int in range(_fade_panels.size()):
		var panel: PanelContainer = _fade_panels[i]
		if panel == null or not is_instance_valid(panel) or not panel.visible:
			continue
		var rect: Rect2 = panel.get_global_rect()
		var covered: bool = false
		for b: Vector3 in blockers:
			if _circle_hits_rect(Vector2(b.x, b.y), b.z, rect):
				covered = true
				break
		var target: float = FADE_ALPHA if covered else 1.0
		var cur: float = _fade_alphas[i]
		var speed: float = FADE_OUT_SPEED if target < cur else FADE_IN_SPEED
		cur = move_toward(cur, target, speed * delta)
		_fade_alphas[i] = cur
		if not is_equal_approx(panel.modulate.a, cur):
			panel.modulate.a = cur

func _circle_hits_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var nearest := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	return center.distance_squared_to(nearest) <= radius * radius

func _collect_hud_blockers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not is_inside_tree():
		return out
	var player_node: Node = _find_player()
	if player_node != null and is_instance_valid(player_node) and player_node is Node2D:
		var ps: Vector2 = (player_node as Node2D).get_global_transform_with_canvas().origin
		out.append(Vector3(ps.x, ps.y, PLAYER_BLOCK_RADIUS))
	for group_name: String in ["enemy", "enemy_attack"]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if not (node is Node2D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.has_method("is_dead") and bool(node.call("is_dead")):
				continue
			if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
				continue
			var n2: Node2D = node as Node2D
			var sp: Vector2 = n2.get_global_transform_with_canvas().origin
			var rad: float = ATTACK_BLOCK_RADIUS
			if group_name == "enemy":
				var br: Variant = node.get("body_radius")
				rad = (float(br) if br != null else 24.0) + ENEMY_BLOCK_PAD
			out.append(Vector3(sp.x, sp.y, rad))
	return out

func _refresh_vitals_and_stacks() -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var glue_val: int = int(run_state.get("glue")) if run_state != null else 0
	_glue_label.text = "胶水 %d" % glue_val

	var player_node: Node = _find_player()
	var hp_val: float = float(player_node.get("hearts")) if player_node != null and player_node.get("hearts") != null else 0.0
	var hp_max: float = float(player_node.get("max_hearts")) if player_node != null and player_node.get("max_hearts") != null else 6.0
	var hp_text: String = str(int(hp_val)) if is_equal_approx(hp_val, floor(hp_val)) else "%.1f" % hp_val
	_hp_label.text = "生命 %s / %d" % [hp_text, int(round(hp_max))]
	_hp_bar_fill.scale.x = clampf(hp_val / maxf(1.0, hp_max), 0.0, 1.0)
	_hp_bar_fill.color = CORAL if hp_val / maxf(1.0, hp_max) > 0.34 else Color(0.85, 0.16, 0.2, 1)

	var page_num: int = int(run_state.get("current_page")) if run_state != null else 1
	var room_num: int = 1
	var alive_count: int = 0
	var rm: Node = _find_room_manager()
	if rm != null:
		room_num = int(rm.get("room_in_page"))
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies") if is_inside_tree() else []
	for e: Node in enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion() and not (e.has_method("is_dead") and bool(e.call("is_dead"))):
			alive_count += 1
	var special_tag: String = "（Boss/精英房）" if room_num == 5 else ""
	var game_mode_s: String = str(run_state.get("game_mode")) if run_state != null else "endless"
	if game_mode_s == "campaign":
		var level_order: int = 0
		var level_pages: int = 1
		var level_id_s: String = str(run_state.get("campaign_level_id")) if run_state != null else ""
		var gd: Node = get_node_or_null(^"/root/GameData")
		if gd != null and gd.has_method("get_level"):
			var lv: LevelDef = gd.call("get_level", level_id_s) as LevelDef
			if lv != null:
				level_order = lv.order
				level_pages = maxi(1, lv.pages)
		if rm != null and rm.has_method("get_campaign_pages") and int(rm.call("get_campaign_pages")) > 0:
			level_pages = int(rm.call("get_campaign_pages"))
		_page_label.text = "闯关 第%d关 · 第%d/%d页 · 第%d/5房 · 敌人 %d" % [maxi(1, level_order), page_num, level_pages, room_num, alive_count]
	else:
		_page_label.text = "第 %d 页 · 第 %d/5 房%s · 敌人 %d" % [page_num, room_num, special_tag, alive_count]

	var max_layers: int = 4
	var speed_mult: float = 1.0
	if rm != null and rm.has_method("get_page_rules"):
		var rules: Dictionary = rm.call("get_page_rules")
		max_layers = int(rules.get("max_layers", 4))
		speed_mult = float(rules.get("enemy_speed_mult", 1.0))
	_rule_label.text = "页面规则：叠层上限 %d · 敌速 x%.2f" % [max_layers, speed_mult]

	if player_node == null:
		_hand_label.text = "手槽：—"
		_back_label.text = "背槽：—"
		return
	var stack_node: Node = player_node.get_node_or_null("PlayerStack")
	if stack_node == null:
		return
	_hand_label.text = _format_slot_line("手槽", stack_node, "hand")
	_back_label.text = _format_slot_line("背槽", stack_node, "back")
	var dmg_mult: float = float(player_node.get("damage_mult"))
	var spd: float = float(player_node.get("move_speed"))
	_stat_label.text = "伤害 x%.2f · 移速 %.0f · 体型 x%.2f" % [dmg_mult, spd, float(player_node.get("hitbox_scale"))]
	if _stack_label_legacy != null:
		_stack_label_legacy.text = _hand_label.text + "\n" + _back_label.text

func _format_slot_line(title: String, stack_node: Node, slot_name: String) -> String:
	var raw: Variant = stack_node.get("stacks")
	if not (raw is Dictionary):
		return "%s：空" % title
	var arr: Array = (raw as Dictionary).get(slot_name, []) as Array
	var names: Array[String] = []
	for i: int in range(arr.size() - 1, -1, -1):
		var def: StickerDef = arr[i] as StickerDef
		if def != null:
			names.append(def.display_name.trim_suffix("贴纸"))
	if names.is_empty():
		return "%s：（空）" % title
	var line: String = " > ".join(names)
	return "%s（%d）：%s" % [title, arr.size(), line]

func _refresh_boss_bar() -> void:
	var boss: Node = null
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.has_method("get_phase_number") and not (node.has_method("is_dead") and bool(node.call("is_dead"))):
			boss = node
			break
	if boss == null:
		_boss_panel.visible = false
		return
	_boss_panel.visible = true
	var hp: float = float(boss.get("hp"))
	var max_hp: float = float(boss.get("max_hp"))
	var ph: int = int(boss.call("get_phase_number"))
	var boss_name: String = "Boss"
	var phase_name: String = "P%d" % ph
	if boss.has_method("get_boss_display_name"):
		boss_name = str(boss.call("get_boss_display_name"))
	if boss.has_method("get_phase_display_name"):
		phase_name = str(boss.call("get_phase_display_name"))
	elif ph >= 1 and ph <= 3:
		phase_name = {1: "P1 擦顶", 2: "P2 地面陷阱", 3: "P3 旋转擦除"}.get(ph, "P1")
	_boss_label.text = "%s · %s" % [boss_name, phase_name]
	_boss_bar_fill.scale.x = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)

func _refresh_attach_buttons() -> void:
	var player_node: Node = _find_player()
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var glue_val: int = int(run_state.get("glue")) if run_state != null else 0
	var stack_node: Node = player_node.get_node_or_null("PlayerStack") if player_node != null else null
	var is_dead: bool = player_node != null and player_node.has_method("get_current_state") and player_node.get("state_machine") != null and player_node.get("state_machine").get("current_state") == 6

	for i: int in range(_attach_buttons.size()):
		if i >= _sticker_defs.size():
			break
		var def: StickerDef = _sticker_defs[i]
		var btn: Button = _attach_buttons[i]
		var cost: int = def.glue_cost
		var slot_arr: Array = []
		var slot_max: int = 2
		var total_now: int = 0
		var total_max: int = 4
		if stack_node != null:
			if stack_node.has_method("get_glue_cost"):
				cost = int(stack_node.call("get_glue_cost", def))
			if stack_node.has_method("get_max_slot_layers"):
				slot_max = int(stack_node.call("get_max_slot_layers"))
			if stack_node.has_method("get_max_layers_limit"):
				total_max = int(stack_node.call("get_max_layers_limit"))
			if stack_node.has_method("get_total_layers"):
				total_now = int(stack_node.call("get_total_layers"))
			var raw: Variant = stack_node.get("stacks")
			if raw is Dictionary:
				slot_arr = (raw as Dictionary).get(def.slot, []) as Array
		var affordable: bool = glue_val >= cost and slot_arr.size() < slot_max and total_now < total_max and not is_dead
		_attach_cost_labels[i].text = "· 胶%d" % cost if cost > 0 else "· 免费"
		_attach_cost_labels[i].add_theme_color_override("font_color", BLUE if glue_val >= cost else CORAL)
		btn.modulate = Color(1, 1, 1, 1.0) if affordable else Color(0.78, 0.78, 0.8, 0.86)

func _build_top_left() -> void:
	_top_left_panel = _make_panel(self, Vector2(12, 10), Vector2(304, 92), BLUE)
	var margin: MarginContainer = _add_margin(_top_left_panel, 8)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)
	_glue_label = _make_label(top_row, "胶水 5", 17, BLUE)
	_glue_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_label = _make_label(top_row, "生命 6 / 6", 17, CORAL)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(286, 8)
	bar_bg.color = Color(0.86, 0.82, 0.78, 1)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)
	_hp_bar_fill = ColorRect.new()
	_hp_bar_fill.size = Vector2(286, 8)
	_hp_bar_fill.position = Vector2.ZERO
	_hp_bar_fill.color = CORAL
	_hp_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_hp_bar_fill)

	_page_label = _make_label(vbox, "第 1 页 · 第 1/5 房", 14, INK)
	_rule_label = _make_label(vbox, "页面规则：叠层上限 4 · 敌速 x1.00", 12, Color(0.36, 0.32, 0.46))

func _build_top_right() -> void:
	_top_right_panel = _make_panel(self, Vector2(966, 10), Vector2(302, 88), CORAL)
	var margin: MarginContainer = _add_margin(_top_right_panel, 8)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)

	_make_label(vbox, "身上叠的贴纸（左→右 = 顶→底）", 11, Color(0.42, 0.36, 0.5))
	_hand_label = _make_label(vbox, "手槽：（空）", 15, INK)
	_back_label = _make_label(vbox, "背槽：（空）", 15, INK)
	_stat_label = _make_label(vbox, "伤害 x1.00 · 移速 190 · 体型 x1.00", 12, Color(0.32, 0.3, 0.42))

func _build_boss_panel() -> void:
	_boss_panel = _make_panel(self, Vector2(454, 10), Vector2(372, 56), CORAL)
	_boss_panel.visible = false
	var margin: MarginContainer = _add_margin(_boss_panel, 8)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)
	_boss_label = _make_label(vbox, "Boss", 14, CORAL)
	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(356, 9)
	bar_bg.color = Color(0.85, 0.8, 0.78, 1)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)
	_boss_bar_fill = ColorRect.new()
	_boss_bar_fill.size = Vector2(356, 9)
	_boss_bar_fill.color = CORAL
	_boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_boss_bar_fill)

func _build_attach_bar() -> void:
	_attach_panel = _make_panel(self, Vector2(388, 630), Vector2(504, 60), Color(0.42, 0.38, 0.55))
	_attach_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var margin: MarginContainer = _add_margin(_attach_panel, 6)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	margin.add_child(vbox)
	_attach_hbox = HBoxContainer.new()
	_attach_hbox.add_theme_constant_override("separation", 6)
	_attach_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_attach_hbox)
	_sync_loadout_bar(true)

func _get_current_loadout_ids() -> Array:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("get_loadout"):
		var ids: Variant = run_state.call("get_loadout")
		if ids is Array and (ids as Array).size() == 4:
			return ids as Array
	return FALLBACK_LOADOUT

## 底部贴纸栏跟随 RunState.loadout 动态重建（开局前自选的 4 张，依次对应 U I O P）。
func _sync_loadout_bar(force: bool = false) -> void:
	if _attach_hbox == null:
		return
	var ids: Array = _get_current_loadout_ids()
	var signature: String = ",".join(ids)
	if not force and signature == _loadout_signature and _sticker_defs.size() == ids.size():
		return
	_loadout_signature = signature
	_rebuild_attach_buttons(ids)

func _rebuild_attach_buttons(ids: Array) -> void:
	if _attach_hbox == null:
		return
	for child: Node in _attach_hbox.get_children():
		_attach_hbox.remove_child(child)
		child.queue_free()
	_attach_buttons.clear()
	_attach_cost_labels.clear()
	_sticker_defs.clear()

	var gd: Node = get_node_or_null(^"/root/GameData")
	if gd != null and gd.has_method("get_sticker"):
		for item: Variant in ids:
			var def: StickerDef = gd.call("get_sticker", str(item)) as StickerDef
			if def != null and _sticker_defs.size() < 4:
				_sticker_defs.append(def)

	for i: int in range(_sticker_defs.size()):
		var def: StickerDef = _sticker_defs[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(116, 44)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_stylebox_override("normal", _btn_style(Color(1.0, 0.99, 0.95), def.color.darkened(0.22)))
		btn.add_theme_stylebox_override("hover", _btn_style(Color(1.0, 0.95, 0.8), def.color))
		btn.add_theme_stylebox_override("pressed", _btn_style(Color(0.95, 0.89, 0.74), def.color))
		btn.tooltip_text = "%s（贴到%s）\n胶水消耗：%d · 耐久：%d\n贴上顶层主动，底层给被动" % [def.display_name, "手槽" if def.slot == "hand" else "背槽", def.glue_cost, def.durability]
		btn.pressed.connect(_on_attach_button_pressed.bind(def.id))
		_attach_hbox.add_child(btn)

		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var icon := TextureRect.new()
		icon.texture = def.icon
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)

		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", -2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)

		var name_lbl := _make_label(col, def.display_name.trim_suffix("贴纸"), 12, INK)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var meta_row := HBoxContainer.new()
		meta_row.add_theme_constant_override("separation", 3)
		meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(meta_row)
		var key_text: String = STICKER_HOTKEY_LABELS[i] if i < STICKER_HOTKEY_LABELS.size() else str(i + 1)
		var key_lbl := _make_label(meta_row, key_text, 11, INK)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cost_lbl := _make_label(meta_row, "· 胶%d" % def.glue_cost, 11, BLUE)
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_attach_cost_labels.append(cost_lbl)
		_attach_buttons.append(btn)
	_loadout_signature = ",".join(ids)

func _on_attach_button_pressed(sticker_id: String) -> void:
	var player_node: Node = _find_player()
	if player_node != null and player_node.has_method("try_attach_sticker"):
		player_node.call("try_attach_sticker", sticker_id)

func _build_banners_and_flash() -> void:
	_notice_label = Label.new()
	_notice_label.position = Vector2(240, 590)
	_notice_label.size = Vector2(800, 30)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_font_size_override("font_size", 17)
	_notice_label.add_theme_color_override("font_color", Color(1, 0.98, 0.92))
	_notice_label.add_theme_color_override("font_outline_color", Color(0.12, 0.1, 0.18, 0.95))
	_notice_label.add_theme_constant_override("outline_size", 6)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_label.visible = false
	add_child(_notice_label)

	_big_banner_label = Label.new()
	_big_banner_label.position = Vector2(190, 262)
	_big_banner_label.size = Vector2(900, 56)
	_big_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_banner_label.add_theme_font_size_override("font_size", 32)
	_big_banner_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	_big_banner_label.add_theme_color_override("font_outline_color", Color(0.13, 0.1, 0.2, 0.96))
	_big_banner_label.add_theme_constant_override("outline_size", 8)
	_big_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_banner_label.visible = false
	add_child(_big_banner_label)

	_hint_label = Label.new()
	_hint_label.position = Vector2(100, 694)
	_hint_label.size = Vector2(1080, 22)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	_hint_label.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.16, 0.96))
	_hint_label.add_theme_constant_override("outline_size", 4)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.text = "WASD 移动 · 鼠标瞄准 · J 拍击(长按投掷) · K 投掷 · L 闪避 · E 撕出 · F 传送门 · U I O P 贴贴纸 · Esc 暂停 · H 帮助"
	add_child(_hint_label)

	_hurt_flash = ColorRect.new()
	_hurt_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt_flash.color = Color(0.95, 0.15, 0.2, 0.0)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt_flash.visible = false
	add_child(_hurt_flash)

func _build_help_panel() -> void:
	_help_panel = _make_panel(self, Vector2(180, 142), Vector2(920, 390), Color(0.35, 0.3, 0.55))
	_help_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_panel.visible = false
	var margin: MarginContainer = _add_margin(_help_panel, 18)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	var t := _make_label(vbox, "《贴纸勇者》玩法说明（按 H 关闭）", 24, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var body: String = (
		"四个核心动词：贴、撕、叠、擦（鼠标只用来瞄准方向）\n"
		+ "· 贴：按 U I O P 或点击底部卡片，花胶水贴当前携带的 4 张贴纸；手槽贴纸贴手槽、背槽贴纸贴背槽。\n"
		+ "· 叠：每槽最多 2 层（页面规则可 +1 总上限）、总共 4 层；只能贴顶层、只能撕顶层。\n"
		+ "   顶层 = 主动技能（直接强化拍击/投掷/护盾）；底层 = 被动效果（被压住后持续生效）。\n"
		+ "· 擦 / 拍击：J 键短按拍击敌人（按住 J 超过 0.35 秒自动改为投掷）；K 键直接把手槽顶层当弹药投出。\n"
		+ "· 撕：E 键撕出并甩出——优先撕手槽顶层，手槽为空时撕背槽顶层（甩出伤害 115%）。\n"
		+ "· 闪避：L 键短暂无敌闪避（0.75 秒冷却），用来躲弹幕和拉开距离。\n"
		+ "· 传送门：清房并选完升级后，右侧出现纸页传送门，走进去出现提示后按 F 进入下一房 / 下一页。\n\n"
		+ "敌人叠满 3 层组合：火×3=爆炸灼烧 · 胶×3=定身传染 · 刺×3=破甲50% · 订书钉×3=钉死重创 · 磁铁×3=聚怪爆破\n"
		+ "混合组合：底层火+顶层胶=粘住灼烧 · 底层刺+顶层胶=定身破甲 · 含重物=击退眩晕\n\n"
		+ "小心橡皮擦怪：优先擦掉你最厚槽的顶层；胶带怪远程吐弹；第 5 房是 Boss/精英。清房后三选一升级！"
	)
	var lbl := _make_label(vbox, body, 15, INK)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _make_panel(parent: Control, pos: Vector2, sz: Vector2, border_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.size = sz
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0.08, 0.06, 0.14, 0.16)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	p.position = pos
	p.size = sz
	return p

func _add_margin(panel: PanelContainer, m: int) -> MarginContainer:
	# PanelContainer 自身处理子节点排布，这里直接用 MarginContainer 作为内部容器。
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", m)
	mc.add_theme_constant_override("margin_top", m - 2)
	mc.add_theme_constant_override("margin_right", m)
	mc.add_theme_constant_override("margin_bottom", m - 2)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(mc)
	return mc

func _make_label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	return sb
