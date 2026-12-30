extends "res://scripts/enemies/enemy_base.gd"
## 纸团怪：远程抛物线抛射纸团，560 HP，抛射 CD 2.6s；纸团落点有圆形预警与落地伤害。
## 状态机 MOVE -> AIM -> THROW -> COOLDOWN。

enum State {
	MOVE,
	AIM,
	THROW,
	COOLDOWN,
}

const PaperBallScene: PackedScene = preload("res://scenes/projectiles/paper_ball.tscn")

const MAX_HP_VALUE: float = 560.0
const BASE_MOVE_SPEED: float = 68.0
const THROW_COOLDOWN: float = 2.6
const AIM_TIME: float = 0.42
const THROW_DURATION: float = 0.14
const ATTACK_RANGE: float = 460.0
const KEEP_DISTANCE_MIN: float = 200.0
const KEEP_DISTANCE_MAX: float = 340.0
const BALL_DURATION: float = 1.0
const BALL_ARC: float = 115.0
const BALL_RADIUS: float = 48.0

@export var ball_damage: float = 1.0

var ai_state: State = State.MOVE
var throws_fired: int = 0

var _state_time_left: float = 0.0
var _throw_cd_remaining: float = 0.0

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.0
	glue_value = 1
	body_radius = 23.0
	visual_color = Color("#e8e4d8")
	super._ready()
	_throw_cd_remaining = THROW_COOLDOWN * 0.75
	_change_state(State.MOVE)

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return

	_throw_cd_remaining = maxf(0.0, _throw_cd_remaining - delta)
	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if not is_rooted() and not is_stunned():
		match ai_state:
			State.MOVE:
				ai_velocity = _compute_spacing_velocity(player_node)
				if _throw_cd_remaining <= AIM_TIME and _is_player_in_range(player_node, ATTACK_RANGE):
					_change_state(State.AIM)

			State.AIM:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if _state_time_left <= 0.0:
					_change_state(State.THROW)

			State.THROW:
				_throw_paper_ball(player_node)
				_throw_cd_remaining = THROW_COOLDOWN
				_change_state(State.COOLDOWN)

			State.COOLDOWN:
				ai_velocity = _compute_spacing_velocity(player_node) * 0.5
				if _throw_cd_remaining <= AIM_TIME and _is_player_in_range(player_node, ATTACK_RANGE):
					_change_state(State.AIM)

	velocity = ai_velocity + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

func _change_state(new_state: State) -> void:
	ai_state = new_state
	match new_state:
		State.MOVE:
			_state_time_left = 0.0
		State.AIM:
			_state_time_left = AIM_TIME
		State.THROW:
			_state_time_left = THROW_DURATION
		State.COOLDOWN:
			_state_time_left = THROW_COOLDOWN

func _throw_paper_ball(player_node: Node2D) -> void:
	throws_fired += 1
	if not is_inside_tree() or player_node == null:
		return
	var container: Node = get_tree().get_first_node_in_group("projectile_container")
	if container == null:
		container = get_parent() if get_parent() != null else get_tree().root
	if container == null:
		return
	var ball: Node2D = PaperBallScene.instantiate() as Node2D
	if ball == null:
		return
	container.add_child(ball)
	var from_pos: Vector2 = global_position + Vector2(0.0, -10.0)
	var aim_pos: Vector2 = player_node.global_position
	var flight_time: float = clampf(from_pos.distance_to(aim_pos) / 420.0, 0.7, 1.25)
	ball.call("setup", from_pos, aim_pos, flight_time, BALL_ARC, BALL_RADIUS, ball_damage)

func _compute_spacing_velocity(player_node: Node2D) -> Vector2:
	if player_node == null:
		return Vector2.ZERO
	var to_player: Vector2 = player_node.global_position - global_position
	var distance: float = to_player.length()
	if distance < 1.0:
		return Vector2.ZERO
	var dir: Vector2 = to_player / distance
	if distance > KEEP_DISTANCE_MAX:
		return dir * speed * _slow_mult
	if distance < KEEP_DISTANCE_MIN:
		return -dir * speed * _slow_mult
	return Vector2.ZERO

func _is_player_in_range(player_node: Node2D, max_range: float) -> bool:
	if player_node == null:
		return false
	return player_node.global_position.distance_to(global_position) <= max_range

func _get_player_node() -> Node2D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Node2D