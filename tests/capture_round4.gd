extends Node
## 第 4 轮改造——分阶段实机截图（非无头渲染）。运行：
## godot --path . res://tests/capture_round4.tscn -- --progress-file=<临时cfg> --out-dir=<目录> --mode=<stage1|stage2|stage3|stage4|all>
## 阶段①：地图模板每局随机洗牌（同种子重开一致 / 不同页不重复 / 不同种子不同 / 闯关第 5 关开局随机）
## 阶段②：8 关关卡选择页分页（第 1 页 1~4 关 / 第 2 页 5~8 挑战关显示「挑战关 · 无新贴纸」）
## 阶段③：3 位新 Boss 实机三阶段（涂改液巨魔 / 订书机重锤 / 胶带旋涡）
## 阶段④：第 8 关三页 Boss 轮战（按种子随机顺序，逐页轮战 3 位新 Boss）

const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")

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
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/round4/shots"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(360.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE ROUND4 TIMEOUT FALLBACK QUIT")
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

func _start_game(cid: String, loadout: Array, mode: String = "endless", level_id: String = "") -> Node2D:
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", cid)
	if _main.has_method("_enter_start_page"):
		_main.call("_enter_start_page")
		await _wait_frames(2)
	_main.call("_start_game_with_loadout", mode, level_id, loadout, false)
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

func _clear_enemies(room: Node2D) -> void:
	var enemies_box: Node = room.get_node_or_null("Enemies")
	if enemies_box == null:
		return
	for ch: Node in enemies_box.get_children():
		enemies_box.remove_child(ch)
		ch.queue_free()

func _clear_projectiles(room: Node2D) -> void:
	var proj_box: Node = room.get_node_or_null("Projectiles")
	if proj_box == null:
		return
	for ch: Node in proj_box.get_children():
		proj_box.remove_child(ch)
		ch.queue_free()

func _freeze_player(pl: Node2D, pos: Vector2, invincible_sec: float) -> void:
	if pl == null:
		return
	pl.global_position = pos
	pl.set("velocity", Vector2.ZERO)
	pl.set("_prefer_mouse_aim", false)
	pl.set("_facing_direction", Vector2.RIGHT)
	pl.set("_invincible_remaining", invincible_sec)

func _spawn_dummy(room: Node2D, scene: PackedScene, pos: Vector2) -> Node2D:
	var enemies_box: Node = room.get_node("Enemies")
	var node: Node2D = scene.instantiate() as Node2D
	enemies_box.add_child(node)
	node.global_position = pos
	node.set_meta("room_owner_id", room.get_instance_id())
	node.set_physics_process(false)
	node.set("velocity", Vector2.ZERO)
	return node

func _mute_hud_text() -> void:
	var hud: Node = _main.get("hud") as Node
	if hud != null:
		hud.set("_notice_timer", 0.0)
		hud.set("_big_banner_timer", 0.0)
		hud.set("_hurt_alpha", 0.0)
		var notice: Node = hud.get("_notice_label") as Node
		if notice is CanvasItem:
			(notice as CanvasItem).visible = false
		var banner: Node = hud.get("_big_banner_label") as Node
		if banner is CanvasItem:
			(banner as CanvasItem).visible = false

func _finish() -> void:
	print("CAPTURE ROUND4 DONE mode=" + _mode)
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

# ============================== 通用：按种子/页号加载房间 ==============================

func _load_page_room(page_num: int, room_num: int, seed_value: int, boss_override: String = "") -> Node2D:
	var rm: Node = _main.get("room_manager") as Node
	rm.set("choice_delay_seconds", 30.0)
	if seed_value > 0:
		rm.call("set_run_seed", seed_value)
	var rules: Dictionary = rm.call("_build_default_page_rules", page_num) as Dictionary
	if not boss_override.is_empty():
		rules["boss_id"] = boss_override
		rules["special_room_kind"] = "boss"
		rules["hp_multiplier"] = 1.0
		rules["damage_multiplier"] = 1.0
		rules["enemy_count_bonus"] = 0
	rm.set("page_rules", rules)
	rm.set("run_active", true)
	rm.set("current_page", page_num)
	rm.set("room_in_page", room_num)
	rm.call("_load_current_room")
	await _wait_frames(3)
	var room: Node2D = _get_room()
	room.set_physics_process(true)
	_clear_projectiles(room)
	return room

func _capture_page(page_num: int, seed_value: int, file_name: String) -> void:
	var room: Node2D = await _load_page_room(page_num, 1, seed_value)
	room.set_physics_process(false)
	_clear_enemies(room)
	_clear_projectiles(room)
	var pl: Node2D = _find_player()
	_freeze_player(pl, Vector2(300, 400), 120.0)
	_spawn_dummy(room, InkBlobScene, Vector2(620, 300))
	_spawn_dummy(room, EraserScene, Vector2(870, 430))
	await _wait_physics(10)
	_mute_hud_text()
	var page_node: Node = room.get_node("Page")
	print("R4 PAGE page=%d seed=%d tpl=%s decals=%s" % [page_num, seed_value, str(page_node.call("get_template_id")), str(page_node.call("get_decal_files"))])
	await _snap(file_name)

# ============================== 阶段①：每局随机洗牌（无限 + 闯关） ==============================

func _stage1() -> void:
	await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	await _capture_page(1, 24680, "r4_s1_01_种子24680_第1页_随机模板A.png")
	await _capture_page(2, 24680, "r4_s1_02_种子24680_第2页_随机模板B.png")
	await _capture_page(3, 24680, "r4_s1_03_种子24680_第3页_随机模板C.png")
	await _capture_page(1, 24680, "r4_s1_04_种子24680_第1页重进_模板与小环境完全一致.png")
	await _capture_page(1, 13579, "r4_s1_05_种子13579_第1页_与种子24680不同.png")
	await _capture_page(2, 13579, "r4_s1_06_种子13579_第2页_顺序不同.png")
	# 闯关第 5 关第 1 页：每关开局同样随机本局种子
	await _start_game("swordsman", ["fire", "spike", "tape", "board"], "campaign", "level_5")
	var rm: Node = _main.get("room_manager") as Node
	var room: Node2D = _get_room()
	room.set_physics_process(false)
	_clear_enemies(room)
	_clear_projectiles(room)
	var pl: Node2D = _find_player()
	_freeze_player(pl, Vector2(300, 400), 120.0)
	await _wait_physics(10)
	_mute_hud_text()
	var page_node: Node = room.get_node("Page")
	print("R4 CAMPAIGN level_5 page=1 seed=%d tpl=%s decals=%s" % [int(rm.call("get_run_seed")), str(page_node.call("get_template_id")), str(page_node.call("get_decal_files"))])
	await _snap("r4_s1_07_闯关第5关第1页_开局随机模板.png")

# ============================== 阶段②：8 关关卡选择页分页 ==============================

func _stage2() -> void:
	_main.call("_enter_start_page")
	await _wait_frames(4)
	_main.call("_open_level_select")
	await _wait_frames(6)
	var ls: Control = _main.get("_level_select") as Control
	ls.call("set_page", 0)
	ls.call("_rebuild_cards")
	await _wait_frames(5)
	await _snap("r4_s2_01_关卡选择页_第1页_1至4关.png")
	ls.call("set_page", 1)
	await _wait_frames(5)
	await _snap("r4_s2_02_关卡选择页_第2页_5至8关挑战关无新贴纸.png")
	print("R4 LEVEL_SELECT total_pages=%d visible=%s" % [int(ls.call("get_total_pages")), str(ls.call("get_visible_level_ids"))])
	_main.call("_enter_start_page")
	await _wait_frames(3)

# ============================== 阶段③：3 位新 Boss 实机三阶段 ==============================

func _load_boss_room(boss_id: String) -> Array:
	var rm: Node = _main.get("room_manager") as Node
	rm.set("choice_delay_seconds", 30.0)
	var room: Node2D = await _load_page_room(1, 5, -1, boss_id)
	var boss: Node2D = null
	for ch: Node in (room.get_node("Enemies") as Node).get_children():
		if ch.has_method("get_boss_display_name"):
			boss = ch as Node2D
		else:
			ch.get_parent().remove_child(ch)
			ch.queue_free()
	await _wait_physics(2)
	return [room, boss]

func _reset_boss_shot(pl: Node2D, boss: Node2D, player_pos: Vector2, boss_pos: Vector2) -> void:
	_freeze_player(pl, player_pos, 120.0)
	if boss != null and is_instance_valid(boss):
		boss.global_position = boss_pos
		boss.set("velocity", Vector2.ZERO)
	_mute_hud_text()

func _stage3() -> void:
	var loadout: Array = ["fire", "spike", "tape", "board"]
	# ---------- 涂改液巨魔 ----------
	await _start_game("swordsman", loadout)
	var pair: Array = await _load_boss_room("whiteout")
	var room: Node2D = pair[0] as Node2D
	var boss: Node2D = pair[1] as Node2D
	var pl: Node2D = _find_player()
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _wait_physics(139)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _snap("r4_s3_01_涂改液巨魔P1_扇形涂改液.png")

	boss.call("set_phase", 2)
	await _wait_physics(2)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _wait_physics(152)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _snap("r4_s3_02_涂改液巨魔P2_白池封锁.png")

	boss.call("set_phase", 3)
	await _wait_physics(2)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _wait_physics(160)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	print("R4 WHITEOUT P3 pool=%d ring=%d summon=%d fan=%d" % [int(boss.get("pool_spawn_count")), int(boss.get("ring_burst_count")), int(boss.get("summon_count")), int(boss.get("fan_volley_count"))])
	await _snap("r4_s3_03_涂改液巨魔P3_白池连发_环形喷溅_召唤小怪.png")

	# ---------- 订书机重锤 ----------
	await _start_game("swordsman", loadout)
	pair = await _load_boss_room("stapler")
	room = pair[0] as Node2D
	boss = pair[1] as Node2D
	pl = _find_player()
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _wait_physics(74)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _snap("r4_s3_04_订书机重锤P1_天降钉雨预警.png")

	boss.set("_slam_timer", 0.05)
	await _wait_physics(12)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	boss.call("_update_slam_warning")
	await _snap("r4_s3_05_订书机重锤P1_直线冲压预警带.png")

	boss.call("set_phase", 2)
	await _wait_physics(36)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(460, 300))
	boss.set("_nail_timer", 0.05)
	await _wait_physics(14)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(460, 300))
	await _snap("r4_s3_06_订书机重锤P2_装甲合拢_四连钉雨.png")

	boss.call("set_phase", 3)
	await _wait_physics(36)
	_reset_boss_shot(pl, boss, Vector2(860, 440), Vector2(460, 290))
	boss.set("_nail_timer", 0.05)
	await _wait_physics(8)
	boss.set("_slam_timer", 0.05)
	await _wait_physics(8)
	_reset_boss_shot(pl, boss, Vector2(860, 440), Vector2(460, 290))
	boss.call("_update_slam_warning")
	await _snap("r4_s3_07_订书机重锤P3_连续冲压_五连钉阵.png")

	# ---------- 胶带旋涡 ----------
	await _start_game("swordsman", loadout)
	pair = await _load_boss_room("tape")
	room = pair[0] as Node2D
	boss = pair[1] as Node2D
	pl = _find_player()
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _wait_physics(82)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _snap("r4_s3_08_胶带旋涡P1_螺旋胶带.png")
	await _wait_physics(62)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(480, 260))
	await _snap("r4_s3_09_胶带旋涡P1_环形爆发.png")

	boss.call("set_phase", 2)
	await _wait_physics(2)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(440, 270))
	await _wait_physics(118)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(440, 270))
	await _snap("r4_s3_10_胶带旋涡P2_粘带圈.png")

	boss.call("set_phase", 3)
	await _wait_physics(2)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(420, 260))
	await _wait_physics(84)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(420, 260))
	await _snap("r4_s3_11_胶带旋涡P3_双向螺旋_双粘带圈.png")
	await _wait_physics(100)
	_reset_boss_shot(pl, boss, Vector2(850, 430), Vector2(420, 260))
	print("R4 TAPE P3 rings=%d spiral=%d boost=%d boosting=%s" % [int(boss.get("sticky_ring_count")), int(boss.get("spiral_bullet_count")), int(boss.get("speed_boost_count")), str(bool(boss.call("is_boosting")))])
	await _snap("r4_s3_12_胶带旋涡P3_短时加速.png")

# ============================== 阶段④：第 8 关三页 Boss 轮战 ==============================

func _stage4() -> void:
	await _start_game("swordsman", ["fire", "spike", "tape", "board"], "campaign", "level_8")
	var rm: Node = _main.get("room_manager") as Node
	rm.call("set_run_seed", 888888)
	rm.set("choice_delay_seconds", 30.0)
	rm.set("run_active", true)
	for pg: int in range(1, 4):
		var rules: Dictionary = rm.call("_build_default_page_rules", pg) as Dictionary
		rules["hp_multiplier"] = 1.0
		rules["damage_multiplier"] = 1.0
		rules["enemy_count_bonus"] = 0
		rm.set("page_rules", rules)
		rm.set("current_page", pg)
		rm.set("room_in_page", 5)
		rm.call("_sync_run_state_page", pg)
		rm.call("_load_current_room")
		await _wait_frames(4)
		await _wait_physics(8)
		var room: Node2D = _get_room()
		room.set_physics_process(false)
		var boss_name: String = ""
		for ch: Node in (room.get_node("Enemies") as Node).get_children():
			if ch.has_method("get_boss_display_name"):
				boss_name = str(ch.call("get_boss_display_name"))
			else:
				ch.get_parent().remove_child(ch)
				ch.queue_free()
		_clear_projectiles(room)
		var pl2: Node2D = _find_player()
		_freeze_player(pl2, Vector2(360, 420), 120.0)
		_mute_hud_text()
		await _wait_physics(2)
		_mute_hud_text()
		print("R4 LEVEL8 page=%d boss=%s" % [pg, boss_name])
		await _snap("r4_s4_0%d_第8关第%d页_轮战Boss_%s.png" % [pg, pg, boss_name])