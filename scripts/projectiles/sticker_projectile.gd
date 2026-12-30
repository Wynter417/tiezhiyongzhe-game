class_name StickerProjectile
extends Area2D
## 贴纸弹（物理层 5 sticker_projectile）：命中敌人造成伤害并贴上 1 层贴纸后消失，可配置弹射一次。

const ENEMY_COLLISION_MASK: int = 2
const TERRAIN_COLLISION_MASK: int = 32
## 贴纸技能表现（阶段①）：贴纸弹的飞行拖尾与专属轮廓配色（纯视觉，不影响碰撞/伤害）。
const STICKER_COLORS: Dictionary = {
	"fire": Color(1.0, 0.44, 0.26),
	"spike": Color(0.56, 0.84, 0.22),
	"dot": Color(0.68, 0.45, 0.97),
	"staple": Color(0.32, 0.78, 0.94),
	"tape": Color(0.98, 0.8, 0.34),
	"board": Color(0.82, 0.62, 0.42),
	"heavy": Color(0.52, 0.57, 0.62),
	"magnet": Color(0.94, 0.32, 0.48),
}

@export var sticker_id: String = ""
@export var speed: float = 540.0
@export var bounce_once: bool = false
@export var bounce_search_radius: float = 280.0
@export var life_time: float = 2.2
## 还能额外穿透几个敌人（0 = 命中第一个敌人后消失）；订书钉贴纸会用到。
@export var pierce: int = 0

var direction: Vector2 = Vector2.RIGHT
var damage: float = 120.0

var _bounce_used: bool = false
var _consumed: bool = false
var _hit_ids: Dictionary = {}
var _icon_sprite: Sprite2D = null
var _fx_age: float = 0.0
var _fx_trail: Array[Vector2] = []

func _ready() -> void:
	add_to_group("sticker_projectile")
	collision_layer = 16
	collision_mask = ENEMY_COLLISION_MASK | TERRAIN_COLLISION_MASK
	monitoring = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_ensure_icon_sprite()
	_apply_visual_tint()

func setup(p_sticker_id: String, p_direction: Vector2, p_bounce_once: bool = false) -> void:
	sticker_id = p_sticker_id
	direction = p_direction.normalized() if p_direction != Vector2.ZERO else Vector2.RIGHT
	bounce_once = p_bounce_once
	rotation = direction.angle()
	_ensure_icon_sprite()
	_apply_visual_tint()

func _physics_process(delta: float) -> void:
	if _consumed:
		return
	_fx_age += delta
	if direction.length_squared() > 0.0:
		global_position += direction.normalized() * speed * delta
	if _icon_sprite != null:
		_icon_sprite.rotation += delta * 9.0
	_fx_trail.append(global_position)
	if _fx_trail.size() > 10:
		_fx_trail.pop_front()
	queue_redraw()
	life_time -= delta
	if life_time <= 0.0:
		_consume_self()

## 贴纸弹飞行表现：拖尾 + 按贴纸种类的专属轮廓（本地坐标 +X 为飞行方向）。
func _draw() -> void:
	if sticker_id.is_empty():
		return
	var c: Color = STICKER_COLORS.get(sticker_id, Color(0.92, 0.9, 0.84)) as Color
	# 拖尾（越靠近弹体越粗越实）
	var n: int = _fx_trail.size()
	for i: int in range(n):
		var lp: Vector2 = to_local(_fx_trail[i])
		var u: float = float(i + 1) / float(n + 1)
		var wobble: float = 1.0
		if sticker_id == "tape":
			wobble = 1.0 + 0.35 * sin(float(i) * 1.3 + _fx_age * 18.0)
		draw_circle(lp, lerpf(2.0, 12.0, u) * wobble, Color(c.r, c.g, c.b, u * 0.5))
	match sticker_id:
		"fire":
			# 火球：外焰 + 亮芯 + 向后舔出的火舌
			draw_circle(Vector2.ZERO, 16.0 + 1.8 * sin(_fx_age * 26.0), Color(1.0, 0.4, 0.22, 0.88))
			draw_circle(Vector2.ZERO, 10.5, Color(1.0, 0.86, 0.42, 0.96))
			draw_colored_polygon(PackedVector2Array([Vector2(-4, 0), Vector2(-30.0 - 8.0 * sin(_fx_age * 24.0), 0), Vector2(-6, 9)]), Color(1.0, 0.5, 0.2, 0.6))
			draw_colored_polygon(PackedVector2Array([Vector2(-4, 0), Vector2(-24.0, -7), Vector2(-6, -9)]), Color(1.0, 0.72, 0.32, 0.55))
		"spike":
			# 绿色尖刺镖
			draw_colored_polygon(PackedVector2Array([Vector2(24, 0), Vector2(-8, 9), Vector2(-3, 0), Vector2(-8, -9)]), Color(0.13, 0.11, 0.2, 0.85))
			draw_colored_polygon(PackedVector2Array([Vector2(21, 0), Vector2(-5, 6.5), Vector2(-1, 0), Vector2(-5, -6.5)]), c)
			draw_line(Vector2(-5, 0), Vector2(17, 0), Color(0.92, 1.0, 0.68, 0.9), 2.0, true)
			draw_line(Vector2(-18, 7), Vector2(-34, 7), Color(0.88, 1.0, 0.62, 0.75), 2.4, true)
			draw_line(Vector2(-16, -8), Vector2(-30, -8), Color(0.88, 1.0, 0.62, 0.6), 2.0, true)
		"staple":
			# 银青订书钉 Π 形本体 + 速度线
			for k: int in range(3):
				var ly: float = (float(k) - 1.0) * 8.0
				draw_line(Vector2(-22.0 - 6.0 * float(k), ly), Vector2(-40.0 - 8.0 * float(k), ly), Color(0.55, 0.9, 1.0, 0.7 - 0.16 * float(k)), 2.6, true)
			var bracket: PackedVector2Array = PackedVector2Array([Vector2(-6, -12), Vector2(14, -12), Vector2(14, 12), Vector2(-6, 12)])
			draw_polyline(bracket, Color(0.13, 0.11, 0.2, 0.9), 7.0, true)
			draw_polyline(bracket, Color(0.78, 0.86, 0.92, 0.98), 4.2, true)
			draw_polyline(bracket, Color(0.95, 1.0, 1.0, 0.92), 1.6, true)
			draw_circle(Vector2(15, -12), 2.6, Color(0.7, 0.95, 1.0, 0.95))
			draw_circle(Vector2(15, 12), 2.6, Color(0.7, 0.95, 1.0, 0.95))
			draw_arc(Vector2.ZERO, 20.0, -0.6, 0.6, 10, Color(0.55, 0.9, 1.0, 0.6), 2.4, true)
		"tape":
			# 黄色胶带飘带
			var ribbon: PackedVector2Array = PackedVector2Array()
			for i: int in range(10):
				var u2: float = float(i) / 9.0
				ribbon.append(Vector2(lerpf(-40.0, 8.0, u2), sin(u2 * 5.4 + _fx_age * 16.0) * 8.0 * (1.0 - u2 * 0.35)))
			draw_polyline(ribbon, Color(0.13, 0.11, 0.2, 0.7), 10.0, true)
			draw_polyline(ribbon, c, 6.5, true)
			draw_polyline(ribbon, Color(1.0, 0.95, 0.68, 0.9), 2.2, true)
			draw_colored_polygon(PackedVector2Array([Vector2(6, -9), Vector2(24, -6), Vector2(24, 6), Vector2(6, 9)]), Color(0.13, 0.11, 0.2, 0.8))
			draw_colored_polygon(PackedVector2Array([Vector2(8, -6.2), Vector2(22, -4), Vector2(22, 4), Vector2(8, 6.2)]), c)
		"magnet":
			# 粉红磁环 + 后掠磁力弧
			for k: int in range(2):
				draw_arc(Vector2(-6.0 - 9.0 * float(k), 0), 15.0 + 5.0 * float(k), -0.9, 0.9, 12, Color(1.0, 0.82, 0.86, 0.85 - 0.3 * float(k)), 3.0, true)
			draw_arc(Vector2.ZERO, 15.0, -PI * 0.5, PI * 0.5, 14, c, 5.0, true)
			draw_arc(Vector2.ZERO, 15.0, PI * 0.5, PI * 1.5, 14, Color(0.13, 0.11, 0.2, 0.8), 4.0, true)
			draw_line(Vector2(0, -19), Vector2(0, -10), Color(1.0, 0.82, 0.86, 0.95), 4.0, true)
			draw_line(Vector2(0, 19), Vector2(0, 10), Color(1.0, 0.82, 0.86, 0.95), 4.0, true)
		_:
			draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 20, Color(c.r, c.g, c.b, 0.85), 3.5, true)

func _on_body_entered(body: Node2D) -> void:
	if _consumed or body == null or not is_instance_valid(body):
		return
	var body_id: int = body.get_instance_id()
	if _hit_ids.has(body_id):
		return

	if _is_terrain(body):
		_hit_ids[body_id] = true
		_consume_self()
		return

	if not _is_enemy(body):
		return

	_hit_ids[body_id] = true
	if body.has_method("take_damage") and damage > 0.0:
		body.call("take_damage", damage)
	var still_alive: bool = not (body.has_method("is_dead") and bool(body.call("is_dead")))
	if still_alive and body.has_method("apply_sticker"):
		body.call("apply_sticker", sticker_id)
		if _upgrade_count("carbon_paper") > 0 and randf() < 0.25:
			body.call("apply_sticker", sticker_id)
	# 胶带弹命中会粘住敌人：减速 30%，持续 1.5 秒。
	if still_alive and sticker_id == "tape" and body.has_method("apply_slow"):
		body.call("apply_slow", 0.7, 1.5)
	_emit_events(&"sticker_projectile_hit", [sticker_id, body])

	# 穿透：还有剩余穿透次数时继续飞行，不消失（同一敌人不会重复命中）。
	if pierce > 0:
		pierce -= 1
		return

	if bounce_once and not _bounce_used:
		var next_target: Node2D = _find_bounce_target()
		if next_target != null:
			_bounce_used = true
			var new_dir: Vector2 = next_target.global_position - global_position
			direction = new_dir.normalized() if new_dir != Vector2.ZERO else -direction
			rotation = direction.angle()
			global_position += direction * 10.0
			return

	_consume_self()

func _find_bounce_target() -> Node2D:
	if not is_inside_tree():
		return null
	var best_target: Node2D = null
	var best_distance: float = bounce_search_radius
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if node == self or not is_instance_valid(node) or not (node is Node2D):
			continue
		if _hit_ids.has(node.get_instance_id()):
			continue
		var candidate: Node2D = node as Node2D
		if candidate.has_method("is_dead") and bool(candidate.call("is_dead")):
			continue
		var distance: float = candidate.global_position.distance_to(global_position)
		if distance > 1.0 and distance < best_distance:
			best_distance = distance
			best_target = candidate
	return best_target

func _consume_self() -> void:
	if _consumed:
		return
	_consumed = true
	queue_free()

func _is_enemy(body: Node2D) -> bool:
	if body.is_in_group("enemy"):
		return true
	if body is CollisionObject2D:
		return (((body as CollisionObject2D).collision_layer & ENEMY_COLLISION_MASK) != 0)
	return false

func _is_terrain(body: Node2D) -> bool:
	if body.is_in_group("terrain"):
		return true
	if body is CollisionObject2D:
		return (((body as CollisionObject2D).collision_layer & TERRAIN_COLLISION_MASK) != 0)
	return false

func _ensure_icon_sprite() -> void:
	if _icon_sprite != null and is_instance_valid(_icon_sprite):
		return
	_icon_sprite = get_node_or_null("IconSprite") as Sprite2D
	if _icon_sprite == null:
		_icon_sprite = Sprite2D.new()
		_icon_sprite.name = "IconSprite"
		_icon_sprite.scale = Vector2.ONE * 0.82
		add_child(_icon_sprite)
	var wb: Polygon2D = get_node_or_null("WhiteBorder") as Polygon2D
	var visual: Polygon2D = get_node_or_null("Visual") as Polygon2D
	if wb != null:
		wb.visible = false
	if visual != null:
		visual.visible = false

func _apply_visual_tint() -> void:
	if sticker_id.is_empty():
		return
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data == null or not game_data.has_method("get_sticker"):
		return
	var def: Resource = game_data.call("get_sticker", sticker_id) as Resource
	if def == null:
		return
	if _icon_sprite != null:
		_icon_sprite.texture = def.get("icon") as Texture2D
		_icon_sprite.rotation = 0.0
	var visual: Polygon2D = get_node_or_null("Visual") as Polygon2D
	if visual != null and visual.visible:
		var sticker_color: Variant = def.get("color")
		if sticker_color is Color:
			visual.color = sticker_color as Color

func _upgrade_count(effect_id: String) -> int:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_meta("upgrade_effects"):
		var counters: Variant = run_state.get_meta("upgrade_effects")
		if counters is Dictionary:
			return int((counters as Dictionary).get(effect_id, 0))
	return 0

func _emit_events(event_name: StringName, args: Array) -> void:
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	if not events_node.has_signal(event_name):
		var arg_names: Array = []
		for i: int in range(args.size()):
			arg_names.append("arg_%d" % i)
		events_node.add_user_signal(String(event_name), arg_names)
	events_node.callv("emit_signal", [event_name] + args)
