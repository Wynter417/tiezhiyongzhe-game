extends Node
## 第 3 轮改造——分阶段实机截图（非无头渲染）。运行：
## godot --path . res://tests/capture_round3.tscn -- --progress-file=<临时cfg> --out-dir=<目录> --mode=<stage1|stage2|stage3|stage4|all>
## 阶段①：玩家贴身特效与刀光移到角色之下 + 护盾/护甲 ×0.75 减淡
## 阶段②：每房清完选完升级 → 右侧传送门 → 走近按 F → 下一房 / 下一页
## 阶段③：6 套同画风地图模板总览（每页带 2~4 个边缘小环境）
## 阶段④：同一模板不同页的小环境差异（第 7/8/9 页 vs 第 1/2/3 页）

const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")
const StapleScene: PackedScene = preload("res://scenes/enemies/staple_mob.tscn")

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
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/round3/截图"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE ROUND3 TIMEOUT FALLBACK QUIT")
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
	_mute_hurt_flash()
	var hud: Node = _main.get("hud") as Node
	if hud != null:
		hud.set("_notice_timer", 0.0)
		hud.set("_big_banner_timer", 0.0)
		var notice: Node = hud.get("_notice_label") as Node
		if notice is CanvasItem:
			(notice as CanvasItem).visible = false
		var banner: Node = hud.get("_big_banner_label") as Node
		if banner is CanvasItem:
			(banner as CanvasItem).visible = false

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
	await _wait_physics(24)

func _press_f() -> void:
	var ev_f: InputEventKey = InputEventKey.new()
	ev_f.keycode = KEY_F
	ev_f.physical_keycode = KEY_F
	ev_f.pressed = true
	await get_tree().physics_frame
	Input.parse_input_event(ev_f)
	await _wait_physics(4)
	var ev_up: InputEventKey = InputEventKey.new()
	ev_up.keycode = KEY_F
	ev_up.physical_keycode = KEY_F
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	await _wait_physics(2)

func _finish() -> void:
	print("CAPTURE ROUND3 DONE mode=" + _mode)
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

# ============================== 阶段①：贴身特效移到角色之下 + 护盾类 ×0.75 ==============================

func _stage1() -> void:
	# --- 第一组：火/尖刺(手) + 胶带/纸板(背) ---
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var room: Node2D = _get_room()
	room.set_physics_process(false)
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 120.0)
	_spawn_dummy(room, EraserScene, Vector2(535, 410))
	await _wait_physics(6)

	# 01 火焰拍击：刀光 + 火焰月牙都在玩家角色之下
	await _reset_stack(pl)
	await _attach(pl, "fire")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	await _snap("r3_s1_01_火焰拍击_刀光与火焰月牙在角色之下.png")
	await _wait_physics(40)

	# 02 尖刺突刺：尖刺月牙在角色之下
	await _reset_stack(pl)
	await _attach(pl, "spike")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(2)
	await _snap("r3_s1_02_尖刺突刺_月牙在角色之下.png")
	await _wait_physics(40)

	# 03a 纸板护盾就绪：盾罩 ×0.75 减淡
	await _reset_stack(pl)
	await _attach(pl, "board")
	await _wait_physics(28)
	await _snap("r3_s1_03_纸板护盾_就绪盾罩减淡25.png")
	# 03b 纸板护盾格挡：碎盾环 ×0.75 减淡（在角色脚下）
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	_mute_hurt_flash()
	await _wait_physics(2)
	await _snap("r3_s1_04_纸板护盾_格挡碎盾环减淡25.png")
	await _wait_physics(30)

	# 09 厚甲缓冲：护甲闪环 + 充能弧 ×0.75 减淡（同一装载里叠两张纸板触发底层被动）
	await _reset_stack(pl)
	await _attach(pl, "board")
	await _attach(pl, "board")
	await _wait_physics(10)
	pl.set("_shield_cooldown", 2.0)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	_mute_hurt_flash()
	await _wait_physics(3)
	await _snap("r3_s1_09_厚甲缓冲_护甲闪环与充能弧减淡25.png")
	await _wait_physics(30)

	# --- 第二组：点/订书钉(手) + 重物/磁铁(背) ---
	pl = await _start_game("swordsman", ["dot", "staple", "heavy", "magnet"])
	room = _get_room()
	room.set_physics_process(false)
	_clear_enemies(room)
	_freeze_player(pl, Vector2(430, 410), 120.0)
	_spawn_dummy(room, EraserScene, Vector2(535, 410))
	await _wait_physics(6)

	# 05 三连拍余震：紫环在角色之下
	await _reset_stack(pl)
	await _attach(pl, "dot")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(11)
	await _snap("r3_s1_05_三连拍余震_紫环在角色之下.png")
	await _wait_physics(40)

	# 06 震地重击：扩散环在角色之下
	await _reset_stack(pl)
	await _attach(pl, "heavy")
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("r3_s1_06_震地重击_范围环在角色之下.png")
	await _wait_physics(40)

	# 07 磁力脉冲：紫环在角色之下
	await _reset_stack(pl)
	await _attach(pl, "magnet")
	_spawn_dummy(room, InkBlobScene, Vector2(480, 270))
	await _wait_physics(16)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(4)
	await _snap("r3_s1_07_磁力脉冲_紫环在角色之下.png")
	await _wait_physics(40)

	# 08 快手连拍：疾速弧环在角色之下（dot ×2 底层被动）
	await _reset_stack(pl)
	await _attach(pl, "dot")
	await _attach(pl, "dot")
	await _wait_physics(10)
	pl.set("_attack_cd_remaining", 0.0)
	pl.call("_try_slap")
	await _wait_physics(3)
	await _snap("r3_s1_08_快手连拍_疾速弧环在角色之下.png")
	await _wait_physics(40)

# ============================== 阶段②：传送门 + F 交互流程 ==============================

func _stage2() -> void:
	var pl: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var rm: Node = _main.get("room_manager") as Node
	var room: Node2D = _get_room()
	var choice: Control = _main.get("sticker_choice") as Control

	# 01 清空第 1 房、选卡延迟期内：右侧仍没有门/传送门
	rm.set("choice_delay_seconds", 1.0)
	_clear_enemies(room)
	_clear_projectiles(room)
	_freeze_player(pl, Vector2(520, 380), 120.0)
	_mute_hurt_flash()
	await _wait_physics(10)
	_mute_hurt_flash()
	await _snap("r3_s2_01_清房未选卡_右侧空无传送门.png")

	# 02 升级三选一弹出：还没选卡，仍不切房不出门
	var waited: int = 0
	while waited < 600 and (choice == null or not bool(choice.get("is_open"))):
		await _wait_physics(1)
		waited += 1
	print("CHOICE opened=" + str(choice != null and bool(choice.get("is_open"))) + " state=" + str(int(rm.get("room_state"))))
	await _snap("r3_s2_02_升级三选一_此时不切房无传送门.png")

	# 选第一张卡 → 只进入 WAITING_PORTAL，不直接切房
	choice.call("choose", 0)
	await _wait_physics(8)
	_freeze_player(pl, Vector2(520, 380), 120.0)
	_mute_hurt_flash()
	await _wait_physics(8)
	print("AFTER CHOOSE state=" + str(int(rm.get("room_state"))) + " portal=" + str(bool(room.call("is_portal_active"))) + " room_in_page=" + str(int(rm.get("room_in_page"))))
	await _snap("r3_s2_03_选完升级_右侧生成传送门.png")

	# 03 走近传送门：出现「按 F 进入下一房」提示
	_freeze_player(pl, Vector2(1122, 360), 120.0)
	await _wait_physics(8)
	print("NEAR prompt=" + str(bool(room.call("is_portal_prompt_visible"))) + " near=" + str(bool(room.call("is_player_near_portal"))))
	await _snap("r3_s2_04_走近传送门_显示按F提示.png")

	# 04 真实按 F → 进入第 1 页第 2 房
	await _press_f()
	await _wait_physics(8)
	pl = _find_player()
	_freeze_player(pl, Vector2(430, 390), 120.0)
	_mute_hurt_flash()
	await _wait_physics(8)
	print("AFTER F page=" + str(int(rm.get("current_page"))) + " room_in_page=" + str(int(rm.get("room_in_page"))) + " state=" + str(int(rm.get("room_state"))) + " portal=" + str(bool(room.call("is_portal_active"))))
	await _snap("r3_s2_05_按F后进入第2房_传送门消失.png")

	# 05 第 5 房 Boss 战：战斗中无传送门
	rm.set("choice_delay_seconds", 0.03)
	rm.set("room_in_page", 5)
	rm.call("_load_current_room")
	await _wait_physics(5)
	pl = _find_player()
	_freeze_player(pl, Vector2(360, 430), 180.0)
	_mute_hurt_flash()
	await _wait_physics(24)
	_mute_hurt_flash()
	await _snap("r3_s2_06_第5房Boss战_战斗中无传送门.png")

	# 清空 Boss 房 → 选卡 → 传送门提示「按 F 进入下一页」
	_clear_enemies(room)
	_clear_projectiles(room)
	waited = 0
	while waited < 600 and (choice == null or not bool(choice.get("is_open"))):
		await _wait_physics(1)
		waited += 1
	choice.call("choose", 0)
	await _wait_physics(8)
	pl = _find_player()
	_freeze_player(pl, Vector2(1122, 360), 180.0)
	_mute_hurt_flash()
	await _wait_physics(8)
	print("ROOM5 portal=" + str(bool(room.call("is_portal_active"))) + " action=" + str(room.call("get_portal_action_text")) + " title=" + str(room.call("get_portal_title_text")))
	await _snap("r3_s2_07_第5房选完_传送门提示按F进入下一页.png")

	# 按 F 翻页 → 第 2 页第 1 房（横线信纸模板）
	await _press_f()
	await _wait_physics(10)
	pl = _find_player()
	_freeze_player(pl, Vector2(420, 390), 120.0)
	_mute_hurt_flash()
	var page_node: Node = room.get_node("Page")
	print("AFTER F2 page=" + str(int(rm.get("current_page"))) + " room_in_page=" + str(int(rm.get("room_in_page"))) + " tpl=" + str(page_node.call("get_template_id")) + " decals=" + str(page_node.call("get_decal_files")) + " hearts=" + str(pl.get("hearts")))
	# 冻结清怪避免弹幕遮挡（关掉房间物理，不触发选卡）
	room.set_physics_process(false)
	_clear_projectiles(room)
	await _wait_physics(6)
	_mute_hurt_flash()
	await _snap("r3_s2_08_翻到第2页第1房_横线信纸模板.png")

# ============================== 阶段③：6 套地图模板总览 ==============================

func _capture_page(page_num: int, file_name: String, with_dummies: bool = true) -> void:
	var rm: Node = _main.get("room_manager") as Node
	var room: Node2D = _get_room()
	rm.set("choice_delay_seconds", 30.0)
	rm.set("run_active", true)
	rm.set("current_page", page_num)
	rm.set("room_in_page", 1)
	if rm.has_method("_sync_run_state_page"):
		rm.call("_sync_run_state_page", page_num)
	rm.call("_load_current_room")
	await _wait_frames(3)
	room.set_physics_process(false)
	var enemies_box: Node = room.get_node("Enemies")
	for ch: Node in enemies_box.get_children():
		enemies_box.remove_child(ch)
		ch.queue_free()
	_clear_projectiles(room)
	var pl: Node2D = _find_player()
	_freeze_player(pl, Vector2(300, 400), 120.0)
	if with_dummies:
		_spawn_dummy(room, InkBlobScene, Vector2(620, 300))
		_spawn_dummy(room, EraserScene, Vector2(870, 430))
	await _wait_physics(12)
	_mute_hud_text()
	var page_node: Node = room.get_node("Page")
	print("PAGE %d tpl=%s decals=%s pos=%s" % [page_num, str(page_node.call("get_template_id")), str(page_node.call("get_decal_files")), str(page_node.call("get_decal_positions"))])
	await _snap(file_name)

func _stage3() -> void:
	var pl0: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var rm: Node = _main.get("room_manager") as Node
	var room: Node2D = _get_room()
	room.set_physics_process(false)
	var labels: Array[String] = ["方格纸", "横线信纸", "点阵手帐纸", "牛皮坐标纸", "日历撕页", "便签拼贴"]
	for i: int in range(6):
		var pg: int = i + 1
		var fname: String = "r3_s3_0%d_模板%d_%s.png" % [pg, pg, labels[i]]
		await _capture_page(pg, fname, true)

# ============================== 阶段④：同一模板不同页的小环境差异 ==============================

func _stage4() -> void:
	var pl0: Node2D = await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	await _capture_page(7, "r3_s4_01_第7页_方格纸_小环境与第1页不同.png", true)
	await _capture_page(8, "r3_s4_02_第8页_横线信纸_小环境与第2页不同.png", true)
	await _capture_page(9, "r3_s4_03_第9页_点阵手帐纸_小环境与第3页不同.png", true)