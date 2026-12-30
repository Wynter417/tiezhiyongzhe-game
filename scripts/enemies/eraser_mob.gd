extends "res://scripts/enemies/enemy_base.gd"
## 橡皮擦怪：优先擦玩家最厚槽的顶层，960 HP，擦除 CD 3s。
## 状态机 SEEK -> WINDUP -> ERASE -> RECOVER。

enum State {
	SEEK,
	WINDUP,
	ERASE,
	RECOVER,
}

const MAX_HP_VALUE: float = 960.0
const BASE_MOVE_SPEED: float = 82.0
const ERASE_COOLDOWN: float = 3.0
const ERASE_RANGE: float = 76.0
const WINDUP_TIME: float = 0.3
const RECOVER_TIME: float = 0.35

@export var erase_cooldown: float = ERASE_COOLDOWN

var ai_state: State = State.SEEK
var last_peeled_sticker: StickerDef = null

var _erase_cd_remaining: float = 0.0
var _state_time_left: float = 0.0

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.0
	glue_value = 2
	body_radius = 28.0
	visual_color = Color("#ef767a")
	super._ready()
	_change_state(State.SEEK)

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return

	_erase_cd_remaining = maxf(0.0, _erase_cd_remaining - delta)
	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if not is_rooted() and not is_stunned():
		match ai_state:
			State.SEEK:
				ai_velocity = _velocity_toward_player(player_node)
				if _erase_cd_remaining <= 0.0 and _distance_to(player_node) <= ERASE_RANGE:
					_change_state(State.WINDUP)

			State.WINDUP:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if _state_time_left <= 0.0:
					_change_state(State.ERASE)

			State.ERASE:
				var erased_ok: bool = _perform_erase()
				if not erased_ok and _distance_to(player_node) <= ERASE_RANGE and player_node != null and player_node.has_method("take_damage"):
					player_node.call("take_damage", contact_damage)
					_emit_notice_to_player("橡皮擦撞到了你！贴纸层数为 0 时也会被撞伤")
				_erase_cd_remaining = erase_cooldown
				_change_state(State.RECOVER)

			State.RECOVER:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if _state_time_left <= 0.0:
					_change_state(State.SEEK)

	velocity = ai_velocity + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

func get_thickest_slot() -> String:
	var player_node: Node = _get_player_node()
	return _resolve_thickest_slot(player_node)

func _perform_erase() -> bool:
	last_peeled_sticker = null
	var player_node: Node = _get_player_node()
	if player_node == null:
		return false
	var stack_node: Node = _get_player_stack_node(player_node)
	if stack_node == null or not stack_node.has_method("peel"):
		return false

	var target_slot: String = _resolve_thickest_slot(player_node)
	if target_slot.is_empty():
		return false
	if _get_slot_count(stack_node, target_slot) <= 0:
		return false

	last_peeled_sticker = stack_node.call("peel", target_slot) as StickerDef
	return last_peeled_sticker != null

func _change_state(new_state: State) -> void:
	ai_state = new_state
	match new_state:
		State.SEEK:
			_state_time_left = 0.0
		State.WINDUP:
			_state_time_left = WINDUP_TIME
		State.ERASE:
			_state_time_left = 0.0
		State.RECOVER:
			_state_time_left = RECOVER_TIME

func _resolve_thickest_slot(player_node: Node) -> String:
	if player_node == null:
		return ""
	var stack_node: Node = _get_player_stack_node(player_node)
	if stack_node == null:
		return ""
	var hand_count: int = _get_slot_count(stack_node, "hand")
	var back_count: int = _get_slot_count(stack_node, "back")
	if hand_count <= 0 and back_count <= 0:
		return ""
	return "hand" if hand_count >= back_count else "back"

func _get_player_stack_node(player_node: Node) -> Node:
	if player_node == null:
		return null
	# 优先使用 player.stack，兼容 player.player_stack 或名为 PlayerStack 的子节点。
	var candidate: Variant = player_node.get("stack")
	if candidate is Node and is_instance_valid(candidate):
		return candidate as Node
	candidate = player_node.get("player_stack")
	if candidate is Node and is_instance_valid(candidate):
		return candidate as Node
	return player_node.get_node_or_null("PlayerStack")

func _get_slot_count(stack_node: Node, slot_name: String) -> int:
	if stack_node == null:
		return 0
	var raw: Variant = stack_node.get("stacks")
	if raw is Dictionary:
		var stacks_dict: Dictionary = raw as Dictionary
		if stacks_dict.has(slot_name) and stacks_dict[slot_name] is Array:
			return (stacks_dict[slot_name] as Array).size()
	return 0

func _velocity_toward_player(player_node: Node2D) -> Vector2:
	if player_node == null:
		return Vector2.ZERO
	var to_player: Vector2 = player_node.global_position - global_position
	if to_player.length() <= 2.0:
		return Vector2.ZERO
	return to_player.normalized() * speed * _slow_mult

func _distance_to(player_node: Node2D) -> float:
	if player_node == null:
		return INF
	return player_node.global_position.distance_to(global_position)

func _get_player_node() -> Node2D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Node2D

func _emit_notice_to_player(_text: String) -> void:
	# 撞击本身已有伤害与受击表现，不额外刷屏提示。
	pass
