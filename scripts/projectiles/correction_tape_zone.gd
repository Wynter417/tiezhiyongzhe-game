extends Area2D
## 修正带怪留下的减速粘带：玩家踩在上面移动速度降低，持续数秒后消失。

const LIFETIME: float = 4.5
const SLOW_FACTOR: float = 0.55
const SLOW_REFRESH: float = 0.25
const ZONE_HALF_LENGTH: float = 34.0
const ZONE_HALF_WIDTH: float = 20.0

var _life_left: float = LIFETIME
var _dir: Vector2 = Vector2.RIGHT
var _inner: Polygon2D = null
var _blink: float = 0.0

func _ready() -> void:
	add_to_group("enemy_attack")
	collision_layer = 8
	collision_mask = 1
	monitoring = true
	monitorable = false
	var shape_node := CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(ZONE_HALF_LENGTH * 2.0, ZONE_HALF_WIDTH * 2.0)
	shape_node.shape = rect
	add_child(shape_node)
	rotation = _dir.angle()
	_build_visual()

func setup(direction: Vector2) -> void:
	_dir = direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	rotation = _dir.angle()

func _build_visual() -> void:
	var border := Polygon2D.new()
	border.name = "Border"
	border.color = Color(1.0, 0.99, 0.97, 0.95)
	border.polygon = _rounded_strip(ZONE_HALF_LENGTH + 3.0, ZONE_HALF_WIDTH + 3.0)
	add_child(border)
	_inner = Polygon2D.new()
	_inner.name = "Inner"
	_inner.color = Color(0.52, 0.87, 0.76, 0.88)
	_inner.polygon = _rounded_strip(ZONE_HALF_LENGTH - 2.0, ZONE_HALF_WIDTH - 2.0)
	add_child(_inner)
	var core := Polygon2D.new()
	core.name = "Core"
	core.color = Color(0.97, 0.99, 0.98, 0.9)
	core.polygon = _rounded_strip(ZONE_HALF_LENGTH - 11.0, ZONE_HALF_WIDTH - 9.0)
	add_child(core)

func _rounded_strip(half_len: float, half_wid: float) -> PackedVector2Array:
	var r: float = minf(half_wid * 0.85, half_len * 0.5)
	var pts: PackedVector2Array = PackedVector2Array()
	var arc_steps: int = 5
	var corners: Array = [
		[Vector2(half_len - r, half_wid - r), 0.0],
		[Vector2(half_len - r, -half_wid + r), -PI * 0.5],
		[Vector2(-half_len + r, -half_wid + r), PI],
		[Vector2(-half_len + r, half_wid - r), PI * 0.5],
	]
	for corner: Array in corners:
		var center: Vector2 = corner[0] as Vector2
		var start_angle: float = float(corner[1])
		for i: int in range(arc_steps + 1):
			var a: float = start_angle + (PI * 0.5) * float(i) / float(arc_steps)
			pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts

func _physics_process(delta: float) -> void:
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()
		return
	for body: Node in get_overlapping_bodies():
		if body != null and body.is_in_group("player") and body.has_method("apply_external_slow"):
			body.call("apply_external_slow", SLOW_FACTOR, SLOW_REFRESH)
	if _life_left < 1.2:
		_blink += delta
		var a: float = 0.55 + 0.35 * sin(_blink * 18.0)
		if _inner != null:
			_inner.modulate.a = clampf(a, 0.25, 1.0)