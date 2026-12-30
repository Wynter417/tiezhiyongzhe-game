extends "res://scripts/enemies/boss_base.gd"
## 涂改液巨魔（Boss id: whiteout）：5000 HP，三阶段控场封锁 + 弹幕 + 召唤。
## P1：扇形涂改液弹幕（5 发扇形，命中附加短暂减速）。
## P2：追加地面「涂改白池」——圆形预警后生成，池内持续掉血并被大幅减速。
## P3：白池连发（一次 2 个）+ 12 发环形喷溅 + 定期召唤修正带小怪（场上最多 4 只）。
## 阶段切换发送 Events.boss_phase_changed(new_phase, old_phase)。

enum State {
	MOVE,
	FAN_WINDUP,
	TRANSITION,
}

const MAX_HP_VALUE: float = 5000.0
const BASE_MOVE_SPEED: float = 58.0
const PHASE_TRANSITION_TIME: float = 0.45

const FAN_INTERVAL_P1: float = 2.6
const FAN_INTERVAL_P2: float = 2.3
const FAN_INTERVAL_P3: float = 1.8
const FAN_WINDUP_TIME: float = 0.38
const FAN_ANGLES: Array[float] = [-0.5, -0.25, 0.0, 0.25, 0.5]
const FAN_BULLET_SPEED: float = 235.0
const FAN_BULLET_DAMAGE: float = 0.5
const FAN_SLOW_FACTOR: float = 0.6
const FAN_SLOW_DURATION: float = 1.2

const POOL_INTERVAL_P2: float = 2.3
const POOL_INTERVAL_P3: float = 1.5
const POOL_WARN_TIME: float = 0.75
const POOL_LIFETIME: float = 5.5
const POOL_RADIUS: float = 70.0
const POOL_TICK_INTERVAL: float = 0.5
const POOL_TICK_DAMAGE: float = 0.4
const POOL_SLOW_FACTOR: float = 0.55
const POOL_SLOW_REFRESH: float = 0.35

const RING_BURST_INTERVAL_P3: float = 4.2
const RING_BULLET_COUNT: int = 12
const RING_BULLET_SPEED: float = 205.0
const RING_BULLET_DAMAGE: float = 0.5

const SUMMON_INTERVAL_P3: float = 8.0
const MAX_SUMMONED: int = 4
const SUMMON_SCENE: PackedScene = preload("res://scenes/enemies/correction_mob.tscn")

var boss_state: State = State.MOVE
var pool_records: Array[Dictionary] = []
var fan_volley_count: int = 0
var pool_spawn_count: int = 0
var ring_burst_count: int = 0
var summon_count: int = 0

var _state_time_left: float = 0.0
var _fan_timer: float = 1.6
var _pool_timer: float = 1.2
var _ring_timer: float = 2.4
var _summon_timer: float = 0.8

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.5
	glue_value = 30
	body_radius = 46.0
	hp_bar_half_width = 46.0
	visual_color = Color("#4f8cc2")
	super._ready()
	phase_number = 1
	_fan_timer = 1.6
	_pool_timer = 1.2
	_ring_timer = 2.4
	_summon_timer = 0.8
	_change_state(State.MOVE)

func get_boss_display_name() -> String:
	return "涂改液巨魔"

func get_phase_display_name() -> String:
	return {1: "P1 扇形涂改液", 2: "P2 白池封锁", 3: "P3 喷溅召唤"}.get(phase_number, "P1")

func get_phase_banner_text(new_phase: int) -> String:
	return {
		2: "涂改液巨魔第二阶段：地面白池会拖慢并持续侵蚀你！",
		3: "涂改液巨魔第三阶段：白池连发 + 环形喷溅 + 召唤修正带小怪！",
	}.get(new_phase, "")

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return
	_update_pools(delta)

	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if boss_state == State.TRANSITION:
		_state_time_left = maxf(0.0, _state_time_left - delta)
		if _state_time_left <= 0.0:
			_change_state(State.MOVE)
	elif not is_rooted() and not is_stunned():
		if boss_state == State.FAN_WINDUP:
			_state_time_left = maxf(0.0, _state_time_left - delta)
			if _state_time_left <= 0.0:
				_fire_fan(player_node)
				_fan_timer = _fan_interval()
				_change_state(State.MOVE)
		else:
			ai_velocity = _velocity_toward(player_node, speed)
			_fan_timer = maxf(0.0, _fan_timer - delta)
			if _fan_timer <= FAN_WINDUP_TIME:
				_state_time_left = FAN_WINDUP_TIME
				_change_state(State.FAN_WINDUP)
			if phase_number >= 2:
				_pool_timer = maxf(0.0, _pool_timer - delta)
				if _pool_timer <= 0.0:
					_plant_pools(player_node)
					_pool_timer = POOL_INTERVAL_P2 if phase_number == 2 else POOL_INTERVAL_P3
			if phase_number >= 3:
				_ring_timer = maxf(0.0, _ring_timer - delta)
				if _ring_timer <= 0.0:
					_fire_ring_burst()
					_ring_timer = RING_BURST_INTERVAL_P3
				_summon_timer = maxf(0.0, _summon_timer - delta)
				if _summon_timer <= 0.0:
					_try_summon()
					_summon_timer = SUMMON_INTERVAL_P3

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
	_fan_timer = maxf(_fan_timer, 1.0)
	_pool_timer = 0.8
	_ring_timer = 1.6
	_summon_timer = 0.7
	_state_time_left = PHASE_TRANSITION_TIME
	_change_state(State.TRANSITION)
	_emit_boss_phase_changed(phase_number, old_phase)

func _update_phase_by_hp() -> void:
	if hp <= max_hp / 3.0:
		set_phase(3)
	elif hp <= max_hp * 2.0 / 3.0:
		set_phase(2)
	else:
		set_phase(1)

func get_active_pool_count() -> int:
	var count: int = 0
	for data: Dictionary in pool_records:
		if not bool(data.get("armed", false)):
			continue
		var node: Variant = data.get("node")
		if node != null and is_instance_valid(node):
			count += 1
	return count

func _fan_interval() -> float:
	match phase_number:
		1:
			return FAN_INTERVAL_P1
		2:
			return FAN_INTERVAL_P2
		_:
			return FAN_INTERVAL_P3

func _change_state(new_state: State) -> void:
	boss_state = new_state

func _fire_fan(player_node: Node2D) -> void:
	fan_volley_count += 1
	var base_dir: Vector2 = Vector2.RIGHT
	if player_node != null:
		var to_player: Vector2 = player_node.global_position - global_position
		if to_player.length() > 1.0:
			base_dir = to_player.normalized()
	var base_angle: float = base_dir.angle()
	for offset: float in FAN_ANGLES:
		var bullet_dir: Vector2 = Vector2.from_angle(base_angle + offset)
		fire_bullet(bullet_dir, FAN_BULLET_DAMAGE, FAN_BULLET_SPEED, FAN_SLOW_FACTOR, FAN_SLOW_DURATION)

func _plant_pools(player_node: Node2D) -> void:
	var target: Vector2 = player_node.global_position if player_node != null else (global_position + Vector2(0.0, 120.0))
	target = _clamp_arena(target, 130.0, 120.0)
	_spawn_pool(target)
	if phase_number >= 3:
		var second: Vector2 = _clamp_arena(target + Vector2(96.0, -54.0), 130.0, 120.0)
		if second.distance_to(target) < 30.0:
			second = _clamp_arena(target - Vector2(96.0, -54.0), 130.0, 120.0)
		_spawn_pool(second)

func _spawn_pool(world_pos: Vector2) -> void:
	pool_spawn_count += 1
	var node: Node2D = _make_ground_ring(POOL_RADIUS, Color(0.93, 0.97, 1.0, 0.42), Color(0.42, 0.66, 0.9, 0.9), 4.0, 30)
	if not _attach_zone_node(node, world_pos):
		pool_records.append({"node": null, "pos": world_pos, "radius": POOL_RADIUS, "warn_left": 0.0, "time_left": POOL_LIFETIME, "tick_left": POOL_TICK_INTERVAL, "armed": true})
		return
	node.scale = Vector2.ONE * 0.72
	pool_records.append({
		"node": node,
		"pos": world_pos,
		"radius": POOL_RADIUS,
		"warn_left": POOL_WARN_TIME,
		"time_left": POOL_LIFETIME,
		"tick_left": POOL_TICK_INTERVAL,
		"armed": false,
	})

func _update_pools(delta: float) -> void:
	for i: int in range(pool_records.size() - 1, -1, -1):
		var data: Dictionary = pool_records[i]
		var node: Node2D = data.get("node") as Node2D
		if data.get("node") != null and (node == null or not is_instance_valid(node)):
			pool_records.remove_at(i)
			continue
		var pos: Vector2 = data["pos"] as Vector2
		var radius: float = float(data.get("radius", POOL_RADIUS))
		if not bool(data.get("armed", false)):
			data["warn_left"] = float(data.get("warn_left", 0.0)) - delta
			if node != null and is_instance_valid(node):
				var total_warn: float = maxf(0.01, POOL_WARN_TIME)
				var progress: float = clampf(1.0 - float(data["warn_left"]) / total_warn, 0.0, 1.0)
				node.scale = Vector2.ONE * lerpf(0.72, 1.0, progress)
				node.modulate.a = 0.55 + 0.35 * sin(progress * 18.0) * 0.5 + 0.2
			if float(data["warn_left"]) <= 0.0:
				data["armed"] = true
				if node != null and is_instance_valid(node):
					node.scale = Vector2.ONE
					node.modulate.a = 1.0
			continue
		data["time_left"] = float(data.get("time_left", 0.0)) - delta
		if float(data["time_left"]) <= 0.0:
			if node != null and is_instance_valid(node):
				node.queue_free()
			pool_records.remove_at(i)
			continue
		if node != null and is_instance_valid(node) and float(data["time_left"]) < 0.9:
			node.modulate.a = clampf(float(data["time_left"]) / 0.9, 0.2, 1.0)
		data["tick_left"] = float(data.get("tick_left", POOL_TICK_INTERVAL)) - delta
		if float(data["tick_left"]) <= 0.0:
			data["tick_left"] = POOL_TICK_INTERVAL
			var player_node: Node2D = _get_player_node()
			if player_node != null and player_node.global_position.distance_to(pos) <= radius:
				if player_node.has_method("take_damage"):
					player_node.call("take_damage", POOL_TICK_DAMAGE)
				if player_node.has_method("apply_external_slow"):
					player_node.call("apply_external_slow", POOL_SLOW_FACTOR, POOL_SLOW_REFRESH)

func _fire_ring_burst() -> void:
	ring_burst_count += 1
	var base_angle: float = float(ring_burst_count) * 0.26
	for i: int in range(RING_BULLET_COUNT):
		var angle: float = base_angle + TAU * float(i) / float(RING_BULLET_COUNT)
		fire_bullet(Vector2.from_angle(angle), RING_BULLET_DAMAGE, RING_BULLET_SPEED)

func _try_summon() -> void:
	if summon_count >= MAX_SUMMONED:
		return
	var parent: Node = get_parent()
	if parent == null or SUMMON_SCENE == null:
		return
	var mob: Node = SUMMON_SCENE.instantiate()
	if mob == null:
		return
	parent.add_child(mob)
	if mob is Node2D:
		var offset: Vector2 = Vector2(-90.0 if summon_count % 2 == 0 else 90.0, 60.0 if summon_count < 2 else -60.0)
		(mob as Node2D).global_position = _clamp_arena(global_position + offset, 120.0, 120.0)
	summon_count += 1

func _clear_pools() -> void:
	for data: Dictionary in pool_records:
		var node: Variant = data.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	pool_records.clear()

func _die() -> void:
	_clear_pools()
	super._die()

func _exit_tree() -> void:
	_clear_pools()