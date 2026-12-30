class_name EnemyBase
extends CharacterBody2D
## 敌人基类：血量、贴纸叠层（满 3 层触发组合并清空）、受击与死亡信号。

signal died(enemy: Node, glue_value: int)

const BulletScene: PackedScene = preload("res://scenes/projectiles/enemy_bullet.tscn")
const EnemyStatusFxScript = preload("res://scripts/fx/enemy_status_fx.gd")

const MAX_STICKER_LAYERS: int = 3
const BURN_TICK_INTERVAL: float = 0.5
const KNOCKBACK_DECAY: float = 900.0

@export var max_hp: float = 2400.0
@export var hp: float = 2400.0
var sticker_layers: Array[String] = []

# 组合/状态效果计时与标记
var burn_remaining: float = 0.0
var burn_dps: float = 0.0
var root_remaining: float = 0.0
var sticky_remaining: float = 0.0
var stun_remaining: float = 0.0
## 钉死（staple x3 组合）：表现上钉住敌人；同时照旧套用定身，数值与旧版一致。
var pin_remaining: float = 0.0
var armor_broken: bool = false
var damage_taken_mult: float = 1.0
var last_combo_ids: Array[String] = []

# 基础与兼容参数
@export var speed: float = 90.0
@export var contact_damage: float = 1.0
@export var glue_value: int = 1
var visual_color: Color = Color("#3d5a80")
var body_radius: float = 16.0
## 血条半宽（随怪物放大到 1.5 倍：默认 30，Boss 更宽）
@export var hp_bar_half_width: float = 30.0

var _knockback: Vector2 = Vector2.ZERO
var _burn_tick: float = 0.0
var _slow_mult: float = 1.0
var _slow_left: float = 0.0
var _contact_cd: float = 0.0
var _dead: bool = false
var _hit_flash: float = 0.0
var _overhead_node: Node2D = null
var _hp_fill: Polygon2D = null
var _layer_icons_root: Node2D = null
var _layers_dirty: bool = true

func _ready() -> void:
	add_to_group("enemy")
	collision_layer = 2
	collision_mask = 32 | 1 | 2 # 地形 + 玩家 + 其他敌人：防止怪物叠成一坨或穿进玩家身体
	hp = max_hp
	_apply_visual()
	_ensure_overhead()
	_ensure_status_fx()
	_layers_dirty = true

func _physics_process(delta: float) -> void:
	if _dead:
		return
	_contact_cd = maxf(0.0, _contact_cd - delta)
	_update_status_timers(delta)
	if _dead:
		return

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

func apply_sticker(id: String) -> void:
	if _dead:
		return
	sticker_layers.append(id)
	_layers_dirty = true
	_emit_events(&"enemy_sticker_applied", [self, id])
	if sticker_layers.size() >= MAX_STICKER_LAYERS:
		var layers_snapshot: Array[String] = sticker_layers.duplicate()
		sticker_layers.clear()
		_layers_dirty = true
		StickerCombos.resolve(self, layers_snapshot)

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, from_dot: bool = false) -> void:
	if _dead:
		return
	var final_damage: float = maxf(0.0, amount) * damage_taken_mult
	hp = maxf(0.0, hp - final_damage)
	_hit_flash = 0.1 if not from_dot else 0.05
	if not from_dot:
		_knockback += knockback
	_emit_events(&"enemy_damaged", [self, final_damage])
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node != null and events_node.has_signal("damage_dealt"):
		events_node.emit_signal("damage_dealt", final_damage, global_position)
	# 打击感反馈（纯表现）：非持续伤害命中时通知 Main 做顿帧/震屏/冲击星。
	if not from_dot and events_node != null and events_node.has_signal("hit_impact"):
		var heavy_hit: bool = final_damage >= 420.0 or knockback.length() > 300.0
		events_node.emit_signal("hit_impact", global_position, final_damage, heavy_hit)
	if hp <= 0.0:
		_die()

func apply_burn(dps: float = 160.0, duration: float = 2.0) -> void:
	if _dead:
		return
	burn_dps = maxf(burn_dps, dps)
	burn_remaining = maxf(burn_remaining, duration)
	_burn_tick = minf(_burn_tick, 0.5) if _burn_tick > 0.0 else 0.25

func apply_root(duration: float) -> void:
	if _dead:
		return
	root_remaining = maxf(root_remaining, duration)

func apply_stick(duration: float) -> void:
	if _dead:
		return
	sticky_remaining = maxf(sticky_remaining, duration)
	root_remaining = maxf(root_remaining, duration)

func apply_stun(duration: float) -> void:
	if _dead:
		return
	stun_remaining = maxf(stun_remaining, duration)

## 钉死状态：与定身同样的行动封锁，额外记录 pin_remaining 供状态表现层绘制银钉。
func apply_pin(duration: float) -> void:
	if _dead:
		return
	pin_remaining = maxf(pin_remaining, duration)
	apply_root(duration)

func apply_armor_break(bonus: float = 0.5) -> void:
	if _dead:
		return
	armor_broken = true
	damage_taken_mult = maxf(damage_taken_mult, 1.0 + bonus)

func apply_knockback(force: Vector2) -> void:
	if _dead:
		return
	_knockback += force

func apply_slow(factor: float, duration: float) -> void:
	if _dead:
		return
	_slow_mult = minf(_slow_mult, clampf(factor, 0.2, 1.0))
	_slow_left = maxf(_slow_left, duration)

func is_rooted() -> bool:
	return root_remaining > 0.0 or sticky_remaining > 0.0

func is_stunned() -> bool:
	return stun_remaining > 0.0

func is_dead() -> bool:
	return _dead

func apply_page_scaling(hp_mult: float, damage_mult: float = 1.0) -> void:
	max_hp *= hp_mult
	hp = max_hp
	contact_damage *= damage_mult

func _update_status_timers(delta: float) -> void:
	_hit_flash = maxf(0.0, _hit_flash - delta)
	if root_remaining > 0.0:
		root_remaining = maxf(0.0, root_remaining - delta)
	if sticky_remaining > 0.0:
		sticky_remaining = maxf(0.0, sticky_remaining - delta)
	if stun_remaining > 0.0:
		stun_remaining = maxf(0.0, stun_remaining - delta)
	if pin_remaining > 0.0:
		pin_remaining = maxf(0.0, pin_remaining - delta)
	if _slow_left > 0.0:
		_slow_left -= delta
		if _slow_left <= 0.0:
			_slow_mult = 1.0
	if burn_remaining > 0.0:
		burn_remaining = maxf(0.0, burn_remaining - delta)
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = BURN_TICK_INTERVAL
			take_damage(burn_dps * BURN_TICK_INTERVAL, Vector2.ZERO, true)
		if burn_remaining <= 0.0:
			burn_dps = 0.0
	_update_overhead_visuals()

func _apply_visual() -> void:
	var visual: Polygon2D = get_node_or_null("Visual") as Polygon2D
	if visual != null:
		visual.color = visual_color
		visual.scale = Vector2.ONE * (body_radius / 16.0)
	var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape != null and collision_shape.shape is CircleShape2D:
		var circle: CircleShape2D = (collision_shape.shape as CircleShape2D).duplicate() as CircleShape2D
		circle.radius = body_radius
		collision_shape.shape = circle

func _ensure_overhead() -> void:
	if _overhead_node != null and is_instance_valid(_overhead_node):
		return
	_overhead_node = get_node_or_null("Overhead") as Node2D
	if _overhead_node == null:
		_overhead_node = Node2D.new()
		_overhead_node.name = "Overhead"
		_overhead_node.z_index = 12
		add_child(_overhead_node)

	var bg: Polygon2D = Polygon2D.new()
	bg.name = "HpBarBg"
	bg.color = Color(0.14, 0.12, 0.2, 0.78)
	bg.polygon = _rect_points(Vector2(-hp_bar_half_width, 0), Vector2(hp_bar_half_width, 7))
	_overhead_node.add_child(bg)

	_hp_fill = Polygon2D.new()
	_hp_fill.name = "HpBarFill"
	_hp_fill.color = Color(0.95, 0.36, 0.34, 1.0)
	_hp_fill.polygon = _rect_points(Vector2(-hp_bar_half_width + 1.5, 1.5), Vector2(hp_bar_half_width - 1.5, 5.5))
	_overhead_node.add_child(_hp_fill)

	_layer_icons_root = Node2D.new()
	_layer_icons_root.name = "LayerIcons"
	_overhead_node.add_child(_layer_icons_root)

func _ensure_status_fx() -> void:
	if get_node_or_null("StatusFx") != null:
		return
	var fx: Node2D = EnemyStatusFxScript.new() as Node2D
	if fx == null:
		return
	fx.name = "StatusFx"
	add_child(fx)

func _update_overhead_visuals() -> void:
	if _overhead_node == null or not is_instance_valid(_overhead_node):
		_ensure_overhead()
	if _overhead_node == null:
		return
	_overhead_node.position = Vector2(0.0, -body_radius - 32.0)
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	if _hp_fill != null:
		_hp_fill.scale = Vector2(maxf(0.001, ratio), 1.0)
		_hp_fill.visible = ratio < 0.999 and ratio > 0.0
	var bg: Polygon2D = _overhead_node.get_node_or_null("HpBarBg") as Polygon2D
	if bg != null:
		bg.visible = ratio < 0.999 and ratio > 0.0

	var sprite: AnimatedSprite2D = get_node_or_null("Sprite") as AnimatedSprite2D
	if sprite != null:
		sprite.modulate = Color(1.65, 1.55, 1.45, 1.0) if _hit_flash > 0.0 else Color.WHITE
		if is_rooted():
			sprite.modulate = Color(1.15, 1.1, 0.7, 1.0)
		elif burn_remaining > 0.0 and _hit_flash <= 0.0:
			sprite.modulate = Color(1.2, 0.85, 0.7, 1.0)

	if _layers_dirty and _layer_icons_root != null:
		_layers_dirty = false
		for child: Node in _layer_icons_root.get_children():
			_layer_icons_root.remove_child(child)
			child.queue_free()
		var gd: Node = get_node_or_null(^"/root/GameData")
		if gd == null or not gd.has_method("get_sticker"):
			return
		var count: int = mini(sticker_layers.size(), 4)
		for i: int in range(count):
			var def: Resource = gd.call("get_sticker", sticker_layers[i]) as Resource
			if def == null:
				continue
			var icon_tex: Texture2D = def.get("icon") as Texture2D
			if icon_tex == null:
				continue
			var s := Sprite2D.new()
			s.texture = icon_tex
			s.scale = Vector2.ONE * 0.64
			s.position = Vector2((float(i) - float(count - 1) * 0.5) * 21.0, -13.0)
			_layer_icons_root.add_child(s)

func _rect_points(p0: Vector2, p1: Vector2) -> PackedVector2Array:
	return PackedVector2Array([p0, Vector2(p1.x, p0.y), p1, Vector2(p0.x, p1.y)])

func fire_bullet(direction: Vector2, bullet_damage: float, bullet_speed: float = 260.0, slow_factor: float = 1.0, slow_duration: float = 0.0) -> void:
	if _dead or direction.length_squared() < 0.001 or not is_inside_tree():
		return
	var container: Node = get_tree().get_first_node_in_group("projectile_container")
	if container == null:
		container = get_parent()
	if container == null:
		return
	var bullet: Node2D = BulletScene.instantiate() as Node2D
	if bullet == null:
		return
	container.add_child(bullet)
	var dir: Vector2 = direction.normalized()
	bullet.global_position = global_position + dir * (body_radius + 10.0)
	if bullet.has_method("setup"):
		bullet.call("setup", dir, bullet_damage, bullet_speed, slow_factor, slow_duration)

func _die() -> void:
	if _dead:
		return
	_dead = true
	sticker_layers.clear()
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("register_kill"):
		run_state.call("register_kill")
	died.emit(self, glue_value)
	_emit_events(&"enemy_died", [self])
	queue_free()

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
