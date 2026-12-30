extends Node2D
## 房间与页面流程管理：每页 5 个房间（第 5 个为精英或 Boss）。
## 流程：Room 清敌（Group "enemies" 为空）-> 开门并发 Events.room_cleared
##       -> RoomManager 触发三选一 -> 选择升级后进下一房；第 5 房完成后发 Events.page_cleared 并翻页。
## 全部跨模块通知通过 /root/Events，不依赖 UI 或旧 main.gd 的节点路径。

const RoomScene: PackedScene = preload("res://scenes/room/room.tscn")

const ROOMS_PER_PAGE: int = 5
const BASE_MAX_LAYERS: int = 4
const EVENTS_PATH: NodePath = ^"/root/Events"
const RUN_STATE_PATH: NodePath = ^"/root/RunState"
const GAME_DATA_PATH: NodePath = ^"/root/GameData"
const MODE_ENDLESS: String = "endless"
const MODE_CAMPAIGN: String = "campaign"
## 无限模式每页第 5 房（Boss 房）的 Boss 池：按本局种子每页随机抽一位，相邻两页不重复。
const ENDLESS_BOSS_POOL: Array[String] = ["eraser", "whiteout", "stapler", "tape"]

enum State {
	IDLE,
	IN_ROOM,
	CHOOSING,
	RUN_OVER,
	## 清房并选完升级后：等待玩家走进右侧传送门并按 F（interact）再推进下一房 / 下一页。
	WAITING_PORTAL,
}

var current_page: int = 1
var room_in_page: int = 1
var room_state: State = State.IDLE
var run_active: bool = false
var page_rules: Dictionary = {}
var special_room_mode: String = "boss"
var auto_start_on_ready: bool = true
var choice_delay_seconds: float = 0.65
var initial_page: int = 1
var upgrade_pool: UpgradePool = null

## 模式分流："endless" 无限模式 / "campaign" 闯关模式（按关卡页数推进，清完最后一页最后一房即通关）。
var game_mode: String = MODE_ENDLESS
var campaign_level_id: String = ""
var campaign_level: LevelDef = null
var campaign_pages: int = 1
## 本局地图随机种子：每开一局（无限模式 / 每个闯关关卡）随机生成一次，整局保持不变；
## RoomTheme 按 run_seed + 页号洗牌分配 6 套地图模板与小环境（同局同页一致、不同局顺序不同）。
var run_seed: int = 1
## 本局闯关 Boss 轮战顺序（仅关卡配置了 boss_rotation 时使用，按 run_seed 每局随机打乱一次）。
var _campaign_boss_order: Array[String] = []

var room = null

var _emitting_run_started: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_events_signals()
	_connect_events()
	_ensure_room()
	if auto_start_on_ready and not run_active:
		var start_page: int = initial_page
		var run_state: Node = _get_run_state()
		if run_state != null and _has_property(run_state, "current_page"):
			start_page = maxi(1, int(run_state.get("current_page")))
		start_run(start_page)

func start_run(start_page: int = 1) -> void:
	_roll_run_seed()
	_start_run_internal(start_page, true)

## 开始无限模式（每页 5 房，第 5 房从 4 位 Boss 中按本局种子随机抽取且相邻页不重复，无限翻页）。
func start_endless() -> void:
	game_mode = MODE_ENDLESS
	campaign_level_id = ""
	campaign_level = null
	campaign_pages = 1
	_campaign_boss_order.clear()
	special_room_mode = "boss"
	_roll_run_seed()
	_start_run_internal(1, true)

## 开始指定关卡的闯关模式：按 LevelDef 的页数/倍率/特殊房类型推进，清完最后一页第 5 房即通关。
func start_campaign_level(level_id: String) -> bool:
	var game_data: Node = get_node_or_null(GAME_DATA_PATH)
	var level: LevelDef = null
	if game_data != null and game_data.has_method("get_level"):
		level = game_data.call("get_level", level_id) as LevelDef
	if level == null:
		push_warning("未知关卡 id：%s" % level_id)
		return false
	game_mode = MODE_CAMPAIGN
	campaign_level_id = level.id
	campaign_level = level
	campaign_pages = maxi(1, level.pages)
	_roll_run_seed()
	_campaign_boss_order = _build_campaign_boss_order(level, run_seed)
	_start_run_internal(1, true)
	return true

## 供测试/截图脚本固定本局种子（正常对局不调用）。
func set_run_seed(value: int) -> void:
	if value > 0:
		run_seed = value
		if game_mode == MODE_CAMPAIGN and campaign_level != null:
			_campaign_boss_order = _build_campaign_boss_order(campaign_level, run_seed)

func get_run_seed() -> int:
	return run_seed

func _roll_run_seed() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	run_seed = rng.randi_range(1, 0x7FFFFF00)

## 关卡配置了 boss_rotation（如第 8 关三 Boss 轮战）时，按本局种子打乱顺序；每页第 5 房依次轮一位。
func _build_campaign_boss_order(level: LevelDef, seed_value: int) -> Array[String]:
	var out: Array[String] = []
	if level == null:
		return out
	for bid: String in level.boss_rotation:
		if not bid.is_empty() and not out.has(bid):
			out.append(bid)
	if out.size() > 1:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = (seed_value * 2654435761 + 97) & 0x7FFFFFFF
		for i: int in range(out.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: String = out[i]
			out[i] = out[j]
			out[j] = tmp
	return out

func is_campaign_mode() -> bool:
	return game_mode == MODE_CAMPAIGN

func get_campaign_pages() -> int:
	return campaign_pages if game_mode == MODE_CAMPAIGN else 0

func end_run(reason: String = "ended") -> void:
	_end_run_internal(reason, true)

func get_page_rules() -> Dictionary:
	return page_rules.duplicate(true)

func get_max_layers_limit() -> int:
	return BASE_MAX_LAYERS + int(page_rules.get("max_layers_bonus", 0))

func is_choosing() -> bool:
	return room_state == State.CHOOSING

func is_waiting_portal() -> bool:
	return room_state == State.WAITING_PORTAL

func is_run_active() -> bool:
	return run_active

func set_page_rules(rules_patch: Dictionary) -> void:
	for key: Variant in rules_patch.keys():
		page_rules[key] = rules_patch[key]
	_apply_page_rules_to_runtime(true)

func apply_page_rule(rule_id: String, value: Variant = null) -> void:
	match rule_id:
		"max_layers_plus_1", "max_layers", "extra_layer", "layer_limit_up":
			if value is int or value is float:
				page_rules["max_layers_bonus"] = int(value)
			else:
				page_rules["max_layers_bonus"] = int(page_rules.get("max_layers_bonus", 0)) + 1
		"enemy_speed_plus_15", "enemy_speed_up", "enemy_haste", "enemy_speed":
			if value is int or value is float:
				page_rules["enemy_speed_mult"] = float(value)
			else:
				page_rules["enemy_speed_mult"] = float(page_rules.get("enemy_speed_mult", 1.0)) * 1.15
		_:
			page_rules[rule_id] = value
	_apply_page_rules_to_runtime(true)

func reset_page_rules() -> void:
	page_rules = _build_default_page_rules(current_page)
	_apply_page_rules_to_runtime(true)

func load_current_page() -> void:
	if not run_active:
		start_run(current_page)
		return
	room_state = State.IN_ROOM
	_load_current_room()

func next_room() -> void:
	if room_state == State.CHOOSING:
		_on_choice_resolved()
		return
	if room_state == State.WAITING_PORTAL:
		_on_portal_entered()
		return
	if not run_active or room_state == State.RUN_OVER:
		return
	if room != null and is_instance_valid(room):
		room.call("open_door")
	_on_room_cleared_flow()

func next_page() -> void:
	if not run_active or room_state == State.RUN_OVER:
		return
	room_state = State.IN_ROOM
	_advance_to_next_page()

func rebuild_room() -> void:
	if room != null and is_instance_valid(room):
		remove_child(room)
		room.queue_free()
	room = RoomScene.instantiate()
	room.name = "Room"
	add_child(room)
	if not run_active:
		start_run(current_page)
		return
	_load_current_room()

func choose_option(index: int) -> bool:
	if room_state != State.CHOOSING:
		return false
	_on_choice_resolved()
	return true

func _start_run_internal(start_page: int, emit_event: bool) -> void:
	_ensure_room()
	_close_choice_ui_if_open()
	current_page = maxi(1, start_page)
	room_in_page = 1
	run_active = true
	room_state = State.IN_ROOM
	_sync_run_state_page(current_page)
	_sync_run_state_mode()
	page_rules = _build_default_page_rules(current_page)

	if emit_event:
		_emitting_run_started = true
		_emit_events(&"run_started", [current_page], ["page_number"])
		_emitting_run_started = false
	_load_current_room()
	_apply_page_rules_to_runtime(false)

func _end_run_internal(reason: String, emit_event: bool) -> void:
	if room_state == State.RUN_OVER or not run_active:
		room_state = State.RUN_OVER
		run_active = false
		return
	run_active = false
	room_state = State.RUN_OVER
	_close_choice_ui_if_open()
	if room != null and is_instance_valid(room) and room.has_method("hide_portal"):
		room.call("hide_portal")
	if emit_event:
		_emit_events(&"run_ended", [reason], ["reason"])

func _load_current_room() -> void:
	_ensure_room()
	if room == null or not is_instance_valid(room):
		return
	_connect_room_portal_signal()
	_set_run_state_room_cleared(false)
	if room.has_method("load_room"):
		room.call("load_room", current_page, room_in_page, page_rules)
	elif room.has_method("start_page"):
		room.call("start_page")
	room_state = State.IN_ROOM
	_push_max_layers_to_player_stack()
	_emit_events(&"room_changed", [current_page, room_in_page], ["page_number", "room_in_page"])

func _on_events_room_cleared() -> void:
	_on_room_cleared_flow()

func _on_room_cleared_flow() -> void:
	if not run_active or room_state != State.IN_ROOM:
		return
	if room != null and is_instance_valid(room) and room.has_method("open_door"):
		room.call("open_door")
	_set_run_state_room_cleared(true)
	room_state = State.CHOOSING
	if choice_delay_seconds > 0.0 and is_inside_tree():
		await get_tree().create_timer(choice_delay_seconds, true, false).timeout
		if not run_active or room_state != State.CHOOSING:
			return

	var pool: UpgradePool = _get_pool()
	var options: Array[UpgradeDef] = pool.draw_three()
	if options.is_empty():
		_on_choice_resolved.call_deferred()
		return

	_emit_events(&"upgrade_choice_requested", [options], ["options"])
	_show_choice_ui(options)

func _on_events_upgrade_applied(_arg1: Variant = null, _arg2: Variant = null) -> void:
	_on_choice_resolved()

func _on_events_upgrade_selected(_arg1: Variant = null) -> void:
	_on_choice_resolved()

func _on_choice_resolved() -> void:
	# 先切出 CHOOSING 状态，确保同一次点击发出的 upgrade_applied / upgrade_selected 不会连跳两房。
	if not run_active or room_state != State.CHOOSING:
		return
	_close_choice_ui_if_open()
	# 本轮改造：选完升级后不再直接切房/翻页，而是在右侧出口生成传送门，玩家走进去按 F 才推进。
	_enter_portal_stage()

## 计算当前房间通关后传送门的文案：普通房→下一房，第 5 房→下一页，闯关最后一页第 5 房→完成闯关。
func get_portal_action_text() -> String:
	var pair: Array = _portal_texts_for_current_room()
	return str(pair[0])

func _portal_texts_for_current_room() -> Array:
	if room_in_page >= ROOMS_PER_PAGE:
		if game_mode == MODE_CAMPAIGN and campaign_level != null and current_page >= campaign_pages:
			return ["完成闯关", "终点传送门"]
		return ["进入下一页", "下一页传送门"]
	return ["进入下一房", "下一房传送门"]

func _enter_portal_stage() -> void:
	room_state = State.WAITING_PORTAL
	var texts: Array = _portal_texts_for_current_room()
	var action_text: String = str(texts[0])
	var title_text: String = str(texts[1])
	if room != null and is_instance_valid(room) and room.has_method("show_portal"):
		_connect_room_portal_signal()
		room.call("show_portal", action_text, title_text)
	_emit_events(&"portal_spawned", [current_page, room_in_page, action_text], ["page_number", "room_in_page", "action_text"])

func _connect_room_portal_signal() -> void:
	if room == null or not is_instance_valid(room):
		return
	if room.has_signal("portal_entered"):
		var cb: Callable = Callable(self, "_on_portal_entered")
		if not room.is_connected("portal_entered", cb):
			room.connect("portal_entered", cb)

## 玩家站进传送门按 F 后：普通房→下一房；第 5 房→下一页（回 1 心、重置页面规则）；闯关最后一房→通关结算。
func _on_portal_entered() -> void:
	if not run_active or room_state != State.WAITING_PORTAL:
		return
	room_state = State.IN_ROOM
	if room_in_page >= ROOMS_PER_PAGE:
		# 闯关模式：清完关卡最后一页的第 5 房并进入传送门即通关结算。
		if game_mode == MODE_CAMPAIGN and campaign_level != null and current_page >= campaign_pages:
			_complete_campaign_level()
			return
		_advance_to_next_page()
	else:
		room_in_page += 1
		_load_current_room()

## 闯关通关：发 Events.campaign_level_cleared(level_id)（Progress 据此解锁贴纸），并结束本局。
func _complete_campaign_level() -> void:
	run_active = false
	room_state = State.RUN_OVER
	_close_choice_ui_if_open()
	_set_run_state_room_cleared(true)
	_emit_events(&"campaign_level_cleared", [campaign_level_id], ["level_id"])
	_emit_events(&"run_ended", ["campaign_cleared"], ["reason"])

func _advance_to_next_page() -> void:
	var finished_page: int = current_page
	current_page += 1
	room_in_page = 1
	_sync_run_state_page(current_page)

	_emit_events(&"page_cleared", [finished_page], ["page_number"])
	_emit_events(&"page_changed", [current_page], ["current_page"])
	reset_page_rules()
	_load_current_room()

func _build_default_page_rules(page_num: int) -> Dictionary:
	var hp_mult: float = 1.0 + float(page_num - 1) * 0.15
	var damage_mult: float = 1.0 + float(page_num - 1) * 0.1
	var count_bonus: int = 0
	if game_mode == MODE_CAMPAIGN and campaign_level != null:
		# 闯关模式：以关卡定义为基础倍率，同关卡内每翻一页小幅递增。
		hp_mult = campaign_level.hp_multiplier * (1.0 + float(page_num - 1) * 0.15)
		damage_mult = campaign_level.damage_multiplier * (1.0 + float(page_num - 1) * 0.1)
		count_bonus = campaign_level.enemy_count_bonus
	else:
		var run_state: Node = _get_run_state()
		if run_state != null and run_state.has_method("get_page_rules"):
			var raw: Variant = run_state.call("get_page_rules")
			if raw is Dictionary:
				var dict: Dictionary = raw as Dictionary
				if dict.has("hp_multiplier"):
					hp_mult = float(dict["hp_multiplier"])
				if dict.has("damage_multiplier"):
					damage_mult = float(dict["damage_multiplier"])

	return {
		"max_layers_bonus": 0,
		"max_layers": BASE_MAX_LAYERS,
		"enemy_speed_mult": 1.0,
		"hp_multiplier": hp_mult,
		"damage_multiplier": damage_mult,
		"enemy_count_bonus": count_bonus,
		"special_room_kind": _resolve_special_room_kind(page_num),
		"boss_id": _resolve_boss_id(page_num),
		"run_seed": run_seed,
		"game_mode": game_mode,
		"campaign_level_id": campaign_level_id,
		"campaign_pages": campaign_pages if game_mode == MODE_CAMPAIGN else 0,
	}

## 本页第 5 房（Boss 房）使用哪一位 Boss：
## - 闯关模式：关卡指定 boss_id，或按关卡 boss_rotation 每局随机打乱后逐页轮战（第 8 关）；
## - 无限模式：按本局种子每页从 4 位现有 Boss 中随机抽取，相邻两页不重复（同局同页稳定）。
func _resolve_boss_id(page_num: int) -> String:
	if game_mode == MODE_CAMPAIGN and campaign_level != null:
		var order: Array[String] = _campaign_boss_order
		if order.is_empty() and not campaign_level.boss_rotation.is_empty():
			order = _build_campaign_boss_order(campaign_level, run_seed)
		if not order.is_empty():
			return order[posmod(maxi(1, page_num) - 1, order.size())]
		if not campaign_level.boss_id.is_empty():
			return campaign_level.boss_id
		return "eraser"
	return _endless_boss_for_page(page_num, run_seed)

## 无尽模式 Boss 递推随机：第 1 页从 4 位中抽，此后每页从「除上一页 Boss 外的 3 位」中抽，
## 每页的随机数种子由本局 run_seed 与页号混合得到；同一局同一页重复计算结果一致，不同局同一页随机变化。
func _endless_boss_for_page(page_num: int, seed_value: int) -> String:
	var prev: String = ""
	var chosen: String = ENDLESS_BOSS_POOL[0]
	var pages: int = maxi(1, page_num)
	for pg: int in range(1, pages + 1):
		var candidates: Array[String] = []
		for bid: String in ENDLESS_BOSS_POOL:
			if bid != prev:
				candidates.append(bid)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = _endless_boss_page_seed(seed_value, pg)
		chosen = candidates[rng.randi_range(0, candidates.size() - 1)]
		prev = chosen
	return chosen

func _endless_boss_page_seed(seed_value: int, page_num: int) -> int:
	var mixed: int = (seed_value * 2654435761 + page_num * 40503 + 0x9E3779B1) & 0x7FFFFFFF
	return mixed if mixed != 0 else 1

func _resolve_special_room_kind(page_num: int) -> String:
	if game_mode == MODE_CAMPAIGN and campaign_level != null:
		return campaign_level.special_room_kind if not campaign_level.special_room_kind.is_empty() else "boss"
	match special_room_mode:
		"elite":
			return "elite"
		"alternate":
			return "boss" if page_num % 2 == 1 else "elite"
		_:
			return "boss"

func _apply_page_rules_to_runtime(emit_signal_event: bool) -> void:
	page_rules["max_layers"] = get_max_layers_limit()
	_push_max_layers_to_player_stack()
	if room != null and is_instance_valid(room) and room.has_method("apply_page_rules"):
		room.call("apply_page_rules", page_rules)
	var run_state: Node = _get_run_state()
	if run_state != null:
		run_state.set_meta("max_layers_limit", int(page_rules["max_layers"]))
	if emit_signal_event:
		_emit_events(&"page_rules_changed", [page_rules.duplicate(true)], ["rules"])

func _push_max_layers_to_player_stack() -> void:
	var player_node: Node = _find_player_node()
	if player_node == null:
		return
	var stack_node: Node = _get_player_stack_node(player_node)
	var limit: int = get_max_layers_limit()
	if stack_node != null:
		if _has_property(stack_node, "max_layers_limit"):
			stack_node.set("max_layers_limit", limit)
		stack_node.set_meta("max_layers_limit", limit)
		stack_node.set_meta("max_layers_bonus", int(page_rules.get("max_layers_bonus", 0)))
	if _has_property(player_node, "max_layers_limit"):
		player_node.set("max_layers_limit", limit)
	player_node.set_meta("max_layers_limit", limit)

func _find_player_node() -> Node:
	if room != null and is_instance_valid(room):
		var local_player: Node = room.get_node_or_null("Player")
		if local_player != null:
			return local_player
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")

func _get_player_stack_node(player_node: Node) -> Node:
	if player_node == null:
		return null
	var candidate: Variant = player_node.get("stack")
	if candidate is Node and is_instance_valid(candidate):
		return candidate as Node
	candidate = player_node.get("player_stack")
	if candidate is Node and is_instance_valid(candidate):
		return candidate as Node
	return player_node.get_node_or_null("PlayerStack")

func _show_choice_ui(options: Array) -> void:
	var ui: Node = _find_choice_ui()
	if ui != null and ui.has_method("show_choices"):
		ui.call("show_choices", options)

func _close_choice_ui_if_open() -> void:
	var ui: Node = _find_choice_ui()
	if ui != null and ui.has_method("close_without_choice"):
		if bool(ui.get("is_open")) or bool(ui.get("visible")):
			ui.call("close_without_choice")

func _find_choice_ui() -> Node:
	if not is_inside_tree():
		return null
	return _find_choice_ui_recursive(get_tree().root)

func _find_choice_ui_recursive(node: Node) -> Node:
	if node is StickerChoice:
		return node
	for child: Node in node.get_children():
		var found: Node = _find_choice_ui_recursive(child)
		if found != null:
			return found
	return null

func _get_pool() -> UpgradePool:
	if upgrade_pool == null:
		upgrade_pool = UpgradePool.new()
	return upgrade_pool

func _ensure_room() -> void:
	if room != null and is_instance_valid(room):
		_connect_room_portal_signal()
		return
	room = get_node_or_null("Room")
	if room == null:
		room = RoomScene.instantiate()
		room.name = "Room"
		add_child(room)
	_connect_room_portal_signal()

func _ensure_events_signals() -> void:
	var events_node: Node = get_node_or_null(EVENTS_PATH)
	if events_node == null:
		return
	_register_signal(events_node, &"room_cleared", [])
	_register_signal(events_node, &"page_cleared", ["page_number"])
	_register_signal(events_node, &"run_started", ["page_number"])
	_register_signal(events_node, &"run_ended", ["reason"])
	_register_signal(events_node, &"upgrade_choice_requested", ["options"])
	_register_signal(events_node, &"page_rules_changed", ["rules"])
	_register_signal(events_node, &"room_changed", ["page_number", "room_in_page"])
	_register_signal(events_node, &"page_changed", ["current_page"])
	_register_signal(events_node, &"game_over", [])
	_register_signal(events_node, &"player_died", [])
	_register_signal(events_node, &"upgrade_applied", ["effect_id", "upgrade"])
	_register_signal(events_node, &"upgrade_selected", ["upgrade"])
	_register_signal(events_node, &"campaign_level_cleared", ["level_id"])
	_register_signal(events_node, &"portal_spawned", ["page_number", "room_in_page", "action_text"])
	_register_signal(events_node, &"portal_entered", [])

func _connect_events() -> void:
	var events_node: Node = get_node_or_null(EVENTS_PATH)
	if events_node == null:
		return
	_connect_once(events_node, &"room_cleared", Callable(self, "_on_events_room_cleared"))
	_connect_once(events_node, &"run_started", Callable(self, "_on_events_run_started"))
	_connect_once(events_node, &"run_ended", Callable(self, "_on_events_run_ended"))
	_connect_once(events_node, &"upgrade_applied", Callable(self, "_on_events_upgrade_applied"))
	_connect_once(events_node, &"upgrade_selected", Callable(self, "_on_events_upgrade_selected"))
	_connect_once(events_node, &"game_over", Callable(self, "_on_events_game_over"))
	_connect_once(events_node, &"player_died", Callable(self, "_on_events_player_died"))
	_register_signal(events_node, &"page_rule_changed", ["effect_id", "upgrade"])
	_connect_once(events_node, &"page_rule_changed", Callable(self, "_on_events_page_rule_changed"))

func _connect_once(events_node: Node, signal_name: StringName, target: Callable) -> void:
	if not events_node.is_connected(signal_name, target):
		events_node.connect(signal_name, target)

func _register_signal(events_node: Node, signal_name: StringName, arg_names: Array) -> void:
	if not events_node.has_signal(signal_name):
		events_node.add_user_signal(String(signal_name), arg_names)

func _on_events_run_started(page_number: Variant = 1) -> void:
	if _emitting_run_started:
		return
	_start_run_internal(maxi(1, int(page_number)), false)

func _on_events_run_ended(reason: Variant = "external") -> void:
	_end_run_internal(str(reason), false)

func _on_events_game_over() -> void:
	if run_active and room_state != State.RUN_OVER:
		end_run("game_over")

func _on_events_player_died() -> void:
	if run_active and room_state != State.RUN_OVER:
		end_run("player_died")

func _on_events_page_rule_changed(effect_id: Variant = "", _upgrade: Variant = null) -> void:
	if str(effect_id) != "rule_thicken":
		return
	# 页面规则·加厚：本页敌人生命 +15%，本页后续普通房数量 -2（翻页重置规则时一并清零）。
	page_rules["hp_multiplier"] = float(page_rules.get("hp_multiplier", 1.0)) * 1.15
	page_rules["enemy_count_bonus"] = int(page_rules.get("enemy_count_bonus", 0)) - 2
	_apply_page_rules_to_runtime(true)

func _emit_events(signal_name: StringName, args: Array, arg_names: Array) -> void:
	if not is_inside_tree():
		return
	var events_node: Node = get_node_or_null(EVENTS_PATH)
	if events_node == null:
		return
	_register_signal(events_node, signal_name, arg_names)
	var declared_count: int = _get_declared_arg_count(events_node, signal_name)
	var used_args: Array = args.slice(0, mini(args.size(), declared_count))
	events_node.callv("emit_signal", [signal_name] + used_args)

func _get_declared_arg_count(events_node: Node, signal_name: StringName) -> int:
	for info: Dictionary in events_node.get_signal_list():
		if StringName(str(info.get("name", ""))) == signal_name:
			return (info.get("args", []) as Array).size()
	return _default_arg_count(signal_name)

func _default_arg_count(signal_name: StringName) -> int:
	if signal_name in [&"room_cleared", &"game_over", &"player_died"]:
		return 0
	return 1

func _sync_run_state_page(page_num: int) -> void:
	var run_state: Node = _get_run_state()
	if run_state != null and _has_property(run_state, "current_page"):
		run_state.set("current_page", page_num)

func _sync_run_state_mode() -> void:
	var run_state: Node = _get_run_state()
	if run_state == null:
		return
	if _has_property(run_state, "game_mode"):
		run_state.set("game_mode", game_mode)
	if _has_property(run_state, "campaign_level_id"):
		run_state.set("campaign_level_id", campaign_level_id if game_mode == MODE_CAMPAIGN else "")

func _set_run_state_room_cleared(value: bool) -> void:
	var run_state: Node = _get_run_state()
	if run_state != null and _has_property(run_state, "room_cleared"):
		run_state.set("room_cleared", value)

func _get_run_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(RUN_STATE_PATH)

func _has_property(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for info: Dictionary in obj.get_property_list():
		if str(info.get("name", "")) == prop_name:
			return true
	return false
