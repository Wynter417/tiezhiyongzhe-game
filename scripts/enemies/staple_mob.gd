extends "res://scripts/enemies/enemy_base.gd"
## 订书钉怪：中距离三连钉扇形射击，720 HP，射击 CD 2.2s。
## 状态机 MOVE -> AIM -> SHOOT -> COOLDOWN。

enum State {
	MOVE,
	AIM,
	SHOOT,
	COOLDOWN,
}

const MAX_HP_VALUE: float = 720.0
const BASE_MOVE_SPEED: float = 70.0
const SHOOT_COOLDOWN: float = 2.2
const AIM_TIME: float = 0.45
const SHOOT_DURATION: float = 0.12
const ATTACK_RANGE: float = 420.0
const KEEP_DISTANCE_MIN: float = 180.0
const KEEP_DISTANCE_MAX: float = 320.0
const FAN_ANGLES: Array[float] = [-0.24, 0.0, 0.24]
const BULLET_SPEED: float = 300.0

@export var bullet_damage: float = 1.0

var ai_state: State = State.MOVE
var shots_fired: int = 0

var _state_time_left: float = 0.0
var _shoot_cd_remaining: float = 0.0
var _aim_dir: Vector2 = Vector2.LEFT

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.0
	glue_value = 2
	body_radius = 24.0
	visual_color = Color("#e63946")
	super._ready()
	_shoot_cd_remaining = SHOOT_COOLDOWN * 0.7
	_change_state(State.MOVE)

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_status_timers(delta)
	if is_dead():
		return

	_shoot_cd_remaining = maxf(0.0, _shoot_cd_remaining - delta)
	var player_node: Node2D = _get_player_node()
	var ai_velocity: Vector2 = Vector2.ZERO

	if not is_rooted() and not is_stunned():
		match ai_state:
			State.MOVE:
				ai_velocity = _compute_spacing_velocity(player_node)
				if _shoot_cd_remaining <= AIM_TIME and _is_player_in_range(player_node, ATTACK_RANGE):
					_change_state(State.AIM)

			State.AIM:
				_state_time_left = maxf(0.0, _state_time_left - delta)
				if player_node != null:
					var aim: Vector2 = player_node.global_position - global_position
					if aim.length_squared() > 0.01:
						_aim_dir = aim.normalized()
				if _state_time_left <= 0.0:
					_change_state(State.SHOOT)

			State.SHOOT:
				_fire_fan()
				_shoot_cd_remaining = SHOOT_COOLDOWN
				_change_state(State.COOLDOWN)

			State.COOLDOWN:
				ai_velocity = _compute_spacing_velocity(player_node) * 0.45
				if _shoot_cd_remaining <= AIM_TIME and _is_player_in_range(player_node, ATTACK_RANGE):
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
		State.SHOOT:
			_state_time_left = SHOOT_DURATION
		State.COOLDOWN:
			_state_time_left = SHOOT_COOLDOWN

func _fire_fan() -> void:
	shots_fired += 1
	if not is_inside_tree():
		return
	var container: Node = get_tree().get_first_node_in_group("projectile_container")
	if container == null:
		container = get_parent() if get_parent() != null else get_tree().root
	if container == null:
		return
	var base_dir: Vector2 = _aim_dir.normalized() if _aim_dir != Vector2.ZERO else Vector2.LEFT
	for angle: float in FAN_ANGLES:
		var dir: Vector2 = base_dir.rotated(angle)
		var bullet: Area2D = BulletScene.instantiate() as Area2D
		if bullet == null:
			continue
		container.add_child(bullet)
		bullet.global_position = global_position + dir * (body_radius + 12.0)
		if bullet.has_method("setup"):
			bullet.call("setup", dir, bullet_damage, BULLET_SPEED)
		bullet.set("damage", bullet_damage)
		var visual: Polygon2D = bullet.get_node_or_null("Visual") as Polygon2D
		if visual != null:
			visual.color = Color("#d6dde8")
		bullet.rotation = dir.angle()
		bullet.scale = Vector2(1.3, 0.62)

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