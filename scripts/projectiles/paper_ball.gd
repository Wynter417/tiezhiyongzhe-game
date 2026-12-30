extends Node2D
## 纸团怪的抛物线纸团：从起点沿抛物线飞向落点，落地时对半径内玩家造成伤害并留下短暂纸渍。
## 加入 projectile_container，清房时随容器一起清理。

const SPLAT_FADE_TIME: float = 0.45
const OUTLINE_COLOR: Color = Color("#1f1b2e")

var start_pos: Vector2 = Vector2.ZERO
var target_pos: Vector2 = Vector2.ZERO
var travel_time: float = 1.0
var arc_height: float = 110.0
var radius: float = 48.0
var damage: float = 1.0

var _t: float = 0.0
var _active: bool = false
var _ball: Node2D = null
var _shadow: Polygon2D = null

func _ready() -> void:
	add_to_group("enemy_attack")
	_build_visual()

func setup(p_start: Vector2, p_target: Vector2, p_travel_time: float = 1.0, p_arc: float = 110.0, p_radius: float = 48.0, p_damage: float = 1.0) -> void:
	start_pos = p_start
	target_pos = p_target
	travel_time = maxf(0.15, p_travel_time)
	arc_height = p_arc
	radius = p_radius
	damage = p_damage
	_t = 0.0
	_active = true
	_update_positions()

func _physics_process(delta: float) -> void:
	if not _active:
		return
	_t = minf(1.0, _t + delta / maxf(0.05, travel_time))
	_update_positions()
	if _t >= 1.0:
		_impact()

func _update_positions() -> void:
	if _ball == null or _shadow == null:
		return
	var ground: Vector2 = start_pos.lerp(target_pos, _t)
	var height: float = arc_height * 4.0 * _t * (1.0 - _t)
	_ball.position = to_local(ground + Vector2(0.0, -height))
	_ball.rotation = _t * 9.5
	_shadow.position = to_local(ground)
	var k: float = 1.0 - 0.45 * 4.0 * _t * (1.0 - _t)
	_shadow.scale = Vector2(k, k)

func _impact() -> void:
	if not _active:
		return
	_active = false
	if is_inside_tree():
		var player_node: Node = get_tree().get_first_node_in_group("player")
		if player_node is Node2D:
			var p: Node2D = player_node as Node2D
			if p.global_position.distance_to(target_pos) <= radius and p.has_method("take_damage"):
				p.call("take_damage", damage)
	_spawn_splat()
	queue_free()

func _spawn_splat() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var splat := Polygon2D.new()
	splat.name = "PaperSplat"
	splat.color = Color(0.96, 0.94, 0.86, 0.88)
	splat.polygon = _ellipse(radius * 0.95, radius * 0.68, 18)
	parent_node.add_child(splat)
	if parent_node is Node2D:
		(splat as Node2D).global_position = target_pos
	var ring := Line2D.new()
	ring.width = 3.0
	ring.closed = true
	ring.default_color = Color(0.55, 0.56, 0.62, 0.85)
	ring.points = _ellipse(radius * 0.95, radius * 0.68, 18)
	splat.add_child(ring)
	var tw: Tween = splat.create_tween()
	tw.tween_property(splat, "modulate:a", 0.0, SPLAT_FADE_TIME).set_delay(0.18)
	tw.tween_callback(Callable(splat, "queue_free"))

func _build_visual() -> void:
	_shadow = Polygon2D.new()
	_shadow.name = "Shadow"
	_shadow.color = Color(0.12, 0.1, 0.18, 0.26)
	_shadow.polygon = _ellipse(24.0, 11.0, 16)
	add_child(_shadow)

	_ball = Node2D.new()
	_ball.name = "Ball"
	add_child(_ball)
	var body := Polygon2D.new()
	body.name = "Body"
	body.color = Color("#f7f4ec")
	body.polygon = _crumpled_polygon(24.0, 10)
	_ball.add_child(body)
	var outline := Line2D.new()
	outline.name = "Outline"
	outline.width = 3.6
	outline.closed = true
	outline.default_color = OUTLINE_COLOR
	outline.points = _crumpled_polygon(24.0, 10)
	_ball.add_child(outline)
	var crease_a := Line2D.new()
	crease_a.width = 2.2
	crease_a.default_color = Color(0.66, 0.68, 0.75)
	crease_a.points = PackedVector2Array([Vector2(-9, -8), Vector2(1, -1), Vector2(-3, 8)])
	_ball.add_child(crease_a)
	var crease_b := Line2D.new()
	crease_b.width = 2.2
	crease_b.default_color = Color(0.66, 0.68, 0.75)
	crease_b.points = PackedVector2Array([Vector2(3, -12), Vector2(8, -3), Vector2(13, 4)])
	_ball.add_child(crease_b)

func _crumpled_polygon(base_radius: float, sides: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides) + 0.22
		var r: float = base_radius * (1.0 if i % 2 == 0 else 0.84)
		pts.append(Vector2(cos(angle), sin(angle)) * r)
	return pts

func _ellipse(rx: float, ry: float, sides: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides)
		pts.append(Vector2(cos(angle) * rx, sin(angle) * ry))
	return pts