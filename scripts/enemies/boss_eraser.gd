extends "res://scripts/enemies/enemy_base.gd"
## 橡皮擦 Boss：4800 HP，三阶段（P1=1 每 4s 擦玩家顶层；P2=2 地面陷阱；P3=3 旋转擦除范围持续伤害）；
## 全程每隔数秒蓄力发起「滚动橡皮擦冲撞」：地面出现红色冲刺预警带，冲撞命中玩家造成 1.5 心伤害，撞墙会短暂眩晕。
## 阶段切换发送 Events.boss_phase_changed(new_phase, old_phase)。

enum Phase {
	P1 = 1,
	P2 = 2,
	P3 = 3,
}

enum State {
	PURSUE,
	WINDUP,
	ERASE,
	PLANT_TRAP,
	SPIN,
	ROLL_WINDUP,
	ROLL_CHARGE,
	ROLL_RECOVER,
	TRANSITION,
}

const MAX_HP_VALUE: float = 4800.0
const BASE_MOVE_SPEED: float = 72.0

const P1_ERASE_INTERVAL: float = 4.0
const P1_WINDUP_TIME: float = 0.3
const ERASE_DURATION: float = 0.15

const P2_TRAP_INTERVAL: float = 2.5
const P2_WINDUP_TIME: float = 0.35
const TRAP_LIFETIME: float = 6.0
const TRAP_RADIUS: float = 44.0
const TRAP_TICK_INTERVAL: float = 0.5
const TRAP_TICK_DAMAGE: float = 0.5

const SPIN_DAMAGE_RADIUS: float = 140.0
const SPIN_TICK_INTERVAL: float = 0.5
const SPIN_TICK_DAMAGE: float = 0.5
const SPIN_ROTATION_SPEED: float = 7.0
const SPIN_MOVE_SPEED: float = 58.0

const PHASE_TRANSITION_TIME: float = 0.5

const ROLL_COOLDOWN_P1: float = 7.0
const ROLL_COOLDOWN_P2: float = 6.0
const ROLL_COOLDOWN_P3: float = 5.0
const ROLL_WINDUP_TIME: float = 0.55
const ROLL_AIM_LOCK_BEFORE: float = 0.16
const ROLL_CHARGE_SPEED: float = 520.0
const ROLL_MAX_DURATION: float = 0.55
const ROLL_DAMAGE: float = 1.5
const ROLL_RECOVER_TIME: float = 0.75
const ROLL_WALL_STUN_TIME: float = 1.05
const ROLL_WARN_LENGTH: float = 280.0
const ROLL_HIT_EXTRA_RADIUS: float = 24.0

const ENEMY_ATTACK_COLLISION_LAYER: int = 8
const PLAYER_COLLISION_MASK: int = 1

var phase: Phase = Phase.P1
var boss_state: State = State.PURSUE
var p1_erase_count: int = 0
var ground_traps: Array[Dictionary] = []

var _state_time_left: float = 0.0
var _p1_timer: float = P1_ERASE_INTERVAL
var _p2_timer: float = P2_TRAP_INTERVAL
var _trap_tick_timer: float = TRAP_TICK_INTERVAL
var _spin_dot_timer: float = SPIN_TICK_INTERVAL
var _spin_angle: float = 0.0
var _roll_timer: float = 5.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _roll_hit_done: bool = false
var _roll_warning: Node2D = null
var roll_charge_count: int = 0

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.5
	glue_value = 20
	body_radius = 45.0
	hp_bar_half_width = 44.0
	visual_color = Color("#d62828")
	super._ready()
	phase = Phase.P1
	_p1_timer = P1_ERASE_INTERVAL
	_p2_timer = P2_TRAP_INTERVAL
	_roll_timer = ROLL_COOLDOWN_P1 * 0.75
	_change_boss_state(State.PURSUE)

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return
	_update_ground_traps(delta)

	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if boss_state == State.TRANSITION:
		_state_time_left = maxf(0.0, _state_time_left - delta)
		if _state_time_left <= 0.0:
			_roll_timer = _roll_cooldown_for_phase()
			_enter_phase_loop_state()
	elif boss_state == State.ROLL_WINDUP or boss_state == State.ROLL_CHARGE or boss_state == State.ROLL_RECOVER:
		ai_velocity = _update_roll(delta, player_node)
	elif not is_rooted() and not is_stunned():
		_roll_timer = maxf(0.0, _roll_timer - delta)
		if _roll_timer <= 0.0 and player_node != null:
			_start_roll(player_node)
		else:
			match phase:
				Phase.P1:
					_p1_timer = maxf(0.0, _p1_timer - delta)
					match boss_state:
						State.WINDUP:
							_state_time_left = maxf(0.0, _state_time_left - delta)
							if _state_time_left <= 0.0:
								_perform_p1_erase()
								_p1_timer = P1_ERASE_INTERVAL
								_state_time_left = ERASE_DURATION
								_change_boss_state(State.ERASE)
						State.ERASE:
							_state_time_left = maxf(0.0, _state_time_left - delta)
							if _state_time_left <= 0.0:
								_change_boss_state(State.PURSUE)
						_:
							ai_velocity = _velocity_toward(player_node, speed)
							if _p1_timer <= P1_WINDUP_TIME:
								_state_time_left = P1_WINDUP_TIME
								_change_boss_state(State.WINDUP)

				Phase.P2:
					_p2_timer = maxf(0.0, _p2_timer - delta)
					if boss_state == State.PLANT_TRAP:
						_state_time_left = maxf(0.0, _state_time_left - delta)
						if _state_time_left <= 0.0:
							_spawn_ground_trap(_trap_target_position(player_node))
							_p2_timer = P2_TRAP_INTERVAL
							_change_boss_state(State.PURSUE)
					else:
						ai_velocity = _velocity_toward(player_node, speed)
						if _p2_timer <= 0.0:
							_change_boss_state(State.PLANT_TRAP)
							_state_time_left = P2_WINDUP_TIME

				Phase.P3:
					_change_spin_loop_if_needed()
					if boss_state == State.SPIN:
						_spin_angle += SPIN_ROTATION_SPEED * delta
						_update_spin_visual()
						ai_velocity = _velocity_toward(player_node, SPIN_MOVE_SPEED * maxf(0.5, speed / BASE_MOVE_SPEED))
						_spin_dot_timer -= delta
						if _spin_dot_timer <= 0.0:
							_spin_dot_timer = SPIN_TICK_INTERVAL
							_apply_spin_damage(player_node)

	velocity = ai_velocity + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, from_dot: bool = false) -> void:
	super.take_damage(amount, knockback, from_dot)
	if not is_dead():
		_update_phase_by_hp()

func set_phase(new_phase: Phase) -> void:
	if is_dead() or new_phase == phase:
		return
	var old_phase: Phase = phase
	phase = new_phase
	_ensure_spin_zone()
	_p1_timer = P1_ERASE_INTERVAL
	_p2_timer = P2_TRAP_INTERVAL
	_spin_dot_timer = SPIN_TICK_INTERVAL
	_cancel_roll_state()
	_state_time_left = PHASE_TRANSITION_TIME
	_change_boss_state(State.TRANSITION)
	_emit_phase_changed(old_phase, new_phase)

func get_phase_number() -> int:
	return int(phase)

func get_boss_display_name() -> String:
	return "橡皮擦大王"

func get_phase_display_name() -> String:
	return {1: "P1 擦顶", 2: "P2 地面陷阱", 3: "P3 旋转擦除"}.get(int(phase), "P1")

func get_phase_banner_text(new_phase: int) -> String:
	return {2: "Boss 第二阶段：地面擦除陷阱出现！", 3: "Boss 第三阶段：旋转擦除！远离红圈范围！"}.get(new_phase, "")

func get_active_trap_count() -> int:
	return ground_traps.size()

func _update_phase_by_hp() -> void:
	if hp <= max_hp / 3.0:
		set_phase(Phase.P3)
	elif hp <= max_hp * 2.0 / 3.0:
		set_phase(Phase.P2)
	else:
		set_phase(Phase.P1)

func _enter_phase_loop_state() -> void:
	match phase:
		Phase.P1:
			_change_boss_state(State.PURSUE)
		Phase.P2:
			_change_boss_state(State.PURSUE)
		Phase.P3:
			_change_boss_state(State.SPIN)

func _change_spin_loop_if_needed() -> void:
	if boss_state != State.SPIN:
		_change_boss_state(State.SPIN)

func _perform_p1_erase() -> bool:
	p1_erase_count += 1
	var player_node: Node = _get_player_node()
	if player_node == null:
		return false
	var stack_node: Node = _get_player_stack_node(player_node)
	if stack_node == null or not stack_node.has_method("peel"):
		return false
	var target_slot: String = _resolve_p1_target_slot(player_node)
	if target_slot.is_empty() or _get_slot_count(stack_node, target_slot) <= 0:
		return false
	var peeled: StickerDef = stack_node.call("peel", target_slot) as StickerDef
	return peeled != null

func _resolve_p1_target_slot(player_node: Node) -> String:
	# P1 每 4s 擦玩家顶层：优先主手 hand 顶层，hand 为空时擦 back 顶层。
	var stack_node: Node = _get_player_stack_node(player_node)
	if _get_slot_count(stack_node, "hand") > 0:
		return "hand"
	if _get_slot_count(stack_node, "back") > 0:
		return "back"
	return ""

func _spawn_ground_trap(world_position: Vector2) -> void:
	var trap_area: Area2D = Area2D.new()
	trap_area.name = "EraserGroundTrap"
	trap_area.collision_layer = ENEMY_ATTACK_COLLISION_LAYER
	trap_area.collision_mask = PLAYER_COLLISION_MASK
	trap_area.monitoring = true
	trap_area.monitorable = false

	var collision_shape: CollisionShape2D = CollisionShape2D.new()
	collision_shape.name = "CollisionShape2D"
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = TRAP_RADIUS
	collision_shape.shape = circle
	trap_area.add_child(collision_shape)

	# 白色外圈 + 珊瑚粉半透明内圈：在米白纸面上清晰标示危险区域。
	var border_visual: Polygon2D = Polygon2D.new()
	border_visual.name = "Border"
	border_visual.color = Color(1.0, 0.99, 0.96, 0.95)
	border_visual.polygon = _make_ring_polygon(TRAP_RADIUS + 4.0, 20)
	trap_area.add_child(border_visual)

	var visual: Polygon2D = Polygon2D.new()
	visual.name = "Visual"
	visual.color = Color(0.96, 0.32, 0.36, 0.52)
	visual.polygon = _make_ring_polygon(TRAP_RADIUS, 20)
	trap_area.add_child(visual)

	var inner_ring := Line2D.new()
	inner_ring.name = "DangerRing"
	inner_ring.width = 3.0
	inner_ring.default_color = Color(0.82, 0.14, 0.22, 0.9)
	inner_ring.closed = true
	inner_ring.points = _make_ring_polygon(TRAP_RADIUS - 5.0, 20)
	trap_area.add_child(inner_ring)

	# 陷阱属于场地危害而非敌人：放进 projectile_container（清房时统一清理），绝不放进 Enemies 容器。
	var container: Node = get_tree().get_first_node_in_group("projectile_container") if is_inside_tree() else null
	if container == null:
		container = get_parent().get_parent() if get_parent() != null else null
	if container == null:
		container = get_tree().root if is_inside_tree() else null
	if container == null:
		trap_area.free()
		return
	container.add_child(trap_area)
	trap_area.global_position = world_position

	var trap_data: Dictionary = {
		"area": trap_area,
		"time_left": TRAP_LIFETIME,
		"tick_left": TRAP_TICK_INTERVAL,
	}
	ground_traps.append(trap_data)

func _update_ground_traps(delta: float) -> void:
	for i: int in range(ground_traps.size() - 1, -1, -1):
		var data: Dictionary = ground_traps[i]
		var area: Area2D = data.get("area") as Area2D
		if area == null or not is_instance_valid(area):
			ground_traps.remove_at(i)
			continue
		data["time_left"] = float(data.get("time_left", 0.0)) - delta
		if float(data["time_left"]) <= 0.0:
			area.queue_free()
			ground_traps.remove_at(i)
			continue

		data["tick_left"] = float(data.get("tick_left", TRAP_TICK_INTERVAL)) - delta
		if float(data["tick_left"]) <= 0.0:
			data["tick_left"] = TRAP_TICK_INTERVAL
			var player_node: Node2D = _get_player_node()
			if player_node != null and player_node.global_position.distance_to(area.global_position) <= TRAP_RADIUS:
				if player_node.has_method("take_damage"):
					player_node.call("take_damage", TRAP_TICK_DAMAGE)

func _apply_spin_damage(player_node: Node2D) -> void:
	if player_node == null:
		return
	if player_node.global_position.distance_to(global_position) <= SPIN_DAMAGE_RADIUS:
		if player_node.has_method("take_damage"):
			player_node.call("take_damage", SPIN_TICK_DAMAGE)

func _die() -> void:
	_clear_traps()
	super._die()

func _clear_traps() -> void:
	for data: Dictionary in ground_traps:
		var area: Area2D = data.get("area") as Area2D
		if area != null and is_instance_valid(area):
			area.queue_free()
	ground_traps.clear()

func _exit_tree() -> void:
	_clear_traps()

func _trap_target_position(player_node: Node2D) -> Vector2:
	if player_node != null:
		return player_node.global_position
	return global_position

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

func _change_boss_state(new_state: State) -> void:
	boss_state = new_state

var _spin_zone: Node2D = null

func _ensure_spin_zone() -> void:
	if _spin_zone != null and is_instance_valid(_spin_zone):
		return
	_spin_zone = get_node_or_null("SpinDangerZone") as Node2D
	if _spin_zone == null:
		_spin_zone = Node2D.new()
		_spin_zone.name = "SpinDangerZone"
		add_child(_spin_zone)
		move_child(_spin_zone, 0) # 画在 Boss 精灵之下、纸面背景之上

		var fill_poly: Polygon2D = Polygon2D.new()
		fill_poly.name = "Fill"
		fill_poly.color = Color(0.96, 0.26, 0.3, 0.16)
		fill_poly.polygon = _make_ring_polygon(SPIN_DAMAGE_RADIUS, 48)
		_spin_zone.add_child(fill_poly)

		var ring: Line2D = Line2D.new()
		ring.name = "Ring"
		ring.width = 4.0
		ring.default_color = Color(0.88, 0.2, 0.26, 0.85)
		ring.closed = true
		ring.points = _make_ring_polygon(SPIN_DAMAGE_RADIUS, 48)
		_spin_zone.add_child(ring)
	_spin_zone.visible = phase == Phase.P3 and not is_dead()

func _update_spin_visual() -> void:
	_ensure_spin_zone()
	_spin_zone.visible = phase == Phase.P3 and not is_dead()
	var visual: Node2D = get_node_or_null("Sprite") as Node2D
	if visual == null:
		visual = get_node_or_null("Visual") as Node2D
	if visual != null:
		visual.rotation = _spin_angle if phase == Phase.P3 else 0.0

func _make_ring_polygon(radius: float, sides: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides)
		points.append(Vector2.from_angle(angle) * radius)
	return points

func _velocity_toward(player_node: Node2D, move_speed: float) -> Vector2:
	if player_node == null:
		return Vector2.ZERO
	var to_player: Vector2 = player_node.global_position - global_position
	if to_player.length() <= 3.0:
		return Vector2.ZERO
	return to_player.normalized() * move_speed

func _get_player_node() -> Node2D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Node2D

func _roll_cooldown_for_phase() -> float:
	match phase:
		Phase.P1:
			return ROLL_COOLDOWN_P1
		Phase.P2:
			return ROLL_COOLDOWN_P2
		_:
			return ROLL_COOLDOWN_P3

func _start_roll(player_node: Node2D) -> void:
	roll_charge_count += 1
	_roll_hit_done = false
	var to_player: Vector2 = player_node.global_position - global_position
	_roll_dir = to_player.normalized() if to_player.length() > 1.0 else Vector2.RIGHT
	_state_time_left = ROLL_WINDUP_TIME
	_change_boss_state(State.ROLL_WINDUP)
	_show_roll_warning(true)

func _update_roll(delta: float, player_node: Node2D) -> Vector2:
	if (boss_state == State.ROLL_WINDUP or boss_state == State.ROLL_CHARGE) and (is_rooted() or is_stunned()):
		_end_roll(false)
		return Vector2.ZERO
	match boss_state:
		State.ROLL_WINDUP:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if player_node != null and _state_time_left > ROLL_AIM_LOCK_BEFORE:
				var to_player: Vector2 = player_node.global_position - global_position
				if to_player.length() > 1.0:
					_roll_dir = to_player.normalized()
			_update_roll_warning()
			if _state_time_left <= 0.0:
				_state_time_left = ROLL_MAX_DURATION
				_change_boss_state(State.ROLL_CHARGE)
				_show_roll_warning(false)
			return Vector2.ZERO
		State.ROLL_CHARGE:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			_spin_roll_sprite(delta)
			if not _roll_hit_done and player_node != null:
				if player_node.global_position.distance_to(global_position) <= body_radius + ROLL_HIT_EXTRA_RADIUS:
					_roll_hit_done = true
					if player_node.has_method("take_damage"):
						player_node.call("take_damage", ROLL_DAMAGE)
			if is_on_wall() or _state_time_left <= 0.0:
				_end_roll(is_on_wall())
				return Vector2.ZERO
			return _roll_dir * ROLL_CHARGE_SPEED
		State.ROLL_RECOVER:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if _state_time_left <= 0.0:
				_reset_sprite_rotation()
				_roll_timer = _roll_cooldown_for_phase()
				_enter_phase_loop_state()
			return Vector2.ZERO
	return Vector2.ZERO

func _end_roll(hit_wall: bool) -> void:
	_show_roll_warning(false)
	_reset_sprite_rotation()
	_state_time_left = ROLL_WALL_STUN_TIME if hit_wall else ROLL_RECOVER_TIME
	_change_boss_state(State.ROLL_RECOVER)

func _cancel_roll_state() -> void:
	_show_roll_warning(false)
	if boss_state == State.ROLL_WINDUP or boss_state == State.ROLL_CHARGE or boss_state == State.ROLL_RECOVER:
		_reset_sprite_rotation()

func _spin_roll_sprite(delta: float) -> void:
	var sprite: Node2D = get_node_or_null("Sprite") as Node2D
	if sprite != null:
		sprite.rotation += 13.0 * delta

func _reset_sprite_rotation() -> void:
	var sprite: Node2D = get_node_or_null("Sprite") as Node2D
	if sprite != null:
		sprite.rotation = 0.0

func _ensure_roll_warning() -> void:
	if _roll_warning != null and is_instance_valid(_roll_warning):
		return
	_roll_warning = Node2D.new()
	_roll_warning.name = "RollWarning"
	add_child(_roll_warning)
	move_child(_roll_warning, 0)
	var start_x: float = body_radius + 10.0
	var line := Line2D.new()
	line.name = "Lane"
	line.width = 16.0
	line.default_color = Color(0.96, 0.32, 0.34, 0.34)
	line.points = PackedVector2Array([Vector2(start_x, 0.0), Vector2(ROLL_WARN_LENGTH, 0.0)])
	_roll_warning.add_child(line)
	var arrow := Polygon2D.new()
	arrow.name = "Arrow"
	arrow.color = Color(0.96, 0.32, 0.34, 0.55)
	arrow.polygon = PackedVector2Array([Vector2(ROLL_WARN_LENGTH + 30.0, 0.0), Vector2(ROLL_WARN_LENGTH - 8.0, -22.0), Vector2(ROLL_WARN_LENGTH - 8.0, 22.0)])
	_roll_warning.add_child(arrow)
	_roll_warning.visible = false

func _show_roll_warning(show_it: bool) -> void:
	if not show_it:
		if _roll_warning != null and is_instance_valid(_roll_warning):
			_roll_warning.visible = false
		return
	_ensure_roll_warning()
	_roll_warning.visible = true
	_update_roll_warning()

func _update_roll_warning() -> void:
	if _roll_warning == null or not is_instance_valid(_roll_warning):
		return
	_roll_warning.rotation = _roll_dir.angle()

func _emit_phase_changed(old_phase: Phase, new_phase: Phase) -> void:
	if not is_inside_tree():
		return
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	if not events_node.has_signal("boss_phase_changed"):
		events_node.add_user_signal("boss_phase_changed", ["new_phase", "old_phase"])
	events_node.emit_signal("boss_phase_changed", int(new_phase), int(old_phase))
