extends Area2D
## 敌方子弹：命中玩家或地形销毁。

var direction = Vector2.RIGHT
var speed: float = 260.0
var damage: float = 1.0
var life_time: float = 4.5
## 可选命中附加效果：slow_factor < 1.0 时命中玩家会施加减速（涂改液弹幕等 Boss 招式使用）。
var slow_factor: float = 1.0
var slow_duration: float = 0.0

func _ready() -> void:
	add_to_group("enemy_attack")
	collision_layer = 8
	collision_mask = 1 | 32
	monitoring = true
	body_entered.connect(_on_body_entered)

func setup(dir: Vector2, bullet_damage: float = 10.0, bullet_speed: float = 260.0, p_slow_factor: float = 1.0, p_slow_duration: float = 0.0) -> void:
	direction = dir.normalized()
	damage = bullet_damage
	speed = bullet_speed
	slow_factor = clampf(p_slow_factor, 0.2, 1.0)
	slow_duration = maxf(0.0, p_slow_duration)

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	life_time -= delta
	if life_time <= 0.0:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.is_in_group("player"):
		if body.has_method("take_damage"):
			body.call("take_damage", damage)
		if slow_duration > 0.0 and slow_factor < 1.0 and body.has_method("apply_external_slow"):
			body.call("apply_external_slow", slow_factor, slow_duration)
		queue_free()
	elif body.is_in_group("terrain"):
		queue_free()
