class_name Player
extends CharacterBody2D
## 玩家贴纸角色：8 方向移动、拍击、投掷、冲刺、撕贴纸甩出、贴贴纸、受击与死亡。
## 贴纸数据与层数只通过 PlayerStack 接口获取/修改，跨模块事件通过 Events 发送。

const StickerProjectileScene: PackedScene = preload("res://scenes/projectiles/sticker_projectile.tscn")
const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const CharacterSpriteFrames = preload("res://scripts/player/character_sprite_frames.gd")
const BladeSlashFxScript = preload("res://scripts/player/blade_slash_fx.gd")
const PlayerAuraFxScript = preload("res://scripts/fx/player_aura_fx.gd")

const PLAYER_COLLISION_LAYER: int = 1
const ENEMY_COLLISION_LAYER: int = 2
const PLAYER_ATTACK_COLLISION_LAYER: int = 4
const TERRAIN_COLLISION_LAYER: int = 32

const SLAP_AREA_NAME: String = "SlapArea"
const SLAP_RADIUS: float = 42.0
const SLAP_OFFSET: float = 38.0
const SLAP_KNOCKBACK: float = 165.0
const CHAR_SPRITE_SCALE: float = 0.72
const MAGNET_PULL_RADIUS: float = 190.0
const MAGNET_PULL_FORCE: float = 250.0
const DEFAULT_HOTKEY_IDS: Array[String] = ["fire", "spike", "tape", "board"]

const EVENTS_NODE_PATH: NodePath = ^"/root/Events"
const RUN_STATE_NODE_PATH: NodePath = ^"/root/RunState"
const GAME_DATA_PATH: NodePath = ^"/root/GameData"

const ACTION_MOVE_LEFT: StringName = &"move_left"
const ACTION_MOVE_RIGHT: StringName = &"move_right"
const ACTION_MOVE_UP: StringName = &"move_up"
const ACTION_MOVE_DOWN: StringName = &"move_down"
const ACTION_ATTACK: StringName = &"attack"
const ACTION_THROW: StringName = &"throw"
const ACTION_DASH: StringName = &"dash"
## E 键：撕出并甩出（优先手槽顶层，手槽为空时撕背槽顶层）。
const ACTION_PEEL: StringName = &"peel"
## 玩家脚下特效层（Room/PlayerFootFx，位于 Player 之前）：以玩家为中心的贴身特效画在角色之下。
const FX_FOOT_GROUP: StringName = &"player_foot_fx_layer"
const FX_UPPER_GROUP: StringName = &"sticker_fx_layer"

@export var base_speed: float = 185.0
@export var base_damage: float = 200.0
@export var throw_damage: float = 160.0
@export var attack_cooldown: float = 0.34
@export var long_press_duration: float = 0.35
@export var action_state_duration: float = 0.16
@export var slap_active_duration: float = 0.12

@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.75
@export var dash_invincible_duration: float = 0.16
@export var dash_speed: float = 470.0

@export var max_hearts: float = 6.0
@export var hurt_invincible_duration: float = 0.65
@export var hurt_duration: float = 0.2

## PlayerStack 管理的运行时修正属性（由 PlayerStack.recompute_stats 写入）。
var move_speed: float = 185.0
var damage_mult: float = 1.0
var hitbox_scale: float = 1.0
var hearts: float = 6.0

@export var player_stack: Node

var state_machine: PlayerState

var _facing_direction: Vector2 = Vector2.RIGHT
var _prefer_mouse_aim: bool = true
var _attack_cd_remaining: float = 0.0
var _attack_hold_time: float = 0.0
var _attack_pressed_latched: bool = false
var _attack_long_fired: bool = false

var _dash_remaining: float = 0.0
var _dash_cooldown_remaining: float = 0.0
var _dash_direction: Vector2 = Vector2.RIGHT
var _invincible_remaining: float = 0.0
var _hurt_remaining: float = 0.0
var _shield_cooldown: float = 0.0
var _external_slow_mult: float = 1.0
var _external_slow_remaining: float = 0.0

var _slap_area: Area2D = null
var _slap_shape_node: CollisionShape2D = null
var _slap_visual: Polygon2D = null
var _slap_visual_timer: float = 0.0
var _slap_active_remaining: float = 0.0
var _slap_hit_ids: Dictionary = {}
var _triple_slap_timer: float = 0.0

var _sprite: AnimatedSprite2D = null
var _sprite_base_scale: Vector2 = Vector2.ONE
var _sprite_pop: Vector2 = Vector2.ONE
var _stack_icons_node: Node2D = null
var _character_id: String = CharacterCatalog.DEFAULT_CHARACTER_ID
var _char_visual: Node2D = null
var _orig_sprite_frames: SpriteFrames = null
var _has_char_frames: bool = false
var _slash_fx: Node2D = null
var _aura_fx: Node2D = null
var _dash_slam_fx_cd: float = 0.0
var _action_kind: String = ""
var _action_group: String = "r"
var _action_flip: bool = false
var _action_eff_angle: float = 0.0
var _action_anim_remaining: float = 0.0

func _ready() -> void:
	add_to_group("player")
	collision_layer = PLAYER_COLLISION_LAYER
	collision_mask = TERRAIN_COLLISION_LAYER | ENEMY_COLLISION_LAYER

	# 在血量初始化与 PlayerStack 缓存移速之前写入所选角色的基础属性。
	var rs_node: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	var initial_char: String = CharacterCatalog.DEFAULT_CHARACTER_ID
	if rs_node != null and rs_node.has_method("get_character_id"):
		initial_char = str(rs_node.call("get_character_id"))
	apply_character(initial_char, false)

	hearts = max_hearts
	move_speed = base_speed
	state_machine = PlayerState.new()

	if _get_player_stack() != null:
		_get_player_stack().set("player", self)
		_call_stack("recompute_stats", [])
	_connect_stack_signals()

	_setup_slap_area()
	_find_sprite()
	_setup_aura_fx()
	_ensure_stack_icons_node()
	_apply_hitbox_modifier()
	_refresh_stack_icons()
	_emit_hp_changed()

func _input(event: InputEvent) -> void:
	# 鼠标仅用于瞄准（左右键不再绑定攻击/投掷）；一旦移动鼠标就优先朝鼠标方向，按任意键则切回自动瞄准。
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > 0.5:
			_prefer_mouse_aim = true
	elif event is InputEventKey and event.is_pressed() and not (event as InputEventKey).echo:
		_prefer_mouse_aim = false

func _physics_process(delta: float) -> void:
	_update_timers(delta)
	_handle_sticker_hotkeys()

	var input_vector: Vector2 = _get_move_vector()
	if input_vector.length_squared() > 0.01:
		_facing_direction = input_vector.normalized()

	var current: PlayerState.State = state_machine.current_state

	if current == PlayerState.State.DEAD:
		velocity = Vector2.ZERO
		move_and_slide()
		_update_sprite_visual()
		return

	if current == PlayerState.State.HURT:
		velocity = velocity.move_toward(Vector2.ZERO, base_speed * 8.0 * delta)
		move_and_slide()
		if _hurt_remaining <= 0.0:
			state_machine.change_state(_idle_or_move_state(input_vector))
		_update_sprite_visual()
		return

	if current == PlayerState.State.DASH:
		velocity = _dash_direction * dash_speed
		move_and_slide()
		_apply_heavy_dash_slam()
		if _dash_remaining <= 0.0:
			state_machine.change_state(_idle_or_move_state(input_vector))
		_update_sprite_visual()
		return

	if _action_just_pressed(ACTION_DASH) and _try_start_dash(input_vector):
		velocity = _dash_direction * dash_speed
		move_and_slide()
		_update_sprite_visual()
		return

	if _action_just_pressed(ACTION_PEEL):
		_peel_and_throw_auto()

	var action_triggered: bool = _handle_attack_input(delta)
	if not action_triggered and _action_just_pressed(ACTION_THROW) and not _is_pointer_over_blocking_ui():
		action_triggered = _try_throw_hand()

	velocity = input_vector * _get_effective_move_speed()
	move_and_slide()

	if action_triggered:
		_update_sprite_visual()
		return

	if current == PlayerState.State.ATTACK or current == PlayerState.State.THROW:
		if state_machine.state_time >= action_state_duration:
			state_machine.change_state(_idle_or_move_state(input_vector))
	else:
		state_machine.change_state(_idle_or_move_state(input_vector))

	_update_sprite_visual()

func take_damage(amount: float = 1.0) -> bool:
	if state_machine == null:
		return false
	if state_machine.current_state == PlayerState.State.DEAD or _invincible_remaining > 0.0:
		return false

	# 背贴顶层纸板护盾：每 5 秒可完全抵挡一次伤害。
	if _has_back_top_effect("shield") and _shield_cooldown <= 0.0:
		_shield_cooldown = 5.0
		_invincible_remaining = 0.35
		_sprite_pop = Vector2(1.18, 1.18)
		if _aura_fx != null and is_instance_valid(_aura_fx) and _aura_fx.has_method("flash_block"):
			_aura_fx.call("flash_block")
		_fx_play("shield_block", global_position, _facing_direction)
		_emit_notice("纸板护盾挡下了一次伤害！", Color(0.95, 0.78, 0.35))
		return false

	_apply_hitbox_modifier()
	var final_amount: float = maxf(0.0, amount) * _get_damage_taken_multiplier()
	# 底层护甲被动减免时的护甲闪光（仅表现，不改变结算）。
	if final_amount < amount - 0.001:
		if _has_passive("thick_armor"):
			_fx_play("armor_thick_flash", global_position, _facing_direction)
		if _has_passive("heavy_armor"):
			_fx_play("armor_heavy_flash", global_position, _facing_direction)
	hearts = maxf(0.0, hearts - final_amount)
	_invincible_remaining = hurt_invincible_duration
	_stop_slap()
	_action_anim_remaining = 0.0
	_action_kind = ""
	_sprite_pop = Vector2(0.82, 1.18)
	_notify_char_action("hurt", Vector2(-_facing_direction.x, 0.0))
	_emit_hp_changed()
	_emit_events(&"player_hurt", [final_amount, hearts])

	if _has_passive("stick_attacker"):
		_retaliate_with_tape()

	if hearts <= 0.0:
		_die()
	else:
		_hurt_remaining = hurt_duration
		state_machine.change_state(PlayerState.State.HURT)
	return true

func apply_external_slow(factor: float, duration: float) -> void:
	_external_slow_mult = minf(_external_slow_mult, clampf(factor, 0.2, 1.0))
	_external_slow_remaining = maxf(_external_slow_remaining, maxf(0.0, duration))

func is_invincible() -> bool:
	return _invincible_remaining > 0.0

func get_shield_cooldown() -> float:
	return _shield_cooldown

func get_current_state() -> PlayerState.State:
	if state_machine == null:
		return PlayerState.State.IDLE
	return state_machine.current_state

func try_attach_sticker(sticker_id: String) -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	var gd: Node = get_node_or_null(GAME_DATA_PATH)
	if gd == null or not gd.has_method("get_sticker"):
		return false
	var def: StickerDef = gd.call("get_sticker", sticker_id) as StickerDef
	if def == null:
		return false
	if not _is_in_current_loadout(sticker_id):
		_emit_notice("这张贴纸不在本局携带的 4 张里（开局前可自选）", Color(1.0, 0.78, 0.65))
		return false

	var ok: bool = bool(stack.call("attach", def, def.slot))
	if ok:
		_sprite_pop = Vector2(1.16, 0.88)
		_notify_char_action("attach", Vector2.RIGHT)
		_emit_notice("啪！贴上%s（%s）" % [def.display_name, "手槽" if def.slot == "hand" else "背槽"], Color(1.0, 0.98, 0.9))
	else:
		_emit_notice(_attach_failure_text(stack, def), Color(1.0, 0.78, 0.65))
	return ok

func _die() -> void:
	velocity = Vector2.ZERO
	_dash_remaining = 0.0
	_hurt_remaining = 0.0
	_stop_slap()
	state_machine.change_state(PlayerState.State.DEAD)
	_emit_events(&"player_died", [])

func _update_timers(delta: float) -> void:
	_attack_cd_remaining = maxf(0.0, _attack_cd_remaining - delta)
	_dash_remaining = maxf(0.0, _dash_remaining - delta)
	_dash_cooldown_remaining = maxf(0.0, _dash_cooldown_remaining - delta)
	_invincible_remaining = maxf(0.0, _invincible_remaining - delta)
	if _external_slow_remaining > 0.0:
		_external_slow_remaining = maxf(0.0, _external_slow_remaining - delta)
		if _external_slow_remaining <= 0.0:
			_external_slow_mult = 1.0
	_hurt_remaining = maxf(0.0, _hurt_remaining - delta)
	_shield_cooldown = maxf(0.0, _shield_cooldown - delta)
	_dash_slam_fx_cd = maxf(0.0, _dash_slam_fx_cd - delta)
	_slap_visual_timer = maxf(0.0, _slap_visual_timer - delta)
	if _slap_visual != null and is_instance_valid(_slap_visual):
		_slap_visual.visible = false
	_action_anim_remaining = maxf(0.0, _action_anim_remaining - delta)
	if _action_anim_remaining <= 0.0:
		_action_kind = ""
	if state_machine != null:
		state_machine.tick(delta)
	if _triple_slap_timer > 0.0:
		_triple_slap_timer = maxf(0.0, _triple_slap_timer - delta)
		if _triple_slap_timer <= 0.0:
			_do_triple_slap_echo()
	if _slap_active_remaining > 0.0:
		_slap_active_remaining = maxf(0.0, _slap_active_remaining - delta)
		if _slap_active_remaining <= 0.0:
			_stop_slap()
		else:
			if _upgrade_count("eraser_head") > 0:
				_erase_nearby_enemy_bullets()
			if _slap_area != null:
				for body: Node2D in _slap_area.get_overlapping_bodies():
					_try_damage_slap_target(body)
	_apply_hitbox_modifier()
	_sprite_pop = _sprite_pop.lerp(Vector2.ONE, minf(1.0, delta * 12.0))
	if _slash_fx != null and is_instance_valid(_slash_fx) and _slash_fx.visible:
		_slash_fx.global_position = global_position + Vector2(0.0, -8.0)

func _handle_sticker_hotkeys() -> void:
	if state_machine != null and state_machine.current_state == PlayerState.State.DEAD:
		return
	var ids: Array = _get_hotkey_sticker_ids()
	for i: int in range(mini(ids.size(), 4)):
		var action_name: StringName = StringName("attach_%d" % (i + 1))
		if InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name):
			try_attach_sticker(str(ids[i]))

## 本局 4 个贴纸热键（U I O P）对应的贴纸 id：读取 RunState 里开局前自选的 loadout。
func _get_hotkey_sticker_ids() -> Array:
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state != null and run_state.has_method("get_loadout"):
		var ids: Variant = run_state.call("get_loadout")
		if ids is Array and (ids as Array).size() >= 4:
			return ids as Array
	return DEFAULT_HOTKEY_IDS

func _is_in_current_loadout(sticker_id: String) -> bool:
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state == null or not run_state.has_method("get_loadout"):
		return true
	var ids: Variant = run_state.call("get_loadout")
	if not (ids is Array):
		return true
	return (ids as Array).has(sticker_id)

func _is_pointer_over_blocking_ui() -> bool:
	if not is_inside_tree():
		return false
	var hovered: Control = get_viewport().gui_get_hovered_control()
	if hovered == null or not hovered.is_visible_in_tree():
		return false
	return hovered.mouse_filter == Control.MOUSE_FILTER_STOP

func _handle_attack_input(delta: float) -> bool:
	if _action_just_pressed(ACTION_ATTACK) and not _is_pointer_over_blocking_ui():
		_attack_pressed_latched = true
		_attack_hold_time = 0.0
		_attack_long_fired = false

	if _action_pressed(ACTION_ATTACK) and _attack_pressed_latched and not _attack_long_fired:
		_attack_hold_time += delta
		if _attack_hold_time >= long_press_duration:
			if _try_throw_hand():
				_attack_long_fired = true
				_attack_hold_time = 0.0
				return true

	if _action_just_released(ACTION_ATTACK):
		var is_tap: bool = _attack_pressed_latched and not _attack_long_fired
		_attack_pressed_latched = false
		_attack_hold_time = 0.0
		_attack_long_fired = false
		if is_tap:
			return _try_slap()
	return false

func _try_slap() -> bool:
	if _attack_cd_remaining > 0.0 or _slap_area == null:
		return false
	var cd: float = attack_cooldown
	if _has_passive("fire_rate_up"):
		var fold_boost: float = 1.0 + 0.15 * float(_upgrade_count("fold_page"))
		cd *= maxf(0.4, 1.0 - 0.18 * fold_boost)
	_attack_cd_remaining = maxf(0.08, cd)
	_slap_active_remaining = slap_active_duration
	_slap_visual_timer = maxf(slap_active_duration, 0.14)
	_slap_hit_ids.clear()

	var dir: Vector2 = _get_aim_direction()
	_lock_action_direction("attack", dir.angle())
	var eff_dir: Vector2 = Vector2.from_angle(_action_eff_angle)
	_facing_direction = eff_dir
	_slap_area.position = eff_dir * SLAP_OFFSET
	_slap_area.rotation = _action_eff_angle
	var reach_scale: float = 1.0 + (hitbox_scale - 1.0) * 0.5
	_slap_area.scale = Vector2.ONE * maxf(0.8, reach_scale)
	_slap_area.monitoring = true
	if _slap_visual != null:
		_slap_visual.visible = false
	_sprite_pop = Vector2(1.18, 0.86)
	state_machine.change_state(PlayerState.State.ATTACK)
	_trigger_slash_fx(_action_eff_angle)
	_play_action_anim_now()
	_play_sticker_active_fx(eff_dir)

	if _upgrade_count("eraser_head") > 0:
		_erase_nearby_enemy_bullets()
	for body: Node2D in _slap_area.get_overlapping_bodies():
		_try_damage_slap_target(body)
	if _has_back_top_effect("ground_slam"):
		_ground_slam_pulse()
	if _has_back_top_effect("tape_shot"):
		_fire_back_tape_dart()
	if _has_back_top_effect("magnet_pull"):
		_magnet_pull_pulse()
	if _has_top_hand("staple"):
		_fire_staple_shot()
	if _has_top_hand("dot"):
		_triple_slap_timer = 0.14
	return true

## 贴纸技能表现（阶段①主动技能）：拍击瞬间按手槽顶层/底层被动叠加专属特效，纯视觉，不影响任何数值。
func _play_sticker_active_fx(eff_dir: Vector2) -> void:
	if _has_top_hand("fire"):
		_fx_play("slash_fire", global_position, eff_dir)
	elif _has_top_hand("spike"):
		_fx_play("slash_spike", global_position, eff_dir)
	elif _has_top_hand("dot"):
		# 三连拍第一拍：预先亮一下紫色拍击环，余震环在 _do_triple_slap_echo 里扩散
		_fx_play("triple_echo", global_position, eff_dir, {"life": 0.14})
	if _has_passive("fire_rate_up"):
		_fx_play("swift_ring", global_position, eff_dir)

## 背槽顶层胶带主动「胶带射击」：每次拍击额外朝瞄准方向射出 1 枚胶带弹（伤害 70% 投掷伤害，命中贴 1 层胶带并减速）。
func _fire_back_tape_dart() -> void:
	var game_data: Node = get_node_or_null(^"/root/GameData")
	if game_data == null or not game_data.has_method("get_sticker"):
		return
	var def: StickerDef = game_data.call("get_sticker", "tape") as StickerDef
	if def == null:
		return
	var aim: Vector2 = _get_aim_direction()
	_fx_play("tape_shot_flash", global_position, aim)
	_spawn_sticker_projectile(def, aim, throw_damage * damage_mult * 0.7)

## 手槽顶层订书钉主动「穿透钉弹」：每次拍击额外朝瞄准方向射出一枚穿透 3 个敌人的订书钉（伤害 70% 投掷伤害，命中贴 1 层订书钉）。
func _fire_staple_shot() -> void:
	var game_data: Node = get_node_or_null(GAME_DATA_PATH)
	if game_data == null or not game_data.has_method("get_sticker"):
		return
	var def: StickerDef = game_data.call("get_sticker", "staple") as StickerDef
	if def == null:
		return
	var aim: Vector2 = _get_aim_direction()
	_fx_play("staple_mark_flash", global_position, aim)
	var projectile: Node = _spawn_sticker_projectile(def, aim, throw_damage * damage_mult * 0.7)
	if projectile != null:
		_set_property_if_present(projectile, "pierce", 3)
		_set_property_if_present(projectile, "speed", 820.0)

## 背槽顶层磁铁主动「磁力脉冲」：每次拍击把半径 190 内的敌人拉向自己（造成 45% 基础伤害）。
func _magnet_pull_pulse() -> void:
	if not is_inside_tree():
		return
	_fx_play("magnet_pulse", global_position, _facing_direction, {"radius": MAGNET_PULL_RADIUS, "life": 0.42})
	var pull_damage: float = base_damage * damage_mult * 0.45
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.is_queued_for_deletion():
			continue
		if enemy.has_method("is_dead") and bool(enemy.call("is_dead")):
			continue
		var diff: Vector2 = global_position - enemy.global_position
		if diff.length() > MAGNET_PULL_RADIUS:
			continue
		if enemy.has_method("take_damage"):
			enemy.call("take_damage", pull_damage)
		if enemy.has_method("apply_knockback") and diff.length_squared() > 1.0 and not (enemy.has_method("is_dead") and bool(enemy.call("is_dead"))):
			enemy.call("apply_knockback", diff.normalized() * MAGNET_PULL_FORCE)

func _stop_slap() -> void:
	_slap_active_remaining = 0.0
	_slap_hit_ids.clear()
	if _slap_area != null:
		_slap_area.monitoring = false

func _setup_slap_area() -> void:
	_slap_area = get_node_or_null(SLAP_AREA_NAME) as Area2D
	if _slap_area == null:
		_slap_area = Area2D.new()
		_slap_area.name = SLAP_AREA_NAME
		add_child(_slap_area)
	_slap_area.collision_layer = PLAYER_ATTACK_COLLISION_LAYER
	_slap_area.collision_mask = ENEMY_COLLISION_LAYER
	_slap_area.monitoring = false
	_slap_area.monitorable = false

	_slap_shape_node = _slap_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _slap_shape_node == null:
		_slap_shape_node = CollisionShape2D.new()
		_slap_shape_node.name = "CollisionShape2D"
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = SLAP_RADIUS
		_slap_shape_node.shape = circle
		_slap_area.add_child(_slap_shape_node)

	_slap_visual = _slap_area.get_node_or_null("SlapVisual") as Polygon2D
	if _slap_visual == null:
		_slap_visual = Polygon2D.new()
		_slap_visual.name = "SlapVisual"
		var arc: PackedVector2Array = PackedVector2Array()
		for i: int in range(13):
			var a: float = deg_to_rad(-62.0 + 124.0 * float(i) / 12.0)
			arc.append(Vector2.from_angle(a) * 58.0)
		for i: int in range(12, -1, -1):
			var a: float = deg_to_rad(-50.0 + 100.0 * float(i) / 12.0)
			arc.append(Vector2.from_angle(a) * 20.0)
		_slap_visual.polygon = arc
		_slap_visual.visible = false
		_slap_area.add_child(_slap_visual)

	if not _slap_area.body_entered.is_connected(_on_slap_body_entered):
		_slap_area.body_entered.connect(_on_slap_body_entered)

func _on_slap_body_entered(body: Node2D) -> void:
	if _slap_active_remaining <= 0.0:
		return
	_try_damage_slap_target(body)

func _try_damage_slap_target(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	var body_id: int = body.get_instance_id()
	if _slap_hit_ids.has(body_id):
		return
	if not _is_enemy_target(body):
		return
	_slap_hit_ids[body_id] = true

	var damage_value: float = base_damage * damage_mult
	var kb_mult: float = 1.0
	if _has_top_hand("spike"):
		damage_value *= 1.5
		kb_mult *= 1.45
	if _has_passive("edge_up"):
		damage_value *= 1.25 * (1.0 + 0.15 * float(_upgrade_count("fold_page")))
	if _has_top_hand("dot"):
		damage_value *= 1.2

	if body.has_method("take_damage"):
		body.call("take_damage", damage_value)
	if body is Node2D and body.has_method("apply_knockback") and not (body.has_method("is_dead") and bool(body.call("is_dead"))):
		var push_dir: Vector2 = ((body as Node2D).global_position - global_position).normalized()
		if push_dir == Vector2.ZERO:
			push_dir = _facing_direction
		body.call("apply_knockback", push_dir * SLAP_KNOCKBACK * kb_mult)

	if body.has_method("apply_burn"):
		if _has_top_hand("fire"):
			body.call("apply_burn", 240.0, 2.0)
		elif _has_passive("burn"):
			body.call("apply_burn", 200.0, 2.0)
	if body.has_method("apply_slow") and _has_passive("stick_attacker"):
		body.call("apply_slow", 0.7, 1.2)

	# 贴纸技能命中表现（阶段①②：被动/主动命中专属反馈，纯视觉）。
	var hit_pos: Vector2 = (body as Node2D).global_position if body is Node2D else global_position
	if _has_top_hand("fire") or _has_passive("burn"):
		_fx_play("ember_touch", hit_pos, _facing_direction)
	if _has_top_hand("spike") or _has_passive("edge_up"):
		_fx_play("edge_up_glint", hit_pos, _facing_direction)
	if _has_passive("stick_attacker"):
		_fx_play("tape_stick", hit_pos, _facing_direction, {"radius": 28.0})

func _do_triple_slap_echo() -> void:
	if state_machine == null or state_machine.current_state == PlayerState.State.DEAD:
		return
	_fx_play("triple_echo", global_position, _facing_direction, {"life": 0.34})
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.global_position.distance_to(global_position) <= 95.0 and enemy.has_method("take_damage"):
			enemy.call("take_damage", base_damage * damage_mult * 0.5)

func _ground_slam_pulse() -> void:
	_fx_play("ground_slam", global_position, _facing_direction, {"radius": 110.0, "life": 0.44})
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.global_position.distance_to(global_position) <= 110.0 and enemy.has_method("take_damage"):
			enemy.call("take_damage", base_damage * damage_mult * 0.7)
			if enemy.has_method("apply_knockback"):
				enemy.call("apply_knockback", (enemy.global_position - global_position).normalized() * 180.0)

func _apply_heavy_dash_slam() -> void:
	if not _has_back_top_effect("ground_slam"):
		return
	if _dash_slam_fx_cd <= 0.0:
		_fx_play("ground_slam", global_position, _dash_direction, {"radius": 75.0, "life": 0.34})
		_dash_slam_fx_cd = 0.14
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.global_position.distance_to(global_position) <= 75.0 and enemy.has_method("take_damage"):
			enemy.call("take_damage", base_damage * damage_mult * 0.45)

func _erase_nearby_enemy_bullets() -> void:
	if not is_inside_tree() or _slap_area == null:
		return
	var center: Vector2 = _slap_area.global_position
	var radius: float = SLAP_RADIUS + 16.0
	for node: Node in get_tree().get_nodes_in_group("enemy_attack"):
		if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
			if (node as Node2D).global_position.distance_to(center) <= radius:
				node.queue_free()

func _try_throw_hand() -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	var top_sticker: StickerDef = stack.call("get_top", "hand") as StickerDef
	if top_sticker == null:
		_emit_notice("手槽是空的！按 U I O P 贴上贴纸，或用 J 拍击", Color(1.0, 0.84, 0.62))
		return false
	var dir: Vector2 = _get_aim_direction()
	if _spawn_sticker_projectile(top_sticker, dir, throw_damage * damage_mult) == null:
		return false

	_consume_hand_top_durability(stack)
	state_machine.change_state(PlayerState.State.THROW)
	_lock_action_direction("throw", dir.angle())
	_sprite_pop = Vector2(0.88, 1.14)
	_play_action_anim_now()
	_emit_events(&"sticker_thrown", [top_sticker, dir])
	return true

## E 键统一撕出：优先撕手槽顶层并甩出；手槽为空时改撕背槽顶层。
func _peel_and_throw_auto() -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	var slot_name: String = ""
	if stack.call("get_top", "hand") != null:
		slot_name = "hand"
	elif stack.call("get_top", "back") != null:
		slot_name = "back"
	else:
		_emit_notice("手槽和背槽都是空的！按 U I O P 贴上贴纸，或用 J 拍击", Color(0.95, 0.88, 0.78))
		return false
	return _peel_and_throw(slot_name)

func _peel_and_throw(slot_name: String) -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	if stack.call("get_top", slot_name) == null:
		_emit_notice("背槽是空的" if slot_name == "back" else "手槽是空的，没有可撕的贴纸", Color(0.95, 0.88, 0.78))
		return false
	var peeled: StickerDef = stack.call("peel", slot_name) as StickerDef
	if peeled == null:
		return false
	var dir: Vector2 = _get_aim_direction()
	_spawn_sticker_projectile(peeled, dir, throw_damage * damage_mult * 1.15)
	_sprite_pop = Vector2(1.15, 0.86)
	state_machine.change_state(PlayerState.State.THROW)
	_lock_action_direction("throw", dir.angle())
	_play_action_anim_now()
	_emit_notice("刺啦！撕下并甩出%s" % peeled.display_name, Color(1.0, 0.95, 0.82))
	return true

func _spawn_sticker_projectile(def: StickerDef, dir: Vector2, hit_damage: float) -> Node2D:
	var projectile: Node2D = StickerProjectileScene.instantiate() as Node2D
	if projectile == null:
		return null
	# 底层被动「钉痕」：所有投掷/撕出/钉弹的伤害额外 +25%。
	if _has_passive("staple_mark"):
		hit_damage *= 1.25
		_fx_play("staple_mark_flash", global_position, dir)
	var throw_dir: Vector2 = dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	_facing_direction = throw_dir
	var container: Node = get_tree().get_first_node_in_group("projectile_container")
	if container == null:
		container = get_parent() if get_parent() != null else get_tree().root
	container.add_child(projectile)
	projectile.global_position = global_position + throw_dir * 34.0

	if projectile.has_method("setup"):
		projectile.call("setup", def.id, throw_dir, def.id == "spike")
	_set_property_if_present(projectile, "direction", throw_dir)
	_set_property_if_present(projectile, "damage", hit_damage)
	_set_property_if_present(projectile, "sticker_id", def.id)
	# 订书钉投掷物自带穿透：普通投掷可再穿透 2 个敌人（拍击钉弹会另行覆盖为 3）。
	if def.id == "staple":
		_set_property_if_present(projectile, "pierce", 2)
		_set_property_if_present(projectile, "speed", 720.0)
	return projectile

func _consume_hand_top_durability(stack: Node) -> void:
	var stacks_dict: Dictionary = stack.get("stacks") as Dictionary
	if stacks_dict == null or not stacks_dict.has("hand"):
		return
	var hand_stack: Array = stacks_dict["hand"] as Array
	if hand_stack.is_empty():
		return
	var top_index: int = hand_stack.size() - 1
	var top_sticker: StickerDef = hand_stack[top_index] as StickerDef
	if top_sticker == null:
		return

	# 用独立副本扣耐久，避免修改共享的 .tres 定义资源。
	var runtime_copy: StickerDef = top_sticker.duplicate() as StickerDef
	runtime_copy.durability -= 1
	if runtime_copy.durability <= 0:
		stack.call("peel", "hand")
	else:
		hand_stack[top_index] = runtime_copy
		stacks_dict["hand"] = hand_stack
		_refresh_stack_icons()

func _try_start_dash(input_vector: Vector2) -> bool:
	if _dash_cooldown_remaining > 0.0 or _dash_remaining > 0.0:
		return false
	_dash_direction = input_vector.normalized() if input_vector != Vector2.ZERO else _facing_direction.normalized()
	if _dash_direction == Vector2.ZERO:
		_dash_direction = Vector2.RIGHT
	_facing_direction = _dash_direction
	_dash_remaining = dash_duration
	_dash_cooldown_remaining = dash_cooldown
	_invincible_remaining = maxf(_invincible_remaining, dash_invincible_duration)
	_stop_slap()
	_action_anim_remaining = 0.0
	_action_kind = ""
	state_machine.change_state(PlayerState.State.DASH)
	_notify_char_action("dash", _dash_direction)
	if _has_back_top_effect("ground_slam"):
		_fx_play("ground_slam", global_position, _dash_direction, {"radius": 82.0, "life": 0.36})
		_dash_slam_fx_cd = 0.14
	return true

func _get_aim_direction() -> Vector2:
	if _prefer_mouse_aim:
		var to_mouse: Vector2 = get_global_mouse_position() - global_position
		if to_mouse.length() > 4.0:
			return to_mouse.normalized()
	# 键盘触发时提供轻度自动瞄准辅助：优先锁定最近敌人，其次面朝方向。
	var nearest: Node2D = null
	var best_dist: float = 300.0
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		if node.has_method("is_dead") and bool(node.call("is_dead")):
			continue
		var d: float = (node as Node2D).global_position.distance_to(global_position)
		if d < best_dist:
			best_dist = d
			nearest = node as Node2D
	if nearest != null:
		return (nearest.global_position - global_position).normalized()
	return _facing_direction.normalized() if _facing_direction != Vector2.ZERO else Vector2.RIGHT

func _get_damage_taken_multiplier() -> float:
	var fold_boost: float = 1.0 + 0.15 * float(_upgrade_count("fold_page"))
	var mult: float = 1.0
	if _has_passive("thick_armor"):
		mult *= maxf(0.5, 1.0 - 0.2 * fold_boost)
	if _has_passive("heavy_armor"):
		mult *= maxf(0.45, 1.0 - 0.3 * fold_boost)
	return mult

func _retaliate_with_tape() -> void:
	_fx_play("tape_retaliate", global_position, _facing_direction, {"radius": 75.0, "life": 0.42})
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if not (node is Node2D) or not is_instance_valid(node):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.global_position.distance_to(global_position) <= 75.0:
			if enemy.has_method("apply_slow"):
				enemy.call("apply_slow", 0.5, 2.0)
			if enemy.has_method("apply_sticker"):
				enemy.call("apply_sticker", "tape")

func _has_top_hand(id: String) -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	var top: StickerDef = stack.call("get_top", "hand") as StickerDef
	return top != null and top.id == id

func _has_back_top_effect(effect: String) -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	var top: StickerDef = stack.call("get_top", "back") as StickerDef
	return top != null and top.top_active == effect

func _has_passive(passive_id: String) -> bool:
	var stack: Node = _get_player_stack()
	if stack == null:
		return false
	for slot_name: String in ["hand", "back"]:
		var passives: Array[String] = stack.call("get_passives", slot_name)
		if passives.has(passive_id):
			return true
	return false

## 供外部（如房间的胶水拾取逻辑）查询玩家当前是否拥有某个底层被动。
func has_passive_id(passive_id: String) -> bool:
	return _has_passive(passive_id)

func _upgrade_count(effect_id: String) -> int:
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	if run_state != null and run_state.has_meta("upgrade_effects"):
		var counters: Variant = run_state.get_meta("upgrade_effects")
		if counters is Dictionary:
			return int((counters as Dictionary).get(effect_id, 0))
	return 0

func _apply_hitbox_modifier() -> void:
	var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape != null:
		collision_shape.scale = Vector2.ONE * maxf(0.1, hitbox_scale)

func _get_effective_move_speed() -> float:
	var base_value: float = move_speed if _get_player_stack() != null else base_speed
	return base_value * _external_slow_mult

func _get_player_stack() -> Node:
	if player_stack != null and is_instance_valid(player_stack):
		return player_stack
	player_stack = get_node_or_null("PlayerStack")
	return player_stack

func _call_stack(method_name: String, args: Array) -> Variant:
	var stack: Node = _get_player_stack()
	if stack == null or not stack.has_method(method_name):
		return null
	return stack.callv(method_name, args)

func _connect_stack_signals() -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node == null:
		return
	for signal_name: String in ["layers_changed", "sticker_attached", "sticker_peeled"]:
		if events_node.has_signal(signal_name):
			var cb: Callable = Callable(self, "_on_stack_changed_signal")
			if not events_node.is_connected(signal_name, cb):
				events_node.connect(signal_name, cb)

func _on_stack_changed_signal(_a: Variant = null, _b: Variant = null) -> void:
	_apply_hitbox_modifier()
	_refresh_stack_icons()

func _ensure_stack_icons_node() -> void:
	_stack_icons_node = get_node_or_null("StackIcons") as Node2D
	if _stack_icons_node == null:
		_stack_icons_node = Node2D.new()
		_stack_icons_node.name = "StackIcons"
		_stack_icons_node.z_index = 4
		add_child(_stack_icons_node)

func _refresh_stack_icons() -> void:
	if _stack_icons_node == null or not is_instance_valid(_stack_icons_node):
		_ensure_stack_icons_node()
	if _stack_icons_node == null:
		return
	for child: Node in _stack_icons_node.get_children():
		_stack_icons_node.remove_child(child)
		child.queue_free()

	var stack: Node = _get_player_stack()
	if stack == null:
		return
	var stacks_dict: Variant = stack.get("stacks")
	if not (stacks_dict is Dictionary):
		return
	var dict: Dictionary = stacks_dict as Dictionary
	var hand_arr: Array = dict.get("hand", []) as Array
	var back_arr: Array = dict.get("back", []) as Array

	for i: int in range(back_arr.size()):
		var def: StickerDef = back_arr[i] as StickerDef
		if def != null and def.icon != null:
			var s := Sprite2D.new()
			s.texture = def.icon
			s.scale = Vector2.ONE * 0.58
			s.position = Vector2(-24.0 - i * 3.0, -12.0 + i * 15.0)
			s.rotation = deg_to_rad(-12.0)
			_stack_icons_node.add_child(s)
	for i: int in range(hand_arr.size()):
		var def: StickerDef = hand_arr[i] as StickerDef
		if def != null and def.icon != null:
			var s := Sprite2D.new()
			s.texture = def.icon
			s.scale = Vector2.ONE * 0.58
			s.position = Vector2(24.0 + i * 3.0, -12.0 + i * 15.0)
			s.rotation = deg_to_rad(12.0)
			_stack_icons_node.add_child(s)

func _find_sprite() -> void:
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite != null:
		if _orig_sprite_frames == null:
			_orig_sprite_frames = _sprite.sprite_frames
	_refresh_character_sprite()

func _refresh_character_sprite() -> void:
	if _sprite == null or not is_instance_valid(_sprite):
		_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite != null:
		if _orig_sprite_frames == null:
			_orig_sprite_frames = _sprite.sprite_frames
		var sf: SpriteFrames = CharacterSpriteFrames.build_for_character(_character_id)
		_has_char_frames = sf != null
		if _has_char_frames:
			_sprite.sprite_frames = sf
			_sprite_base_scale = Vector2.ONE * CHAR_SPRITE_SCALE
			_sprite.offset = Vector2(0.0, -12.0)
		else:
			if _orig_sprite_frames != null:
				_sprite.sprite_frames = _orig_sprite_frames
			_sprite_base_scale = Vector2.ONE
			_sprite.offset = Vector2.ZERO
		_sprite.visible = true
	_action_anim_remaining = 0.0
	_action_kind = ""
	if _char_visual != null and is_instance_valid(_char_visual):
		var cv: Node = _char_visual
		_char_visual = null
		if cv.get_parent() != null:
			cv.get_parent().remove_child(cv)
		cv.queue_free()
	_char_visual = null

func _exit_tree() -> void:
	if _slash_fx != null and is_instance_valid(_slash_fx):
		_slash_fx.queue_free()
	_slash_fx = null

func _setup_slash_fx_node() -> void:
	if _slash_fx != null and is_instance_valid(_slash_fx) and _slash_fx.is_inside_tree():
		return
	if _slash_fx != null and is_instance_valid(_slash_fx):
		_slash_fx.queue_free()
	_slash_fx = null
	var parent_node: Node = get_parent()
	if parent_node == null or not is_inside_tree():
		return
	var fx: Node2D = BladeSlashFxScript.new() as Node2D
	fx.name = "BladeSlashFx"
	fx.z_as_relative = false
	fx.z_index = 0
	parent_node.add_child(fx)
	if not fx.is_inside_tree():
		return
	# 本轮：刀光改画在玩家角色之下（纸背景之上、玩家之下），不再盖住玩家。
	var foot_fx: Node = parent_node.get_node_or_null("PlayerFootFx")
	if foot_fx != null:
		parent_node.move_child(fx, foot_fx.get_index() + 1)
	else:
		parent_node.move_child(fx, get_index())
	_slash_fx = fx
	_slash_fx.global_position = global_position + Vector2(0.0, -8.0)

func _lock_action_direction(kind: String, aim_angle: float) -> void:
	var info: Dictionary = CharacterSpriteFrames.pick_direction_group(aim_angle)
	_action_kind = kind
	_action_group = str(info["group"])
	_action_flip = bool(info["flip_h"])
	_action_eff_angle = float(info["angle"])
	_action_anim_remaining = CharacterSpriteFrames.action_duration_for(_character_id, kind)

func _play_action_anim_now() -> void:
	if _sprite == null or not is_instance_valid(_sprite) or not _has_char_frames:
		return
	var anim: StringName = StringName("%s_%s" % [_action_kind, _action_group])
	if _sprite.sprite_frames.has_animation(anim):
		_sprite.flip_h = _action_flip
		_sprite.animation = anim
		_sprite.frame = 0
		_sprite.play(anim)

func _trigger_slash_fx(angle_rad: float) -> void:
	_setup_slash_fx_node()
	var def: Dictionary = CharacterCatalog.get_def(_character_id)
	var dur: float = float(def.get("slash_duration", 0.2))
	var arc_deg: float = float(def.get("slash_arc_deg", 135.0))
	var c_main: Color = def.get("slash_color", Color(0.4, 0.78, 1.0, 0.95))
	var c_core: Color = def.get("slash_core_color", Color(0.86, 0.97, 1.0, 1.0))
	var accent: Color = def.get("accent_color", Color(0.25, 0.62, 0.92, 1.0))
	if _upgrade_count("eraser_head") > 0:
		c_main = Color(0.55, 0.82, 1.0, 0.95)
	# 贴纸技能表现：手槽顶层主动会改变刀光主色/弧长（纯视觉，不改变判定范围）。
	if _has_top_hand("fire"):
		c_main = Color(1.0, 0.48, 0.26, 0.98)
		c_core = Color(1.0, 0.93, 0.58, 1.0)
		accent = Color(1.0, 0.3, 0.16, 1.0)
		arc_deg += 18.0
	elif _has_top_hand("spike"):
		c_main = Color(0.56, 0.84, 0.22, 0.98)
		c_core = Color(0.93, 1.0, 0.7, 1.0)
		accent = Color(0.36, 0.68, 0.12, 1.0)
		arc_deg += 6.0
	elif _has_top_hand("dot"):
		c_main = Color(0.68, 0.44, 0.97, 0.98)
		c_core = Color(0.95, 0.9, 1.0, 1.0)
		accent = Color(0.5, 0.24, 0.86, 1.0)
	if _slash_fx != null and _slash_fx.has_method("trigger"):
		_slash_fx.global_position = global_position + Vector2(0.0, -8.0)
		_slash_fx.call("trigger", _character_id, angle_rad, dur, c_main, c_core, accent, arc_deg)

# ============================== 贴纸技能表现接入（纯视觉层） ==============================

func _setup_aura_fx() -> void:
	if _aura_fx != null and is_instance_valid(_aura_fx):
		return
	var aura: Node2D = PlayerAuraFxScript.new() as Node2D
	aura.name = "PlayerAuraFx"
	add_child(aura)
	move_child(aura, 0)
	_aura_fx = aura

func _fx_layer(kind: String = "") -> Node:
	if not is_inside_tree():
		return null
	# 以玩家为中心的贴身特效（刀光/挥砍/护盾/震地等）优先走脚下层 PlayerFootFx，画在角色之下。
	if not kind.is_empty():
		var foot_layer: Node = get_tree().get_first_node_in_group(FX_FOOT_GROUP)
		if foot_layer != null and foot_layer.has_method("is_player_foot_kind") and bool(foot_layer.call("is_player_foot_kind", kind)):
			return foot_layer
	return get_tree().get_first_node_in_group(FX_UPPER_GROUP)

func _fx_play(kind: String, pos: Vector2, dir: Vector2 = Vector2.RIGHT, params: Dictionary = {}) -> void:
	var layer: Node = _fx_layer(kind)
	if layer != null and layer.has_method("play"):
		layer.call("play", kind, pos, dir, params)

func _update_sprite_visual() -> void:
	if _sprite == null or not is_instance_valid(_sprite):
		_find_sprite()
	if _sprite == null or state_machine == null:
		return
	var current: PlayerState.State = state_machine.current_state
	_sprite.visible = true

	if current == PlayerState.State.DEAD:
		if _has_char_frames and _sprite.sprite_frames.has_animation(&"hurt"):
			if _sprite.animation != &"hurt":
				_sprite.play(&"hurt")
			_sprite.stop()
			_sprite.frame = 3
		else:
			_sprite.stop()
			_sprite.frame = 0
		_sprite.modulate.a = 0.5
		_sprite.scale = Vector2(_sprite_base_scale.x * _sprite_pop.x, _sprite_base_scale.y * _sprite_pop.y)
		return

	_sprite.modulate.a = 0.65 if (is_invincible() and current != PlayerState.State.DASH and int(Time.get_ticks_msec() / 60) % 2 == 0) else 1.0

	if not _has_char_frames:
		var fallback_anim: String = "idle"
		if current == PlayerState.State.HURT:
			fallback_anim = "hurt"
		elif current == PlayerState.State.ATTACK or current == PlayerState.State.THROW or _slap_visual_timer > 0.0:
			fallback_anim = "attack"
		elif velocity.length() > 14.0:
			fallback_anim = "move"
		if _sprite.sprite_frames.has_animation(StringName(fallback_anim)) and _sprite.animation != StringName(fallback_anim):
			_sprite.play(StringName(fallback_anim))
		if absf(_facing_direction.x) > 0.1:
			_sprite.flip_h = _facing_direction.x < 0.0
		_sprite.scale = Vector2(_sprite_base_scale.x * _sprite_pop.x, _sprite_base_scale.y * _sprite_pop.y)
		return

	var anim: String = "idle"
	var flip: bool = _facing_direction.x < 0.0
	if current == PlayerState.State.HURT:
		anim = "hurt"
		_action_anim_remaining = 0.0
		_action_kind = ""
	elif current == PlayerState.State.DASH:
		anim = "dash"
		_action_anim_remaining = 0.0
		_action_kind = ""
	elif _action_anim_remaining > 0.0 and _action_kind == "attack":
		anim = "attack_" + _action_group
		flip = _action_flip
	elif _action_anim_remaining > 0.0 and _action_kind == "throw":
		anim = "throw_" + _action_group
		flip = _action_flip
	elif velocity.length() > 14.0:
		anim = "move"

	if anim.begins_with("attack_") or anim.begins_with("throw_"):
		if _action_group == "u" or _action_group == "d":
			flip = false

	if not _sprite.sprite_frames.has_animation(StringName(anim)):
		anim = "idle"
	var anim_sn: StringName = StringName(anim)
	if _sprite.animation != anim_sn:
		_sprite.play(anim_sn)
	elif not _sprite.is_playing() and _sprite.sprite_frames.get_animation_loop(anim_sn):
		_sprite.play(anim_sn)
	_sprite.flip_h = flip
	_sprite.scale = Vector2(_sprite_base_scale.x * _sprite_pop.x, _sprite_base_scale.y * _sprite_pop.y)

func _is_enemy_target(body: Node2D) -> bool:
	if body.is_in_group("enemy"):
		return true
	if body is CollisionObject2D:
		return (((body as CollisionObject2D).collision_layer & ENEMY_COLLISION_LAYER) != 0)
	return false

func _idle_or_move_state(input_vector: Vector2) -> PlayerState.State:
	return PlayerState.State.MOVE if input_vector.length_squared() > 0.01 else PlayerState.State.IDLE

func _get_move_vector() -> Vector2:
	var actions: Array[StringName] = [ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN]
	for action_name: StringName in actions:
		if not InputMap.has_action(action_name):
			return Vector2.ZERO
	return Input.get_vector(ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN)

func _action_just_pressed(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)

func _action_just_released(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_released(action_name)

func _action_pressed(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_pressed(action_name)

func _set_property_if_present(target: Object, property_name: String, value: Variant) -> void:
	if target == null or not _has_property(target, property_name):
		return
	target.set(property_name, value)

func _has_property(target: Object, property_name: String) -> bool:
	for property_info: Dictionary in target.get_property_list():
		if str(property_info.get("name", "")) == property_name:
			return true
	return false

func _emit_hp_changed() -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node != null and events_node.has_signal("player_hp_changed"):
		events_node.emit_signal("player_hp_changed", hearts, max_hearts)

func _attach_failure_text(stack: Node, def: StickerDef) -> String:
	var run_state: Node = get_node_or_null(RUN_STATE_NODE_PATH)
	var cost: int = def.glue_cost
	var slot_max: int = 2
	var total_max: int = 4
	if stack.has_method("get_glue_cost"):
		cost = int(stack.call("get_glue_cost", def))
	if stack.has_method("get_max_slot_layers"):
		slot_max = int(stack.call("get_max_slot_layers"))
	if stack.has_method("get_max_layers_limit"):
		total_max = int(stack.call("get_max_layers_limit"))
	if run_state != null and int(run_state.get("glue")) < cost:
		return "胶水不足（需要 %d）！捡蓝色胶滴补充" % cost
	var slot_arr: Array = (stack.get("stacks") as Dictionary).get(def.slot, []) as Array
	if slot_arr.size() >= slot_max:
		return "%s已满（%d层），先撕下再叠" % ["手槽" if def.slot == "hand" else "背槽", slot_max]
	return "贴纸总层数已达上限（%d层）" % total_max

func _emit_notice(text: String, color: Color) -> void:
	_emit_events(&"notice_requested", [text, color])

func get_facing_direction() -> Vector2:
	return _facing_direction

## 仅供外观武器朝向参考（不影响拍击实际判定方向）。
func get_aim_direction_for_visual() -> Vector2:
	if is_inside_tree() and _prefer_mouse_aim:
		var to_mouse: Vector2 = get_global_mouse_position() - global_position
		if to_mouse.length() > 12.0:
			return to_mouse.normalized()
	return _facing_direction.normalized() if _facing_direction != Vector2.ZERO else Vector2.RIGHT

func get_slash_visual_timer() -> float:
	return _slap_visual_timer

func get_current_character_id() -> String:
	return _character_id

## 应用角色基础属性与外观；reset_health 为 true 时把当前心数补满到新上限。
func apply_character(character_id: String, reset_health: bool = true) -> void:
	_character_id = CharacterCatalog.normalize_id(character_id)
	var st: Dictionary = CharacterCatalog.get_stats(_character_id)
	max_hearts = float(st.get("max_hearts", max_hearts))
	base_speed = float(st.get("base_speed", base_speed))
	base_damage = float(st.get("base_damage", base_damage))
	throw_damage = float(st.get("throw_damage", throw_damage))
	attack_cooldown = float(st.get("attack_cooldown", attack_cooldown))
	dash_cooldown = float(st.get("dash_cooldown", dash_cooldown))
	dash_speed = float(st.get("dash_speed", dash_speed))
	if reset_health or not is_inside_tree():
		hearts = max_hearts
	if is_inside_tree():
		var stack: Node = _get_player_stack()
		if stack != null:
			stack.set("_base_move_speed", base_speed)
			_call_stack("recompute_stats", [])
			move_speed = float(get("move_speed"))
		else:
			move_speed = base_speed
		_refresh_character_sprite()
		_emit_hp_changed()

func _notify_char_action(_action_name: String, _dir: Vector2) -> void:
	pass

func _emit_events(event_name: StringName, args: Array) -> void:
	var events_node: Node = get_node_or_null(EVENTS_NODE_PATH)
	if events_node == null:
		return
	if not events_node.has_signal(event_name):
		var arg_names: Array = []
		for i: int in range(args.size()):
			arg_names.append("arg_%d" % i)
		events_node.add_user_signal(String(event_name), arg_names)
	events_node.callv("emit_signal", [event_name] + args)
