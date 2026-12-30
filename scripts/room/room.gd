extends Node2D
## 单个房间：按页码与房内序号（1..5）生成敌人，用 Group "enemies" 统计存活。
## 清敌 -> 开门 -> 通过 Events.room_cleared 通知外部（不直接引用 RoomManager）。

signal room_cleared
signal door_opened
signal door_entered
## 玩家站进传送门范围并按 F（interact）后发出：由 RoomManager 负责推进下一房 / 下一页 / 通关结算。
signal portal_entered

const PortalFxScript = preload("res://scripts/room/portal_fx.gd")

const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const TapeScene: PackedScene = preload("res://scenes/enemies/tape_mob.tscn")
const BossScene: PackedScene = preload("res://scenes/enemies/boss_eraser.tscn")
const BossWhiteoutScene: PackedScene = preload("res://scenes/enemies/boss_whiteout.tscn")
const BossStaplerScene: PackedScene = preload("res://scenes/enemies/boss_stapler.tscn")
const BossTapeScene: PackedScene = preload("res://scenes/enemies/boss_tape.tscn")
const StapleScene: PackedScene = preload("res://scenes/enemies/staple_mob.tscn")
const PaperballScene: PackedScene = preload("res://scenes/enemies/paperball_mob.tscn")
const CorrectionScene: PackedScene = preload("res://scenes/enemies/correction_mob.tscn")
const GluePickupScene: PackedScene = preload("res://scenes/pickups/glue_pickup.tscn")

const ROOMS_PER_PAGE: int = 5
const ENEMY_GROUP: StringName = &"enemies"
const BASE_MAX_LAYERS: int = 4
const MAX_PLAYER_GROUP: StringName = &"player"
const EVENTS_PATH: NodePath = ^"/root/Events"
const RUN_STATE_PATH: NodePath = ^"/root/RunState"

const DOOR_POSITION: Vector2 = Vector2(1176.0, 360.0)
## 传送门交互半径：玩家中心进入该范围显示「按 F …」提示并允许交互。
const PORTAL_INTERACT_RADIUS: float = 84.0
const PICKUP_MAGNET_RADIUS: float = 165.0
const PICKUP_MAGNET_SPEED: float = 360.0
const PLAYER_SPAWN_POSITION: Vector2 = Vector2(170.0, 360.0)

enum State {
	IDLE,
	FIGHTING,
	CLEARED,
}

var page_number: int = 1
var room_in_page: int = 1
var state: State = State.IDLE
var door_open: bool = false
## 传送门状态：清房 + 选完升级后由 RoomManager 调 show_portal() 激活。
var portal_active: bool = false
var portal_prompt_visible: bool = false
var portal_action_text: String = ""
var portal_title_text: String = ""
var last_special_kind: String = ""
## 最近一次特殊房实际出场的 Boss id（eraser / whiteout / stapler / tape；精英房为空串）。
var last_boss_id: String = ""
var special_room_kind: String = "boss"
var page_rules: Dictionary = {}

var _enemies_container: Node2D = null
var _projectiles_container: Node2D = null
var _pickups_container: Node2D = null
var _player_node: Node2D = null
var _door: Area2D = null
var _portal_fx: Node2D = null
var _portal_consumed: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawned_any_enemy: bool = false
var _glue_pull_fx_cd: float = 0.0

func _ready() -> void:
	# RoomManager 为 ALWAYS（便于暂停期接收信号推进流程），房间内部所有角色/弹幕必须可暂停。
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()
	_ensure_containers()
	_ensure_door()
	_refresh_player_ref()
	_tag_existing_enemies()

func _physics_process(delta: float) -> void:
	_update_pickup_magnet(delta)
	_update_portal_interaction()
	if state != State.FIGHTING or not _spawned_any_enemy:
		return
	if get_alive_enemies().is_empty():
		_handle_room_cleared()

func load_room(p_page_number: int, p_room_in_page: int, rules: Dictionary = {}) -> void:
	_ensure_containers()
	_ensure_door()
	_refresh_player_ref()

	page_number = maxi(1, p_page_number)
	room_in_page = clampi(p_room_in_page, 1, ROOMS_PER_PAGE)
	page_rules = rules.duplicate(true)
	_apply_page_theme()
	last_special_kind = ""
	last_boss_id = ""
	state = State.FIGHTING
	door_open = false
	portal_active = false
	portal_prompt_visible = false
	portal_action_text = ""
	portal_title_text = ""
	_portal_consumed = false
	_spawned_any_enemy = false

	_clear_container(_enemies_container)
	_clear_container(_projectiles_container)
	_clear_container(_pickups_container)
	_set_door_node_active(false)
	_set_run_state_room_cleared(false)
	_reset_player_position_for_room()

	if room_in_page == ROOMS_PER_PAGE:
		_spawn_special_room()
	else:
		_spawn_normal_room()

	apply_page_rules(page_rules)
	_spawned_any_enemy = true

func start_page() -> void:
	load_room(page_number, room_in_page, page_rules)

## 按“本局种子 + 页码”切换地图模板（每局洗牌，6 套轮内不重复）并在四周边缘重排小环境装饰（纯装饰不碰撞）。
func _apply_page_theme() -> void:
	var page_node: Node = get_node_or_null("Page")
	if page_node != null and page_node.has_method("apply_page"):
		page_node.call("apply_page", page_number, int(page_rules.get("run_seed", RoomTheme.DEFAULT_RUN_SEED)))

func get_alive_enemies() -> Array[Node]:
	_tag_existing_enemies()
	var result: Array[Node] = []
	if not is_inside_tree():
		return result
	for node: Node in get_tree().get_nodes_in_group(ENEMY_GROUP):
		if _is_alive_enemy_in_room(node):
			result.append(node)
	return result

func get_alive_enemy_count() -> int:
	return get_alive_enemies().size()

func is_cleared() -> bool:
	return state == State.CLEARED

func is_special_room() -> bool:
	return room_in_page == ROOMS_PER_PAGE

func is_door_open() -> bool:
	return door_open

func set_door_open(opened: bool) -> void:
	if not opened:
		door_open = false
		portal_active = false
		portal_prompt_visible = false
		_set_door_node_active(false)
		return
	open_door()

## 清房后调用：只记录清房状态并发 door_opened，不再直接显示可交互门；
## 真正的纸页传送门要等玩家选完升级后由 RoomManager 调 show_portal() 生成。
func open_door() -> void:
	if state == State.FIGHTING:
		state = State.CLEARED
	if door_open:
		return
	door_open = true
	_set_run_state_room_cleared(true)
	door_opened.emit()

# ============================== 传送门（选完升级后出现，按 F 交互） ==============================

func show_portal(action_text: String = "进入下一房", title_text: String = "下一房传送门") -> void:
	_ensure_door()
	portal_active = true
	_portal_consumed = false
	portal_action_text = action_text
	portal_title_text = title_text
	portal_prompt_visible = false
	_set_door_node_active(true)
	_update_portal_interaction()

func hide_portal() -> void:
	portal_active = false
	portal_prompt_visible = false
	_portal_consumed = false
	_set_door_node_active(false)

func is_portal_active() -> bool:
	return portal_active

func is_portal_prompt_visible() -> bool:
	return portal_prompt_visible

func get_portal_action_text() -> String:
	return portal_action_text

func get_portal_title_text() -> String:
	return portal_title_text

func get_portal_fx() -> Node2D:
	return _portal_fx

func is_player_near_portal() -> bool:
	return _is_player_near_portal()

## 玩家在传送门范围内按下 F（interact）时触发；也供测试与脚本直接调用。单次生效。
func trigger_portal_enter() -> bool:
	if not portal_active or _portal_consumed:
		return false
	_portal_consumed = true
	portal_active = false
	portal_prompt_visible = false
	_set_door_node_active(false)
	portal_entered.emit()
	_emit_events(&"portal_entered", [], [])
	return true

func _update_portal_interaction() -> void:
	if not portal_active:
		if portal_prompt_visible:
			portal_prompt_visible = false
			if _portal_fx != null and is_instance_valid(_portal_fx) and _portal_fx.has_method("set_prompt_visible"):
				_portal_fx.call("set_prompt_visible", false)
		return
	var near: bool = _is_player_near_portal()
	if portal_prompt_visible != near:
		portal_prompt_visible = near
		if _portal_fx != null and is_instance_valid(_portal_fx) and _portal_fx.has_method("set_prompt_visible"):
			_portal_fx.call("set_prompt_visible", near)
	if near and not _portal_consumed and is_inside_tree() and Input.is_action_just_pressed("interact"):
		trigger_portal_enter()

func _is_player_near_portal() -> bool:
	if _player_node == null or not is_instance_valid(_player_node):
		_refresh_player_ref()
	if _player_node == null or not is_instance_valid(_player_node):
		return false
	return _player_node.global_position.distance_to(DOOR_POSITION) <= PORTAL_INTERACT_RADIUS

func apply_page_rules(new_rules: Dictionary) -> void:
	for key: Variant in new_rules.keys():
		page_rules[key] = new_rules[key]
	var speed_mult: float = maxf(0.05, float(page_rules.get("enemy_speed_mult", 1.0)))
	for enemy: Node in get_alive_enemies():
		_apply_speed_mult_to_enemy(enemy, speed_mult)

func get_page_rules() -> Dictionary:
	return page_rules.duplicate(true)

func _spawn_normal_room() -> void:
	var count: int = int(page_rules.get("room_enemy_count", 3 + room_in_page))
	count = maxi(2, count + int(page_rules.get("enemy_count_bonus", 0)))
	for i: int in range(count):
		var scene: PackedScene = _pick_normal_enemy_scene()
		_spawn_enemy(scene, _random_spawn_position(), false)

func _spawn_special_room() -> void:
	var kind: String = str(page_rules.get("special_room_kind", special_room_kind))
	last_special_kind = kind
	if kind == "none":
		_spawn_normal_room()
		return
	if kind == "elite":
		var elite_scene: PackedScene = EraserScene if page_number < 3 else TapeScene
		var elite_node: Node = _spawn_enemy(elite_scene, Vector2(640.0, 180.0), false)
		if elite_node != null:
			elite_node.add_to_group("elite")
			elite_node.set_meta("is_elite", true)
			elite_node.set_meta("elite_multiplier", 2.5)
			_scale_enemy_hp(elite_node, 2.5)
			if elite_node is Node2D:
				(elite_node as Node2D).scale = Vector2.ONE * 1.3
		var minions: int = 2 + mini(2, page_number)
		for i: int in range(minions):
			_spawn_enemy(InkBlobScene, _random_spawn_position(), false)
	else:
		var boss_id: String = str(page_rules.get("boss_id", "eraser"))
		last_boss_id = boss_id
		_spawn_enemy(_boss_scene_for_id(boss_id), Vector2(640.0, 150.0), false)
		var minions: int = 1 + mini(3, page_number)
		for i: int in range(minions):
			_spawn_enemy(InkBlobScene, _random_spawn_position(), false)

func _boss_scene_for_id(boss_id: String) -> PackedScene:
	match boss_id:
		"whiteout":
			return BossWhiteoutScene
		"stapler":
			return BossStaplerScene
		"tape":
			return BossTapeScene
		_:
			return BossScene

func _pick_normal_enemy_scene() -> PackedScene:
	var page_bonus: float = float(maxi(0, page_number - 2))
	var entries: Array = []
	var tape_weight: float = 0.16 + 0.04 * float(room_in_page)
	if room_in_page >= 2 or page_number >= 2:
		entries.append([TapeScene, tape_weight])
	else:
		# 第 1 页第 1 房不刷胶带怪：权重并入墨水怪。
		entries.append([InkBlobScene, tape_weight])
	entries.append([EraserScene, 0.18 + 0.04 * float(room_in_page)])
	if page_number >= 2:
		# 第 2 页起逐步加入订书钉怪 / 纸团怪 / 修正带怪，权重随房内序号与页码递增。
		var new_weight: float = minf(0.26, 0.06 + 0.025 * float(room_in_page) + 0.04 * page_bonus)
		entries.append([StapleScene, new_weight])
		entries.append([PaperballScene, new_weight])
		entries.append([CorrectionScene, new_weight])
	entries.append([InkBlobScene, 0.30])
	var total: float = 0.0
	for entry: Array in entries:
		total += float(entry[1])
	var roll: float = _rng.randf() * total
	for entry2: Array in entries:
		roll -= float(entry2[1])
		if roll < 0.0:
			return entry2[0] as PackedScene
	return InkBlobScene

func _spawn_enemy(scene: PackedScene, spawn_pos: Vector2, _unused: bool) -> Node:
	if scene == null or _enemies_container == null:
		return null
	var enemy: Node = scene.instantiate()
	enemy.set_meta("room_owner_id", get_instance_id())
	enemy.add_to_group(ENEMY_GROUP)
	_enemies_container.add_child(enemy)
	if enemy is Node2D:
		(enemy as Node2D).global_position = spawn_pos
	enemy.add_to_group(ENEMY_GROUP)

	var hp_mult: float = float(page_rules.get("hp_multiplier", 1.0))
	var damage_mult: float = float(page_rules.get("damage_multiplier", 1.0))
	if enemy.has_method("apply_page_scaling"):
		enemy.call("apply_page_scaling", hp_mult, damage_mult)

	if enemy.has_signal("died"):
		enemy.connect("died", _on_enemy_died)
	if not enemy.tree_exited.is_connected(_on_tracked_enemy_tree_exited.bind(enemy)):
		enemy.tree_exited.connect(_on_tracked_enemy_tree_exited.bind(enemy))
	_apply_speed_mult_to_enemy(enemy, maxf(0.05, float(page_rules.get("enemy_speed_mult", 1.0))))
	return enemy

func _scale_enemy_hp(enemy: Node, factor: float) -> void:
	if _has_property(enemy, "max_hp"):
		enemy.set("max_hp", float(enemy.get("max_hp")) * factor)
	if _has_property(enemy, "hp"):
		enemy.set("hp", float(enemy.get("max_hp")))

func _apply_speed_mult_to_enemy(enemy: Node, speed_mult: float) -> void:
	if not _has_property(enemy, "speed"):
		return
	var base_speed: float = 0.0
	if enemy.has_meta("room_base_speed"):
		base_speed = float(enemy.get_meta("room_base_speed"))
	else:
		base_speed = float(enemy.get("speed"))
		enemy.set_meta("room_base_speed", base_speed)
	enemy.set("speed", base_speed * speed_mult)
	enemy.set_meta("page_speed_mult", speed_mult)

func _tag_existing_enemies() -> void:
	if _enemies_container == null or not is_instance_valid(_enemies_container):
		return
	for child: Node in _enemies_container.get_children():
		if child.is_in_group("enemy") or (child is CharacterBody2D and child.has_method("take_damage")):
			if not child.is_in_group(ENEMY_GROUP):
				child.add_to_group(ENEMY_GROUP)
			child.set_meta("room_owner_id", get_instance_id())

func _is_alive_enemy_in_room(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if not node.has_method("take_damage") or not node.has_method("is_dead"):
		return false
	if node.is_queued_for_deletion():
		return false
	if not _owns_enemy(node):
		return false
	if node.has_method("is_dead") and bool(node.call("is_dead")):
		return false
	return true

func _owns_enemy(node: Node) -> bool:
	if _enemies_container != null and is_instance_valid(_enemies_container):
		if node.get_parent() == _enemies_container or _enemies_container.is_ancestor_of(node):
			return true
	if node.get_parent() == self:
		return true
	return int(node.get_meta("room_owner_id", 0)) == get_instance_id()

func _on_tracked_enemy_tree_exited(_enemy: Node) -> void:
	_check_cleared_deferred.call_deferred()

func _check_cleared_deferred() -> void:
	if state == State.FIGHTING and _spawned_any_enemy and is_inside_tree():
		if get_alive_enemies().is_empty():
			_handle_room_cleared()

func _handle_room_cleared() -> void:
	if state != State.FIGHTING:
		return
	state = State.CLEARED
	_clear_container(_projectiles_container)
	open_door()
	var run_state: Node = get_node_or_null(RUN_STATE_PATH)
	if run_state != null and _has_property(run_state, "rooms_cleared_count"):
		run_state.set("rooms_cleared_count", int(run_state.get("rooms_cleared_count")) + 1)
	room_cleared.emit()
	_emit_events(&"room_cleared", [], [])

func _on_enemy_died(enemy: Node, glue_value: int) -> void:
	var drop_pos: Vector2 = Vector2(640.0, 360.0)
	if enemy != null and is_instance_valid(enemy) and enemy is Node2D:
		drop_pos = (enemy as Node2D).global_position
	if _pickups_container == null or GluePickupScene == null:
		return
	for i: int in range(maxi(1, glue_value)):
		var pickup: Node = GluePickupScene.instantiate()
		_pickups_container.add_child(pickup)
		if pickup is Node2D:
			(pickup as Node2D).global_position = drop_pos + Vector2(_rng.randf_range(-22.0, 22.0), _rng.randf_range(-22.0, 22.0))
		if pickup is Area2D and not (pickup as Area2D).body_entered.is_connected(_on_pickup_body_entered.bind(pickup)):
			(pickup as Area2D).body_entered.connect(_on_pickup_body_entered.bind(pickup))

func _on_pickup_body_entered(body: Node, pickup: Node) -> void:
	if pickup == null or not is_instance_valid(pickup) or pickup.is_queued_for_deletion():
		return
	if body != null and body.is_in_group("player"):
		var run_state: Node = get_node_or_null(RUN_STATE_PATH)
		if run_state != null and run_state.has_method("add_glue"):
			# 磁铁贴纸底层被动「胶水磁铁」：每颗胶水额外 +1（双倍胶水）。
			var amount: int = 1
			if _player_has_passive(body, "glue_magnet"):
				amount = 2
				if body is Node2D:
					_fx_play("glue_bonus", (body as Node2D).global_position, Vector2.UP, {"life": 0.36})
			run_state.call("add_glue", amount)
		pickup.queue_free()

func _player_has_passive(player_node: Node, passive_id: String) -> bool:
	if player_node == null or not is_instance_valid(player_node):
		return false
	if not player_node.has_method("has_passive_id"):
		return false
	return bool(player_node.call("has_passive_id", passive_id))

func _get_pickup_magnet_radius() -> float:
	if _player_has_passive(_player_node, "glue_magnet"):
		return PICKUP_MAGNET_RADIUS * 2.2
	return PICKUP_MAGNET_RADIUS

func _update_pickup_magnet(delta: float) -> void:
	if _player_node == null or not is_instance_valid(_player_node) or _pickups_container == null:
		_refresh_player_ref()
		if _player_node == null:
			return
	var magnet_radius: float = _get_pickup_magnet_radius()
	var has_glue_magnet: bool = _player_has_passive(_player_node, "glue_magnet")
	_glue_pull_fx_cd = maxf(0.0, _glue_pull_fx_cd - delta)
	for child: Node in _pickups_container.get_children():
		if not (child is Node2D) or child.is_queued_for_deletion():
			continue
		var node: Node2D = child as Node2D
		var to_player: Vector2 = _player_node.global_position - node.global_position
		if to_player.length() < magnet_radius and to_player.length() > 1.0:
			node.global_position += to_player.normalized() * PICKUP_MAGNET_SPEED * delta
			# 「胶水磁铁」被动表现：被吸住的胶水滴拖出粉色牵引光。
			if has_glue_magnet and _glue_pull_fx_cd <= 0.0:
				_glue_pull_fx_cd = 0.06
				_fx_play("glue_magnet_pull", node.global_position, to_player.normalized(), {"target": _player_node.global_position, "life": 0.2})

func _fx_play(kind: String, pos: Vector2, dir: Vector2 = Vector2.RIGHT, params: Dictionary = {}) -> void:
	if not is_inside_tree():
		return
	var layer: Node = get_tree().get_first_node_in_group("sticker_fx_layer")
	if layer != null and layer.has_method("play"):
		layer.call("play", kind, pos, dir, params)

func _on_door_body_entered(body: Node) -> void:
	if not portal_active or _portal_consumed or body == null or not body.is_in_group("player"):
		return
	door_entered.emit()
	_emit_events(&"door_entered", [], [])

func _ensure_containers() -> void:
	_enemies_container = get_node_or_null("Enemies") as Node2D
	if _enemies_container == null:
		_enemies_container = Node2D.new()
		_enemies_container.name = "Enemies"
		add_child(_enemies_container)
	if not _enemies_container.child_entered_tree.is_connected(_on_enemy_container_child_entered):
		_enemies_container.child_entered_tree.connect(_on_enemy_container_child_entered)

	_projectiles_container = get_node_or_null("Projectiles") as Node2D
	if _projectiles_container == null:
		_projectiles_container = Node2D.new()
		_projectiles_container.name = "Projectiles"
		add_child(_projectiles_container)
	_projectiles_container.add_to_group("projectile_container")

	_pickups_container = get_node_or_null("Pickups") as Node2D
	if _pickups_container == null:
		_pickups_container = Node2D.new()
		_pickups_container.name = "Pickups"
		add_child(_pickups_container)

func _on_enemy_container_child_entered(node: Node) -> void:
	if node == null or not node.has_method("take_damage") or not node.has_method("is_dead"):
		return
	node.add_to_group(ENEMY_GROUP)
	node.set_meta("room_owner_id", get_instance_id())

func _refresh_player_ref() -> void:
	_player_node = get_node_or_null("Player") as Node2D
	if _player_node == null and is_inside_tree():
		_player_node = get_tree().get_first_node_in_group(MAX_PLAYER_GROUP) as Node2D

func _reset_player_position_for_room() -> void:
	_refresh_player_ref()
	if _player_node == null or not is_instance_valid(_player_node):
		return
	_player_node.global_position = PLAYER_SPAWN_POSITION
	if _player_node is CharacterBody2D:
		(_player_node as CharacterBody2D).velocity = Vector2.ZERO
	# 每翻到新一页的第 1 房，回 1 颗心作为续航奖励。
	if room_in_page == 1 and page_number > 1 and _has_property(_player_node, "hearts") and _has_property(_player_node, "max_hearts"):
		_player_node.set("hearts", minf(float(_player_node.get("max_hearts")), float(_player_node.get("hearts")) + 1.0))

## 右侧出口位置（DOOR_POSITION = 1176,360）的感应区，内部挂纸页漩涡传送门 PortalFx（取代旧绿门视觉）。
func _ensure_door() -> void:
	if _door != null and is_instance_valid(_door):
		_ensure_portal_fx()
		return
	_door = get_node_or_null("ExitDoor") as Area2D
	if _door == null:
		_door = Area2D.new()
		_door.name = "ExitDoor"
		_door.position = DOOR_POSITION
		_door.collision_layer = 0
		_door.collision_mask = 1
		_door.monitoring = false
		_door.monitorable = false

		var shape_node: CollisionShape2D = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(64.0, 128.0)
		shape_node.shape = rect
		_door.add_child(shape_node)

		add_child(_door)
		_door.position = DOOR_POSITION
	_ensure_portal_fx()
	if not _door.body_entered.is_connected(_on_door_body_entered):
		_door.body_entered.connect(_on_door_body_entered)
	_set_door_node_active(portal_active)

func _ensure_portal_fx() -> void:
	if _door == null or not is_instance_valid(_door):
		return
	if _portal_fx != null and is_instance_valid(_portal_fx):
		return
	_portal_fx = _door.get_node_or_null("PortalFx") as Node2D
	if _portal_fx == null:
		_portal_fx = PortalFxScript.new() as Node2D
		_portal_fx.name = "PortalFx"
		_door.add_child(_portal_fx)
	_portal_fx.position = Vector2.ZERO
	_portal_fx.call("set_portal_active", false)

func _set_door_node_active(active: bool) -> void:
	if _door == null or not is_instance_valid(_door):
		return
	_door.visible = active
	_door.monitoring = active
	_door.monitorable = active
	if _portal_fx != null and is_instance_valid(_portal_fx) and _portal_fx.has_method("set_portal_active"):
		_portal_fx.call("set_portal_active", active, portal_action_text, portal_title_text)

func _clear_container(container_node: Node) -> void:
	if container_node == null:
		return
	for child: Node in container_node.get_children():
		container_node.remove_child(child)
		child.queue_free()

func _random_spawn_position() -> Vector2:
	for i: int in range(24):
		var candidate: Vector2 = Vector2(_rng.randf_range(120.0, 1120.0), _rng.randf_range(120.0, 600.0))
		if _player_node == null or not is_instance_valid(_player_node) or candidate.distance_to(_player_node.global_position) > 240.0:
			return candidate
	return Vector2(160.0, 160.0)

func _set_run_state_room_cleared(value: bool) -> void:
	var run_state: Node = get_node_or_null(RUN_STATE_PATH)
	if run_state != null and _has_property(run_state, "room_cleared"):
		run_state.set("room_cleared", value)

func _emit_events(signal_name: StringName, args: Array, arg_names: Array) -> void:
	if not is_inside_tree():
		return
	var events_node: Node = get_node_or_null(EVENTS_PATH)
	if events_node == null:
		return
	if not events_node.has_signal(signal_name):
		events_node.add_user_signal(String(signal_name), arg_names)
	var declared_count: int = _get_declared_arg_count(events_node, signal_name)
	var used_args: Array = args.slice(0, mini(args.size(), declared_count))
	events_node.callv("emit_signal", [signal_name] + used_args)

func _get_declared_arg_count(events_node: Node, signal_name: StringName) -> int:
	for info: Dictionary in events_node.get_signal_list():
		if StringName(str(info.get("name", ""))) == signal_name:
			return (info.get("args", []) as Array).size()
	return 0 if signal_name in [&"room_cleared", &"door_entered"] else 1

func _has_property(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for info: Dictionary in obj.get_property_list():
		if str(info.get("name", "")) == prop_name:
			return true
	return false
