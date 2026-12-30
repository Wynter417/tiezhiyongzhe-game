class_name StickerCombos
extends RefCounted
## 贴纸组合结算：敌人满 3 层贴纸时由 EnemyBase 调用 resolve(enemy, layers)。
## layers 顺序约定：index 0 为底层，最后一个元素为顶层。

const FIRE_BURN_DURATION: float = 2.0
const FIRE_BURN_DPS: float = 160.0
const FIRE_EXPLOSION_RADIUS: float = 110.0
const FIRE_EXPLOSION_DAMAGE: float = 320.0

const TAPE_ROOT_DURATION: float = 2.0
const TAPE_INFECT_RADIUS: float = 140.0

const SPIKE_ARMOR_BONUS: float = 0.5

const MIXED_ROOT_DURATION: float = 2.0

const HEAVY_KNOCKBACK_FORCE: float = 320.0
const HEAVY_STUN_DURATION: float = 0.5

const STAPLE_PIN_DURATION: float = 2.5
const STAPLE_PIN_DAMAGE: float = 480.0
const MAGNET_VORTEX_RADIUS: float = 220.0
const MAGNET_VORTEX_PULL: float = 300.0
const MAGNET_VORTEX_DAMAGE: float = 240.0

static func resolve(enemy: Node, layers: Array) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var typed_layers: Array[String] = []
	for item: Variant in layers:
		typed_layers.append(str(item))
	if typed_layers.is_empty():
		return

	var triggered: Array[String] = []

	# 三个 x3 组合（全同种），与下面的底层/顶层组合在首尾同异上天然互斥。
	if _is_all_stickers(typed_layers, "fire"):
		_apply_fire_burst(enemy)
		triggered.append("fire_x3")
	elif _is_all_stickers(typed_layers, "tape"):
		_apply_tape_snare(enemy)
		triggered.append("tape_x3")
	elif _is_all_stickers(typed_layers, "spike"):
		_apply_armor_break(enemy)
		triggered.append("spike_x3")
	elif _is_all_stickers(typed_layers, "staple"):
		_apply_staple_pin(enemy)
		triggered.append("staple_x3")
	elif _is_all_stickers(typed_layers, "magnet"):
		_apply_magnet_vortex(enemy)
		triggered.append("magnet_x3")
	else:
		if _matches_bottom_top(typed_layers, "fire", "tape"):
			_apply_stick_and_burn(enemy)
			triggered.append("fire_tape")
		elif _matches_bottom_top(typed_layers, "spike", "tape"):
			_apply_root_and_armor_break(enemy)
			triggered.append("spike_tape")

	# 含 heavy 时额外叠加击退 + 眩晕 0.5s（即使与其他组合同时满足也生效）。
	if typed_layers.has("heavy"):
		_apply_heavy_knockback_stun(enemy)
		triggered.append("heavy")

	if _has_property(enemy, "last_combo_ids"):
		enemy.set("last_combo_ids", triggered)

	var event_pos: Vector2 = Vector2.ZERO
	if enemy is Node2D:
		event_pos = (enemy as Node2D).global_position
	for combo_id: String in triggered:
		_emit_combo_event(&"combo_triggered", [combo_id, event_pos])

static func _is_all_stickers(layers: Array[String], sticker_id: String) -> bool:
	if layers.size() < 3:
		return false
	for id: String in layers:
		if id != sticker_id:
			return false
	return true

static func _matches_bottom_top(layers: Array[String], bottom_id: String, top_id: String) -> bool:
	if layers.size() < 2:
		return false
	return layers[0] == bottom_id and layers[layers.size() - 1] == top_id

## fire x3：范围爆炸 + 灼烧 2s。
static func _apply_fire_burst(enemy: Node) -> void:
	var center: Vector2 = Vector2.ZERO
	if enemy is Node2D:
		center = (enemy as Node2D).global_position

	# 主目标施加灼烧 2s；若后续爆炸致死也不会影响已挂灼烧结算。
	if enemy.has_method("apply_burn"):
		enemy.call("apply_burn", FIRE_BURN_DPS, FIRE_BURN_DURATION)

	var targets: Array[Node2D] = _get_nearby_enemies(center, FIRE_EXPLOSION_RADIUS)
	var hit_ids: Dictionary = {}
	for target: Node2D in targets:
		if target == null or not is_instance_valid(target):
			continue
		hit_ids[target.get_instance_id()] = true
		if target.has_method("take_damage"):
			target.call("take_damage", FIRE_EXPLOSION_DAMAGE)
	# 未入树的测试目标不在 group 内时，主目标同样结算一次爆炸伤害。
	if not hit_ids.has(enemy.get_instance_id()) and enemy.has_method("take_damage"):
		enemy.call("take_damage", FIRE_EXPLOSION_DAMAGE)

## tape x3：定身 2s，传染相邻敌人。
static func _apply_tape_snare(enemy: Node) -> void:
	if enemy.has_method("apply_root"):
		enemy.call("apply_root", TAPE_ROOT_DURATION)
	var center: Vector2 = Vector2.ZERO
	if enemy is Node2D:
		center = (enemy as Node2D).global_position
	for neighbor: Node2D in _get_nearby_enemies(center, TAPE_INFECT_RADIUS):
		if neighbor == null or not is_instance_valid(neighbor) or neighbor == enemy:
			continue
		if neighbor.has_method("apply_root"):
			neighbor.call("apply_root", TAPE_ROOT_DURATION)

## spike x3：破甲，受击伤害 +50%。
static func _apply_armor_break(enemy: Node) -> void:
	if enemy.has_method("apply_armor_break"):
		enemy.call("apply_armor_break", SPIKE_ARMOR_BONUS)
	else:
		enemy.set("armor_broken", true)
		enemy.set("damage_taken_mult", 1.0 + SPIKE_ARMOR_BONUS)

## staple x3：把敌人钉死在原地 2.5 秒，并立即造成 480 点伤害。
static func _apply_staple_pin(enemy: Node) -> void:
	# 钉死：与旧版一致地封锁行动（apply_pin 内部仍调用 apply_root），额外点亮银钉表现。
	if enemy.has_method("apply_pin"):
		enemy.call("apply_pin", STAPLE_PIN_DURATION)
	elif enemy.has_method("apply_root"):
		enemy.call("apply_root", STAPLE_PIN_DURATION)
	if enemy.has_method("take_damage"):
		enemy.call("take_damage", STAPLE_PIN_DAMAGE)

## magnet x3：以目标为中心产生磁力漩涡，把半径 220 内的其他敌人拉向中心，并各造成 240 点范围伤害。
static func _apply_magnet_vortex(enemy: Node) -> void:
	if not (enemy is Node2D):
		if enemy.has_method("take_damage"):
			enemy.call("take_damage", MAGNET_VORTEX_DAMAGE)
		return
	var center: Vector2 = (enemy as Node2D).global_position
	var hit_ids: Dictionary = {}
	for target: Node2D in _get_nearby_enemies(center, MAGNET_VORTEX_RADIUS):
		if target == null or not is_instance_valid(target):
			continue
		hit_ids[target.get_instance_id()] = true
		if target != enemy and target.has_method("apply_knockback"):
			var pull_dir: Vector2 = center - target.global_position
			if pull_dir.length_squared() > 1.0:
				target.call("apply_knockback", pull_dir.normalized() * MAGNET_VORTEX_PULL)
		if target.has_method("take_damage"):
			target.call("take_damage", MAGNET_VORTEX_DAMAGE)
	if not hit_ids.has(enemy.get_instance_id()) and enemy.has_method("take_damage"):
		enemy.call("take_damage", MAGNET_VORTEX_DAMAGE)

## 底层 fire + 顶层 tape：粘住并灼烧。
static func _apply_stick_and_burn(enemy: Node) -> void:
	if enemy.has_method("apply_stick"):
		enemy.call("apply_stick", MIXED_ROOT_DURATION)
	elif enemy.has_method("apply_root"):
		enemy.call("apply_root", MIXED_ROOT_DURATION)
	if enemy.has_method("apply_burn"):
		enemy.call("apply_burn", FIRE_BURN_DPS, FIRE_BURN_DURATION)

## 底层 spike + 顶层 tape：定身并破甲。
static func _apply_root_and_armor_break(enemy: Node) -> void:
	if enemy.has_method("apply_root"):
		enemy.call("apply_root", TAPE_ROOT_DURATION)
	_apply_armor_break(enemy)

## 含 heavy：击退 + 眩晕 0.5s（击退方向默认远离最近玩家）。
static func _apply_heavy_knockback_stun(enemy: Node) -> void:
	var push_dir: Vector2 = Vector2.UP
	var tree: SceneTree = _get_scene_tree()
	if tree != null and enemy is Node2D:
		var player: Node = tree.get_first_node_in_group("player")
		if player is Node2D:
			var diff: Vector2 = (enemy as Node2D).global_position - (player as Node2D).global_position
			if diff.length_squared() > 0.01:
				push_dir = diff.normalized()
	if enemy.has_method("apply_knockback"):
		enemy.call("apply_knockback", push_dir * HEAVY_KNOCKBACK_FORCE)
	if enemy.has_method("apply_stun"):
		enemy.call("apply_stun", HEAVY_STUN_DURATION)

static func _get_nearby_enemies(center: Vector2, radius: float) -> Array[Node2D]:
	var result: Array[Node2D] = []
	var tree: SceneTree = _get_scene_tree()
	if tree == null:
		return result
	for node: Node in tree.get_nodes_in_group("enemy"):
		if node is Node2D and is_instance_valid(node):
			var node_2d: Node2D = node as Node2D
			if node_2d.global_position.distance_to(center) <= radius:
				result.append(node_2d)
	return result

static func _get_scene_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _has_property(target: Object, property_name: String) -> bool:
	if target == null:
		return false
	for property_info: Dictionary in target.get_property_list():
		if str(property_info.get("name", "")) == property_name:
			return true
	return false

static func _emit_combo_event(event_name: StringName, args: Array) -> void:
	var tree: SceneTree = _get_scene_tree()
	if tree == null:
		return
	var events_node: Node = tree.root.get_node_or_null("Events")
	if events_node == null:
		return
	if not events_node.has_signal(event_name):
		events_node.add_user_signal(String(event_name), ["combo_id", "position"])
	events_node.callv("emit_signal", [event_name] + args)
