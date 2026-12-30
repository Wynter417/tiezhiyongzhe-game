class_name StickerChoice
extends Control
## 升级三选一面板：暂停游戏，展示 3 张带稀有度颜色的卡片，点击应用升级并恢复游戏。

signal upgrade_selected(upgrade: UpgradeDef)
## 兼容旧 main.gd 的信号名声明（同时发出，参数为升级 id）。
signal sticker_selected(sticker_id: String)

const CARD_NODE_NAMES: Array[String] = ["Choice1", "Choice2", "Choice3"]
const MAX_CARDS: int = 3

var is_open: bool = false
var last_chosen_upgrade: UpgradeDef = null
var applied_upgrades: Array[String] = []

var _options: Array[UpgradeDef] = []
var _pool: UpgradePool = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	for i: int in range(CARD_NODE_NAMES.size()):
		var button: Button = get_node_or_null(CARD_NODE_NAMES[i]) as Button
		if button != null:
			button.text = ""
			button.pressed.connect(_on_choice_pressed.bind(i))
			_style_card(i, null)

func show_choices(options: Array) -> void:
	_options.clear()
	for item: Variant in options:
		if item is UpgradeDef and not _options.has(item):
			_options.append(item as UpgradeDef)
		if _options.size() >= MAX_CARDS:
			break

	if _options.size() < MAX_CARDS:
		var exclude_ids: Array = []
		for existing: UpgradeDef in _options:
			exclude_ids.append(existing.id)
		var extra: Array[UpgradeDef] = _get_pool().draw(MAX_CARDS - _options.size(), exclude_ids)
		for extra_def: UpgradeDef in extra:
			if not exclude_ids.has(extra_def.id):
				_options.append(extra_def)
				exclude_ids.append(extra_def.id)

	for i: int in range(CARD_NODE_NAMES.size()):
		var button: Button = get_node_or_null(CARD_NODE_NAMES[i]) as Button
		if button == null:
			continue
		if i < _options.size():
			var def: UpgradeDef = _options[i]
			_fill_card_text(button, def)
			_style_card(i, def)
			button.disabled = false
			button.visible = true
		else:
			button.visible = false
			button.disabled = true

	last_chosen_upgrade = null
	is_open = true
	visible = true
	if get_parent() != null:
		get_parent().move_child(self, get_parent().get_child_count() - 1)
	get_tree().paused = true

func choose(index: int) -> bool:
	if not is_open or index < 0 or index >= _options.size():
		return false
	var chosen: UpgradeDef = _options[index]
	is_open = false

	apply_upgrade(chosen)
	last_chosen_upgrade = chosen
	applied_upgrades.append(chosen.id)
	_get_pool().mark_owned(chosen)

	visible = false
	_options.clear()
	get_tree().paused = false

	upgrade_selected.emit(chosen)
	sticker_selected.emit(chosen.id)
	_emit_events(&"upgrade_applied", [chosen.effect_id, chosen])
	_emit_events(&"upgrade_selected", [chosen])
	return true

func apply_upgrade(upgrade: UpgradeDef) -> void:
	if upgrade == null:
		return
	_record_owned(upgrade.id)

	var tree: SceneTree = get_tree()
	var player_node: Node = tree.get_first_node_in_group("player") if tree != null else null
	match upgrade.effect_id:
		"thick_cardboard":
			if player_node != null and _has_property(player_node, "max_hearts"):
				player_node.set("max_hearts", float(player_node.get("max_hearts")) + 1.0)
				if _has_property(player_node, "hearts"):
					var new_max: float = float(player_node.get("max_hearts"))
					var current_hp: float = float(player_node.get("hearts"))
					player_node.set("hearts", minf(new_max, current_hp + 1.0))
		"page_knife":
			if player_node != null and _has_property(player_node, "base_damage"):
				player_node.set("base_damage", float(player_node.get("base_damage")) + 80.0)
		"curl_edge":
			if player_node != null and _has_property(player_node, "attack_cooldown"):
				var cd: float = float(player_node.get("attack_cooldown"))
				player_node.set("attack_cooldown", maxf(0.08, cd * 0.9))

	# 其余效果及跨模块规则统一记录到 RunState 元数据并通过 Events 通知对应系统消费。
	var run_state: Node = _get_run_state()
	if run_state != null:
		var counters: Dictionary = {}
		if run_state.has_meta("upgrade_effects") and run_state.get_meta("upgrade_effects") is Dictionary:
			counters = (run_state.get_meta("upgrade_effects") as Dictionary).duplicate()
		counters[upgrade.effect_id] = int(counters.get(upgrade.effect_id, 0)) + 1
		run_state.set_meta("upgrade_effects", counters)
		if upgrade.get_normalized_rarity() == UpgradeDef.RARITY_PAGE_RULE:
			_emit_events(&"page_rule_changed", [upgrade.effect_id, upgrade])

func close_without_choice() -> void:
	if not is_open and not visible:
		return
	is_open = false
	_options.clear()
	visible = false
	get_tree().paused = false

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_1:
			choose(0)
			get_viewport().set_input_as_handled()
		KEY_2:
			choose(1)
			get_viewport().set_input_as_handled()
		KEY_3:
			choose(2)
			get_viewport().set_input_as_handled()

func _on_choice_pressed(index: int) -> void:
	choose(index)

func _fill_card_text(button: Button, def: UpgradeDef) -> void:
	var name_label: Label = button.get_node_or_null("Content/VBox/NameLabel") as Label
	var rarity_label: Label = button.get_node_or_null("Content/VBox/RarityLabel") as Label
	var accent_bar: ColorRect = button.get_node_or_null("Content/VBox/AccentBar") as ColorRect
	var desc_label: Label = button.get_node_or_null("Content/VBox/DescLabel") as Label
	var rarity_color: Color = def.get_rarity_color()
	if name_label != null:
		name_label.text = def.display_name
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.clip_text = false
	if rarity_label != null:
		rarity_label.text = def.get_rarity_label()
		rarity_label.add_theme_color_override("font_color", rarity_color)
	if accent_bar != null:
		accent_bar.color = rarity_color
	if desc_label != null:
		desc_label.text = def.description
		# 中文没有空格：必须用 WORD_SMART 才会在卡片宽度内按字换行（AUTOWRAP_WORD 只按词边界断行，整句会溢出卡片）。
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.clip_text = false
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _style_card(index: int, def: UpgradeDef) -> void:
	if index < 0 or index >= CARD_NODE_NAMES.size():
		return
	var button: Button = get_node_or_null(CARD_NODE_NAMES[index]) as Button
	if button == null:
		return
	var border_color: Color = def.get_rarity_color() if def != null else UpgradeDef.COLOR_COMMON
	button.add_theme_stylebox_override("normal", _make_card_style(Color("#fffdf7"), border_color, 4))
	button.add_theme_stylebox_override("hover", _make_card_style(Color("#fff3d6"), border_color, 6))
	button.add_theme_stylebox_override("pressed", _make_card_style(Color("#f6e7c8"), border_color, 6))
	button.add_theme_stylebox_override("focus", _make_card_style(Color("#fff3d6"), border_color, 5))
	button.add_theme_stylebox_override("disabled", _make_card_style(Color("#ece8df"), border_color, 3))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _make_card_style(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0.0, 4.0)
	return style

func _get_pool() -> UpgradePool:
	if _pool == null:
		_pool = UpgradePool.new()
	return _pool

func _record_owned(upgrade_id: String) -> void:
	var run_state: Node = _get_run_state()
	if run_state == null or upgrade_id.is_empty():
		return
	if _has_property(run_state, "owned_upgrades"):
		var current: Variant = run_state.get("owned_upgrades")
		if current is Array:
			var arr: Array = (current as Array).duplicate()
			if not arr.has(upgrade_id):
				arr.append(upgrade_id)
			run_state.set("owned_upgrades", arr)
	else:
		var meta_arr: Array = []
		if run_state.has_meta("owned_upgrades") and run_state.get_meta("owned_upgrades") is Array:
			meta_arr = (run_state.get_meta("owned_upgrades") as Array).duplicate()
		if not meta_arr.has(upgrade_id):
			meta_arr.append(upgrade_id)
		run_state.set_meta("owned_upgrades", meta_arr)

func _get_run_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/RunState")

func _has_property(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for info: Dictionary in obj.get_property_list():
		if String(info.get("name", "")) == prop_name:
			return true
	return false

func _emit_events(event_name: StringName, args: Array) -> void:
	if not is_inside_tree():
		return
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	if not events_node.has_signal(event_name):
		var arg_names: Array = []
		for i: int in range(args.size()):
			arg_names.append("arg_%d" % i)
		events_node.add_user_signal(String(event_name), arg_names)
	events_node.callv("emit_signal", [event_name] + args)
