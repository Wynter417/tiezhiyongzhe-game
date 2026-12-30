extends "res://scripts/enemies/boss_base.gd"
## 订书机重锤（Boss id: stapler）：5600 HP，三阶段重装冲压 + 天降钉雨 + 装甲减伤。
## P1：直线冲压（长条红色预警带 → 高速前冲，命中 1.5 心，撞墙硬直）+ 三连天降钉雨（红圈落点）。
## P2：装甲合拢（常态受伤 ×0.6，冲压后的硬直窗口打开装甲受伤 ×1.25），钉雨变为 4 连。
## P3：连续冲压（冲压后接第二次冲压）+ 5 连大范围钉阵。
## 阶段切换发送 Events.boss_phase_changed(new_phase, old_phase)。

enum State {
	PURSUE,
	SLAM_WINDUP,
	SLAM_CHARGE,
	SLAM_RECOVER,
	STUN,
	TRANSITION,
}

const MAX_HP_VALUE: float = 5600.0
const BASE_MOVE_SPEED: float = 62.0
const PHASE_TRANSITION_TIME: float = 0.5

const SLAM_COOLDOWN_P1: float = 6.0
const SLAM_COOLDOWN_P2: float = 5.2
const SLAM_COOLDOWN_P3: float = 4.4
const SLAM_WINDUP_TIME: float = 0.62
const SLAM_AIM_LOCK_BEFORE: float = 0.16
const SLAM_CHARGE_SPEED: float = 640.0
const SLAM_MAX_DURATION: float = 0.5
const SLAM_DAMAGE: float = 1.5
const SLAM_RECOVER_TIME: float = 0.7
const SLAM_WALL_STUN_TIME: float = 1.05
const SLAM_HIT_EXTRA_RADIUS: float = 26.0
const SLAM_LANE_LENGTH: float = 420.0
const SLAM_LANE_HALF_WIDTH: float = 38.0

const NAIL_INTERVAL_P1: float = 3.4
const NAIL_INTERVAL_P2: float = 2.8
const NAIL_INTERVAL_P3: float = 2.2
const NAIL_WARN_TIME: float = 0.62
const NAIL_DAMAGE: float = 0.8
const NAIL_LINGER_TIME: float = 0.22
const NAIL_RADIUS_P1: float = 44.0
const NAIL_RADIUS_P3: float = 54.0
const NAIL_COUNT_P1: int = 3
const NAIL_COUNT_P2: int = 4
const NAIL_COUNT_P3: int = 5

const ARMOR_CLOSED_MULT: float = 0.6
const ARMOR_OPEN_MULT: float = 1.25

var boss_state: State = State.PURSUE
var armor_closed: bool = false
var nail_records: Array[Dictionary] = []
var slam_charge_count: int = 0
var nail_rain_count: int = 0
var wall_stun_count: int = 0

var _state_time_left: float = 0.0
var _slam_timer: float = 2.4
var _nail_timer: float = 1.2
var _slam_dir: Vector2 = Vector2.RIGHT
var _slam_hit_done: bool = false
var _slam_chain_left: int = 0
var _slam_warning: Node2D = null

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.5
	glue_value = 30
	body_radius = 50.0
	hp_bar_half_width = 48.0
	visual_color = Color("#7d8796")
	super._ready()
	phase_number = 1
	armor_closed = false
	_slam_timer = 2.4
	_nail_timer = 1.2
	_slam_chain_left = 0
	_change_state(State.PURSUE)

func get_boss_display_name() -> String:
	return "订书机重锤"

func get_phase_display_name() -> String:
	return {1: "P1 冲压钉雨", 2: "P2 装甲合拢", 3: "P3 连续冲压"}.get(phase_number, "P1")

func get_phase_banner_text(new_phase: int) -> String:
	return {
		2: "订书机重锤第二阶段：装甲合拢减伤，抓住撞墙硬直窗口猛攻！",
		3: "订书机重锤第三阶段：连续冲压 + 大范围钉阵！",
	}.get(new_phase, "")

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return
	_update_nail_marks(delta)

	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if boss_state == State.TRANSITION:
		_state_time_left = maxf(0.0, _state_time_left - delta)
		if _state_time_left <= 0.0:
			_slam_timer = _slam_cooldown()
			_change_state(State.PURSUE)
	elif boss_state == State.SLAM_WINDUP or boss_state == State.SLAM_CHARGE or boss_state == State.SLAM_RECOVER or boss_state == State.STUN:
		ai_velocity = _update_slam(delta, player_node)
	elif not is_rooted() and not is_stunned():
		_slam_timer = maxf(0.0, _slam_timer - delta)
		_nail_timer = maxf(0.0, _nail_timer - delta)
		if _nail_timer <= 0.0:
			_spawn_nail_rain(player_node)
			_nail_timer = _nail_interval()
		if _slam_timer <= 0.0 and player_node != null:
			_start_slam(player_node, false)
		else:
			ai_velocity = _velocity_toward(player_node, speed)

	velocity = ai_velocity + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, from_dot: bool = false) -> void:
	super.take_damage(amount, knockback, from_dot)
	if not is_dead():
		_update_phase_by_hp()

func set_phase(new_phase: int) -> void:
	if is_dead():
		return
	var clamped: int = clampi(new_phase, 1, 3)
	if clamped == phase_number:
		return
	var old_phase: int = phase_number
	phase_number = clamped
	armor_closed = phase_number >= 2
	_apply_armor_state()
	_slam_timer = _slam_cooldown()
	_nail_timer = 0.9
	_slam_chain_left = 0
	_show_slam_warning(false)
	_state_time_left = PHASE_TRANSITION_TIME
	_change_state(State.TRANSITION)
	_emit_boss_phase_changed(phase_number, old_phase)

func is_armor_closed() -> bool:
	return armor_closed and phase_number >= 2

func get_nail_mark_count() -> int:
	var count: int = 0
	for data: Dictionary in nail_records:
		var node: Variant = data.get("node")
		if node == null or is_instance_valid(node):
			count += 1
	return count

func _update_phase_by_hp() -> void:
	if hp <= max_hp / 3.0:
		set_phase(3)
	elif hp <= max_hp * 2.0 / 3.0:
		set_phase(2)
	else:
		set_phase(1)

func _change_state(new_state: State) -> void:
	boss_state = new_state

func _slam_cooldown() -> float:
	match phase_number:
		1:
			return SLAM_COOLDOWN_P1
		2:
			return SLAM_COOLDOWN_P2
		_:
			return SLAM_COOLDOWN_P3

func _nail_interval() -> float:
	match phase_number:
		1:
			return NAIL_INTERVAL_P1
		2:
			return NAIL_INTERVAL_P2
		_:
			return NAIL_INTERVAL_P3

func _nail_count() -> int:
	match phase_number:
		1:
			return NAIL_COUNT_P1
		2:
			return NAIL_COUNT_P2
		_:
			return NAIL_COUNT_P3

func _nail_radius() -> float:
	return NAIL_RADIUS_P1 if phase_number < 3 else NAIL_RADIUS_P3

func _apply_armor_state() -> void:
	if phase_number < 2:
		armor_closed = false
		damage_taken_mult = 1.0
		if armor_broken:
			damage_taken_mult = 1.5
		return
	var mult: float = ARMOR_CLOSED_MULT if armor_closed else ARMOR_OPEN_MULT
	if armor_broken:
		mult = maxf(mult, 1.5)
	damage_taken_mult = mult

func _start_slam(player_node: Node2D, is_chain: bool) -> void:
	if not is_chain:
		_slam_chain_left = 1 if phase_number >= 3 else 0
	slam_charge_count += 1
	_slam_hit_done = false
	var to_player: Vector2 = player_node.global_position - global_position
	_slam_dir = to_player.normalized() if to_player.length() > 1.0 else Vector2.RIGHT
	_state_time_left = SLAM_WINDUP_TIME
	if phase_number >= 2:
		armor_closed = true
		_apply_armor_state()
	_change_state(State.SLAM_WINDUP)
	_show_slam_warning(true)

func _update_slam(delta: float, player_node: Node2D) -> Vector2:
	if (boss_state == State.SLAM_WINDUP or boss_state == State.SLAM_CHARGE) and (is_rooted() or is_stunned()):
		_end_slam(false)
		return Vector2.ZERO
	match boss_state:
		State.SLAM_WINDUP:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if player_node != null and _state_time_left > SLAM_AIM_LOCK_BEFORE:
				var to_player: Vector2 = player_node.global_position - global_position
				if to_player.length() > 1.0:
					_slam_dir = to_player.normalized()
			_update_slam_warning()
			if _state_time_left <= 0.0:
				_state_time_left = SLAM_MAX_DURATION
				_change_state(State.SLAM_CHARGE)
				_show_slam_warning(false)
			return Vector2.ZERO
		State.SLAM_CHARGE:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if not _slam_hit_done and player_node != null:
				if player_node.global_position.distance_to(global_position) <= body_radius + SLAM_HIT_EXTRA_RADIUS:
					_slam_hit_done = true
					if player_node.has_method("take_damage"):
						player_node.call("take_damage", SLAM_DAMAGE)
			if is_on_wall() or _state_time_left <= 0.0:
				_end_slam(is_on_wall())
				return Vector2.ZERO
			return _slam_dir * SLAM_CHARGE_SPEED
		State.SLAM_RECOVER:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if _state_time_left <= 0.0:
				_finish_slam_recovery(player_node)
			return Vector2.ZERO
		State.STUN:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if _state_time_left <= 0.0:
				_finish_slam_recovery(player_node)
			return Vector2.ZERO
	return Vector2.ZERO

func _end_slam(hit_wall: bool) -> void:
	_show_slam_warning(false)
	_slam_hit_done = false
	if hit_wall:
		wall_stun_count += 1
		_state_time_left = SLAM_WALL_STUN_TIME
		_change_state(State.STUN)
	else:
		_state_time_left = SLAM_RECOVER_TIME
		_change_state(State.SLAM_RECOVER)
	# 冲压结束进入硬直窗口：装甲打开，伤害承受提高（P2 起生效）。
	if phase_number >= 2:
		armor_closed = false
		_apply_armor_state()

func _finish_slam_recovery(player_node: Node2D) -> void:
	if _slam_chain_left > 0 and player_node != null and not is_rooted() and not is_stunned():
		_slam_chain_left -= 1
		_start_slam(player_node, true)
		return
	_slam_chain_left = 0
	if phase_number >= 2:
		armor_closed = true
		_apply_armor_state()
	_slam_timer = _slam_cooldown()
	_change_state(State.PURSUE)

func _spawn_nail_rain(player_node: Node2D) -> void:
	nail_rain_count += 1
	var base: Vector2 = player_node.global_position if player_node != null else Vector2(640.0, 360.0)
	var count: int = _nail_count()
	var radius: float = _nail_radius()
	var spread: float = 105.0 if phase_number < 3 else 130.0
	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(spread, 0.0),
		Vector2(-spread, 0.0),
		Vector2(0.0, spread),
		Vector2(0.0, -spread),
	]
	for i: int in range(mini(count, offsets.size())):
		var pos: Vector2 = _clamp_arena(base + offsets[i], 100.0, 100.0)
		_spawn_nail_mark(pos, radius)

func _spawn_nail_mark(world_pos: Vector2, radius: float) -> void:
	var node: Node2D = _make_ground_ring(radius, Color(1.0, 0.82, 0.28, 0.16), Color(0.95, 0.5, 0.2, 0.92), 4.0, 26)
	var attached: bool = _attach_zone_node(node, world_pos)
	if attached:
		node.scale = Vector2.ONE * 0.6
	nail_records.append({
		"node": node if attached else null,
		"pos": world_pos,
		"radius": radius,
		"warn_left": NAIL_WARN_TIME,
		"linger": 0.0,
		"landed": false,
	})

func _update_nail_marks(delta: float) -> void:
	for i: int in range(nail_records.size() - 1, -1, -1):
		var data: Dictionary = nail_records[i]
		var node: Node2D = data.get("node") as Node2D
		if data.get("node") != null and (node == null or not is_instance_valid(node)):
			nail_records.remove_at(i)
			continue
		var pos: Vector2 = data["pos"] as Vector2
		var radius: float = float(data.get("radius", NAIL_RADIUS_P1))
		if not bool(data.get("landed", false)):
			data["warn_left"] = float(data.get("warn_left", 0.0)) - delta
			if node != null and is_instance_valid(node):
				var total_warn: float = maxf(0.01, NAIL_WARN_TIME)
				var progress: float = clampf(1.0 - float(data["warn_left"]) / total_warn, 0.0, 1.0)
				node.scale = Vector2.ONE * lerpf(0.6, 1.0, progress)
				node.modulate.a = 0.65 + 0.35 * sin(progress * 20.0) * 0.5
			if float(data["warn_left"]) <= 0.0:
				data["landed"] = true
				data["linger"] = NAIL_LINGER_TIME
				var player_node: Node2D = _get_player_node()
				if player_node != null and player_node.global_position.distance_to(pos) <= radius:
					if player_node.has_method("take_damage"):
						player_node.call("take_damage", NAIL_DAMAGE)
				if node != null and is_instance_valid(node):
					node.scale = Vector2.ONE
					node.modulate.a = 1.0
					var fill: Node = node.get_node_or_null("Fill")
					if fill is Polygon2D:
						(fill as Polygon2D).color = Color(0.62, 0.66, 0.74, 0.55)
					var ring: Node = node.get_node_or_null("Ring")
					if ring is Line2D:
						(ring as Line2D).default_color = Color(0.42, 0.46, 0.54, 0.9)
			continue
		data["linger"] = float(data.get("linger", 0.0)) - delta
		if node != null and is_instance_valid(node):
			node.modulate.a = clampf(float(data["linger"]) / maxf(0.01, NAIL_LINGER_TIME), 0.0, 1.0)
		if float(data["linger"]) <= 0.0:
			if node != null and is_instance_valid(node):
				node.queue_free()
			nail_records.remove_at(i)

func _ensure_slam_warning() -> void:
	if _slam_warning != null and is_instance_valid(_slam_warning):
		return
	_slam_warning = Node2D.new()
	_slam_warning.name = "SlamWarning"
	add_child(_slam_warning)
	move_child(_slam_warning, 0)
	var start_x: float = body_radius + 12.0
	var end_x: float = start_x + SLAM_LANE_LENGTH
	var lane: Polygon2D = Polygon2D.new()
	lane.name = "Lane"
	lane.color = Color(0.95, 0.3, 0.26, 0.30)
	lane.polygon = PackedVector2Array([
		Vector2(start_x, -SLAM_LANE_HALF_WIDTH),
		Vector2(end_x, -SLAM_LANE_HALF_WIDTH),
		Vector2(end_x, SLAM_LANE_HALF_WIDTH),
		Vector2(start_x, SLAM_LANE_HALF_WIDTH),
	])
	_slam_warning.add_child(lane)
	var edge: Line2D = Line2D.new()
	edge.name = "Edge"
	edge.width = 4.0
	edge.default_color = Color(0.92, 0.22, 0.2, 0.85)
	edge.closed = true
	edge.points = PackedVector2Array([
		Vector2(start_x, -SLAM_LANE_HALF_WIDTH),
		Vector2(end_x, -SLAM_LANE_HALF_WIDTH),
		Vector2(end_x, SLAM_LANE_HALF_WIDTH),
		Vector2(start_x, SLAM_LANE_HALF_WIDTH),
	])
	_slam_warning.add_child(edge)
	var arrow: Polygon2D = Polygon2D.new()
	arrow.name = "Arrow"
	arrow.color = Color(0.95, 0.28, 0.24, 0.6)
	arrow.polygon = PackedVector2Array([
		Vector2(end_x + 26.0, 0.0),
		Vector2(end_x - 6.0, -20.0),
		Vector2(end_x - 6.0, 20.0),
	])
	_slam_warning.add_child(arrow)
	_slam_warning.visible = false

func _show_slam_warning(show_it: bool) -> void:
	if not show_it:
		if _slam_warning != null and is_instance_valid(_slam_warning):
			_slam_warning.visible = false
		return
	_ensure_slam_warning()
	_slam_warning.visible = true
	_update_slam_warning()

func _update_slam_warning() -> void:
	if _slam_warning == null or not is_instance_valid(_slam_warning):
		return
	_slam_warning.rotation = _slam_dir.angle()

func _clear_nails() -> void:
	for data: Dictionary in nail_records:
		var node: Variant = data.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	nail_records.clear()

func _die() -> void:
	_show_slam_warning(false)
	_clear_nails()
	super._die()

func _exit_tree() -> void:
	_clear_nails()