extends Node
## 玩家贴纸堆叠组件：管理 hand / back 两个槽位（后进先出，顶层在数组末尾）。
## 支持页面规则“层数上限 +1”（读取下发到本节点的 max_layers_limit meta）与相关升级效果。

const MAX_LAYERS: int = 4
const MAX_SLOT_LAYERS: int = 2
const VALID_SLOTS: Array[String] = ["hand", "back"]

const DAMAGE_MULT_PER_LAYER: float = 0.08
const MOVE_SPEED_LOSS_PER_LAYER: float = 0.04
const HITBOX_SCALE_PER_LAYER: float = 0.12
const DEFAULT_BASE_MOVE_SPEED: float = 270.0

const EVENTS_NODE_PATH: NodePath = ^"/root/Events"
const RUN_STATE_NODE_PATH: NodePath = ^"/root/RunState"

const SIGNAL_STICKER_ATTACHED: StringName = &"sticker_attached"
const SIGNAL_STICKER_PEELED: StringName = &"sticker_peeled"
const SIGNAL_LAYERS_CHANGED: StringName = &"layers_changed"
const SIGNAL_LAYER_FULL: StringName = &"layer_full"

@export var player: Node

var stacks := {"hand": [], "back": []}
var _base_move_speed: float = 0.0

func _ready() -> void:
	_ensure_event_signals()
	if player == null:
		player = get_parent()

func get_max_layers_limit() -> int:
	if has_meta("max_layers_limit"):
		return maxi(MAX_LAYERS, int(get_meta("max_layers_limit")))
	return MAX_LAYERS

func get_max_slot_layers() -> int:
	var total_limit: int = get_max_layers_limit()
	return maxi(MAX_SLOT_LAYERS, int(ceil(float(total_limit) / 2.0)))

func get_glue_cost(sticker: StickerDef) -> int:
	if sticker == null:
		return 0
	var discount: int = 1 if _upgrade_count("double_sided_tape") > 0 else 0
	return maxi(0, sticker.glue_cost - discount)

## 贴到指定槽位的顶层；检查槽位、层数、贴纸槽位匹配与胶水，成功后扣胶水并重算属性。
func attach(sticker: StickerDef, slot: String) -> bool:
	if sticker == null:
		return false
	if not VALID_SLOTS.has(slot):
		return false
	if sticker.slot != slot:
		return false

	var max_slot_layers: int = get_max_slot_layers()
	var max_layers: int = get_max_layers_limit()
	var slot_stack: Array = stacks[slot] as Array
	if slot_stack.size() >= max_slot_layers:
		return false
	if get_total_layers() >= max_layers:
		return false
	if sticker.glue_cost < 0:
		return false

	var cost: int = get_glue_cost(sticker)
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state == null:
		return false
	var current_glue: int = int(run_state.get("glue"))
	if current_glue < cost:
		return false

	if cost > 0:
		if run_state.has_method("spend_glue"):
			if not bool(run_state.call("spend_glue", cost)):
				return false
		else:
			run_state.set("glue", current_glue - cost)
	slot_stack.append(sticker)
	stacks[slot] = slot_stack

	recompute_stats()
	_emit_sticker_event(SIGNAL_STICKER_ATTACHED, sticker, slot)
	var total_layers: int = get_total_layers()
	_emit_count_event(SIGNAL_LAYERS_CHANGED, total_layers)
	if total_layers >= max_layers:
		_emit_count_event(SIGNAL_LAYER_FULL, total_layers)
	return true

## 撕下指定槽位的顶层贴纸并返回；空槽或非法槽位返回 null。
func peel(slot: String) -> StickerDef:
	if not VALID_SLOTS.has(slot):
		return null
	var slot_stack: Array = stacks[slot] as Array
	if slot_stack.is_empty():
		return null

	var peeled: StickerDef = slot_stack.pop_back() as StickerDef
	stacks[slot] = slot_stack

	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state != null and _upgrade_count("glue_recycle") > 0:
		if run_state.has_method("add_glue"):
			run_state.call("add_glue", 1)
		else:
			run_state.set("glue", int(run_state.get("glue")) + 1)

	recompute_stats()
	_emit_sticker_event(SIGNAL_STICKER_PEELED, peeled, slot)
	_emit_count_event(SIGNAL_LAYERS_CHANGED, get_total_layers())
	return peeled

func get_total_layers() -> int:
	var hand_stack: Array = stacks["hand"] as Array
	var back_stack: Array = stacks["back"] as Array
	return hand_stack.size() + back_stack.size()

func get_top(slot: String) -> StickerDef:
	if not VALID_SLOTS.has(slot):
		return null
	var slot_stack: Array = stacks[slot] as Array
	if slot_stack.is_empty():
		return null
	return slot_stack.back() as StickerDef

## 获取该槽底层贴纸提供的被动标识（bottom_passive）列表，不含顶层层。
func get_passives(slot: String) -> Array[String]:
	var passives: Array[String] = []
	if not VALID_SLOTS.has(slot):
		return passives
	var slot_stack: Array = stacks[slot] as Array
	var bottom_count: int = maxi(0, slot_stack.size() - 1)
	for i: int in range(bottom_count):
		var sticker_def: StickerDef = slot_stack[i] as StickerDef
		if sticker_def != null and not sticker_def.bottom_passive.is_empty():
			passives.append(sticker_def.bottom_passive)
	return passives

## 按总层数更新玩家属性：damage_mult +8%/层、move_speed -4%/层（静电贴减半）、hitbox_scale +12%/层。
func recompute_stats() -> void:
	var target_player: Node = player
	if target_player == null:
		target_player = get_parent()
	if target_player == null:
		return

	if _base_move_speed <= 0.0:
		_base_move_speed = _resolve_base_move_speed(target_player)

	var total_layers: int = get_total_layers()
	var speed_loss_per_layer: float = MOVE_SPEED_LOSS_PER_LAYER * (0.5 if _upgrade_count("static_cling") > 0 else 1.0)
	var new_damage_mult: float = 1.0 + DAMAGE_MULT_PER_LAYER * float(total_layers)
	var new_move_speed: float = _base_move_speed * (1.0 - speed_loss_per_layer * float(total_layers))
	var new_hitbox_scale: float = 1.0 + HITBOX_SCALE_PER_LAYER * float(total_layers)

	_set_float_if_present(target_player, "damage_mult", new_damage_mult)
	_set_float_if_present(target_player, "move_speed", new_move_speed)
	_set_float_if_present(target_player, "hitbox_scale", new_hitbox_scale)

func _upgrade_count(effect_id: String) -> int:
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state != null and run_state.has_meta("upgrade_effects"):
		var counters: Variant = run_state.get_meta("upgrade_effects")
		if counters is Dictionary:
			return int((counters as Dictionary).get(effect_id, 0))
	return 0

func _resolve_base_move_speed(target_player: Node) -> float:
	var candidate_names: Array[String] = ["base_move_speed", "base_speed", "move_speed"]
	for property_name: String in candidate_names:
		if _has_property(target_player, property_name):
			var raw_value: Variant = target_player.get(property_name)
			if raw_value is int or raw_value is float:
				var speed_value: float = float(raw_value)
				if speed_value > 0.0:
					return speed_value
	return DEFAULT_BASE_MOVE_SPEED

func _set_float_if_present(target: Object, property_name: String, value: float) -> void:
	if _has_property(target, property_name):
		target.set(property_name, value)

func _has_property(target: Object, property_name: String) -> bool:
	if target == null:
		return false
	for property_info: Dictionary in target.get_property_list():
		if str(property_info.get("name", "")) == property_name:
			return true
	return false

func _ensure_event_signals() -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node == null:
		return
	_register_signal_if_missing(events_node, SIGNAL_STICKER_ATTACHED, ["sticker", "slot"])
	_register_signal_if_missing(events_node, SIGNAL_STICKER_PEELED, ["sticker", "slot"])
	_register_signal_if_missing(events_node, SIGNAL_LAYERS_CHANGED, ["total_layers"])
	_register_signal_if_missing(events_node, SIGNAL_LAYER_FULL, ["total_layers"])

func _register_signal_if_missing(events_node: Node, signal_name: StringName, arguments: Array) -> void:
	if not events_node.has_signal(signal_name):
		events_node.add_user_signal(String(signal_name), arguments)

func _emit_sticker_event(signal_name: StringName, sticker: StickerDef, slot: String) -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node == null:
		return
	_register_signal_if_missing(events_node, signal_name, ["sticker", "slot"])
	events_node.emit_signal(signal_name, sticker, slot)

func _emit_count_event(signal_name: StringName, total_layers: int) -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node == null:
		return
	_register_signal_if_missing(events_node, signal_name, ["total_layers"])
	events_node.emit_signal(signal_name, total_layers)
