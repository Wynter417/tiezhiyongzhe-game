extends "res://scripts/enemies/enemy_base.gd"
## 新 Boss 共用基类：阶段编号与显示名/横幅文案接口、玩家查找、地面预警环绘制与区域容器定位。
## 大 Boss 统一使用四位数血量、三阶段、独立招式与阶段横幅；HUD Boss 条通过 get_boss_display_name / get_phase_display_name 动态显示。

const ENEMY_ATTACK_COLLISION_LAYER: int = 8
const PLAYER_COLLISION_MASK: int = 1

var phase_number: int = 1

func get_phase_number() -> int:
	return phase_number

func get_boss_display_name() -> String:
	return "Boss"

func get_phase_display_name() -> String:
	return "P%d" % phase_number

func get_phase_banner_text(_new_phase: int) -> String:
	return ""

func _emit_boss_phase_changed(new_phase: int, old_phase: int) -> void:
	if not is_inside_tree():
		return
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	if not events_node.has_signal("boss_phase_changed"):
		events_node.add_user_signal("boss_phase_changed", ["new_phase", "old_phase"])
	events_node.emit_signal("boss_phase_changed", new_phase, old_phase)

func _get_player_node() -> Node2D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Node2D

func _velocity_toward(player_node: Node2D, move_speed: float) -> Vector2:
	if player_node == null:
		return Vector2.ZERO
	var to_player: Vector2 = player_node.global_position - global_position
	if to_player.length() <= 3.0:
		return Vector2.ZERO
	return to_player.normalized() * move_speed

func _make_ring_polygon(radius: float, sides: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(sides):
		var angle: float = TAU * float(i) / float(sides)
		points.append(Vector2.from_angle(angle) * radius)
	return points

## 地面预警/区域节点（纸面之上、Boss 之下）：root 含 Fill（半透明填充）与 Ring（描边环），调用方负责加入区域容器并定位。
func _make_ground_ring(radius: float, fill_color: Color, border_color: Color, border_width: float = 4.0, sides: int = 32) -> Node2D:
	var root: Node2D = Node2D.new()
	var fill: Polygon2D = Polygon2D.new()
	fill.name = "Fill"
	fill.color = fill_color
	fill.polygon = _make_ring_polygon(radius, sides)
	root.add_child(fill)
	var ring: Line2D = Line2D.new()
	ring.name = "Ring"
	ring.width = border_width
	ring.default_color = border_color
	ring.closed = true
	ring.points = _make_ring_polygon(radius, sides)
	root.add_child(ring)
	return root

## 场地危害/预警视觉的容器：优先用本房间的 Projectiles，其次全局 projectile_container，最后退回父节点。
func _zone_container() -> Node:
	if is_inside_tree():
		var p: Node = get_parent()
		if p != null:
			var grand: Node = p.get_parent()
			if grand != null:
				var proj: Node = grand.get_node_or_null("Projectiles")
				if proj != null:
					return proj
		var in_group: Node = get_tree().get_first_node_in_group("projectile_container")
		if in_group != null:
			return in_group
	return get_parent()

## 把场地预警/区域视觉挂到容器（节点自身仍由各 Boss 脚本直接定位与计时）。
func _attach_zone_node(node: Node2D, world_pos: Vector2) -> bool:
	var container: Node = _zone_container()
	if container == null or node == null:
		node.queue_free()
		return false
	container.add_child(node)
	node.global_position = world_pos
	return true

func _clamp_arena(pos: Vector2, margin_x: float = 120.0, margin_y: float = 110.0) -> Vector2:
	return Vector2(clampf(pos.x, margin_x, 1280.0 - margin_x), clampf(pos.y, margin_y, 720.0 - margin_y))