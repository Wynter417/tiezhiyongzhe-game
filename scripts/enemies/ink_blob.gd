extends "res://scripts/enemies/enemy_base.gd"
## 墨水怪：近战冲撞，480 HP，基础移速 90；状态机 CHASE -> WINDUP -> CHARGE -> RECOVER。

enum State {
	CHASE,
	WINDUP,
	CHARGE,
	RECOVER,
}

const BASE_MOVE_SPEED: float = 90.0
const CHARGE_TRIGGER_RANGE: float = 175.0
const CHARGE_SPEED: float = 250.0
const WINDUP_TIME: float = 0.35
const CHARGE_DURATION: float = 0.3
const RECOVER_TIME: float = 0.45

var ai_state: State = State.CHASE

var _state_time_left: float = 0.0
var _charge_dir: Vector2 = Vector2.RIGHT
var _charge_hit_done: bool = false

func _ready() -> void:
	max_hp = 480.0
	speed = BASE_MOVE_SPEED
	contact_damage = 1.0
	glue_value = 1
	body_radius = 22.0
	visual_color = Color("#2b2d42")
	super._ready()
	_change_state(State.CHASE)

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return

	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if not is_rooted() and not is_stunned():
		match ai_state:
			State.CHASE:
				if player_node != null:
					var to_player: Vector2 = player_node.global_position - global_position
					if to_player.length() > 2.0:
						ai_velocity = to_player.normalized() * speed * _slow_mult
					if to_player.length() <= CHARGE_TRIGGER_RANGE:
						_change_state(State.WINDUP)

			State.WINDUP:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if player_node != null:
					var aim: Vector2 = player_node.global_position - global_position
					if aim.length_squared() > 0.01:
						_charge_dir = aim.normalized()
				if _state_time_left <= 0.0:
					_change_state(State.CHARGE)

			State.CHARGE:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				ai_velocity = _charge_dir * CHARGE_SPEED * maxf(0.5, speed / BASE_MOVE_SPEED)
				_check_charge_hit(player_node)
				if ai_state == State.CHARGE and (_state_time_left <= 0.0 or is_on_wall()):
					_change_state(State.RECOVER)

			State.RECOVER:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if _state_time_left <= 0.0:
					_change_state(State.CHASE)

	velocity = ai_velocity + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

func _change_state(new_state: State) -> void:
	ai_state = new_state
	match new_state:
		State.CHASE:
			_state_time_left = 0.0
		State.WINDUP:
			_state_time_left = WINDUP_TIME
		State.CHARGE:
			_state_time_left = CHARGE_DURATION
			_charge_hit_done = false
		State.RECOVER:
			_state_time_left = RECOVER_TIME

func _check_charge_hit(player_node: Node2D) -> void:
	if _charge_hit_done or player_node == null:
		return
	var distance: float = player_node.global_position.distance_to(global_position)
	if distance <= body_radius + 22.0 and player_node.has_method("take_damage"):
		player_node.call("take_damage", contact_damage)
		_charge_hit_done = true
		_change_state(State.RECOVER)

func _get_player_node() -> Node2D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Node2D
