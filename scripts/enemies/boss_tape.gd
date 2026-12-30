extends "res://scripts/enemies/boss_base.gd"
## 胶带旋涡（Boss id: tape）：4600 HP，三阶段螺旋弹幕 + 粘带缠绕。
## P1：旋转胶带螺旋弹幕（单臂持续旋转发射）+ 周期环形爆发。
## P2：追加地面粘带圈（预警后生成，踩到大幅减速并「粘住」）+ 环形爆发加密。
## P3：双向螺旋弹幕（正反两条旋转臂）+ 每次 2 个粘带圈 + 短时加速（每 7 秒加速 1.6 秒）。
## 阶段切换发送 Events.boss_phase_changed(new_phase, old_phase)。

const MAX_HP_VALUE: float = 4600.0
const BASE_MOVE_SPEED: float = 74.0
const PHASE_TRANSITION_TIME: float = 0.4

const SPIRAL_TICK_P1: float = 0.34
const SPIRAL_TICK_P2: float = 0.30
const SPIRAL_TICK_P3: float = 0.26
const SPIRAL_STEP: float = 0.38
const SPIRAL_BULLET_SPEED: float = 215.0
const SPIRAL_BULLET_SPEED_P3: float = 245.0
const SPIRAL_BULLET_DAMAGE: float = 0.5

const RING_BURST_INTERVAL: float = 4.6
const RING_BURST_SPEED: float = 200.0
const RING_BURST_DAMAGE: float = 0.6

const TAPE_RING_WARN_TIME: float = 0.65
const TAPE_RING_LIFETIME: float = 4.5
const TAPE_RING_RADIUS: float = 62.0
const TAPE_RING_SLOW_FACTOR: float = 0.5
const TAPE_RING_SLOW_REFRESH: float = 0.25
const TAPE_RING_INTERVAL_P1: float = 2.8
const TAPE_RING_INTERVAL_P2: float = 2.4
const TAPE_RING_INTERVAL_P3: float = 1.9

const SPEED_BOOST_INTERVAL: float = 7.0
const SPEED_BOOST_DURATION: float = 1.6
const SPEED_BOOST_MULT: float = 1.7

var tape_records: Array[Dictionary] = []
var spiral_bullet_count: int = 0
var ring_burst_count: int = 0
var sticky_ring_count: int = 0
var speed_boost_count: int = 0

var _spiral_angle: float = 0.0
var _spiral_timer: float = 0.6
var _ring_timer: float = 2.2
var _tape_timer: float = 1.4
var _boost_timer: float = 3.5
var _boost_left: float = 0.0
var _transition_left: float = 0.0

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.2
	glue_value = 30
	body_radius = 44.0
	hp_bar_half_width = 44.0
	visual_color = Color("#4fbfa8")
	super._ready()
	phase_number = 1
	_spiral_angle = 0.0
	_spiral_timer = 0.6
	_ring_timer = 2.2
	_tape_timer = 1.4
	_boost_timer = 3.5
	_boost_left = 0.0
	_transition_left = 0.0

func get_boss_display_name() -> String:
	return "胶带旋涡"

func get_phase_display_name() -> String:
	return {1: "P1 螺旋胶带", 2: "P2 粘带圈", 3: "P3 双向螺旋 + 加速"}.get(phase_number, "P1")

func get_phase_banner_text(new_phase: int) -> String:
	return {
		2: "胶带旋涡第二阶段：地面粘带圈会拖慢并粘住你！",
		3: "胶带旋涡第三阶段：双向螺旋弹幕 + 更多粘带圈 + 短时加速！",
	}.get(new_phase, "")

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return
	_update_tape_rings(delta)

	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if _transition_left > 0.0:
		_transition_left = maxf(0.0, _transition_left - delta)
	elif not is_rooted() and not is_stunned():
		if phase_number >= 3:
			if _boost_left > 0.0:
				_boost_left = maxf(0.0, _boost_left - delta)
			_boost_timer = maxf(0.0, _boost_timer - delta)
			if _boost_timer <= 0.0:
				_boost_left = SPEED_BOOST_DURATION
				_boost_timer = SPEED_BOOST_INTERVAL
				speed_boost_count += 1
		var move_speed: float = speed * (SPEED_BOOST_MULT if _boost_left > 0.0 else 1.0)
		ai_velocity = _velocity_toward(player_node, move_speed)

		_spiral_timer = maxf(0.0, _spiral_timer - delta)
		if _spiral_timer <= 0.0:
			_spiral_timer = _spiral_tick()
			_emit_spiral()

		_ring_timer = maxf(0.0, _ring_timer - delta)
		if _ring_timer <= 0.0:
			_ring_timer = RING_BURST_INTERVAL
			_fire_ring_burst()

		if phase_number >= 2:
			_tape_timer = maxf(0.0, _tape_timer - delta)
			if _tape_timer <= 0.0:
				_tape_timer = _tape_interval()
				_drop_tape_rings(player_node)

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
	_transition_left = PHASE_TRANSITION_TIME
	_spiral_timer = 0.5
	_ring_timer = 1.4
	_tape_timer = 0.8
	_boost_timer = 2.4
	_boost_left = 0.0
	_emit_boss_phase_changed(phase_number, old_phase)

func is_boosting() -> bool:
	return _boost_left > 0.0

func get_active_tape_ring_count() -> int:
	var count: int = 0
	for data: Dictionary in tape_records:
		if not bool(data.get("armed", false)):
			continue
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

func _spiral_tick() -> float:
	match phase_number:
		1:
			return SPIRAL_TICK_P1
		2:
			return SPIRAL_TICK_P2
		_:
			return SPIRAL_TICK_P3

func _tape_interval() -> float:
	match phase_number:
		1:
			return TAPE_RING_INTERVAL_P1
		2:
			return TAPE_RING_INTERVAL_P2
		_:
			return TAPE_RING_INTERVAL_P3

func _ring_burst_count() -> int:
	match phase_number:
		1:
			return 8
		2:
			return 10
		_:
			return 12

func _emit_spiral() -> void:
	var bullet_speed: float = SPIRAL_BULLET_SPEED if phase_number < 3 else SPIRAL_BULLET_SPEED_P3
	fire_bullet(Vector2.from_angle(_spiral_angle), SPIRAL_BULLET_DAMAGE, bullet_speed)
	spiral_bullet_count += 1
	if phase_number >= 3:
		fire_bullet(Vector2.from_angle(-_spiral_angle), SPIRAL_BULLET_DAMAGE, bullet_speed)
		spiral_bullet_count += 1
	_spiral_angle = wrapf(_spiral_angle + SPIRAL_STEP, 0.0, TAU)

func _fire_ring_burst() -> void:
	ring_burst_count += 1
	var count: int = _ring_burst_count()
	var base_angle: float = float(ring_burst_count) * 0.19
	for i: int in range(count):
		var angle: float = base_angle + TAU * float(i) / float(count)
		fire_bullet(Vector2.from_angle(angle), RING_BURST_DAMAGE, RING_BURST_SPEED)

func _drop_tape_rings(player_node: Node2D) -> void:
	var target: Vector2 = player_node.global_position if player_node != null else (global_position + Vector2(80.0, 0.0))
	target = _clamp_arena(target, 130.0, 120.0)
	_spawn_tape_ring(target)
	if phase_number >= 3:
		var offset: Vector2 = Vector2(0.0, 118.0) if target.y < 480.0 else Vector2(0.0, -118.0)
		var second: Vector2 = _clamp_arena(target + offset, 130.0, 120.0)
		if second.distance_to(target) < 30.0:
			second = _clamp_arena(target - offset, 130.0, 120.0)
		_spawn_tape_ring(second)

func _spawn_tape_ring(world_pos: Vector2) -> void:
	sticky_ring_count += 1
	var node: Node2D = _make_ground_ring(TAPE_RING_RADIUS, Color(0.45, 0.85, 0.75, 0.22), Color(0.2, 0.62, 0.52, 0.9), 5.0, 32)
	var attached: bool = _attach_zone_node(node, world_pos)
	if attached:
		node.scale = Vector2.ONE * 0.7
		var inner: Line2D = Line2D.new()
		inner.name = "TapeCore"
		inner.width = 2.0
		inner.default_color = Color(1.0, 1.0, 1.0, 0.75)
		inner.closed = true
		inner.points = _make_ring_polygon(TAPE_RING_RADIUS - 10.0, 28)
		node.add_child(inner)
	tape_records.append({
		"node": node if attached else null,
		"pos": world_pos,
		"radius": TAPE_RING_RADIUS,
		"warn_left": TAPE_RING_WARN_TIME,
		"time_left": TAPE_RING_LIFETIME,
		"armed": false,
	})

func _update_tape_rings(delta: float) -> void:
	for i: int in range(tape_records.size() - 1, -1, -1):
		var data: Dictionary = tape_records[i]
		var node: Node2D = data.get("node") as Node2D
		if data.get("node") != null and (node == null or not is_instance_valid(node)):
			tape_records.remove_at(i)
			continue
		var pos: Vector2 = data["pos"] as Vector2
		var radius: float = float(data.get("radius", TAPE_RING_RADIUS))
		if not bool(data.get("armed", false)):
			data["warn_left"] = float(data.get("warn_left", 0.0)) - delta
			if node != null and is_instance_valid(node):
				var total_warn: float = maxf(0.01, TAPE_RING_WARN_TIME)
				var progress: float = clampf(1.0 - float(data["warn_left"]) / total_warn, 0.0, 1.0)
				node.scale = Vector2.ONE * lerpf(0.7, 1.0, progress)
				node.modulate.a = 0.6 + 0.4 * sin(progress * 18.0) * 0.5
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
			tape_records.remove_at(i)
			continue
		if node != null and is_instance_valid(node) and float(data["time_left"]) < 0.9:
			node.modulate.a = clampf(float(data["time_left"]) / 0.9, 0.2, 1.0)
		var player_node: Node2D = _get_player_node()
		if player_node != null and player_node.global_position.distance_to(pos) <= radius:
			if player_node.has_method("apply_external_slow"):
				player_node.call("apply_external_slow", TAPE_RING_SLOW_FACTOR, TAPE_RING_SLOW_REFRESH)

func _clear_tape_rings() -> void:
	for data: Dictionary in tape_records:
		var node: Variant = data.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	tape_records.clear()

func _die() -> void:
	_clear_tape_rings()
	super._die()

func _exit_tree() -> void:
	_clear_tape_rings()