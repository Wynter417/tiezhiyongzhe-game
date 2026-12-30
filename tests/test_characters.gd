extends Node
## 四角色专项断言测试。运行方式（必须带临时 progress-file）：
## godot --headless --path . res://tests/test_characters_runner.tscn -- --progress-file=<临时cfg路径>

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const CharacterSpriteFrames = preload("res://scripts/player/character_sprite_frames.gd")
const PlayerScene: PackedScene = preload("res://scenes/player/player.tscn")
const CharacterSelectScene: PackedScene = preload("res://scenes/ui/character_select.tscn")
const StartMenuScene: PackedScene = preload("res://scenes/ui/start_menu.tscn")
const LoadoutSelectScene: PackedScene = preload("res://scenes/ui/loadout_select.tscn")
const MainScene: PackedScene = preload("res://scenes/main.tscn")
const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const TapeScene: PackedScene = preload("res://scenes/enemies/tape_mob.tscn")
const BossEraserScene: PackedScene = preload("res://scenes/enemies/boss_eraser.tscn")
const StapleScene: PackedScene = preload("res://scenes/enemies/staple_mob.tscn")
const PaperballScene: PackedScene = preload("res://scenes/enemies/paperball_mob.tscn")
const CorrectionScene: PackedScene = preload("res://scenes/enemies/correction_mob.tscn")
const RoomScene: PackedScene = preload("res://scenes/room/room.tscn")

var _failures: Array[String] = []
var _pass_count: int = 0

class DummyEnemy extends CharacterBody2D:
	var taken: Array[float] = []
	func _ready() -> void:
		add_to_group("enemy")
		collision_layer = 2
		collision_mask = 0
		var cs := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 16.0
		cs.shape = c
		add_child(cs)
	func take_damage(amount: float) -> void:
		taken.append(amount)
	func apply_knockback(_v: Vector2) -> void:
		pass

## 第 4 轮 Boss 专项测试用的假玩家：只加入 player 组并接收伤害/减速回调，避免依赖真实生命组件。
class DummyBossTarget extends Node2D:
	var hits: int = 0
	var slows: int = 0
	func _ready() -> void:
		add_to_group("player")
	func take_damage(_amount: float) -> void:
		hits += 1
	func apply_external_slow(_factor: float, _duration: float) -> void:
		slows += 1

func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass_count += 1
	else:
		_failures.append(msg)
		push_error("ASSERT FAIL: " + msg)

func _near(a: float, b: float, eps: float = 0.05) -> bool:
	return absf(a - b) <= eps

func _rect_inside_screen(ctrl: Control) -> bool:
	var r: Rect2 = ctrl.get_global_rect()
	return r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= 1281.0 and r.end.y <= 721.0 and r.size.x > 1.0 and r.size.y > 1.0

func _await_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _await_frames(2)
	_test_catalog()
	await _test_three_digit_numbers()
	await _test_new_mobs_and_boss_roll()
	_test_direction_and_frames()
	await _test_state_and_persistence()
	await _test_players()
	await _test_character_select_ui()
	await _test_menus_ui()
	await _test_main_integration()
	await _test_sticker_fx()
	await _test_round3()
	await _test_round4()
	await _test_round5()

	# 收尾：确保退出时解除暂停、恢复真实鼠标捕获默认态（测试进程独立，不影响真实存档）
	get_tree().paused = false
	if _failures.is_empty():
		print("PASS: test_characters.gd 全部通过，共 %d 条断言" % _pass_count)
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("FAIL_ITEM: " + f)
		print("FAIL: test_characters.gd 通过 %d 条，失败 %d 条" % [_pass_count, _failures.size()])
		get_tree().quit(1)

func _test_catalog() -> void:
	var all: Array = CharacterCatalog.get_all()
	_check(all.size() == 4, "目录应包含 4 个角色")
	var expected_ids: Array[String] = ["swordsman", "ronin", "heavy", "puppet"]
	var names_seen: Dictionary = {}
	var weapons_seen: Dictionary = {}
	for i: int in range(expected_ids.size()):
		var def: Dictionary = CharacterCatalog.get_def(expected_ids[i])
		_check(str(def["id"]) == expected_ids[i], "角色顺序第 %d 个应为 %s" % [i, expected_ids[i]])
		_check(not str(def["name"]).is_empty(), "角色显示名不能为空")
		_check(not str(def["weapon_name"]).is_empty(), "武器名不能为空")
		_check(load(str(def["portrait_path"])) is Texture2D, "立绘可加载: " + expected_ids[i])
		_check(str(def["portrait_path"]).ends_with("portrait_v2.png"), "立绘使用 B 方案定稿 portrait_v2: " + expected_ids[i])
		names_seen[str(def["name"])] = true
		weapons_seen[str(def["weapon_name"])] = true
	_check(names_seen.size() == 4, "4 个角色名互不相同")
	_check(weapons_seen.size() == 4, "4 把笔刀名互不相同")
	_check(CharacterCatalog.is_valid_id("puppet") and not CharacterCatalog.is_valid_id("unknown_x"), "is_valid_id 校验正确")
	_check(CharacterCatalog.normalize_id("unknown_x") == "swordsman", "非法角色 id 回退到 swordsman")
	var stats_s: Dictionary = CharacterCatalog.get_stats("swordsman")
	stats_s["max_hearts"] = 999
	_check(float(CharacterCatalog.get_stats("swordsman")["max_hearts"]) != 999.0, "get_stats 返回副本，外部修改不污染目录")

func _test_three_digit_numbers() -> void:
	# 三位数数值口径（×80 等比）：玩家输出、普通小怪血量三位数；Boss 允许四位数；玩家承伤仍为心数制。
	var expected_dmg: Dictionary = {"swordsman": [224.0, 160.0], "ronin": [280.0, 192.0], "heavy": [320.0, 112.0], "puppet": [160.0, 280.0]}
	for cid: String in expected_dmg.keys():
		var st: Dictionary = CharacterCatalog.get_stats(cid)
		var exp_pair: Array = expected_dmg[cid] as Array
		_check(_near(float(st["base_damage"]), float(exp_pair[0]), 0.01) and _near(float(st["throw_damage"]), float(exp_pair[1]), 0.01), cid + " 三位数伤害口径（挥刀/投掷）：%s/%s" % [str(st["base_damage"]), str(st["throw_damage"])])
		_check(float(st["base_damage"]) >= 100.0 and float(st["base_damage"]) <= 999.0 and float(st["throw_damage"]) >= 100.0 and float(st["throw_damage"]) <= 999.0, cid + " 挥刀/投掷均为三位数")
		_check(float(st["max_hearts"]) <= 8.0, cid + " 玩家承伤心数制保持不变")
		var lines: Array[String] = CharacterCatalog.stat_text_lines(cid)
		_check(lines[1].begins_with("挥刀 %d伤" % int(round(float(st["base_damage"])))) and lines[2].begins_with("投掷 %d伤" % int(round(float(st["throw_damage"])))), cid + " 角色卡伤害文案显示整数三位数：" + lines[1])
		var bars: Array = CharacterCatalog.stat_bars(cid)
		_check(str(bars[2]["value"]) == str(int(round(float(st["base_damage"])))) and str(bars[3]["value"]) == str(int(round(float(st["throw_damage"])))), cid + " 能力条数值显示三位数整数")
	var monster_cases: Array = [
		[InkBlobScene, 480.0, 1.0, "墨水怪"],
		[EraserScene, 960.0, 1.0, "橡皮擦怪"],
		[TapeScene, 640.0, 1.0, "胶带怪"],
		[BossEraserScene, 4800.0, 1.5, "Boss 橡皮擦大王"],
	]
	for case_item: Array in monster_cases:
		var scene: PackedScene = case_item[0] as PackedScene
		var mob: Node = scene.instantiate()
		add_child(mob)
		await _await_physics(1)
		_check(_near(float(mob.get("max_hp")), float(case_item[1]), 0.5), str(case_item[3]) + " 血量口径 = " + str(case_item[1]) + "（实际 " + str(mob.get("max_hp")) + "）")
		_check(_near(float(mob.get("contact_damage")), float(case_item[2]), 0.01), str(case_item[3]) + " 接触伤害保持心数制 = " + str(case_item[2]))
		if str(case_item[3]) != "Boss 橡皮擦大王":
			_check(float(mob.get("max_hp")) >= 100.0 and float(mob.get("max_hp")) <= 999.0, str(case_item[3]) + " 血量属于三位数")
		mob.queue_free()
		await _await_physics(1)
	_check(_near(StickerCombos.FIRE_BURN_DPS, 160.0, 0.01) and _near(StickerCombos.FIRE_EXPLOSION_DAMAGE, 320.0, 0.01) and _near(StickerCombos.STAPLE_PIN_DAMAGE, 480.0, 0.01) and _near(StickerCombos.MAGNET_VORTEX_DAMAGE, 240.0, 0.01), "贴纸固定组合伤害同步三位数（160/320/480/240）")
	var pk: Resource = load("res://resources/upgrades/page_knife.tres")
	_check(pk != null and str(pk.get("description")).contains("+80"), "撕页刀升级文案同步为 +80")

func _test_new_mobs_and_boss_roll() -> void:
	# ---------- 1) 新怪基础属性 ----------
	var new_cases: Array = [[StapleScene, 720.0, "订书钉怪"], [PaperballScene, 560.0, "纸团怪"], [CorrectionScene, 880.0, "修正带怪"]]
	for case_item: Array in new_cases:
		var mob: Node = (case_item[0] as PackedScene).instantiate()
		add_child(mob)
		await _await_physics(1)
		_check(_near(float(mob.get("max_hp")), float(case_item[1]), 0.5), str(case_item[2]) + " 血量三位数口径 = " + str(case_item[1]))
		_check(float(mob.get("max_hp")) >= 100.0 and float(mob.get("max_hp")) <= 999.0, str(case_item[2]) + " 血量属于三位数")
		_check(_near(float(mob.get("contact_damage")), 1.0, 0.01), str(case_item[2]) + " 接触伤害保持 1 心")
		_check(float(mob.get("body_radius")) >= 22.0, str(case_item[2]) + " 体型同步放大（碰撞半径 >=22）")
		mob.queue_free()
		await _await_physics(1)

	# ---------- 2) 搭建测试战场 ----------
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", "swordsman")
	var room_sim := Node2D.new()
	room_sim.name = "NewMobsTestRoom"
	add_child(room_sim)
	var enemies_box := Node2D.new()
	enemies_box.name = "Enemies"
	room_sim.add_child(enemies_box)
	var proj_box := Node2D.new()
	proj_box.name = "Projectiles"
	proj_box.add_to_group("projectile_container")
	room_sim.add_child(proj_box)

	var p: Node = PlayerScene.instantiate()
	room_sim.add_child(p)
	(p as Node2D).global_position = Vector2(600, 400)
	p.set("velocity", Vector2.ZERO)
	await _await_physics(2)

	# ---------- 3) 订书钉怪：三连钉扇形射击 ----------
	var staple: Node = StapleScene.instantiate()
	enemies_box.add_child(staple)
	(staple as Node2D).global_position = (p as Node2D).global_position + Vector2(240, 0)
	await _await_physics(110)
	_check(int(staple.get("shots_fired")) >= 1, "订书钉怪完成蓄力并开火（shots=" + str(staple.get("shots_fired")) + "）")
	var bullets: Array = []
	for ch: Node in proj_box.get_children():
		if ch is Area2D and ch.has_method("setup") and ch.get("direction") != null:
			bullets.append(ch)
	_check(bullets.size() >= 3, "订书钉怪一次射出 3 枚订书钉（实际 " + str(bullets.size()) + "）")
	var dirs: Dictionary = {}
	for b: Node in bullets:
		dirs[snappedf((b.get("direction") as Vector2).angle(), 0.01)] = true
	_check(dirs.size() >= 3, "三连钉呈扇形 3 个不同角度（实际 " + str(dirs.size()) + "）")
	staple.queue_free()
	for ch2: Node in proj_box.get_children():
		ch2.queue_free()
	(p as CharacterBody2D).set("hearts", float(p.get("max_hearts")))
	(p as CharacterBody2D).set("_invincible_remaining", 0.0)
	(p as CharacterBody2D).set("velocity", Vector2.ZERO)
	await _await_physics(3)

	# ---------- 4) 纸团怪：抛物线纸团落地 ----------
	var paper: Node = PaperballScene.instantiate()
	enemies_box.add_child(paper)
	(paper as Node2D).global_position = (p as Node2D).global_position + Vector2(260, 0)
	paper.set("_throw_cd_remaining", 0.05)
	var guard_throw: int = 0
	while int(paper.get("throws_fired")) < 1 and guard_throw < 100:
		guard_throw += 1
		await _await_physics(1)
	_check(int(paper.get("throws_fired")) >= 1, "纸团怪抛出抛物线纸团（throws=" + str(paper.get("throws_fired")) + "）")
	var paper_balls: Array = []
	for ch3: Node in proj_box.get_children():
		if str(ch3.name).begins_with("PaperBall"):
			paper_balls.append(ch3)
	_check(paper_balls.size() >= 1, "抛物线纸团投射物已进入战场")
	if paper_balls.size() >= 1:
		var pb: Node2D = paper_balls[0] as Node2D
		await _await_physics(14)
		var ball_node: Node2D = pb.get_node_or_null("Ball") as Node2D
		var shadow_node: Node2D = pb.get_node_or_null("Shadow") as Node2D
		var raised: bool = ball_node != null and shadow_node != null and ball_node.position.y < shadow_node.position.y - 10.0
		_check(raised, "纸团飞行途中抬升形成抛物线弧线（Ball.y=%.1f, Shadow.y=%.1f）" % [ball_node.position.y if ball_node != null else 999.0, shadow_node.position.y if shadow_node != null else 999.0])
		await _await_physics(110)
		_check(not is_instance_valid(pb) or pb.is_queued_for_deletion(), "纸团落地后自动销毁")
	paper.queue_free()
	for ch4: Node in proj_box.get_children():
		ch4.queue_free()
	(p as CharacterBody2D).set("hearts", float(p.get("max_hearts")))
	(p as CharacterBody2D).set("_invincible_remaining", 0.0)
	await _await_physics(3)

	# ---------- 5) 修正带怪：留下减速粘带 & 玩家减速 ----------
	var corr: Node = CorrectionScene.instantiate()
	enemies_box.add_child(corr)
	(corr as Node2D).global_position = (p as Node2D).global_position + Vector2(360, 0)
	await _await_physics(60)
	_check(int(corr.get("zones_dropped")) >= 1, "修正带怪走过留下减速粘带（zones=" + str(corr.get("zones_dropped")) + "）")
	var zones: Array = []
	for ch5: Node in proj_box.get_children():
		if ch5 is Area2D and ch5.get_script() == preload("res://scripts/projectiles/correction_tape_zone.gd"):
			zones.append(ch5)
	_check(zones.size() >= 1, "减速粘带区域存在于战场")
	var base_spd: float = float(p.call("_get_effective_move_speed"))
	if zones.size() >= 1:
		var zone: Node2D = zones[0] as Node2D
		zone.global_position = (p as Node2D).global_position
		await _await_physics(4)
		var slowed_spd: float = float(p.call("_get_effective_move_speed"))
		_check(slowed_spd < base_spd * 0.8, "踩上粘带后玩家移速降低（" + str(base_spd) + " -> " + str(slowed_spd) + "）")
		zone.global_position = Vector2(50, 50)
		await _await_physics(28)
		_check(_near(float(p.call("_get_effective_move_speed")), base_spd, 1.0), "离开粘带后玩家移速恢复")
	corr.queue_free()
	for ch6: Node in proj_box.get_children():
		ch6.queue_free()
	await _await_physics(3)

	# ---------- 6) Boss 滚动橡皮擦冲撞 ----------
	var boss: Node = BossEraserScene.instantiate()
	enemies_box.add_child(boss)
	(boss as Node2D).global_position = Vector2(250, 400)
	(p as Node2D).global_position = Vector2(520, 400)
	(p as CharacterBody2D).set("hearts", float(p.get("max_hearts")))
	(p as CharacterBody2D).set("_invincible_remaining", 0.0)
	boss.set("_roll_timer", 0.05)
	await _await_physics(12)
	_check(int(boss.get("roll_charge_count")) >= 1, "Boss 进入滚动橡皮擦冲撞蓄力（count=" + str(boss.get("roll_charge_count")) + "）")
	_check(int(boss.get("boss_state")) == 5, "Boss 状态切到 ROLL_WINDUP（实际 " + str(boss.get("boss_state")) + "）")
	var warn: Node2D = boss.get("_roll_warning") as Node2D
	_check(warn != null and is_instance_valid(warn) and warn.visible, "冲撞前地面出现红色预警带")
	var bx_before: float = (boss as Node2D).global_position.x
	await _await_physics(80)
	var bx_after: float = (boss as Node2D).global_position.x
	_check(bx_after - bx_before > 120.0, "Boss 冲撞阶段高速前冲（位移 %.1f）" % (bx_after - bx_before))
	_check(float(p.get("hearts")) < float(p.get("max_hearts")), "冲撞命中玩家造成伤害（hearts=%.2f）" % float(p.get("hearts")))
	_check(int(boss.get("boss_state")) == 7 or int(boss.get("boss_state")) == 0 or int(boss.get("boss_state")) == 1, "冲撞后进入硬直恢复或回到追击（state=" + str(boss.get("boss_state")) + "）")
	boss.queue_free()
	room_sim.queue_free()
	await _await_physics(2)

	# ---------- 7) 刷怪权重：第 1 页不出新怪，第 2 页起逐步出现 ----------
	var probe: Node = RoomScene.instantiate()
	add_child(probe)
	await _await_physics(1)
	probe.set("page_number", 1)
	var page1_new: int = 0
	for r_idx: int in range(1, 6):
		probe.set("room_in_page", r_idx)
		for _n: int in range(120):
			var sc: PackedScene = probe.call("_pick_normal_enemy_scene") as PackedScene
			if sc == StapleScene or sc == PaperballScene or sc == CorrectionScene:
				page1_new += 1
	_check(page1_new == 0, "第 1 页普通房不刷出新怪（实际 " + str(page1_new) + "）")
	probe.set("page_number", 2)
	probe.set("room_in_page", 5)
	var page2_counts: Dictionary = {}
	for _n2: int in range(600):
		var sc2: PackedScene = probe.call("_pick_normal_enemy_scene") as PackedScene
		page2_counts[sc2] = int(page2_counts.get(sc2, 0)) + 1
	_check(int(page2_counts.get(StapleScene, 0)) > 0 and int(page2_counts.get(PaperballScene, 0)) > 0 and int(page2_counts.get(CorrectionScene, 0)) > 0, "第 2 页后期普通房可刷出 3 种新怪：" + str(page2_counts.get(StapleScene, 0)) + "/" + str(page2_counts.get(PaperballScene, 0)) + "/" + str(page2_counts.get(CorrectionScene, 0)))
	_check(int(page2_counts.get(InkBlobScene, 0)) + int(page2_counts.get(TapeScene, 0)) + int(page2_counts.get(EraserScene, 0)) > 0, "第 2 页仍保留旧怪出现")
	probe.queue_free()
	await _await_physics(2)

func _test_direction_and_frames() -> void:
	var cases: Array = [
		[0.0, "r", false, 0.0],
		[45.0, "dr", false, 45.0],
		[90.0, "d", false, 90.0],
		[135.0, "dr", true, 135.0],
		[180.0, "r", true, 180.0],
		[-135.0, "ur", true, -135.0],
		[-90.0, "u", false, -90.0],
		[-45.0, "ur", false, -45.0],
		[22.0, "r", false, 0.0],
		[23.0, "dr", false, 45.0],
		[-67.0, "ur", false, -45.0],
		[-68.0, "u", false, -90.0],
	]
	for c: Array in cases:
		var info: Dictionary = CharacterSpriteFrames.pick_direction_group(deg_to_rad(float(c[0])))
		var exp_ang: float = deg_to_rad(float(c[3]))
		_check(str(info["group"]) == str(c[1]) and bool(info["flip_h"]) == bool(c[2]) and _near(float(info["angle"]), exp_ang, 0.01),
			"方向组就近映射角度 %s° -> %s flip=%s" % [str(c[0]), str(c[1]), str(c[2])])
	for cid: String in ["swordsman", "ronin", "heavy", "puppet"]:
		_check(CharacterSpriteFrames.has_full_frames(cid), cid + " 56 张序列帧全部存在")
		var sf: SpriteFrames = CharacterSpriteFrames.build_for_character(cid)
		_check(sf != null, cid + " 构建独立 SpriteFrames 成功")
		if sf != null:
			for g: String in CharacterSpriteFrames.GROUP_NAMES:
				var anim: StringName = StringName(g)
				_check(sf.has_animation(anim) and sf.get_frame_count(anim) == 4, cid + " 动画组 4 帧齐全: " + g)
			var t0: Texture2D = sf.get_frame_texture(&"idle", 0)
			_check(t0 != null and t0.get_width() == 384 and t0.get_height() == 384, cid + " 序列帧贴图为 384x384")
			_check(sf.get_animation_loop(&"idle") and sf.get_animation_loop(&"move"), cid + " idle/move 设置循环")
			_check(not sf.get_animation_loop(&"attack_r") and not sf.get_animation_loop(&"throw_r"), cid + " attack/throw 不循环")
		_check(_near(CharacterSpriteFrames.action_duration_for(cid, "attack"), 4.0 / CharacterSpriteFrames.attack_fps_for(cid), 0.001), cid + " 攻击锁组时长等于 4 帧时长")

func _test_state_and_persistence() -> void:
	var rs: Node = get_node("/root/RunState")
	var prog: Node = get_node("/root/Progress")
	# 安全铁律：存档路径必须已被 --progress-file 重定向到临时目录
	_check(str(prog.get("save_path")) != "user://progress.cfg" and str(prog.get("save_path")).contains("progress-file") == false, "临时存档路径生效（非 user://progress.cfg）：" + str(prog.get("save_path")))
	_check(str(prog.get("save_path")).begins_with("C:") or str(prog.get("save_path")).contains("Temp"), "临时存档位于系统临时目录")

	rs.call("set_character", "ronin")
	_check(str(rs.call("get_character_id")) == "ronin", "RunState.set_character 生效")
	_check(not bool(rs.call("set_character", "invalid_id")) and str(rs.call("get_character_id")) == "ronin", "RunState 拒绝非法角色 id")
	rs.call("reset_run")
	_check(str(rs.call("get_character_id")) == "ronin", "reset_run 不清除所选角色")

	prog.call("set_last_character", "heavy")
	_check(str(prog.get("last_character")) == "heavy", "Progress.set_last_character 更新字段")
	_check(str(rs.call("get_character_id")) == "heavy", "Progress.set_last_character 同步到 RunState")

	var cfg := ConfigFile.new()
	_check(cfg.load(str(prog.get("save_path"))) == OK and str(cfg.get_value("progress", "last_character", "")) == "heavy", "存档 cfg 中 last_character 落盘为 heavy")

	# 模拟重启：把内存角色改掉，再从 cfg 重新加载并同步
	rs.call("set_character", "swordsman")
	prog.call("load_progress")
	prog.call("_sync_character_to_run_state")
	_check(str(rs.call("get_character_id")) == "heavy", "重启重读存档后角色恢复为 heavy")

	cfg.set_value("progress", "last_character", "broken_id")
	cfg.save(str(prog.get("save_path")))
	prog.call("load_progress")
	prog.call("_sync_character_to_run_state")
	_check(str(prog.get("last_character")) == "swordsman" and str(rs.call("get_character_id")) == "swordsman", "存档损坏角色 id 自动回退默认小剑客")

	rs.call("set_character", "swordsman")
	prog.call("set_last_character", "swordsman")
	await _await_frames(1)

func _test_players() -> void:
	var rs: Node = get_node("/root/RunState")
	var prog: Node = get_node("/root/Progress")
	# 防止测试期间真实敌人或新手任务干扰：直接单测 Player 实例
	for cid: String in ["swordsman", "ronin", "heavy", "puppet"]:
		rs.call("set_character", cid)
		var p: Node = PlayerScene.instantiate()
		add_child(p)
		await _await_physics(2)
		var st: Dictionary = CharacterCatalog.get_stats(cid)
		_check(str(p.call("get_current_character_id")) == cid, "玩家实例角色 id = " + cid)
		_check(_near(float(p.get("max_hearts")), float(st["max_hearts"])) and _near(float(p.get("hearts")), float(st["max_hearts"])), cid + " 最大生命与初始生命正确：" + str(p.get("max_hearts")))
		_check(_near(float(p.get("base_speed")), float(st["base_speed"])) and _near(float(p.get("move_speed")), float(st["base_speed"])), cid + " 基础/实际移速与 PlayerStack 一致：" + str(p.get("move_speed")))
		_check(_near(float(p.get("base_damage")), float(st["base_damage"])), cid + " 挥刀基础伤害 = " + str(st["base_damage"]))
		_check(_near(float(p.get("throw_damage")), float(st["throw_damage"])), cid + " 投掷伤害 = " + str(st["throw_damage"]))
		_check(_near(float(p.get("attack_cooldown")), float(st["attack_cooldown"])), cid + " 挥刀 CD 正确")
		_check(_near(float(p.get("dash_cooldown")), float(st["dash_cooldown"])) and _near(float(p.get("dash_speed")), float(st["dash_speed"])), cid + " 冲刺 CD 与速度正确")

		# B 方案：代码拼装节点移除，改用 AnimatedSprite2D 播放 56 帧序列帧
		var cv: Node = p.get("_char_visual") as Node
		_check(cv == null, cid + " A 方案 CharacterVisual 已移除（_char_visual 为 null）")
		_check(bool(p.get("_has_char_frames")), cid + " 已启用角色专属 SpriteFrames")
		var sp_node: AnimatedSprite2D = p.get("_sprite") as AnimatedSprite2D
		_check(sp_node != null and sp_node.visible, cid + " AnimatedSprite2D 可见并承载序列帧")

		# 独立方向组映射与碰撞区对齐单元验证（直接锁组，不受鼠标移动事件影响）
		p.call("_lock_action_direction", "attack", deg_to_rad(180.0))
		p.call("_update_sprite_visual")
		_check(str(p.get("_action_group")) == "r" and bool(p.get("_action_flip")), cid + " 朝左180°锁组复用 r 并 flip_h=true")
		_check(String(sp_node.animation) == "attack_r" and sp_node.flip_h, cid + " 左向镜像精灵播 attack_r 且 flip_h=true")
		p.call("_lock_action_direction", "attack", deg_to_rad(-90.0))
		p.call("_update_sprite_visual")
		_check(String(sp_node.animation) == "attack_u" and not sp_node.flip_h, cid + " 正上90°锁组播 attack_u 不镜像")

		# 真实 slap 战斗验证（敌人动态摆在真实瞄准射线上，保证命中且与方向组自洽）
		var room_sim := Node2D.new()
		room_sim.name = "TestRoom_" + cid
		add_child(room_sim)
		remove_child(p)
		room_sim.add_child(p)
		var enemies_box := Node2D.new()
		enemies_box.name = "Enemies"
		room_sim.add_child(enemies_box)

		(p as Node2D).global_position = Vector2(1200, 1200)
		p.set("velocity", Vector2.ZERO)
		p.set("_prefer_mouse_aim", false)
		p.set("_facing_direction", Vector2.RIGHT)
		p.call("_stop_slap")
		p.set("_action_anim_remaining", 0.0)
		p.set("_action_kind", "")
		var enemy := DummyEnemy.new()
		room_sim.add_child(enemy)
		enemy.global_position = (p as Node2D).global_position + Vector2(40, 0)
		await _await_physics(3)
		enemy.global_position = (p as Node2D).global_position + Vector2(40, 0)
		await _await_physics(2)
		var aim_now: Vector2 = (p.call("_get_aim_direction") as Vector2).normalized()
		enemy.global_position = (p as Node2D).global_position + aim_now * 40.0
		p.set("_attack_cd_remaining", 0.0)
		var slap_ok: bool = bool(p.call("_try_slap"))
		await _await_physics(1)
		_check(slap_ok, cid + " _try_slap 触发成功")
		_check(enemy.taken.size() >= 1 and _near(enemy.taken[0], float(st["base_damage"]), 0.05), cid + " 实战挥刀命中伤害 = 角色笔刀伤害 %.1f" % float(st["base_damage"]))
		_check(str(p.get("_action_kind")) == "attack" and str(p.get("_action_group")) != "", cid + " 攻击锁组 kind=attack 生效")
		var slap_area: Node2D = p.get("_slap_area") as Node2D
		var eff_a: float = float(p.get("_action_eff_angle"))
		_check(slap_area != null and slap_area.position.distance_to(Vector2.from_angle(eff_a) * 38.0) < 0.5 and _near(slap_area.rotation, eff_a, 0.01), cid + " 拍击碰撞区偏移与朝向对齐有效方向角")
		p.call("_update_sprite_visual")
		_check(String(sp_node.animation) == "attack_" + str(p.get("_action_group")), cid + " 精灵播放对应方向 attack 序列帧（" + String(sp_node.animation) + "）")
		var fx: Node2D = p.get("_slash_fx") as Node2D
		_check(fx != null and is_instance_valid(fx) and fx.visible, cid + " 卡通月牙刀光节点已触发显示")
		if fx != null and is_instance_valid(fx):
			_check(fx.get_parent() == room_sim and fx.get_index() < enemies_box.get_index(), cid + " 刀光位于 Player 与 Enemies 之间（在敌人下层，绝不盖敌人）")
			_check(_near(wrapf(fx.rotation - eff_a, -PI, PI), 0.0, 0.01), cid + " 刀光旋转角度贴合方向组有效角度")

		# 投掷动作序列帧验证（直接锁 throw 方向组验证动画播放，并验证刀光被清理/不叠加新刀光）
		if fx != null:
			fx.call("stop_fx")
		p.call("_stop_slap")
		p.set("_action_anim_remaining", 0.0)
		p.set("_action_kind", "")
		p.call("_lock_action_direction", "throw", deg_to_rad(-40.0))
		p.call("_update_sprite_visual")
		_check(String(sp_node.animation) == "throw_ur" and not sp_node.flip_h, cid + " 右上投掷播放 throw_ur 序列帧")
		_check(fx == null or not fx.visible, cid + " 投掷动作无挥刀刀光残留")

		# 冲刺与受击打断锁组
		p.set("_dash_cooldown_remaining", 0.0)
		p.call("_try_start_dash", Vector2.RIGHT)
		p.call("_update_sprite_visual")
		_check(String(sp_node.animation) == "dash" and _near(float(p.get("_action_anim_remaining")), 0.0, 0.001), cid + " 冲刺打断攻击锁组并播放 dash")
		p.set("_dash_remaining", 0.0)
		p.get("state_machine").set("current_state", 0)
		p.set("_invincible_remaining", 0.0)
		p.set("hearts", float(p.get("max_hearts")))
		p.call("_stop_slap")
		var hurt_ok: bool = bool(p.call("take_damage", 1.0))
		p.set("_invincible_remaining", 0.0)
		p.call("_update_sprite_visual")
		_check(hurt_ok and _near(float(p.get("hearts")), float(st["max_hearts"]) - 1.0), cid + " 受击扣血正确")
		_check(float(p.get("_hurt_remaining")) > 0.0 and String(sp_node.animation) == "hurt", cid + " 受击打断攻击并播放 hurt 序列帧")

		# 确保撕掉所有贴纸、卸下状态效果，恢复裸奔移速后再测热切换基础移速
		var stack_node: Node = p.get("_stack") as Node
		if stack_node == null:
			stack_node = p.get_node_or_null("PlayerStack")
		if stack_node == null:
			for ch: Node in p.get_children():
				if ch.has_method("peel") and ch.has_method("get_total_layers"):
					stack_node = ch
					break
		if stack_node != null and stack_node.has_method("peel"):
			var guard_peel: int = 0
			while int(stack_node.call("get_total_layers")) > 0 and guard_peel < 20:
				stack_node.call("peel", "hand")
				stack_node.call("peel", "back")
				guard_peel += 1

		enemy.queue_free()
		room_sim.remove_child(p)
		room_sim.queue_free()
		add_child(p)
		await _await_physics(2)

		# 同一玩家实例中途切换角色：移速缓存需同步刷新而非回退 185
		var other: String = "puppet" if cid != "puppet" else "heavy"
		p.call("apply_character", other, false)
		var ost: Dictionary = CharacterCatalog.get_stats(other)
		_check(str(p.call("get_current_character_id")) == other and _near(float(p.get("move_speed")), float(ost["base_speed"])), cid + " -> " + other + " 热切换角色后移速正确：" + str(p.get("move_speed")))

		p.queue_free()
		await _await_physics(2)

	# 恢复默认测试环境
	rs.call("set_character", "swordsman")
	prog.call("set_last_character", "swordsman")

func _await_physics(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame

func _test_character_select_ui() -> void:
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", "ronin")

	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var cs: Control = CharacterSelectScene.instantiate() as Control
	layer.add_child(cs)
	await _await_frames(3)

	cs.call("open_select", "")
	await _await_frames(3)
	_check(bool(cs.call("is_open")) and cs.visible, "角色选择页 open_select 后打开")
	_check(str(cs.call("get_selected_character")) == "ronin", "open_select 默认读取 RunState 当前角色 ronin")

	var card: PanelContainer = cs.get_node("Card") as PanelContainer
	_check(_rect_inside_screen(card), "角色选择页主面板完整处于 1280x720 内：" + str(card.get_global_rect()))

	for cid: String in ["swordsman", "ronin", "heavy", "puppet"]:
		var btn: Button = cs.call("get_card_button", cid) as Button
		_check(btn != null and is_instance_valid(btn) and _rect_inside_screen(btn), "角色卡片按钮可见且不出屏：" + cid)
	var confirm_btn: Button = cs.find_child("ConfirmButton", true, false) as Button
	_check(confirm_btn != null and _rect_inside_screen(confirm_btn), "确认按钮存在且不出屏：" + (str(confirm_btn.get_global_rect()) if confirm_btn != null else "null"))
	var back_btn: Button = cs.find_child("BackButton", true, false) as Button
	_check(back_btn != null and _rect_inside_screen(back_btn), "返回按钮存在且不出屏")

	# 点选隔离：只改本页预览，不写 RunState
	(rs.get_node("/root/RunState") as Node)
	var ronin_btn: Button = cs.call("get_card_button", "ronin") as Button
	ronin_btn.pressed.emit()
	_check(str(cs.call("get_selected_character")) == "ronin" and str(rs.call("get_character_id")) == "ronin", "选中已选卡正常")
	var puppet_btn: Button = cs.call("get_card_button", "puppet") as Button
	puppet_btn.pressed.emit()
	_check(str(cs.call("get_selected_character")) == "puppet", "点击纸偶卡更新本页选中")
	_check(str(rs.call("get_character_id")) == "ronin", "未点确认前不会修改 RunState 已存角色")
	var pv: Node = cs.call("get_preview_visual") as Node
	_check(pv != null and str(pv.call("get_character_id")) == "puppet", "右侧预览角色实时切为纸偶")
	_check(pv != null and bool(pv.get("_has_frames")), "右侧预览组件使用 B 方案序列帧（非 A 拼装）")
	_check(not bool(cs.call("select_character", "not_exist")), "select_character 拒绝非法 id")
	for cid_check: String in ["swordsman", "ronin", "heavy", "puppet"]:
		cs.call("select_character", cid_check)
		await _await_frames(1)
		_check(bool(pv.get("_has_frames")) and str(pv.get("_character_id")) == cid_check, "切换角色卡后右侧预览序列帧同步为 " + cid_check)

	# 演示按钮触发动作（新序列帧组与刀光开关）
	var demo_slash: Button = cs.find_child("DemoButton_slash", true, false) as Button
	_check(demo_slash != null, "挥刀演示按钮存在")
	if demo_slash != null:
		demo_slash.pressed.emit()
		await _await_frames(1)
		var psp: AnimatedSprite2D = pv.call("get_sprite") as AnimatedSprite2D
		_check(psp != null and String(psp.animation).begins_with("attack_"), "点击「挥刀 J」按钮播放 attack_* 序列帧（实际 " + (String(psp.animation) if psp != null else "null") + "）")
		var pfx: Node = pv.get("_fx") as Node
		_check(pfx != null and bool(pfx.get("visible")), "挥刀演示同步触发专属刀光")
	var demo_throw: Button = cs.find_child("DemoButton_throw", true, false) as Button
	_check(demo_throw != null, "投掷演示按钮存在")
	if demo_throw != null:
		demo_throw.pressed.emit()
		await _await_frames(1)
		var psp2: AnimatedSprite2D = pv.call("get_sprite") as AnimatedSprite2D
		_check(psp2 != null and String(psp2.animation).begins_with("throw_"), "点击「投掷 K」按钮播放 throw_* 序列帧")
	var demo_dash: Button = cs.find_child("DemoButton_dash", true, false) as Button
	if demo_dash != null:
		demo_dash.pressed.emit()
		await _await_frames(1)
		var psp3: AnimatedSprite2D = pv.call("get_sprite") as AnimatedSprite2D
		_check(psp3 != null and String(psp3.animation) == "dash", "点击「冲刺 L」按钮播放 dash 序列帧")

	# 取消（Esc）不写存档
	var got_back: Array = []
	cs.connect("back_requested", func() -> void: got_back.append(true))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	cs.call("_input", esc)
	_check(got_back.size() == 1 and not cs.visible, "按 Esc 关闭角色页并发出 back_requested")
	_check(str(rs.call("get_character_id")) == "ronin", "Esc 取消后 RunState 仍为原角色 ronin")

	# 确认写信号
	cs.call("open_select", "puppet")
	await _await_frames(2)
	var got_confirm: Array = []
	cs.connect("confirmed", func(id: String) -> void: got_confirm.append(id))
	confirm_btn.pressed.emit()
	_check(got_confirm.size() == 1 and str(got_confirm[0]) == "puppet" and not cs.visible, "点确认按钮发出 confirmed(puppet) 并关闭")

	layer.queue_free()
	await _await_frames(1)
	rs.call("set_character", "swordsman")

func _test_menus_ui() -> void:
	var rs: Node = get_node("/root/RunState")
	var prog: Node = get_node("/root/Progress")
	rs.call("set_character", "heavy")

	var layer := CanvasLayer.new()
	layer.layer = 101
	add_child(layer)

	# 开始页
	var sm: Control = StartMenuScene.instantiate() as Control
	layer.add_child(sm)
	sm.call("show_menu")
	await _await_frames(4)
	var sm_char_btn: Button = sm.find_child("CharacterButton", true, false) as Button
	_check(sm_char_btn != null and _rect_inside_screen(sm_char_btn), "开始页「角色选择」按钮存在且在屏幕内")
	var sm_panel: PanelContainer = sm.find_child("CharacterPanel", true, false) as PanelContainer
	_check(sm_panel != null and _rect_inside_screen(sm_panel), "开始页角色栏面板完整在屏幕内：" + (str(sm_panel.get_global_rect()) if sm_panel != null else "null"))
	var quit_btn: Button = sm.find_child("QuitButton", true, false) as Button
	if quit_btn == null:
		for b: Node in sm.find_children("*", "Button", true, false):
			if (b as Button).text == "退出游戏":
				quit_btn = b as Button
	_check(quit_btn != null and _rect_inside_screen(quit_btn), "开始页「退出游戏」按钮仍在 720 高度内：" + (str(quit_btn.get_global_rect()) if quit_btn != null else "null"))
	var got_sm_sig: Array = []
	sm.connect("character_select_requested", func() -> void: got_sm_sig.append(true))
	if sm_char_btn != null:
		sm_char_btn.pressed.emit()
	_check(got_sm_sig.size() == 1, "开始页「角色选择」按钮发出 character_select_requested 信号")

	# 贴纸自选页（解锁全部 8 张贴纸做最拥挤场景测试）
	var all_ids: Array[String] = []
	var gd: Node = get_node("/root/GameData")
	for item: Variant in gd.call("get_all_stickers"):
		if item != null:
			var sid: String = str(item.get("id"))
			if not sid.is_empty():
				all_ids.append(sid)
	if not all_ids.is_empty():
		prog.set("unlocked_stickers", all_ids)
	var ls: Control = LoadoutSelectScene.instantiate() as Control
	layer.add_child(ls)
	ls.call("open_select", [])
	await _await_frames(4)
	var ls_card: Control = ls.get("panel") as Control
	if ls_card == null:
		for child: Node in ls.get_children():
			if child is PanelContainer and (child as PanelContainer).size.x > 1000.0:
				ls_card = child as Control
				break
	_check(ls_card != null and _rect_inside_screen(ls_card), "贴纸自选页主面板（8 卡）在 720 高度内：" + (str(ls_card.get_global_rect()) if ls_card != null else "null"))
	var change_btn: Button = ls.find_child("ChangeCharacterButton", true, false) as Button
	_check(change_btn != null and _rect_inside_screen(change_btn), "贴纸自选页「更换角色」按钮存在且在屏幕内")
	var ls_confirm: Button = ls.find_child("ConfirmButton", true, false) as Button
	if ls_confirm == null:
		ls_confirm = ls.get("_confirm_button") as Button
	_check(ls_confirm != null and _rect_inside_screen(ls_confirm), "贴纸自选页确认按钮不出屏")
	var bar_lbl: Label = ls.get("_character_bar_label") as Label
	_check(bar_lbl != null and bar_lbl.text.contains("硬壳铅笔重装手"), "贴纸自选页角色栏显示当前重装手：" + (bar_lbl.text if bar_lbl != null else ""))
	var got_change: Array = []
	ls.connect("change_character_requested", func() -> void: got_change.append(true))
	if change_btn != null:
		change_btn.pressed.emit()
	_check(got_change.size() == 1, "「更换角色」按钮发出 change_character_requested")

	prog.call("load_progress")
	layer.queue_free()
	await _await_frames(1)
	rs.call("set_character", "swordsman")

func _test_main_integration() -> void:
	var rs: Node = get_node("/root/RunState")
	var prog: Node = get_node("/root/Progress")
	rs.call("set_character", "swordsman")
	prog.call("set_last_character", "swordsman")

	var main_node: Node = MainScene.instantiate()
	add_child(main_node)
	await _await_frames(5)

	var sm: Node = main_node.get("_start_menu") as Node
	var cs: Control = main_node.get("_character_select") as Control
	var ls: Control = main_node.get("_loadout_select") as Control
	_check(sm != null and cs != null and ls != null, "main.tscn 内开始页/角色选择页/贴纸自选页均已实例化")
	_check(cs != null and not cs.visible and sm != null and (sm as Control).visible, "初始停在开始页且角色选择页隐藏")

	# 1. 从开始进入角色选择并确认保存
	var sm_char_btn: Button = (sm as Node).find_child("CharacterButton", true, false) as Button
	sm_char_btn.pressed.emit()
	await _await_frames(2)
	_check(cs.visible and not (sm as Control).visible, "开始页点「角色选择」后切到角色选择页")
	cs.call("select_character", "puppet")
	var confirm_btn: Button = cs.find_child("ConfirmButton", true, false) as Button
	confirm_btn.pressed.emit()
	await _await_frames(3)
	_check(not cs.visible and (sm as Control).visible, "角色选择页确认后返回开始页")
	_check(str(rs.call("get_character_id")) == "puppet", "确认后 RunState 角色变为纸偶")
	_check(str(prog.get("last_character")) == "puppet", "确认后 Progress 存档角色变为纸偶")

	# 2. 贴纸自选页内更换角色，草稿保留（包括少于 4 张的草稿），取消也返回自选页
	main_node.call("_open_loadout_select", "endless", "")
	await _await_frames(3)
	_check(ls.visible, "打开贴纸自选页")
	ls.call("clear_selection")
	ls.call("toggle_sticker", "fire")
	ls.call("toggle_sticker", "tape")
	await _await_frames(1)
	_check((ls.call("get_selected") as Array).size() == 2, "自选页草稿设为 2 张贴纸")

	var change_btn: Button = ls.find_child("ChangeCharacterButton", true, false) as Button
	change_btn.pressed.emit()
	await _await_frames(2)
	_check(not ls.visible and cs.visible, "自选页点「更换角色」跳到角色选择页并隐藏自选页")

	# 在角色页选浪客但按返回（不改已存角色，仍回自选页且保留草稿）
	cs.call("select_character", "ronin")
	cs.call("_close")
	await _await_frames(3)
	_check(cs != null and not cs.visible and ls.visible, "从自选页进入角色页后 Esc 返回自选页")
	_check((ls.call("get_selected") as Array).size() == 2 and (ls.call("get_selected") as Array).has("tape"), "Esc 返回自选页时保留原 2 张贴纸草稿")
	_check(str(rs.call("get_character_id")) == "puppet", "Esc 返回时角色未改变，仍为纸偶")

	# 再次进入并确认切换为浪客
	change_btn.pressed.emit()
	await _await_frames(2)
	cs.call("select_character", "ronin")
	cs.call("confirm")
	await _await_frames(3)
	_check(ls.visible and str(rs.call("get_character_id")) == "ronin", "自选页确认更换角色后回到自选页且角色已换")
	_check((ls.call("get_selected") as Array).size() == 2 and (ls.call("get_selected") as Array).has("fire") and (ls.call("get_selected") as Array).has("tape"), "确认换角色返回自选页仍精确保留 2 张贴纸草稿")

	# 3. 实际开局：confirm 需选满 4 张（原版规则），在草稿基础上再补 2 张后确认开局
	ls.call("toggle_sticker", "spike")
	ls.call("toggle_sticker", "board")
	_check((ls.call("get_selected") as Array).size() == 4, "补齐草稿到 4 张贴纸以满足开局条件")
	ls.call("confirm")
	await _await_frames(6)
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	_check(players.size() >= 1, "开局后场景中存在玩家节点")
	if not players.is_empty():
		var pl: Node = players[0] as Node
		_check(str(pl.call("get_current_character_id")) == "ronin", "开局玩家角色 id 为 ronin")
		var st: Dictionary = CharacterCatalog.get_stats("ronin")
		_check(_near(float(pl.get("max_hearts")), float(st["max_hearts"])) and _near(float(pl.get("move_speed")), float(st["base_speed"])), "开局玩家生命/移速与浪客一致")

	# 4. 重读磁盘存档模拟重启验证持久化
	prog.call("load_progress")
	prog.call("_sync_character_to_run_state")
	_check(str(rs.call("get_character_id")) == "ronin", "磁盘 cfg 重启加载仍为浪客 ronin")

	# 清理 main 实例并恢复干净存档内容供后续截图/测试使用
	main_node.queue_free()
	get_tree().paused = false
	await _await_frames(3)
	rs.call("set_character", "swordsman")
	prog.call("set_last_character", "swordsman")

## 本轮「不同贴纸效果技能表现增强」专项断言：纯表现层特效、敌人状态层、打击感与组合爆发接线。
func _test_sticker_fx() -> void:
	# ---------- 1) StickerFxLayer 纯绘制层 ----------
	var FxScript: Script = load("res://scripts/fx/sticker_fx_layer.gd") as Script
	_check(FxScript != null, "特效层脚本 sticker_fx_layer.gd 可加载")
	var fx: Node2D = FxScript.new() as Node2D
	add_child(fx)
	await _await_physics(1)
	_check(fx.is_in_group("sticker_fx_layer"), "StickerFxLayer 加入 sticker_fx_layer 组")
	var lives: Dictionary = FxScript.get_script_constant_map().get("DEFAULT_LIVES", {}) as Dictionary
	var expected_kinds: Array[String] = [
		"slash_fire", "slash_spike", "triple_echo", "ground_slam", "magnet_pulse", "shield_block", "tape_shot_flash",
		"ember_touch", "edge_up_glint", "swift_ring", "staple_mark_flash", "tape_retaliate", "tape_stick",
		"armor_thick_flash", "armor_heavy_flash", "glue_magnet_pull", "glue_bonus",
		"combo_fire_x3", "combo_tape_x3", "combo_spike_x3", "combo_staple_x3", "combo_magnet_x3",
		"combo_fire_tape", "combo_spike_tape", "combo_heavy",
	]
	_check(lives.size() == 25, "特效层默认寿命表覆盖 25 种特效（实际 %d）" % lives.size())
	var all_kinds_ok: bool = true
	for kind: String in expected_kinds:
		if not lives.has(kind):
			all_kinds_ok = false
	_check(all_kinds_ok, "特效层覆盖 8 主动 + 9 被动/提示 + 8 组合 = 25 种 kind")
	for i: int in range(expected_kinds.size()):
		fx.call("play", expected_kinds[i], Vector2(200.0 + float(i) * 25.0, 300.0))
	var played_all: bool = true
	for kind: String in expected_kinds:
		if not bool(fx.call("has_kind", kind)):
			played_all = false
	_check(played_all, "一次播放 25 种特效全部可被查询到（active=%d）" % int(fx.call("active_count")))
	_check(bool(fx.call("was_played", "combo_heavy")) and bool(fx.call("was_played", "slash_fire")), "was_played 记录已播放的特效种类")
	fx.call("clear_fx")
	_check(int(fx.call("active_count")) == 0 and not bool(fx.call("was_played", "slash_fire")), "clear_fx 清空在播特效与播放记录")
	# 同 kind 极短时间近似位置去重
	fx.call("play", "slash_fire", Vector2(300, 300))
	fx.call("play", "slash_fire", Vector2(303, 302))
	_check(int(fx.call("active_count")) == 1, "同种特效 0.04s 内 9px 内去重（只保留 1 个）")
	fx.call("play", "slash_fire", Vector2(400, 300))
	_check(int(fx.call("active_count")) == 2, "同种特效超出 9px 不去重")
	fx.call("clear_fx")
	# 上限 48：远处铺开 60 个不重位的同种特效
	for i2: int in range(60):
		fx.call("play", "slash_fire", Vector2(100.0 + float(i2) * 30.0, 60.0))
	_check(int(fx.call("active_count")) == 48, "特效层上限 48 个（实际 %d）" % int(fx.call("active_count")))
	fx.call("play", "完全没有的kind", Vector2.ZERO)
	_check(int(fx.call("active_count")) == 48, "未知 kind 不产生特效也不报错")
	fx.call("clear_fx")
	fx.queue_free()
	await _await_physics(1)

	# ---------- 2) 房间节点层级：StickerFxLayer 在 Player 与 Enemies 之间 ----------
	var probe: Node = RoomScene.instantiate()
	add_child(probe)
	await _await_physics(1)
	var room_fx: Node = probe.get_node_or_null("StickerFxLayer")
	_check(room_fx != null and room_fx.get_script() == FxScript, "room.tscn 内含 StickerFxLayer 且挂载贴纸特效层脚本")
	var r_pl: Node = probe.get_node_or_null("Player")
	var r_en: Node = probe.get_node_or_null("Enemies")
	_check(room_fx != null and r_pl != null and r_en != null and r_pl.get_index() < room_fx.get_index() and room_fx.get_index() < r_en.get_index(), "StickerFxLayer 位于 Player 之后、Enemies 之前（特效在敌人下层）")
	probe.queue_free()
	await _await_physics(1)

	# ---------- 3) 敌人状态层 StatusFx / apply_pin / hit_impact ----------
	var ev: Node = get_node("/root/Events")
	var hits: Array = []
	var on_hit: Callable = func(_p: Vector2, amt: float, heavy: bool) -> void:
		hits.append([amt, heavy])
	ev.connect("hit_impact", on_hit)
	var ink: Node = InkBlobScene.instantiate()
	add_child(ink)
	await _await_physics(1)
	_check(ink.get_node_or_null("StatusFx") != null, "敌人 _ready 自动挂载 StatusFx 状态表现节点")
	_check(_near(float(ink.get("pin_remaining")), 0.0, 0.001), "pin_remaining 初始为 0")
	ink.set("hp", 99999.0)
	ink.set("max_hp", 99999.0)
	ink.call("apply_pin", 2.0)
	_check(_near(float(ink.get("pin_remaining")), 2.0, 0.001) and float(ink.get("root_remaining")) >= 1.999, "apply_pin 记录钉死时间并同时施加定身")
	_check(bool(ink.call("is_rooted")), "钉死状态下 is_rooted() 为真（行动仍被封锁）")
	ink.call("_update_status_timers", 0.5)
	_check(_near(float(ink.get("pin_remaining")), 1.5, 0.001), "pin_remaining 随状态计时递减（1.5）")
	hits.clear()
	ink.call("take_damage", 100.0, Vector2.ZERO, false)
	_check(hits.size() == 1 and _near(float(hits[0][0]), 100.0, 0.01) and not bool(hits[0][1]), "普通命中 100 发出 hit_impact 且 heavy=false")
	ink.call("take_damage", 420.0, Vector2.ZERO, false)
	_check(hits.size() == 2 and bool(hits[1][1]), "伤害 >= 420 发出 hit_impact 且 heavy=true")
	hits.clear()
	ink.call("take_damage", 80.0, Vector2.ZERO, true)
	_check(hits.is_empty(), "持续伤害 from_dot=true 不触发 hit_impact（灼烧跳伤不顿帧）")
	ink.call("take_damage", 50.0, Vector2(320.0, 0.0), false)
	_check(hits.size() == 1 and bool(hits[0][1]), "击退力度 > 300 的小伤害也判为 heavy 命中")
	ev.disconnect("hit_impact", on_hit)
	ink.queue_free()
	await _await_physics(1)

	# ---------- 4) 玩家光环层 PlayerAuraFx：挂在 Sprite 之下（z_index=0） ----------
	var rs2: Node = get_node("/root/RunState")
	rs2.call("set_character", "swordsman")
	var p4: Node = PlayerScene.instantiate()
	add_child(p4)
	await _await_physics(2)
	var aura: Node2D = p4.get_node_or_null("PlayerAuraFx") as Node2D
	_check(aura != null, "玩家 _ready 挂载 PlayerAuraFx 光环/护盾层")
	if aura != null:
		_check(aura.z_as_relative == false and aura.z_index == 0, "PlayerAuraFx 固定 z_index=0，不随玩家层级抬高")
		var p_sprite: Node = p4.get_node_or_null("Sprite")
		_check(p_sprite != null and aura.get_index() < p_sprite.get_index(), "PlayerAuraFx 排在 Sprite 之前（画在角色身体之下）")
	p4.queue_free()
	await _await_physics(1)

	# ---------- 5) 贴纸弹：8 色配色表存在 ----------
	var ProjScript: Script = load("res://scripts/projectiles/sticker_projectile.gd") as Script
	var proj_colors: Dictionary = ProjScript.get_script_constant_map().get("STICKER_COLORS", {}) as Dictionary
	var color_ids_ok: bool = true
	for sid: String in ["fire", "spike", "dot", "staple", "tape", "board", "heavy", "magnet"]:
		if not proj_colors.has(sid):
			color_ids_ok = false
	_check(proj_colors.size() == 8 and color_ids_ok, "贴纸弹 STICKER_COLORS 覆盖 8 种贴纸（实际 %d）" % proj_colors.size())

	# ---------- 6) Main 接入：真实信号链触发 8 种组合 → 特效层播放 combo_xxx ----------
	var m2: Node = MainScene.instantiate()
	add_child(m2)
	await _await_frames(4)
	_check(m2.has_method("is_hitstop_active") and not bool(m2.call("is_hitstop_active")), "Main 提供顿帧状态查询且初始未激活")
	m2.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
	await _await_frames(10)
	get_tree().paused = false
	var rm2: Node = m2.get("room_manager") as Node
	var room2: Node = rm2.get("room") as Node if rm2 != null else null
	var fx2: Node = room2.get_node_or_null("StickerFxLayer") if room2 != null else null
	_check(fx2 != null, "开局后房间内存在 StickerFxLayer")
	if fx2 != null and room2 != null:
		room2.set_physics_process(false)
		fx2.call("clear_fx")
		var ebox: Node = room2.get_node("Enemies")
		for ch: Node in ebox.get_children():
			ebox.remove_child(ch)
			ch.queue_free()
		var e2: Node2D = InkBlobScene.instantiate() as Node2D
		ebox.add_child(e2)
		e2.global_position = Vector2(600, 400)
		e2.set_physics_process(false)
		await _await_physics(2)
		var combo_groups: Array = [
			["fire_x3", ["fire", "fire", "fire"]],
			["tape_x3", ["tape", "tape", "tape"]],
			["spike_x3", ["spike", "spike", "spike"]],
			["staple_x3", ["staple", "staple", "staple"]],
			["magnet_x3", ["magnet", "magnet", "magnet"]],
			["fire_tape", ["fire", "tape", "tape"]],
			["spike_tape", ["spike", "tape", "tape"]],
			["heavy", ["heavy", "fire", "spike"]],
		]
		for grp: Array in combo_groups:
			var cid_exp: String = str(grp[0])
			e2.set("hp", 99999.0)
			e2.set("max_hp", 99999.0)
			for sid2: Variant in (grp[1] as Array):
				e2.call("apply_sticker", str(sid2))
				await _await_physics(1)
			await _await_physics(1)
			_check(bool(fx2.call("was_played", "combo_" + cid_exp)), "真实信号链：贴出 %s 组合 → 特效层播放 combo_%s" % [cid_exp, cid_exp])

		# ---------- 7) 打击感：伤害数字四级分档 + 冲击星节点 ----------
		m2.call("_clear_fx")
		m2.call("_on_damage_dealt", 650.0, Vector2(600, 400))
		m2.call("_on_damage_dealt", 320.0, Vector2(610, 400))
		m2.call("_on_damage_dealt", 180.0, Vector2(620, 400))
		m2.call("_on_damage_dealt", 80.0, Vector2(630, 400))
		var sizes: Array[int] = []
		var pops: Array[float] = []
		var texts: Array[String] = []
		for it2: Dictionary in (m2.get("_fx_items") as Array):
			var nd2: Node = it2.get("node") as Node
			if nd2 is Label:
				var lb: Label = nd2 as Label
				sizes.append(lb.get_theme_font_size("font_size"))
				pops.append(float(it2.get("pop_scale")))
				texts.append(lb.text)
		_check(sizes == [24, 20, 16, 14], "伤害数字按量级四级分档（24/20/16/14 号，实际 %s）" % str(sizes))
		_check(pops == [1.75, 1.6, 1.4, 1.25], "伤害数字弹跳初缩放随量级递增（1.75/1.6/1.4/1.25，实际 %s）" % str(pops))
		_check(texts == ["650", "320", "180", "80"], "伤害数字取整显示无多余小数（实际 %s）" % str(texts))
		var before_n: int = (m2.get("_fx_items") as Array).size()
		m2.call("_on_hit_impact", Vector2(600, 400), 500.0, true)
		var after_items: Array = m2.get("_fx_items") as Array
		_check(after_items.size() == before_n + 2, "hit_impact 追加 1 颗冲击星 + 1 圈外环共 2 个表现节点")
		var star_ok: bool = false
		for i3: int in range(before_n, after_items.size()):
			var n3: Node = (after_items[i3] as Dictionary).get("node") as Node
			if n3 is Polygon2D and str((after_items[i3] as Dictionary).get("kind", "")) == "pop":
				star_ok = true
		_check(star_ok, "hit_impact 生成的八芒星为 Polygon2D 且走 pop 弹跳动画")
	m2.queue_free()
	await _await_frames(2)
	get_tree().paused = false
	rs2.call("set_character", "swordsman")
	var prog2: Node = get_node("/root/Progress")
	prog2.call("set_last_character", "swordsman")

# ============================== 第 3 轮改造专项 ==============================
# ① 玩家贴身特效与刀光移到角色之下（透明不变），仅护盾/护甲三类 ×0.75 减淡；
# ② 清房 + 选完升级后在右侧生成传送门，走近按 F（interact）才进下一房 / 下一页；
# ③ 6 套 1280x720 同画风地图模板 + 每套 8 张透明小环境，按页号确定性每页叠 2~4 个在四周边缘。
func _test_round3() -> void:
	# ---------- 1) 脚下特效层 PlayerFootFx 与 alpha 规则 ----------
	var FxScript: Script = load("res://scripts/fx/sticker_fx_layer.gd") as Script
	var AuraScript: Script = load("res://scripts/fx/player_aura_fx.gd") as Script
	var fx_consts: Dictionary = FxScript.get_script_constant_map()
	var foot_kinds_list: Array = fx_consts.get("PLAYER_FOOT_KINDS", []) as Array
	_check(foot_kinds_list.size() == 13, "贴纸特效层声明 13 种玩家贴身特效 kind（实际 %d）" % foot_kinds_list.size())
	var expect_foot: Array[String] = [
		"slash_fire", "slash_spike", "triple_echo", "ground_slam", "magnet_pulse", "shield_block",
		"tape_shot_flash", "staple_mark_flash", "swift_ring", "tape_retaliate",
		"armor_thick_flash", "armor_heavy_flash", "tape_stick",
	]
	var foot_kinds_ok: bool = true
	for k: String in expect_foot:
		if not foot_kinds_list.has(k):
			foot_kinds_ok = false
	_check(foot_kinds_ok, "PLAYER_FOOT_KINDS 覆盖火焰/尖刺月牙、三连拍、疾速环、护盾/护甲/格挡、钉痕/胶带闪、震地/磁力/反粘等 13 种")
	var shield_kinds: Array = fx_consts.get("SHIELD_KINDS", []) as Array
	_check(shield_kinds.size() == 3 and shield_kinds.has("shield_block") and shield_kinds.has("armor_thick_flash") and shield_kinds.has("armor_heavy_flash"), "SHIELD_KINDS 仅含 shield_block / armor_thick_flash / armor_heavy_flash 三类")
	_check(_near(float(fx_consts.get("SHIELD_ALPHA_MUL", 0.0)), 0.75, 0.001), "SHIELD_ALPHA_MUL = 0.75（护盾类降低 25% 不透明度）")
	var probe_fx: Node2D = FxScript.new() as Node2D
	add_child(probe_fx)
	await _await_physics(1)
	var kinds_alpha_ok: bool = true
	for k2: String in expect_foot:
		var want: float = 0.75 if shield_kinds.has(k2) else 1.0
		if not _near(float(probe_fx.call("alpha_mul_for", k2)), want, 0.001):
			kinds_alpha_ok = false
	_check(kinds_alpha_ok, "贴身特效里只有护盾/护甲三类透明度倍率 0.75，其余 10 种保持 1.0（只移层级不变淡）")
	_check(_near(float(probe_fx.call("alpha_mul_for", "ember_touch")), 1.0, 0.001) and not bool(probe_fx.call("is_player_foot_kind", "ember_touch")), "非贴身特效（如 ember_touch）倍率 1.0 且不属于脚下层")
	probe_fx.call("play", "shield_block", Vector2(300, 300))
	probe_fx.call("play", "slash_fire", Vector2(500, 300))
	_check(_near(float(probe_fx.call("active_alpha_mul", "shield_block")), 0.75, 0.001), "在播 shield_block 记录 alpha_mul=0.75")
	_check(_near(float(probe_fx.call("active_alpha_mul", "slash_fire")), 1.0, 0.001), "在播 slash_fire 记录 alpha_mul=1.0（不变淡）")
	probe_fx.queue_free()
	await _await_physics(1)
	_check(_near(float(AuraScript.get_script_constant_map().get("ALPHA_MUL", 0.0)), 0.75, 0.001), "PlayerAuraFx.ALPHA_MUL = 0.75（护盾罩/充能弧/碎盾环整体减淡 25%）")

	# room.tscn 节点顺序 + 输入映射
	var probe: Node = RoomScene.instantiate()
	add_child(probe)
	await _await_physics(1)
	var foot_node: Node = probe.get_node_or_null("PlayerFootFx")
	var upper_node: Node = probe.get_node_or_null("StickerFxLayer")
	var probe_player: Node = probe.get_node_or_null("Player")
	var probe_enemies: Node = probe.get_node_or_null("Enemies")
	_check(foot_node != null and foot_node.get_script() == FxScript and foot_node.is_in_group("player_foot_fx_layer"), "room.tscn 含 PlayerFootFx，挂贴纸特效层脚本并加入 player_foot_fx_layer 组")
	_check(foot_node != null and probe_player != null and upper_node != null and probe_enemies != null and foot_node.get_index() < probe_player.get_index() and probe_player.get_index() < upper_node.get_index() and upper_node.get_index() < probe_enemies.get_index(), "节点顺序 PlayerFootFx < Player < StickerFxLayer < Enemies（贴身特效在玩家之下，上层特效仍在玩家与敌人之下）")
	var has_f: bool = false
	var has_e: bool = false
	for ev_item: InputEvent in InputMap.action_get_events("interact"):
		if ev_item is InputEventKey and ((ev_item as InputEventKey).physical_keycode == KEY_F or (ev_item as InputEventKey).keycode == KEY_F):
			has_f = true
	for ev_item2: InputEvent in InputMap.action_get_events("peel"):
		if ev_item2 is InputEventKey and ((ev_item2 as InputEventKey).physical_keycode == KEY_E or (ev_item2 as InputEventKey).keycode == KEY_E):
			has_e = true
	_check(InputMap.has_action("interact") and has_f, "InputMap 注册 interact 动作并绑定 F 键")
	_check(has_e, "peel 仍绑定 E 键，与 interact(F) 不冲突")
	probe.queue_free()
	await _await_physics(1)

	# ---------- 2) 6 套地图模板与 48 张小环境素材 ----------
	_check(RoomTheme.TEMPLATES.size() == 6, "RoomTheme 定义 6 套地图模板")
	var expect_ids: Array[String] = ["grid", "lined", "dotgrid", "kraft", "calendar", "sticky"]
	var ids_ok: bool = true
	var decals_total: int = 0
	var bg_ok: bool = true
	var decal_files_ok: bool = true
	var decal_alpha_ok: bool = true
	for ti: int in range(RoomTheme.TEMPLATES.size()):
		var tpl: Dictionary = RoomTheme.TEMPLATES[ti]
		if str(tpl["id"]) != expect_ids[ti]:
			ids_ok = false
		var bg_tex: Texture2D = load(str(tpl["bg"])) as Texture2D
		if bg_tex == null or bg_tex.get_size() != Vector2(1280.0, 720.0):
			bg_ok = false
		var tpl_names: Array = tpl["decals"] as Array
		if tpl_names.size() != 8:
			decal_files_ok = false
		for dn: Variant in tpl_names:
			decals_total += 1
			var dpath: String = RoomTheme.DECAL_DIR + str(dn)
			if not FileAccess.file_exists(dpath):
				decal_files_ok = false
				continue
			var dtex: Texture2D = load(dpath) as Texture2D
			if dtex == null:
				decal_files_ok = false
				continue
			var dimg: Image = dtex.get_image()
			if dimg == null or not dimg.detect_alpha() or dimg.get_pixel(0, 0).a > 0.02:
				decal_alpha_ok = false
	_check(ids_ok, "6 套模板 id 顺序为 grid / lined / dotgrid / kraft / calendar / sticky")
	_check(decals_total == 48 and decal_files_ok, "每套 8 张共 48 张透明小环境 PNG 均存在且可加载（实际 %d）" % decals_total)
	_check(decal_alpha_ok, "48 张小环境 PNG 均带透明通道且左上角透明")
	_check(bg_ok, "6 张模板背景均为可加载的 1280x720 贴图")
	var perm_default_ok: bool = true
	var seen_default: Dictionary = {}
	for pg0: int in range(1, 7):
		var tid0: String = RoomTheme.template_id_for_page(pg0)
		if seen_default.has(tid0):
			perm_default_ok = false
		seen_default[tid0] = true
	_check(perm_default_ok and seen_default.size() == 6, "第 4 轮：默认种子下第 1~6 页洗牌出 6 套互不重复的模板")

	var det_ok: bool = true
	var count_range_ok: bool = true
	var unique_ok: bool = true
	var in_tpl_ok: bool = true
	var edge_ok: bool = true
	var bounds_ok: bool = true
	var all_files_ok: bool = true
	for pg: int in range(1, 31):
		var lay_a: Array[Dictionary] = RoomTheme.decal_layout_for_page(pg)
		var lay_b: Array[Dictionary] = RoomTheme.decal_layout_for_page(pg)
		if lay_a.size() != lay_b.size():
			det_ok = false
		var seen: Dictionary = {}
		var allowed: Array = RoomTheme.template_for_page(pg)["decals"] as Array
		if lay_a.size() < RoomTheme.MIN_DECALS or lay_a.size() > RoomTheme.MAX_DECALS:
			count_range_ok = false
		for idx: int in range(lay_a.size()):
			var ra: Dictionary = lay_a[idx]
			var rb: Dictionary = lay_b[idx]
			if str(ra["file"]) != str(rb["file"]) or (ra["pos"] as Vector2) != (rb["pos"] as Vector2) or not _near(float(ra["rot"]), float(rb["rot"]), 0.0001) or not _near(float(ra["scale"]), float(rb["scale"]), 0.0001):
				det_ok = false
			if seen.has(str(ra["file"])):
				unique_ok = false
			seen[str(ra["file"])] = true
			if not allowed.has(str(ra["file"])):
				in_tpl_ok = false
			if not FileAccess.file_exists(str(ra["path"])):
				all_files_ok = false
			var pos: Vector2 = ra["pos"] as Vector2
			if RoomTheme.BATTLE_SAFE_RECT.has_point(pos):
				edge_ok = false
			if pos.x < 75.0 or pos.y < 80.0 or pos.x > 1215.0 or pos.y > 640.0:
				bounds_ok = false
	_check(det_ok, "同一页重复计算布局完全一致（按页号确定性种子，第 1~30 页全检）")
	_check(count_range_ok, "每页小环境数量都在 2~4 个之间（第 1~30 页全检）")
	_check(unique_ok, "同一页内小环境互不重复")
	_check(in_tpl_ok, "每页抽取的小环境都来自当前模板的 8 张专属素材")
	_check(edge_ok, "所有小环境槽位与抖动结果都在中部战斗区 BATTLE_SAFE_RECT 之外")
	_check(bounds_ok and all_files_ok, "所有小环境中心都留在屏幕边缘安全区且 PNG 路径存在")

	# 第 4 轮起模板每局洗牌：同一模板在跨轮的不同页（第 1~12 页中找同模板的页对）小环境布局必须不同。
	var sig_first: Dictionary = {}
	var same_tpl_pair_found: bool = false
	var same_tpl_pair_diff: bool = true
	for pgx: int in range(1, 13):
		var tidx: String = RoomTheme.template_id_for_page(pgx)
		var sigx: String = ""
		for dx: Dictionary in RoomTheme.decal_layout_for_page(pgx):
			sigx += "%s@%s;" % [str(dx["file"]), str(dx["pos"])]
		if sig_first.has(tidx):
			same_tpl_pair_found = true
			if str(sig_first[tidx]) == sigx:
				same_tpl_pair_diff = false
		sig_first[tidx] = sigx
	_check(same_tpl_pair_found and same_tpl_pair_diff, "同一套模板出现在不同页时小环境布局不同（默认种子，第 1~12 页逐对比较）")

	# Page 节点按页切换模板与小环境
	var PageScript: Script = load("res://scripts/room/page.gd") as Script
	var probe2: Node = RoomScene.instantiate()
	add_child(probe2)
	await _await_frames(2)
	var page_node: Node = probe2.get_node_or_null("Page")
	_check(page_node != null and page_node.get_script() == PageScript, "page.tscn 根节点挂载 page.gd 脚本")
	var l1: Array[Dictionary] = RoomTheme.decal_layout_for_page(1)
	if page_node != null:
		_check(str(page_node.call("get_template_id")) == RoomTheme.template_id_for_page(1) and int(page_node.call("get_run_seed")) == RoomTheme.DEFAULT_RUN_SEED, "房间初始 Page 模板为默认种子第 1 页洗牌结果（%s）" % str(page_node.call("get_template_id")))
		var decals_root: Node = page_node.get_node_or_null("Decals")
		_check(decals_root != null and decals_root.get_child_count() == int(page_node.call("get_decal_count")) and int(page_node.call("get_decal_count")) == l1.size(), "Page 按第 1 页布局实例化 Decals 精灵（%d 个）" % l1.size())
		var only_sprites: bool = true
		if decals_root != null:
			for dn2: Node in decals_root.get_children():
				if not (dn2 is Sprite2D) or (dn2 as Sprite2D).texture == null:
					only_sprites = false
		var page_has_body: bool = false
		for pch: Node in page_node.find_children("*", "CollisionObject2D", true, false):
			page_has_body = true
		_check(only_sprites and not page_has_body, "小环境全部是纯 Sprite2D，Page 内无碰撞体（不影响移动、拾取与弹幕）")
		var test_seed_a: int = 20261226
		page_node.call("apply_page", 3, test_seed_a)
		await _await_frames(2)
		var tex3: Texture2D = (page_node.get_node("PaperTexture") as Sprite2D).texture
		_check(str(page_node.call("get_template_id")) == RoomTheme.template_id_for_page(3, test_seed_a) and int(page_node.call("get_run_seed")) == test_seed_a and tex3 != null and tex3.get_size() == Vector2(1280.0, 720.0), "apply_page(3, 局种子) 切到该种子洗牌出的模板（%s，1280x720）" % RoomTheme.template_id_for_page(3, test_seed_a))
		var files3: Array = page_node.call("get_decal_files") as Array
		var exp3: Array[Dictionary] = RoomTheme.decal_layout_for_page(3, test_seed_a)
		var files3_ok: bool = files3.size() == exp3.size()
		if files3_ok:
			for i3: int in range(exp3.size()):
				if str(files3[i3]) != str(exp3[i3]["file"]):
					files3_ok = false
		_check(files3_ok, "apply_page(3, 局种子) 的小环境文件序列与 RoomTheme 同种子第 3 页布局一致")
		var test_seed_b: int = 555001
		probe2.call("load_room", 7, 1, {"run_seed": test_seed_b})
		await _await_frames(2)
		var files7: Array = page_node.call("get_decal_files") as Array
		var exp7: Array[Dictionary] = RoomTheme.decal_layout_for_page(7, test_seed_b)
		var files7_ok: bool = files7.size() == exp7.size()
		if files7_ok:
			for i7: int in range(exp7.size()):
				if str(files7[i7]) != str(exp7[i7]["file"]):
					files7_ok = false
		_check(str(page_node.call("get_template_id")) == RoomTheme.template_id_for_page(7, test_seed_b) and int(page_node.call("get_run_seed")) == test_seed_b and files7_ok, "load_room(第 7 页, rules.run_seed=555001) 使用该种子洗牌出的模板与小环境（%s）" % RoomTheme.template_id_for_page(7, test_seed_b))
	probe2.queue_free()
	await _await_physics(2)

	# ---------- 3) 实战接线：路由 / 刀光层级 / 传送门流程 ----------
	var rs3: Node = get_node("/root/RunState")
	rs3.call("set_character", "swordsman")
	var m3: Node = MainScene.instantiate()
	add_child(m3)
	await _await_frames(4)
	m3.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
	await _await_frames(10)
	get_tree().paused = false
	var rm3: Node = m3.get("room_manager") as Node
	var room3: Node = rm3.get("room") as Node if rm3 != null else null
	_check(room3 != null, "第 3 轮：无限模式开局后存在房间实例")
	if room3 != null and rm3 != null:
		rm3.set("choice_delay_seconds", 0.02)
		var pl3: Node2D = room3.get_node("Player") as Node2D
		var foot3: Node = room3.get_node("PlayerFootFx")
		var upper3: Node = room3.get_node("StickerFxLayer")
		var door3: Node = room3.get_node_or_null("ExitDoor")
		_check(foot3.is_in_group("player_foot_fx_layer") and upper3.is_in_group("sticker_fx_layer") and foot3.get_index() < pl3.get_index(), "实战房间里 PlayerFootFx（脚下层）位于玩家之前（玩家之下）且独立入组")
		# 路由：底层特效（slash_fire 等 13 种）→ 脚下层；上层特效（ember_touch）→ StickerFxLayer
		foot3.call("clear_fx")
		upper3.call("clear_fx")
		pl3.call("_fx_play", "slash_fire", Vector2(400, 360), Vector2.RIGHT)
		_check(bool(foot3.call("was_played", "slash_fire")) and not bool(upper3.call("was_played", "slash_fire")), "slash_fire（火焰月牙）经玩家路由进入脚下层 PlayerFootFx，不再进上层 StickerFxLayer")
		foot3.call("clear_fx")
		upper3.call("clear_fx")
		pl3.call("_fx_play", "ember_touch", Vector2(420, 360), Vector2.RIGHT)
		_check(bool(upper3.call("was_played", "ember_touch")) and not bool(foot3.call("was_played", "ember_touch")), "敌人被动 ember_touch 仍走上层 StickerFxLayer（不误入脚下层）")
		var foot_routing_ok: bool = true
		for fk: String in ["slash_spike", "triple_echo", "swift_ring", "ground_slam", "magnet_pulse", "staple_mark_flash", "tape_retaliate", "tape_stick", "tape_shot_flash"]:
			foot3.call("clear_fx")
			upper3.call("clear_fx")
			pl3.call("_fx_play", fk, Vector2(430, 360), Vector2.RIGHT)
			if not bool(foot3.call("was_played", fk)) or bool(upper3.call("was_played", fk)):
				foot_routing_ok = false
		_check(foot_routing_ok, "尖刺月牙、三连拍紫环、疾速弧环、震地、磁力、钉痕、胶带反粘/命中/粘身等贴身特效全部路由到脚下层")
		var shield_routing_ok: bool = true
		for sk: String in ["shield_block", "armor_thick_flash", "armor_heavy_flash"]:
			foot3.call("clear_fx")
			upper3.call("clear_fx")
			pl3.call("_fx_play", sk, Vector2(440, 360), Vector2.RIGHT)
			if not bool(foot3.call("was_played", sk)) or not _near(float(foot3.call("active_alpha_mul", sk)), 0.75, 0.001):
				shield_routing_ok = false
		_check(shield_routing_ok, "护盾格挡/厚甲/重装三类闪环路由到脚下层且 alpha_mul=0.75（减淡 25%）")
		# 刀光节点层级：PlayerFootFx < BladeSlashFx < Player < Enemies
		pl3.call("_setup_slash_fx_node")
		var slash_fx: Node = room3.get_node_or_null("BladeSlashFx")
		_check(slash_fx != null and slash_fx is Node2D and (slash_fx as Node2D).z_index == 0 and foot3.get_index() < slash_fx.get_index() and slash_fx.get_index() < pl3.get_index(), "BladeSlashFx 刀光排在 PlayerFootFx 之后、Player 之前（画在角色脚下、纸面之上）且 z_index=0")
		if slash_fx != null:
			_check(slash_fx.get_index() < (room3.get_node("Enemies") as Node).get_index(), "BladeSlashFx 同样位于敌人 Enemies 之下")
		# 传送门初始关闭
		_check(door3 != null and door3.get_node_or_null("PortalFx") != null, "房间右侧 ExitDoor 挂载纸页传送门节点 PortalFx")
		var exit_visual_removed: bool = true
		if door3 != null:
			for ch: Node in door3.get_children():
				if ch is Polygon2D or str(ch.name) == "Visual" or str(ch.name) == "Frame":
					exit_visual_removed = false
		_check(exit_visual_removed, "ExitDoor 下不再保留旧绿门 Frame / Visual 多边形")
		_check(not bool(room3.call("is_portal_active")) and door3 != null and not (door3 as Node2D).visible, "开局战斗中右侧不显示传送门")
		_check(not bool(room3.call("trigger_portal_enter")), "战斗中调用 trigger_portal_enter 无效（清房 + 选卡前不会切房）")
		# 清房 → 三选一：选卡期间仍无传送门
		var ebox3: Node = room3.get_node("Enemies")
		for ch2: Node in ebox3.get_children():
			ebox3.remove_child(ch2)
			ch2.queue_free()
		var choice3: Control = m3.get("sticker_choice") as Control
		var waited: int = 0
		while waited < 400 and (choice3 == null or not bool(choice3.get("is_open"))):
			await _await_physics(1)
			waited += 1
		_check(choice3 != null and bool(choice3.get("is_open")) and int(rm3.get("room_state")) == 2, "清空第 1 房敌人后弹出升级三选一（room_state=CHOOSING）")
		_check(not bool(room3.call("is_portal_active")) and door3 != null and not (door3 as Node2D).visible, "选卡期间右侧不显示传送门（旧流程不再清房即开门）")
		var chose_ok: bool = false
		if choice3 != null:
			chose_ok = bool(choice3.call("choose", 0))
		await _await_physics(4)
		_check(chose_ok and int(rm3.get("room_state")) == 4 and bool(rm3.call("is_waiting_portal")), "选完升级后进入 WAITING_PORTAL 状态（不直接切房）")
		_check(int(rm3.get("room_in_page")) == 1 and int(rm3.get("current_page")) == 1, "选完升级后仍停留在第 1 页第 1 房，等待玩家使用传送门")
		_check(bool(room3.call("is_portal_active")) and door3 != null and bool((door3 as Node2D).visible), "右侧 ExitDoor 传送门被激活显示")
		_check(str(room3.call("get_portal_action_text")) == "进入下一房" and str(room3.call("get_portal_title_text")) == "下一房传送门", "普通房传送门文案：进入下一房 / 下一房传送门")
		var pfx3: Node = room3.call("get_portal_fx") as Node
		_check(pfx3 != null and bool(pfx3.get("portal_active")) and str(pfx3.get("action_text")) == "进入下一房" and bool((pfx3 as CanvasItem).visible), "PortalFx 收到激活状态与动作文案并可见")
		# 远处无提示；走近显示提示
		await _await_physics(2)
		_check(not bool(room3.call("is_portal_prompt_visible")), "玩家在出生点（远离传送门）时不显示「按 F」提示")
		pl3.global_position = Vector2(1146.0, 360.0)
		await _await_physics(3)
		_check(bool(room3.call("is_player_near_portal")) and bool(room3.call("is_portal_prompt_visible")) and bool(pfx3.get("prompt_visible")), "玩家走进传送门交互半径内显示「按 F 进入下一房」提示")
		# 真实按 F（interact）推进：在物理帧开头注入按键事件，让 Room 的 _physics_process 读到 just_pressed
		var ev_f: InputEventKey = InputEventKey.new()
		ev_f.keycode = KEY_F
		ev_f.physical_keycode = KEY_F
		ev_f.pressed = true
		await get_tree().physics_frame
		Input.parse_input_event(ev_f)
		await _await_physics(4)
		var ev_f_up: InputEventKey = InputEventKey.new()
		ev_f_up.keycode = KEY_F
		ev_f_up.physical_keycode = KEY_F
		ev_f_up.pressed = false
		Input.parse_input_event(ev_f_up)
		await _await_physics(2)
		_check(int(rm3.get("room_in_page")) == 2 and int(rm3.get("current_page")) == 1 and int(rm3.get("room_state")) == 1, "走到门前按下 F 后进入第 1 页第 2 房（IN_ROOM），页号不变")
		_check(not bool(room3.call("is_portal_active")) and not (door3 as Node2D).visible, "进入下一房后传送门关闭隐藏，等待该房清敌后再出现")

		# 第 5 房（Boss 房）：清房 + 选卡 → 传送门文案「进入下一页」，按 F 翻页并回 1 心
		rm3.set("room_in_page", 5)
		rm3.call("_load_current_room")
		await _await_physics(3)
		get_tree().paused = false
		pl3 = room3.get_node("Player") as Node2D
		var max_h3: float = float(pl3.get("max_hearts"))
		pl3.set("hearts", maxf(1.0, max_h3 - 1.0))
		var hearts_before: float = float(pl3.get("hearts"))
		var ebox5: Node = room3.get_node("Enemies")
		for ch5: Node in ebox5.get_children():
			ebox5.remove_child(ch5)
			ch5.queue_free()
		var waited5: int = 0
		while waited5 < 400 and (choice3 == null or not bool(choice3.get("is_open"))):
			await _await_physics(1)
			waited5 += 1
		_check(choice3 != null and bool(choice3.get("is_open")), "进入第 5 房并清空敌人后弹出升级三选一")
		if choice3 != null and bool(choice3.get("is_open")):
			choice3.call("choose", 0)
		await _await_physics(4)
		_check(int(rm3.get("room_state")) == 4 and bool(room3.call("is_portal_active")), "第 5 房选完升级后进入 WAITING_PORTAL 并生成传送门")
		_check(str(room3.call("get_portal_action_text")) == "进入下一页" and str(room3.call("get_portal_title_text")) == "下一页传送门", "第 5 房传送门文案：进入下一页 / 下一页传送门")
		# 站在传送门半径外（不按 F）停留若干物理帧：不自动翻页
		pl3.global_position = Vector2(1040.0, 360.0)
		await _await_physics(8)
		_check(int(rm3.get("current_page")) == 1 and int(rm3.get("room_state")) == 4 and not bool(room3.call("is_portal_prompt_visible")), "站在传送门外不按 F 可自由停留，不会自动进入下一页")
		# 走进门内（不用真实按键，直接走同一交互入口）验证翻页
		pl3.global_position = Vector2(1146.0, 360.0)
		await _await_physics(3)
		var trig_ok: bool = bool(room3.call("trigger_portal_enter"))
		await _await_physics(4)
		_check(trig_ok and int(rm3.get("current_page")) == 2 and int(rm3.get("room_in_page")) == 1 and int(rm3.get("room_state")) == 1, "第 5 房传送门交互后翻到第 2 页第 1 房（回 1 心、重置页面规则）")
		pl3 = room3.get_node("Player") as Node2D
		_check(_near(float(pl3.get("hearts")), minf(max_h3, hearts_before + 1.0), 0.001), "翻到新一页第 1 房回 1 颗心（%.1f → %.1f / 上限 %.0f）" % [hearts_before, float(pl3.get("hearts")), max_h3])
		var page3: Node = room3.get_node("Page")
		var run_seed3: int = int(rm3.call("get_run_seed"))
		_check(str(page3.call("get_template_id")) == RoomTheme.template_id_for_page(2, run_seed3) and int(page3.call("get_run_seed")) == run_seed3 and int(page3.call("get_decal_count")) >= 2, "第 2 页按本局种子洗牌出的模板（%s）并带小环境装饰" % RoomTheme.template_id_for_page(2, run_seed3))
		_check(not bool(room3.call("is_portal_active")) and not (door3 as Node2D).visible, "翻页后传送门关闭隐藏，等待第 2 页第 1 房清敌")
		var far_rules_ok: bool = true
		for k3: String in ["max_layers_bonus", "enemy_speed_mult", "enemy_count_bonus"]:
			if str(k3) == "max_layers_bonus" and int(rm3.call("get_page_rules").get(k3, 0)) != 0:
				far_rules_ok = false
		_check(far_rules_ok and int(rm3.call("get_page_rules").get("max_layers", 4)) == 4, "翻到第 2 页后页面规则重置为默认（4 层上限）")

		# 闯关最后一页第 5 房的终点传送门文案
		var gd3: Node = get_node("/root/GameData")
		var levels3: Array = gd3.call("get_all_levels") as Array
		if not levels3.is_empty():
			var lv0: LevelDef = levels3[0] as LevelDef
			var saved_mode: Variant = rm3.get("game_mode")
			var saved_level: Variant = rm3.get("campaign_level")
			var saved_pages: Variant = rm3.get("campaign_pages")
			var saved_page: Variant = rm3.get("current_page")
			var saved_room_in_page: Variant = rm3.get("room_in_page")
			rm3.set("game_mode", "campaign")
			rm3.set("campaign_level", lv0)
			rm3.set("campaign_pages", maxi(1, lv0.pages))
			rm3.set("current_page", maxi(1, lv0.pages))
			rm3.set("room_in_page", 5)
			var pair_end: Array = rm3.call("_portal_texts_for_current_room") as Array
			_check(str(pair_end[0]) == "完成闯关" and str(pair_end[1]) == "终点传送门", "闯关最后一页第 5 房传送门文案：完成闯关 / 终点传送门")
			rm3.set("game_mode", saved_mode)
			rm3.set("campaign_level", saved_level)
			rm3.set("campaign_pages", saved_pages)
			rm3.set("current_page", saved_page)
			rm3.set("room_in_page", saved_room_in_page)
	m3.queue_free()
	await _await_frames(3)
	await _await_physics(2)
	get_tree().paused = false
	rs3.call("set_character", "swordsman")
	var prog3: Node = get_node("/root/Progress")
	prog3.call("set_last_character", "swordsman")

# ============================== 第 4 轮：地图每局洗牌 / 8 关+分页 / 3 位新 Boss ==============================

func _round4_decal_sig(page_number: int, run_seed: int) -> String:
	var sig: String = ""
	for d: Dictionary in RoomTheme.decal_layout_for_page(page_number, run_seed):
		var pos: Vector2 = d["pos"] as Vector2
		sig += "%s@%.2f,%.2f;" % [str(d["file"]), pos.x, pos.y]
	return sig

func _test_round4() -> void:
	await _test_round4_map_shuffle()
	await _test_round4_levels_ui()
	await _test_round4_boss_rotation()
	await _test_round4_boss_roster()
	await _test_round4_new_bosses()

func _test_round4_map_shuffle() -> void:
	var seeds: Array[int] = [0, 1, 2, 777, 123456, 20261226, 0x7FFFFF00]
	var perm_ok: bool = true
	var det_ok: bool = true
	for sd: int in seeds:
		for cycle: int in range(2):
			var order: Array[int] = RoomTheme.shuffle_order_for_cycle(sd, cycle)
			var seen: Dictionary = {}
			if order.size() != RoomTheme.TEMPLATE_COUNT:
				perm_ok = false
			for known_i: int in range(order.size()):
				var iv: int = order[known_i]
				if iv < 0 or iv >= RoomTheme.TEMPLATE_COUNT or seen.has(iv):
					perm_ok = false
				seen[iv] = true
			if seen.size() != RoomTheme.TEMPLATE_COUNT:
				perm_ok = false
			for k: int in range(RoomTheme.TEMPLATE_COUNT):
				var pg: int = cycle * RoomTheme.TEMPLATE_COUNT + k + 1
				if RoomTheme.template_index_for_page(pg, sd) != order[k]:
					perm_ok = false
				if RoomTheme.template_id_for_page(pg, sd) != str(RoomTheme.TEMPLATES[order[k]]["id"]):
					perm_ok = false
		for pgd: int in [1, 2, 3, 4, 5, 6, 7, 8, 12, 13]:
			var tid: String = RoomTheme.template_id_for_page(pgd, sd)
			var sig_a: String = _round4_decal_sig(pgd, sd)
			var sig_b: String = _round4_decal_sig(pgd, sd)
			if tid != RoomTheme.template_id_for_page(pgd, sd) or sig_a != sig_b:
				det_ok = false
	_check(perm_ok, "第 4 轮：每局种子下每 6 页一轮均洗牌出 6 套互不重复的模板（第 1~12 页映射一致）")
	_check(det_ok, "同局同页重复计算模板与小环境布局完全一致（7 种局种子 × 10 个页号）")
	var saw_new_cycle: bool = false
	for sd2: int in seeds:
		if RoomTheme.shuffle_order_for_cycle(sd2, 1) != RoomTheme.shuffle_order_for_cycle(sd2, 0):
			saw_new_cycle = true
	_check(saw_new_cycle, "第 7 页起进入第二轮独立洗牌（排列不固定沿用第 1~6 页）")
	var diff_found: bool = false
	for pgd2: int in range(1, 13):
		if RoomTheme.template_id_for_page(pgd2, 111) != RoomTheme.template_id_for_page(pgd2, 222):
			diff_found = true
	_check(diff_found, "不同局种子同一页的模板顺序不同（种子 111 vs 222）")
	var decal_diff_found: bool = false
	for pgd3: int in range(1, 7):
		if _round4_decal_sig(pgd3, 111) != _round4_decal_sig(pgd3, 222):
			decal_diff_found = true
	_check(decal_diff_found, "不同局种子的小环境布局随种子变化（种子 111 vs 222）")
	var layout_ok: bool = true
	var sd_list: Array[int] = [111, 777, 0x7FFFFF00]
	for sd3: int in sd_list:
		for pg3: int in range(1, 13):
			var tpl3: Dictionary = RoomTheme.template_for_page(pg3, sd3)
			var allowed3: Array = tpl3["decals"] as Array
			var lay3: Array[Dictionary] = RoomTheme.decal_layout_for_page(pg3, sd3)
			if lay3.size() < RoomTheme.MIN_DECALS or lay3.size() > RoomTheme.MAX_DECALS:
				layout_ok = false
			for d3: Dictionary in lay3:
				if not allowed3.has(str(d3["file"])) or RoomTheme.BATTLE_SAFE_RECT.has_point(d3["pos"] as Vector2):
					layout_ok = false
	_check(layout_ok, "多种子下每页小环境仍为 2~4 个、取自当前模板且都在中部战斗区之外")
	var first_ids: Dictionary = {}
	for sd_first: int in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]:
		first_ids[RoomTheme.template_id_for_page(1, sd_first)] = true
	_check(first_ids.size() >= 3, "12 个不同局种子的第 1 页覆盖 %d 种模板（开场不再固定方格纸）" % first_ids.size())
	# 同一模板跨页小环境不同（多种子抽检）
	var cross_page_ok: bool = true
	for sd4: int in [111, 222, 777]:
		var sig_by_tpl: Dictionary = {}
		for pg4: int in range(1, 13):
			var tid4: String = RoomTheme.template_id_for_page(pg4, sd4)
			var sig4: String = _round4_decal_sig(pg4, sd4)
			if sig_by_tpl.has(tid4) and str(sig_by_tpl[tid4]) == sig4:
				cross_page_ok = false
			sig_by_tpl[tid4] = sig4
	_check(cross_page_ok, "同一模板跨页的小环境布局不同（种子 111/222/777 第 1~12 页逐对比较）")

func _test_round4_levels_ui() -> void:
	var gd: Node = get_node("/root/GameData")
	var levels: Array = gd.call("get_all_levels") as Array
	_check(levels.size() == 8, "闯关模式扩展到 8 关（实际 %d）" % levels.size())
	var exp_ids: Array[String] = ["level_1", "level_2", "level_3", "level_4", "level_5", "level_6", "level_7", "level_8"]
	var exp_pages: Array[int] = [1, 1, 2, 2, 2, 2, 3, 3]
	var exp_boss: Array[String] = ["eraser", "eraser", "eraser", "eraser", "whiteout", "stapler", "tape", "eraser"]
	var exp_req: Array[String] = ["", "level_1", "level_2", "level_3", "level_4", "level_5", "level_6", "level_7"]
	var def_ok: bool = levels.size() == 8
	if def_ok:
		for i: int in range(8):
			var lv: LevelDef = levels[i] as LevelDef
			if lv == null:
				def_ok = false
				continue
			if lv.id != exp_ids[i] or lv.order != i + 1 or lv.pages != exp_pages[i]:
				def_ok = false
			if lv.required_level != exp_req[i]:
				def_ok = false
			if lv.boss_id != exp_boss[i]:
				def_ok = false
			if i >= 4 and not lv.unlock_sticker.is_empty():
				def_ok = false
			if i < 4 and lv.unlock_sticker.is_empty():
				def_ok = false
	_check(def_ok, "8 关 id/顺序/页数（1,1,2,2,2,2,3,3）与逐关解锁链正确；第 5~8 关为挑战关（无新贴纸），Boss 归属为 4 橡皮擦 / 5 涂改液 / 6 订书机 / 7 胶带")
	if levels.size() == 8:
		var lv5: LevelDef = levels[4] as LevelDef
		var lv6: LevelDef = levels[5] as LevelDef
		var lv7: LevelDef = levels[6] as LevelDef
		var lv8: LevelDef = levels[7] as LevelDef
		var mult_ok: bool = _near(lv5.hp_multiplier, 1.45, 0.001) and _near(lv5.damage_multiplier, 1.25, 0.001) \
			and _near(lv6.hp_multiplier, 1.6, 0.001) and _near(lv6.damage_multiplier, 1.35, 0.001) \
			and _near(lv7.hp_multiplier, 1.75, 0.001) and _near(lv7.damage_multiplier, 1.45, 0.001) \
			and _near(lv8.hp_multiplier, 1.9, 0.001) and _near(lv8.damage_multiplier, 1.55, 0.001)
		_check(mult_ok, "第 5~8 关难度倍率逐关递增（1.45/1.6/1.75/1.9 血，1.25/1.35/1.45/1.55 伤）")
		var rot8_ok: bool = lv8.boss_rotation.size() == 3 and lv8.boss_rotation.has("whiteout") and lv8.boss_rotation.has("stapler") and lv8.boss_rotation.has("tape")
		_check(rot8_ok, "第 8 关配置三 Boss 轮战列表（whiteout / stapler / tape）")

	# 关卡选择页：每页 4 张，共 2 页，翻页 / 页码 / 挑战关卡片
	var ls_scene: PackedScene = load("res://scenes/ui/level_select.tscn") as PackedScene
	_check(ls_scene != null, "关卡选择页场景 level_select.tscn 可加载")
	if ls_scene == null:
		return
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 102
	add_child(layer)
	var ls: Control = ls_scene.instantiate() as Control
	layer.add_child(ls)
	await _await_frames(3)
	ls.call("open_select")
	await _await_frames(3)
	ls.call("set_page", 0)
	ls.call("_rebuild_cards")
	await _await_frames(2)
	var vis0: Array[String] = ls.call("get_visible_level_ids") as Array[String]
	_check(int(ls.call("get_total_pages")) == 2 and vis0.size() == 4 and str(vis0[0]) == "level_1" and str(vis0[3]) == "level_4", "关卡选择页分页：共 2 页，第 1 页显示第 1~4 关（4 张卡片）")
	var page0_texts: String = ""
	for node: Node in (ls.get("_cards_hbox") as Node).find_children("*", "Label", true, false):
		page0_texts += (node as Label).text + "|"
	_check(page0_texts.contains("通关解锁贴纸") and not page0_texts.contains("挑战关"), "第 1 页 4 张普通关卡卡片显示通关解锁贴纸信息")
	var prev_btn0: Button = ls.get("_prev_button") as Button
	var next_btn0: Button = ls.get("_next_button") as Button
	var page_lbl0: Label = ls.get("_page_label") as Label
	_check(int(ls.call("get_page_index")) == 0 and prev_btn0 != null and prev_btn0.disabled and next_btn0 != null and not next_btn0.disabled and page_lbl0 != null and page_lbl0.text == "第 1 / 2 页", "第 1 页：上一页禁用、下一页可用，页脚显示「第 1 / 2 页」")
	var turned: bool = bool(ls.call("turn_page", 1))
	await _await_frames(2)
	var vis1: Array[String] = ls.call("get_visible_level_ids") as Array[String]
	_check(turned and int(ls.call("get_page_index")) == 1 and vis1.size() == 4 and str(vis1[0]) == "level_5" and str(vis1[3]) == "level_8", "点下一页翻到第 2 页：显示第 5~8 关（4 张卡片）")
	var page1_texts: String = ""
	for node2: Node in (ls.get("_cards_hbox") as Node).find_children("*", "Label", true, false):
		page1_texts += (node2 as Label).text + "|"
	_check(page1_texts.contains("挑战关") and page1_texts.contains("无新贴纸"), "第 2 页 4 张挑战关卡片显示「挑战关 / 无新贴纸」")
	var prev_btn1: Button = ls.get("_prev_button") as Button
	var next_btn1: Button = ls.get("_next_button") as Button
	var page_lbl1: Label = ls.get("_page_label") as Label
	_check(prev_btn1 != null and not prev_btn1.disabled and next_btn1 != null and next_btn1.disabled and page_lbl1 != null and page_lbl1.text == "第 2 / 2 页", "第 2 页：上一页可用、下一页禁用，页脚显示「第 2 / 2 页」")
	var turned_back: bool = bool(ls.call("turn_page", -1))
	await _await_frames(1)
	_check(turned_back and int(ls.call("get_page_index")) == 0, "再点上一页可翻回第 1 页")
	# 键盘 → 翻页（模拟按键事件）
	var ev_right: InputEventKey = InputEventKey.new()
	ev_right.keycode = KEY_RIGHT
	ev_right.physical_keycode = KEY_RIGHT
	ev_right.pressed = true
	ls.call("_input", ev_right)
	await _await_frames(1)
	_check(int(ls.call("get_page_index")) == 1, "关卡选择页按 → 键翻到第 2 页")
	# 数字键 8 在未解锁时不应直接选中；数字键 1 发出 level_chosen("level_1")
	var chosen_ids: Array[String] = []
	ls.connect("level_chosen", func(lid: String) -> void: chosen_ids.append(lid))
	var ev_8: InputEventKey = InputEventKey.new()
	ev_8.keycode = KEY_8
	ev_8.physical_keycode = KEY_8
	ev_8.pressed = true
	ls.call("_input", ev_8)
	await _await_frames(1)
	var digit8_blocked: bool = chosen_ids.is_empty()
	var ev_1: InputEventKey = InputEventKey.new()
	ev_1.keycode = KEY_1
	ev_1.physical_keycode = KEY_1
	ev_1.pressed = true
	ls.call("_input", ev_1)
	await _await_frames(1)
	_check(digit8_blocked and chosen_ids.size() == 1 and chosen_ids[0] == "level_1", "数字键 1~8 直达：未解锁的 8 关按键无效，数字键 1 选中第 1 关并发出 level_chosen")
	layer.queue_free()
	await _await_frames(2)

func _test_round4_boss_rotation() -> void:
	var rm_scene: PackedScene = load("res://scenes/room/room_manager.tscn") as PackedScene
	var rm: Node = rm_scene.instantiate()
	rm.set("auto_start_on_ready", false)
	rm.set("choice_delay_seconds", 0.02)
	add_child(rm)
	await _await_frames(3)
	var rs: Node = get_node("/root/RunState")
	var saved_mode: Variant = rs.get("game_mode")
	var saved_level_id: Variant = rs.get("campaign_level_id")
	var saved_page: Variant = rs.get("current_page")
	var saved_cleared: Variant = rs.get("room_cleared")

	# 1) 无限模式：第 5 房 Boss 按本局种子每页随机、相邻两页不重复（详细随机性见第 5 轮测试）
	rm.call("start_endless")
	await _await_physics(2)
	var endless_ok: bool = true
	var seed_e1: int = int(rm.call("get_run_seed"))
	var prev_boss_e: String = ""
	for pg_i: int in range(1, 9):
		var rules_e: Dictionary = rm.call("_build_default_page_rules", pg_i) as Dictionary
		var bid_e: String = str(rules_e.get("boss_id", ""))
		if not ["eraser", "whiteout", "stapler", "tape"].has(bid_e) or bid_e == prev_boss_e:
			endless_ok = false
		if int(rules_e.get("run_seed", -1)) != seed_e1:
			endless_ok = false
		prev_boss_e = bid_e
	_check(endless_ok, "无限模式：第 1~8 页第 5 房 Boss 均来自 4 位现有 Boss，且相邻两页不重复，页面规则携带本局种子")
	var room_e: Node = rm.get("room") as Node
	var page_e: Node = room_e.get_node("Page")
	var erules: Dictionary = rm.call("get_page_rules") as Dictionary
	_check(seed_e1 > 0 and str(page_e.call("get_template_id")) == RoomTheme.template_id_for_page(1, seed_e1) and int(page_e.call("get_run_seed")) == seed_e1 and int(erules.get("run_seed", -1)) == seed_e1, "无限模式开局：Page 使用本局随机种子洗牌出的第 1 页模板（%s，种子 %d）" % [str(page_e.call("get_template_id")), seed_e1])

	# 2) 闯关模式：第 1~4 关仍为橡皮擦大王，第 5/6/7 关各自专属新 Boss
	var gd: Node = get_node("/root/GameData")
	var camp_ok: bool = true
	var exp_by_level: Dictionary = {"level_1": "eraser", "level_2": "eraser", "level_3": "eraser", "level_4": "eraser", "level_5": "whiteout", "level_6": "stapler", "level_7": "tape"}
	for lid: String in ["level_1", "level_2", "level_3", "level_4", "level_5", "level_6", "level_7"]:
		if not bool(rm.call("start_campaign_level", lid)):
			camp_ok = false
			continue
		await _await_physics(1)
		var lvd: LevelDef = gd.call("get_level", lid) as LevelDef
		if lvd == null or int(rm.get("campaign_pages")) != lvd.pages:
			camp_ok = false
			continue
		for pgi: int in range(1, lvd.pages + 1):
			var rules_c: Dictionary = rm.call("_build_default_page_rules", pgi) as Dictionary
			if str(rules_c.get("boss_id", "")) != str(exp_by_level[lid]):
				camp_ok = false
	_check(camp_ok, "闯关模式：第 1~4 关第 5 房保持橡皮擦大王；第 5/6/7 关第 5 房分别为涂改液巨魔/订书机重锤/胶带旋涡，页数与关卡定义一致")

	# 闯关每局重掷种子，地图不再固定
	rm.call("start_campaign_level", "level_5")
	await _await_physics(2)
	var cseed1: int = int(rm.call("get_run_seed"))
	var room_c: Node = rm.get("room") as Node
	var page_c: Node = room_c.get_node("Page")
	_check(cseed1 > 0 and str(page_c.call("get_template_id")) == RoomTheme.template_id_for_page(1, cseed1) and int(page_c.call("get_run_seed")) == cseed1, "闯关开局：Page 模板由本局种子决定（第 5 关第 1 页 = %s）" % str(page_c.call("get_template_id")))
	rm.call("start_campaign_level", "level_5")
	await _await_physics(2)
	var cseed2: int = int(rm.call("get_run_seed"))
	_check(cseed1 != cseed2, "闯关关卡每开一局重新随机本局种子（两次开局：%d vs %d）" % [cseed1, cseed2])

	# 3) 第 8 关：三页轮战 3 位新 Boss，顺序每局随机；实际房间投放与顺序一致
	var rot_ok: bool = true
	var orders_seen: Dictionary = {}
	for sd8: int in [101, 202, 303, 404, 505, 606]:
		rm.call("start_campaign_level", "level_8")
		await _await_physics(1)
		rm.call("set_run_seed", sd8)
		var seq: Array[String] = []
		for pgi2: int in range(1, 4):
			var rules_8: Dictionary = rm.call("_build_default_page_rules", pgi2) as Dictionary
			seq.append(str(rules_8.get("boss_id", "")))
		if seq.size() != 3 or seq[0] == seq[1] or seq[1] == seq[2] or seq[0] == seq[2]:
			rot_ok = false
		if not (seq.has("whiteout") and seq.has("stapler") and seq.has("tape")):
			rot_ok = false
		if int(rm.get("campaign_pages")) != 3:
			rot_ok = false
		for pgi3: int in range(1, 4):
			var rules_8b: Dictionary = rm.call("_build_default_page_rules", pgi3) as Dictionary
			rm.set("current_page", pgi3)
			rm.set("room_in_page", 5)
			rm.set("page_rules", rules_8b)
			rm.call("_load_current_room")
			await _await_physics(1)
			var rnode: Node = rm.get("room") as Node
			if str(rnode.get("last_boss_id")) != seq[pgi3 - 1]:
				rot_ok = false
		orders_seen[",".join(seq)] = true
	_check(rot_ok, "第 8 关（3 页）：每页第 5 房轮战 3 位不同新 Boss，实际投放的 last_boss_id 与轮战顺序一致")
	_check(orders_seen.size() >= 2, "第 8 关 Boss 轮战顺序随每局种子随机打乱（6 个种子出现 %d 种不同顺序）" % orders_seen.size())

	rm.call("end_run", "round4_test")
	await _await_physics(2)
	rm.queue_free()
	await _await_frames(3)
	await _await_physics(2)
	rs.set("game_mode", saved_mode)
	rs.set("campaign_level_id", saved_level_id)
	rs.set("current_page", saved_page)
	rs.set("room_cleared", saved_cleared)

func _test_round4_boss_roster() -> void:
	var probe: Node = RoomScene.instantiate()
	add_child(probe)
	await _await_frames(2)
	var boss_scripts: Dictionary = {
		"eraser": "res://scripts/enemies/boss_eraser.gd",
		"whiteout": "res://scripts/enemies/boss_whiteout.gd",
		"stapler": "res://scripts/enemies/boss_stapler.gd",
		"tape": "res://scripts/enemies/boss_tape.gd",
	}
	var roster_ok: bool = true
	var hp_ok: bool = true
	for bid: String in ["eraser", "whiteout", "stapler", "tape"]:
		probe.call("load_room", 1, 5, {"boss_id": bid, "run_seed": 4242, "hp_multiplier": 1.0, "damage_multiplier": 1.0, "special_room_kind": "boss", "enemy_count_bonus": 0, "max_layers": 4})
		await _await_physics(2)
		if str(probe.get("last_boss_id")) != bid:
			roster_ok = false
		var want_script: Script = load(str(boss_scripts[bid])) as Script
		var found: Node = null
		for ch: Node in (probe.get_node("Enemies") as Node).get_children():
			if ch.get_script() == want_script:
				found = ch
				break
		if found == null:
			roster_ok = false
		else:
			var mh: float = float(found.get("max_hp"))
			if mh < 1000.0 or mh >= 10000.0 or not _near(mh, float(found.get("hp")), 0.5) or not found.is_in_group("enemy"):
				hp_ok = false
	_check(roster_ok, "房间第 5 房按 boss_id 投放 4 种 Boss（eraser/whiteout/stapler/tape），last_boss_id 与实例脚本一致")
	_check(hp_ok, "4 位 Boss 均为四位数血量且出场满血（4800 / 5000 / 5600 / 4600）")
	probe.queue_free()
	await _await_frames(3)
	await _await_physics(2)

func _test_round4_new_bosses() -> void:
	var arena: Node2D = Node2D.new()
	add_child(arena)
	var dummy: DummyBossTarget = DummyBossTarget.new()
	dummy.position = Vector2(760.0, 360.0)
	arena.add_child(dummy)
	var events_node: Node = get_node("/root/Events")
	if not events_node.has_signal("boss_phase_changed"):
		events_node.add_user_signal("boss_phase_changed", ["new_phase", "old_phase"])
	var phase_log: Array = []
	var phase_cb: Callable = func(new_phase: int, old_phase: int) -> void:
		phase_log.append([new_phase, old_phase])
	events_node.connect("boss_phase_changed", phase_cb)

	# HUD：直接调用刷新函数检查 Boss 条动态名称/阶段（关闭其 _process 以避免依赖完整游戏场景）
	var hud_scene: PackedScene = load("res://scenes/ui/hud.tscn") as PackedScene
	var hud: Control = hud_scene.instantiate() as Control
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(hud)
	await _await_frames(1)
	var boss_label: Label = hud.get("_boss_label") as Label
	var boss_panel: PanelContainer = hud.get("_boss_panel") as PanelContainer
	var hud_ok: bool = true

	# ---------- 涂改液巨魔 ----------
	var whiteout_scene: PackedScene = load("res://scenes/enemies/boss_whiteout.tscn") as PackedScene
	var whiteout: Node = whiteout_scene.instantiate()
	arena.add_child(whiteout)
	whiteout.global_position = Vector2(360.0, 300.0)
	await _await_physics(2)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_panel == null or not boss_panel.visible or boss_label.text != "涂改液巨魔 · P1 扇形涂改液":
		hud_ok = false
	_check(whiteout.is_in_group("enemy") and _near(float(whiteout.get("max_hp")), 5000.0, 0.5) and int(whiteout.call("get_phase_number")) == 1 and str(whiteout.call("get_boss_display_name")) == "涂改液巨魔" and str(whiteout.call("get_phase_display_name")) == "P1 扇形涂改液", "涂改液巨魔：5000 血、初始 P1「扇形涂改液」")
	phase_log.clear()
	await _await_physics(130)
	_check(int(whiteout.get("fan_volley_count")) >= 1 and int(whiteout.get("pool_spawn_count")) == 0 and int(whiteout.get("ring_burst_count")) == 0 and int(whiteout.get("summon_count")) == 0, "涂改液巨魔 P1：只释放扇形涂改液弹幕（扇形 %d 次，未出白池/环爆/召唤）" % int(whiteout.get("fan_volley_count")))
	whiteout.call("set_phase", 2)
	await _await_physics(2)
	var w_phase2_event: bool = phase_log.size() >= 1 and int((phase_log[0] as Array)[0]) == 2 and int((phase_log[0] as Array)[1]) == 1
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "涂改液巨魔 · P2 白池封锁":
		hud_ok = false
	await _await_physics(125)
	_check(w_phase2_event and int(whiteout.call("get_phase_number")) == 2 and str(whiteout.call("get_phase_display_name")) == "P2 白池封锁" and str(whiteout.call("get_phase_banner_text", 2)).contains("白池"), "涂改液巨魔切到 P2：发出阶段切换事件，HUD 显示「涂改液巨魔 · P2 白池封锁」，横幅说明白池")
	_check(int(whiteout.get("pool_spawn_count")) >= 1 and int(whiteout.get("summon_count")) == 0 and int(whiteout.get("ring_burst_count")) == 0, "涂改液巨魔 P2：开始生成地面白池（已生成 %d 个），尚无环爆与召唤" % int(whiteout.get("pool_spawn_count")))
	var pools_before: int = int(whiteout.get("pool_spawn_count"))
	var summons_before: int = int(whiteout.get("summon_count"))
	phase_log.clear()
	whiteout.call("set_phase", 3)
	await _await_physics(2)
	var w_phase3_event: bool = phase_log.size() >= 1 and int((phase_log[0] as Array)[0]) == 3
	await _await_physics(183)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "涂改液巨魔 · P3 喷溅召唤":
		hud_ok = false
	_check(w_phase3_event and int(whiteout.call("get_phase_number")) == 3 and str(whiteout.call("get_phase_banner_text", 3)).contains("召唤") and str(whiteout.call("get_phase_banner_text", 3)).contains("涂改液巨魔"), "涂改液巨魔切到 P3：阶段事件与「喷溅召唤」横幅正确，HUD 显示「涂改液巨魔 · P3 喷溅召唤」")
	var pool_delta: int = int(whiteout.get("pool_spawn_count")) - pools_before
	var summon_delta: int = int(whiteout.get("summon_count")) - summons_before
	_check(pool_delta >= 2 and int(whiteout.get("ring_burst_count")) >= 1 and summon_delta >= 1 and int(whiteout.get("summon_count")) <= 4, "涂改液巨魔 P3：白池连发（+%d）、环形喷溅（%d 次）并召唤修正带小怪（+%d，上限 4）" % [pool_delta, int(whiteout.get("ring_burst_count")), summon_delta])
	whiteout.queue_free()
	await _await_physics(3)

	# 清理上一只 Boss 留下的召唤物/弹幕/地面区域
	for ch_w: Node in arena.get_children():
		if ch_w != dummy:
			arena.remove_child(ch_w)
			ch_w.queue_free()
	await _await_physics(2)

	# ---------- 订书机重锤 ----------
	var stapler_scene: PackedScene = load("res://scenes/enemies/boss_stapler.tscn") as PackedScene
	var stapler: Node = stapler_scene.instantiate()
	arena.add_child(stapler)
	stapler.global_position = Vector2(360.0, 360.0)
	dummy.position = Vector2(760.0, 360.0)
	await _await_physics(2)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "订书机重锤 · P1 冲压钉雨":
		hud_ok = false
	_check(stapler.is_in_group("enemy") and _near(float(stapler.get("max_hp")), 5600.0, 0.5) and int(stapler.call("get_phase_number")) == 1 and str(stapler.call("get_boss_display_name")) == "订书机重锤" and str(stapler.call("get_phase_display_name")) == "P1 冲压钉雨", "订书机重锤：5600 血、初始 P1「冲压钉雨」")
	phase_log.clear()
	await _await_physics(95)
	var p1_nails_ok: bool = int(stapler.get("nail_rain_count")) >= 1 and int(stapler.call("get_nail_mark_count")) >= 1
	await _await_physics(65)
	var p1_slam_ok: bool = int(stapler.get("slam_charge_count")) >= 1
	_check(p1_nails_ok and p1_slam_ok and not bool(stapler.call("is_armor_closed")), "订书机重锤 P1：先降钉雨（红圈钉痕 %d 个）再起手直线冲压，常态无装甲减伤" % int(stapler.call("get_nail_mark_count")))
	stapler.call("set_phase", 2)
	await _await_physics(2)
	var s_phase2_event: bool = phase_log.size() >= 1 and int((phase_log[0] as Array)[0]) == 2
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "订书机重锤 · P2 装甲合拢":
		hud_ok = false
	_check(s_phase2_event and int(stapler.call("get_phase_number")) == 2 and bool(stapler.call("is_armor_closed")) and _near(float(stapler.get("damage_taken_mult")), 0.6, 0.01) and str(stapler.call("get_phase_banner_text", 2)).contains("装甲"), "订书机重锤 P2：装甲合拢减伤（受伤 ×0.6），HUD 显示「订书机重锤 · P2 装甲合拢」并播报装甲横幅")
	stapler.call("_end_slam", false)
	await _await_physics(2)
	_check(not bool(stapler.call("is_armor_closed")) and _near(float(stapler.get("damage_taken_mult")), 1.25, 0.01), "订书机重锤 P2：冲压结束进入硬直窗口，装甲打开（受伤 ×1.25）")
	stapler.call("_finish_slam_recovery", dummy)
	await _await_physics(2)
	_check(bool(stapler.call("is_armor_closed")) and _near(float(stapler.get("damage_taken_mult")), 0.6, 0.01), "订书机重锤 P2：硬直结束装甲重新合拢（受伤回到 ×0.6）")
	phase_log.clear()
	stapler.call("set_phase", 3)
	await _await_physics(35)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "订书机重锤 · P3 连续冲压":
		hud_ok = false
	stapler.set("_slam_timer", 0.0)
	await _await_physics(4)
	var slam_before: int = int(stapler.get("slam_charge_count"))
	stapler.call("_end_slam", false)
	stapler.call("_finish_slam_recovery", dummy)
	await _await_physics(2)
	var slam_after: int = int(stapler.get("slam_charge_count"))
	_check(phase_log.size() >= 1 and int(stapler.call("get_phase_number")) == 3 and str(stapler.call("get_phase_banner_text", 3)).contains("连续冲压") and slam_after == slam_before + 1 and int(stapler.get("boss_state")) == 1, "订书机重锤 P3：连续冲压——第一次冲压结束后自动接第二次冲压（slam %d → %d），HUD 显示「P3 连续冲压」" % [slam_before, slam_after])
	stapler.call("_end_slam", false)
	stapler.call("_finish_slam_recovery", dummy)
	await _await_physics(2)
	stapler.set("_nail_timer", 0.0)
	await _await_physics(3)
	_check(int(stapler.call("get_nail_mark_count")) >= 5, "订书机重锤 P3：天降钉雨升级为 5 连大范围钉阵（当前钉痕 %d 个）" % int(stapler.call("get_nail_mark_count")))
	stapler.queue_free()
	await _await_physics(3)
	for ch_s: Node in arena.get_children():
		if ch_s != dummy:
			arena.remove_child(ch_s)
			ch_s.queue_free()
	await _await_physics(2)

	# ---------- 胶带旋涡 ----------
	var tape_scene: PackedScene = load("res://scenes/enemies/boss_tape.tscn") as PackedScene
	var tape: Node = tape_scene.instantiate()
	arena.add_child(tape)
	tape.global_position = Vector2(360.0, 300.0)
	dummy.position = Vector2(760.0, 360.0)
	await _await_physics(2)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "胶带旋涡 · P1 螺旋胶带":
		hud_ok = false
	_check(tape.is_in_group("enemy") and _near(float(tape.get("max_hp")), 4600.0, 0.5) and int(tape.call("get_phase_number")) == 1 and str(tape.call("get_boss_display_name")) == "胶带旋涡" and str(tape.call("get_phase_display_name")) == "P1 螺旋胶带", "胶带旋涡：4600 血、初始 P1「螺旋胶带」")
	phase_log.clear()
	await _await_physics(145)
	_check(int(tape.get("spiral_bullet_count")) >= 1 and int(tape.get("ring_burst_count")) >= 1 and int(tape.get("sticky_ring_count")) == 0, "胶带旋涡 P1：旋转螺旋弹幕（%d 发）+ 环形爆发（%d 次），尚未投放地面粘带圈" % [int(tape.get("spiral_bullet_count")), int(tape.get("ring_burst_count"))])
	tape.call("set_phase", 2)
	await _await_physics(2)
	var t_phase2_event: bool = phase_log.size() >= 1 and int((phase_log[0] as Array)[0]) == 2
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "胶带旋涡 · P2 粘带圈":
		hud_ok = false
	await _await_physics(125)
	_check(t_phase2_event and int(tape.call("get_phase_number")) == 2 and str(tape.call("get_phase_banner_text", 2)).contains("粘带圈") and int(tape.get("sticky_ring_count")) >= 1 and int(tape.call("get_active_tape_ring_count")) >= 1, "胶带旋涡 P2：投放地面粘带圈并在预警后生效（已投放 %d，生效 %d），HUD 显示「P2 粘带圈」" % [int(tape.get("sticky_ring_count")), int(tape.call("get_active_tape_ring_count"))])
	var sticky_before: int = int(tape.get("sticky_ring_count"))
	var spiral_before: int = int(tape.get("spiral_bullet_count"))
	phase_log.clear()
	tape.call("set_phase", 3)
	await _await_physics(2)
	var t_phase3_event: bool = phase_log.size() >= 1 and int((phase_log[0] as Array)[0]) == 3
	await _await_physics(176)
	hud.call("_refresh_boss_bar")
	if boss_label == null or boss_label.text != "胶带旋涡 · P3 双向螺旋 + 加速":
		hud_ok = false
	var sticky_delta: int = int(tape.get("sticky_ring_count")) - sticky_before
	_check(t_phase3_event and int(tape.call("get_phase_number")) == 3 and str(tape.call("get_phase_banner_text", 3)).contains("双向螺旋") and sticky_delta >= 2 and int(tape.get("speed_boost_count")) >= 1 and bool(tape.call("is_boosting")), "胶带旋涡 P3：粘带圈变为一次 2 个（+%d），周期性短时加速（增幅 %d 次，当前加速中），HUD 显示「P3 双向螺旋 + 加速」" % [sticky_delta, int(tape.get("speed_boost_count"))])
	var spiral_delta: int = int(tape.get("spiral_bullet_count")) - spiral_before
	_check(spiral_delta >= 2 and spiral_delta % 2 == 0, "胶带旋涡 P3：双向螺旋弹幕每次齐射 2 发（本阶段累计 %d 发，为偶数）" % spiral_delta)
	tape.queue_free()
	await _await_physics(3)

	_check(hud_ok, "HUD Boss 条随当前 Boss 与阶段动态刷新：涂改液巨魔 / 订书机重锤 / 胶带旋涡 的名称与 P1~P3 阶段文案全部匹配")
	if events_node.is_connected("boss_phase_changed", phase_cb):
		events_node.disconnect("boss_phase_changed", phase_cb)
	hud.queue_free()
	for ch_f: Node in arena.get_children():
		if ch_f != dummy:
			arena.remove_child(ch_f)
			ch_f.queue_free()
	dummy.queue_free()
	arena.queue_free()
	await _await_frames(2)
	await _await_physics(2)
	get_tree().paused = false

# ============================== 第 5 轮：无尽模式 Boss 每页随机（相邻不重复） ==============================

func _test_round5() -> void:
	await _test_round5_endless_boss_random()

func _test_round5_endless_boss_random() -> void:
	var rm_scene: PackedScene = load("res://scenes/room/room_manager.tscn") as PackedScene
	var rm: Node = rm_scene.instantiate()
	rm.set("auto_start_on_ready", false)
	rm.set("choice_delay_seconds", 0.02)
	add_child(rm)
	await _await_frames(3)
	var rs: Node = get_node("/root/RunState")
	var saved_mode: Variant = rs.get("game_mode")
	var saved_level_id: Variant = rs.get("campaign_level_id")
	var saved_page: Variant = rs.get("current_page")
	var saved_cleared: Variant = rs.get("room_cleared")

	rm.call("start_endless")
	await _await_physics(2)
	var pool: Array[String] = ["eraser", "whiteout", "stapler", "tape"]
	var seeds: Array[int] = [101, 202, 303, 404, 505, 606, 4242, 24680, 13579, 888888]
	var seqs: Dictionary = {}
	var first_set: Dictionary = {}
	var all_pool_ok: bool = true
	var adj_ok: bool = true
	var det_ok: bool = true
	var seed_field_ok: bool = true
	for sd: int in seeds:
		rm.call("set_run_seed", sd)
		var seq: Array[String] = []
		for pg: int in range(1, 11):
			var rules: Dictionary = rm.call("_build_default_page_rules", pg) as Dictionary
			var bid: String = str(rules.get("boss_id", ""))
			if not pool.has(bid):
				all_pool_ok = false
			if seq.size() > 0 and bid == seq[seq.size() - 1]:
				adj_ok = false
			if int(rules.get("run_seed", -1)) != sd:
				seed_field_ok = false
			seq.append(bid)
		for pg_chk: int in [1, 2, 5, 10]:
			var rules_rep: Dictionary = rm.call("_build_default_page_rules", pg_chk) as Dictionary
			if str(rules_rep.get("boss_id", "")) != seq[pg_chk - 1]:
				det_ok = false
		seqs[",".join(seq)] = true
		first_set[seq[0]] = true
	_check(all_pool_ok, "无尽模式随机 Boss 池：10 个种子 × 第 1~10 页 Boss 全部来自现有 4 位 Boss（eraser/whiteout/stapler/tape）")
	_check(adj_ok, "无尽模式相邻两页 Boss 不重复：10 个种子 × 第 1~10 页全部满足")
	_check(det_ok and seed_field_ok, "无尽模式同局同页稳定：固定 run_seed 后重复读取第 1/2/5/10 页 boss_id 完全一致，页面规则携带本局种子")
	_check(first_set.size() >= 3, "无尽模式第 1 页不再固定橡皮擦大王：10 个种子随机出 %d 种不同首 Boss" % first_set.size())
	_check(seqs.size() >= 6, "无尽模式 Boss 序列随 run_seed 变化：10 个种子出现 %d 种不同序列" % seqs.size())

	# 实际房间投放 + 地图随机保持：固定种子 24680 逐页加载第 5 房
	rm.call("start_endless")
	await _await_physics(2)
	rm.call("set_run_seed", 24680)
	var room_ok: bool = true
	var map_ok: bool = true
	var placed_seq: Array[String] = []
	var tpl_on_pages: Dictionary = {}
	for pg_room: int in range(1, 5):
		var rules_r: Dictionary = rm.call("_build_default_page_rules", pg_room) as Dictionary
		rm.set("current_page", pg_room)
		rm.set("room_in_page", 5)
		rm.set("page_rules", rules_r)
		rm.call("_load_current_room")
		await _await_physics(2)
		var room_node: Node = rm.get("room") as Node
		var boss_id_placed: String = str(room_node.get("last_boss_id"))
		placed_seq.append(boss_id_placed)
		if boss_id_placed != str(rules_r.get("boss_id", "")):
			room_ok = false
		var page_node: Node = room_node.get_node("Page")
		if str(page_node.call("get_template_id")) != RoomTheme.template_id_for_page(pg_room, 24680) or int(page_node.call("get_run_seed")) != 24680:
			map_ok = false
		if pg_room <= 4:
			tpl_on_pages[str(page_node.call("get_template_id"))] = true
	_check(room_ok, "无尽模式实际房间投放：种子 24680 第 1~4 页第 5 房 last_boss_id 与随机规则一致（%s）" % "→".join(placed_seq))
	for pg_tpl: int in range(1, 7):
		tpl_on_pages[RoomTheme.template_id_for_page(pg_tpl, 24680)] = true
	map_ok = map_ok and tpl_on_pages.size() == RoomTheme.TEMPLATE_COUNT
	_check(map_ok, "无尽模式地图随机规则保持不变：种子 24680 第 1~6 页覆盖 6 套模板不重复，实际房间 Page 模板与本局种子一致")

	rm.call("end_run", "round5_test")
	await _await_physics(2)
	rm.queue_free()
	await _await_frames(3)
	await _await_physics(2)
	rs.set("game_mode", saved_mode)
	rs.set("campaign_level_id", saved_level_id)
	rs.set("current_page", saved_page)
	rs.set("room_cleared", saved_cleared)
