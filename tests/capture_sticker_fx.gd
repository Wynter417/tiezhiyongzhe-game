extends Node
## 贴纸技能表现增强——分阶段实机截图（非无头渲染）。运行：
## godot --path . res://tests/capture_sticker_fx.tscn -- --progress-file=<临时cfg> --out-dir=<目录> --mode=<stage1|stage2|stage3|stage4|all>

const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")
const TapeScene: PackedScene = preload("res://scenes/enemies/tape_mob.tscn")
const StapleScene: PackedScene = preload("res://scenes/enemies/staple_mob.tscn")
const CorrectionScene: PackedScene = preload("res://scenes/enemies/correction_mob.tscn")
const GluePickupScene: PackedScene = preload("res://scenes/pickups/glue_pickup.tscn")

var _out_dir: String = ""
var _mode: String = "all"
var _main: Node = null

func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.trim_prefix("--out-dir=")
		elif arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
	if _out_dir.is_empty():
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/fx_round/截图"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(220.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE FX TIMEOUT FALLBACK QUIT")
		get_tree().quit(1)
	)

func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _wait_physics(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame

func _snap(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = _out_dir.path_join(file_name)
	var err: Error = img.save_png(path)
	print("SAVED: " + path + " err=" + str(err))

func _ensure_main() -> void:
	var cs: Node = get_tree().current_scene
	if cs != null and cs != self and cs.get_script() == preload("res://scripts/main.gd"):
		_main = cs
	else:
		_main = preload("res://scenes/main.tscn").instantiate()
		get_tree().root.add_child(_main)
		await _wait_frames(6)

func _find_player() -> Node2D:
	for node: Node in get_tree().get_nodes_in_group("player"):
		if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
			return node as Node2D
	return null

func _start_game(cid: String, loadout: Array) -> Node2D:
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", cid)
	_main.call("_start_game_with_loadout", "endless", "", loadout, false)
	get_tree().paused = false
	await _wait_frames(16)
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		cam.position_smoothing_enabled = false
	var pl: Node2D = _find_player()
	rs.set("glue", 999)
	return pl

func _get_room() -> Node2D:
	var rm: Node = _main.get("room_manager") as Node
	if rm == null:
		return null
	return rm.get("room") as Node2D

func _clear_battlefield(room: Node2D) -> void:
	room.set_physics_process(false)
	var enemies_box: Node = room.get_node_or_null("Enemies")
	var proj_box: Node = room.get_node_or_null("Projectiles")
	if enemies_box != null:
		for ch: Node in enemies_box.get_children():
			enemies_box.remove_child(ch)
			ch.queue_free()
	if proj_box != null:
		for ch2: Node in proj_box.get_children():
			proj_box.remove_child(ch2)
			ch2.queue_free()
	var door_area: Area2D = room.get_node_or_null("ExitDoor") as Area2D
	if door_area != null:
		door_area.visible = false
	room.call("_set_door_node_active", false)

func _freeze_player(pl: Node2D, pos: Vector2, invincible_sec: float) -> void:
	pl.global_position = pos
	pl.set("velocity", Vector2.ZERO)
	pl.set("_prefer_mouse_aim", false)
	pl.set("_facing_direction", Vector2.RIGHT)
	pl.set("_invincible_remaining", invincible_sec)

## 生成一个静止的靶子敌人（不追人、不攻击，仅保留受击/状态表现与所有绘制）。
func _spawn_dummy(room: Node2D, scene: PackedScene, pos: Vector2) -> Node2D:
	var enemies_box: Node = room.get_node("Enemies")
	var node: Node2D = scene.instantiate() as Node2D
	enemies_box.add_child(node)
	node.global_position = pos
	node.set_meta("room_owner_id", room.get_instance_id())
	node.set_physics_process(false)
	node.set("velocity", Vector2.ZERO)
	return node

func _clear_enemies(room: Node2D) -> void:
	var enemies_box: Node = room.get_node_or_null("Enemies")
	if enemies_box == null:
		return
	for ch: Node in enemies_box.get_children():
		enemies_box.remove_child(ch)
		ch.queue_free()

func _mute_hurt_flash() -> void:
	var hud: Node = _main.get("hud") as Node
	if hud != null:
		hud.set("_hurt_alpha", 0.0)

func _reset_stack(pl: Node2D) -> void:
	var stack: Node = pl.get_node_or_null("PlayerStack")
	if stack == null:
		return
	var guard: int = 0
	while int(stack.call("get_total_layers")) > 0 and guard < 12:
		stack.call("peel", "hand")
		stack.call("peel", "back")
		guard += 1
	await _wait_physics(2)

func _attach(pl: Node2D, sticker_id: String) -> void:
	var ok: bool = bool(pl.call("try_attach_sticker", sticker_id))
	print("ATTACH %s -> %s" % [sticker_id, str(ok)])
	# 等贴上贴纸的金色爆花消散，避免干扰技能特效截图
	await _wait_physics(24)

func _finish() -> void:
	print("CAPTURE STICKER FX DONE mode=" + _mode)
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().quit(0)

func _run() -> void:
	await _wait_frames(6)
	await _ensure_main()
	if _mode == "stage1" or _mode == "all":
		await _stage1()
	if _mode == "stage2" or _mode == "all":
		await _stage2()
	if _mode == "stage3" or _mode == "all":
		await _stage3()
	if _mode == "stage4" or _mode == "all":
		await _stage4()
	await _finish()

# ============================== 阶段①：8 张贴纸顶层主动特效 ==============================

func _stage1() -> void:
	# --- 第一组：火/尖刺(手) + 胶带/纸板(背) ---
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var room: Node2D = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(535, 410))
	await _wait_physics(6)

	# 01 火焰拍击
	await _reset_stack(pl)
	await _attach(pl, "fire")
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	await _snap("s1_01_火焰拍击.png")
	await _wait_physics(34)

	# 02 尖刺突刺
	await _reset_stack(pl)
	await _attach(pl, "spike")
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	await _snap("s1_02_尖刺突刺.png")
	await _wait_physics(34)

	# 05 胶带射击（背槽顶层胶带主动）：拍击同时射出胶带弹
	await _reset_stack(pl)
	await _attach(pl, "tape")
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("s1_05_胶带射击.png")
	await _wait_physics(50)

	# 06a 纸板护盾就绪：玩家身上的金棕盾罩
	await _reset_stack(pl)
	await _attach(pl, "board")
	await _wait_physics(26)
	await _snap("s1_06a_纸板护盾_就绪盾罩.png")
	# 06b 纸板护盾格挡：盾罩破碎闪光
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	await _wait_physics(2)
	await _snap("s1_06b_纸板护盾_格挡破碎.png")
	await _wait_physics(30)

	# --- 第二组：点/订书钉(手) + 重物/磁铁(背) ---
	pl = await _start_game("swordsman", ["dot", "staple", "heavy", "magnet"])
	room = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(535, 410))
	await _wait_physics(6)

	# 03 三连拍余震（第一拍后 0.14s 的紫色余震环）
	await _reset_stack(pl)
	await _attach(pl, "dot")
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(11)
	await _snap("s1_03_三连拍余震.png")
	await _wait_physics(40)

	# 04 穿透钉弹（手槽顶层订书钉主动）
	await _reset_stack(pl)
	await _attach(pl, "staple")
	_spawn_dummy(room, EraserScene, Vector2(630, 410))
	_spawn_dummy(room, EraserScene, Vector2(770, 410))
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(7)
	await _snap("s1_04_穿透钉弹.png")
	await _wait_physics(50)

	# 07 震地重击（背槽顶层重物主动）
	await _reset_stack(pl)
	await _attach(pl, "heavy")
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("s1_07_震地重击.png")
	await _wait_physics(40)

	# 08 磁力脉冲（背槽顶层磁铁主动）
	await _reset_stack(pl)
	await _attach(pl, "magnet")
	_spawn_dummy(room, InkBlobScene, Vector2(480, 270))
	await _wait_physics(20)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(4)
	await _snap("s1_08_磁力脉冲.png")
	await _wait_physics(40)

# ============================== 阶段②：底层被动 + 敌人状态 ==============================

func _stage2() -> void:
	# --- 敌人六种状态总览 ---
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var room: Node2D = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(128, 360), 60.0)
	var e_burn: Node2D = _spawn_dummy(room, InkBlobScene, Vector2(300, 220))
	var e_tape: Node2D = _spawn_dummy(room, EraserScene, Vector2(640, 220))
	var e_pin: Node2D = _spawn_dummy(room, EraserScene, Vector2(980, 220))
	var e_break: Node2D = _spawn_dummy(room, StapleScene, Vector2(300, 520))
	var e_stun: Node2D = _spawn_dummy(room, CorrectionScene, Vector2(640, 520))
	var e_slow: Node2D = _spawn_dummy(room, TapeScene, Vector2(980, 520))
	await _wait_physics(4)
	e_burn.call("apply_burn", 160.0, 30.0)
	e_tape.call("apply_root", 30.0)
	e_pin.call("apply_pin", 30.0)
	e_break.call("apply_armor_break", 0.5)
	e_stun.call("apply_stun", 30.0)
	e_slow.call("apply_slow", 0.5, 30.0)
	await _wait_physics(26)
	await _snap("s2_01_敌人六种状态总览_灼烧_胶带_钉死_破甲_眩晕_减速.png")

	# --- 底层被动：余烬之触（拍击点燃，敌人身上冒火苗）---
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(530, 410))
	await _wait_physics(4)
	await _reset_stack(pl)
	await _attach(pl, "fire")
	await _attach(pl, "fire")
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("s2_02_余烬之触_拍击点燃与敌人灼烧火苗.png")
	await _wait_physics(34)

	# --- 底层被动：开刃磨锋（命中处绿白十字闪）---
	await _reset_stack(pl)
	await _attach(pl, "spike")
	await _attach(pl, "spike")
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	await _snap("s2_03_开刃磨锋_命中处十字闪.png")
	await _wait_physics(34)

	# --- 底层被动：反粘背胶（受击时胶带环 + 周围敌人被减速/粘胶带）---
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, InkBlobScene, Vector2(498, 404))
	await _reset_stack(pl)
	await _attach(pl, "tape")
	await _attach(pl, "tape")
	await _wait_physics(8)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	_mute_hurt_flash()
	await _wait_physics(4)
	await _snap("s2_04_反粘背胶_受击胶带环与敌人减速.png")
	await _wait_physics(40)

	# --- 底层被动：厚甲缓冲（纸板护盾冷却中受伤减免时的护甲闪环 + 充能弧）---
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	await _reset_stack(pl)
	await _attach(pl, "board")
	await _attach(pl, "board")
	await _wait_physics(8)
	pl.set("_shield_cooldown", 2.0)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	_mute_hurt_flash()
	await _wait_physics(3)
	await _snap("s2_05_厚甲缓冲_护甲闪环与护盾充能弧.png")
	await _wait_physics(30)

	# --- 第二组：点/订书钉(手) + 重物/磁铁(背) ---
	pl = await _start_game("swordsman", ["dot", "staple", "heavy", "magnet"])
	room = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(530, 410))
	await _wait_physics(6)

	# --- 底层被动：快手连拍（拍击瞬间角色周围的疾速弧环）---
	await _reset_stack(pl)
	await _attach(pl, "dot")
	await _attach(pl, "dot")
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("s2_06_快手连拍_角色疾速弧环.png")
	await _wait_physics(36)

	# --- 底层被动：钉痕（投掷钉弹带钉痕闪 + 穿透钉弹飞行）---
	await _reset_stack(pl)
	var eb: Node = room.get_node("Enemies")
	if eb != null:
		for ch: Node in eb.get_children():
			eb.remove_child(ch)
			ch.queue_free()
	_spawn_dummy(room, EraserScene, Vector2(670, 410))
	await _attach(pl, "staple")
	await _reset_stack(pl)
	await _attach(pl, "staple")
	await _wait_physics(12)
	pl.call("_try_throw_hand")
	await _wait_physics(6)
	await _snap("s2_07_钉痕_投掷钉弹与钉痕闪光.png")
	await _wait_physics(40)

	# --- 底层被动：重装护体（受伤减免时的重甲闪环）---
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	await _reset_stack(pl)
	await _attach(pl, "heavy")
	await _attach(pl, "heavy")
	await _wait_physics(6)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	_mute_hurt_flash()
	await _wait_physics(3)
	await _snap("s2_08_重装护体_重甲闪环.png")
	await _wait_physics(36)

	# --- 底层被动：胶水磁铁（大范围吸附 + 粉色牵引线；拾取时双倍胶水闪环）---
	await _reset_stack(pl)
	await _attach(pl, "magnet")
	await _attach(pl, "magnet")
	await _wait_physics(10)
	var pickups_box: Node = room.get_node_or_null("Pickups")
	if pickups_box != null:
		var pickup: Node2D = GluePickupScene.instantiate() as Node2D
		pickups_box.add_child(pickup)
		pickup.global_position = Vector2(640, 410)
		for _i: int in range(12):
			room.call("_update_pickup_magnet", 1.0 / 60.0)
			await _wait_physics(1)
		await _snap("s2_09_胶水磁铁_粉色牵引线吸附胶水.png")
		# 模拟被吸到身边拾取：触发双倍胶水表现
		pickup.global_position = pl.global_position + Vector2(14, 6)
		room.call("_on_pickup_body_entered", pl, pickup)
		await _wait_physics(3)
		await _snap("s2_10_胶水磁铁_双倍胶水拾取光环.png")

# ============================== 阶段③：打击感反馈 ==============================

func _stage3() -> void:
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var room: Node2D = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(530, 410))
	await _wait_physics(6)

	# 01 普通命中：命中瞬间顿帧 + 冲击星 + 伤害数字弹跳（16 号金黄数字）
	await _reset_stack(pl)
	await _attach(pl, "fire")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	print("HITSTOP s3_01 active=" + str(_main.call("is_hitstop_active")) + " time_scale=" + str(Engine.time_scale))
	await _snap("s3_01_普通命中_顿帧冲击星与数字弹跳.png")
	await _wait_physics(40)

	# 02 重击命中（尖刺双层：底层开刃磨锋 + 顶层尖刺突刺，单次伤害 > 420）：大号冲击星 + 大号橙金数字 + 更强震屏
	await _reset_stack(pl)
	await _attach(pl, "spike")
	await _attach(pl, "spike")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	print("HITSTOP s3_02 active=" + str(_main.call("is_hitstop_active")) + " time_scale=" + str(Engine.time_scale))
	await _snap("s3_02_重击命中_大星闪与大号橙金数字.png")
	await _wait_physics(40)

	# 03 伤害数字分级：灼烧跳伤（小号淡蓝 ~80）与主伤害（中号金黄）同屏；持续伤害不触发顿帧
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 60.0)
	_spawn_dummy(room, EraserScene, Vector2(530, 410))
	var e_burn: Node2D = _spawn_dummy(room, InkBlobScene, Vector2(660, 300))
	await _reset_stack(pl)
	await _attach(pl, "fire")
	await _wait_physics(20)
	e_burn.call("apply_burn", 160.0, 3.0)
	for _i: int in range(4):
		e_burn.call("_update_status_timers", 0.05)
		await _wait_physics(1)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(1)
	e_burn.call("_update_status_timers", 0.06)
	print("HITSTOP s3_03 (slap hit) active=" + str(_main.call("is_hitstop_active")))
	await _wait_physics(2)
	var dbg: Array = []
	for it: Dictionary in (_main.get("_fx_items") as Array):
		var nd: Node = it.get("node") as Node
		if nd is Label:
			dbg.append("%s@%s a=%.2f" % [(nd as Label).text, str((nd as Label).position), (nd as Label).modulate.a])
	print("FX DBG s3_03 labels: " + str(dbg))
	await _snap("s3_03_伤害数字分级_灼烧小数字与主伤害.png")
	await _wait_physics(40)

# ============================== 阶段④：组合爆发特效 ==============================

func _combo_shot(fx_layer: Node, id: String, center: Vector2, frames: int, file_name: String) -> void:
	_main.call("_clear_fx")
	if fx_layer != null:
		fx_layer.call("clear_fx")
	await _wait_physics(2)
	_mute_hurt_flash()
	_main.call("_on_combo_triggered", id, center)
	await _wait_physics(frames)
	var cnt: int = int(fx_layer.call("active_count")) if fx_layer != null else -1
	var has: bool = bool(fx_layer.call("has_kind", "combo_" + id)) if fx_layer != null else false
	print("COMBO %s kind=combo_%s active=%d has_kind=%s" % [id, id, cnt, str(has)])
	await _snap(file_name)
	await _wait_physics(44)

func _stage4() -> void:
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var room: Node2D = _get_room()
	_clear_battlefield(room)
	_freeze_player(pl, Vector2(330, 470), 180.0)
	var center := Vector2(660, 360)
	_spawn_dummy(room, InkBlobScene, center)
	await _wait_physics(8)
	var fx_layer: Node = get_tree().get_first_node_in_group("sticker_fx_layer")
	print("FX LAYER stage4: " + str(fx_layer))
	await _combo_shot(fx_layer, "fire_x3", center, 7, "s4_01_火焰三连_连环爆炸.png")
	await _combo_shot(fx_layer, "tape_x3", center, 8, "s4_02_胶带三连_定身传染.png")
	await _combo_shot(fx_layer, "spike_x3", center, 7, "s4_03_尖刺三连_破甲爆发.png")
	await _combo_shot(fx_layer, "staple_x3", center, 10, "s4_04_订书钉三连_四钉钉死.png")
	await _combo_shot(fx_layer, "magnet_x3", center, 8, "s4_05_磁铁三连_磁力漩涡.png")
	await _combo_shot(fx_layer, "fire_tape", center, 7, "s4_06_火胶组合_火焰胶带.png")
	await _combo_shot(fx_layer, "spike_tape", center, 7, "s4_07_刺胶组合_尖刺胶带.png")
	await _combo_shot(fx_layer, "heavy", center, 8, "s4_08_重物压顶_三重冲击环.png")