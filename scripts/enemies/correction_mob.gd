extends "res://scripts/enemies/enemy_base.gd"
## 修正带怪：追击玩家并一路留下减速粘带，880 HP，每 1.25s 留下一条粘带。

const CorrectionZoneScript: Script = preload("res://scripts/projectiles/correction_tape_zone.gd")

const MAX_HP_VALUE: float = 880.0
const BASE_MOVE_SPEED: float = 84.0
const DROP_INTERVAL: float = 1.25
const DROP_DISTANCE_EPS: float = 0.5

var zones_dropped: int = 0

var _drop_timer: float = 0.55

func _ready() -> void:
	max_hp = MAX_HP_VALUE
	speed = BASE_MOVE_SPEED
	contact_damage = 1.0
	glue_value = 2
	body_radius = 24.0
	visual_color = Color("#7fe0c0")
	super._ready()

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_contact_cd = maxf(0.0, _contact_cd - delta)
	_update_status_timers(delta)
	if is_dead():
		return

	_drop_timer = maxf(0.0, _drop_timer - delta)
	var move_dir: Vector2 = Vector2.ZERO
	if root_remaining <= 0.0 and sticky_remaining <= 0.0 and stun_remaining <= 0.0:
		var target: Node = get_tree().get_first_node_in_group("player")
		if target is Node2D:
			var target_node: Node2D = target as Node2D
			var to_target: Vector2 = target_node.global_position - global_position
			if to_target.length() > 4.0:
				move_dir = to_target.normalized()
			if to_target.length() < body_radius + 20.0 and _contact_cd <= 0.0 and target.has_method("take_damage"):
				target.call("take_damage", contact_damage)
				_contact_cd = 0.85

	velocity = move_dir * speed * _slow_mult + _knockback
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()

	if move_dir.length_squared() > DROP_DISTANCE_EPS and _drop_timer <= 0.0 and not is_rooted() and not is_stunned():
		_drop_timer = DROP_INTERVAL
		_drop_tape_zone(move_dir)

func _drop_tape_zone(move_dir: Vector2) -> void:
	if not is_inside_tree():
		return
	var container: Node = get_tree().get_first_node_in_group("projectile_container")
	if container == null:
		container = get_parent() if get_parent() != null else get_tree().root
	if container == null:
		return
	var zone: Area2D = CorrectionZoneScript.new() as Area2D
	if zone == null:
		return
	zone.call("setup", move_dir)
	container.add_child(zone)
	zone.global_position = global_position
	zones_dropped += 1