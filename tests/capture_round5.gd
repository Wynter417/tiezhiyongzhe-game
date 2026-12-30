extends Node
## 第 5 轮改造——无尽模式每页 Boss 随机（相邻页不重复）分阶段实机截图。运行：
## godot --path . res://tests/capture_round5.tscn -- --progress-file=<临时cfg> --out-dir=<目录> --mode=<plan|stage1|stage2|stage3|all>
## 阶段①：种子 24680 的无尽模式第 1~7 页 Boss 房（每页随机 + 相邻不重复 + 6 套模板一轮后继续），以及第 1 页重进一致
## 阶段②：换种子 13579 第 1~4 页，Boss 序列与种子 24680 不同
## 阶段③：第 1 页不再固定橡皮擦大王——4 个种子在第 1 页分别随机到 4 位不同 Boss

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
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/round5/shots"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE ROUND5 TIMEOUT FALLBACK QUIT")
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
	if _main.has_method("_enter_start_page"):
		_main.call("_enter_start_page")
		await _wait_frames(2)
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
	print("CAPTURE ROUND5 DONE mode=" + _mode)
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().quit(0)

func _run() -> void:
	await _wait_frames(6)
	if _mode == "plan":
		await _plan()
		await _finish()
		return
	await _ensure_main()
	if _mode == "stage1" or _mode == "all":
		await _stage1()
	if _mode == "stage2" or _mode == "all":
		await _stage2()
	if _mode == "stage3" or _mode == "all":
		await _stage3()
	await _finish()

# ============================== plan：列出多种子 Boss 序列供挑种子 ==============================

func _plan() -> void:
	var rm_scene: PackedScene = load("res://scenes/room/room_manager.tscn") as PackedScene
	var rm: Node = rm_scene.instantiate()
	rm.set("auto_start_on_ready", false)
	rm.set("choice_delay_seconds", 30.0)
	get_tree().root.add_child(rm)
	await _wait_frames(3)
	rm.call("start_endless")
	await _wait_physics(2)
	var first_map: Dictionary = {}
	var lines: Array[String] = []
	for sd: int in range(1, 121):
		rm.call("set_run_seed", sd)
		var seq: Array[String] = []
		for pg: int in range(1, 11):
			var rules: Dictionary = rm.call("_build_default_page_rules", pg) as Dictionary
			seq.append(str(rules.get("boss_id", "")))
		lines.append("R5 PLAN seed=%d seq=%s" % [sd, ",".join(seq)])
		if not first_map.has(seq[0]):
			first_map[seq[0]] = sd
	for ln: String in lines:
		print(ln)
	print("R5 PLAN FIRST_MAP=%s" % str(first_map))
	for sd2: int in [24680, 13579, 888888, 4242]:
		rm.call("set_run_seed", sd2)
		var seq2: Array[String] = []
		for pg2: int in range(1, 9):
			var rules2: Dictionary = rm.call("_build_default_page_rules", pg2) as Dictionary
			seq2.append(str(rules2.get("boss_id", "")))
		print("R5 PLAN SAMPLE seed=%d seq=%s" % [sd2, ",".join(seq2)])
	rm.queue_free()
	await _wait_frames(2)

# ============================== 加载无尽模式指定页第 5 房 Boss 并截图 ==============================

func _capture_boss_page(page_num: int, seed_value: int, file_name_template: String) -> Dictionary:
	var rm: Node = _main.get("room_manager") as Node
	rm.set("choice_delay_seconds", 30.0)
	rm.set("game_mode", "endless")
	rm.set("campaign_level_id", "")
	rm.set("campaign_level", null)
	rm.set("run_active", true)
	rm.call("set_run_seed", seed_value)
	var rules: Dictionary = rm.call("_build_default_page_rules", page_num) as Dictionary
	rm.set("page_rules", rules)
	rm.set("current_page", page_num)
	rm.set("room_in_page", 5)
	rm.call("_sync_run_state_page", page_num)
	rm.call("_load_current_room")
	await _wait_frames(4)
	await _wait_physics(6)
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
	var hud: Node = _main.get("hud") as Node
	if hud != null and hud.has_method("_refresh_boss_bar"):
		hud.call("_refresh_boss_bar")
	var page_node: Node = room.get_node("Page")
	var boss_id_rule: String = str(rules.get("boss_id", ""))
	var info: Dictionary = {
		"seed": seed_value,
		"page": page_num,
		"boss_id": boss_id_rule,
		"boss_name": boss_name,
		"last_boss_id": str(room.get("last_boss_id")),
		"template": str(page_node.call("get_template_id")),
	}
	print("R5 BOSS seed=%d page=%d rule_boss=%s last_boss=%s name=%s tpl=%s" % [seed_value, page_num, boss_id_rule, str(room.get("last_boss_id")), boss_name, str(page_node.call("get_template_id"))])
	await _snap(file_name_template % boss_name)
	return info

# ============================== 阶段①：种子 24680 第 1~7 页 + 第 1 页重进 ==============================

func _stage1() -> void:
	await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	for pg: int in range(1, 8):
		await _capture_boss_page(pg, 24680, "r5_s1_%02d_种子24680_第%d页_Boss_%%s.png" % [pg, pg])
	await _capture_boss_page(1, 24680, "r5_s1_08_种子24680_第1页重进_Boss_%s一致.png")

# ============================== 阶段②：种子 13579 第 1~4 页 ==============================

func _stage2() -> void:
	await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	for pg: int in range(1, 5):
		await _capture_boss_page(pg, 13579, "r5_s2_%02d_种子13579_第%d页_Boss_%%s.png" % [pg, pg])

# ============================== 阶段③：4 个种子第 1 页覆盖 4 位不同 Boss ==============================

func _stage3() -> void:
	var picks: Array = _stage3_picks()
	await _start_game("swordsman", ["fire", "spike", "tape", "board"])
	var i: int = 1
	for pair: Array in picks:
		var sd: int = int(pair[0])
		await _capture_boss_page(1, sd, "r5_s3_%02d_种子%d_第1页随机首Boss_%%s.png" % [i, sd])
		i += 1

## plan 实测：种子 2 第 1 页=eraser，种子 1=whiteout，种子 3=stapler，种子 4=tape
func _stage3_picks() -> Array:
	return [[2, "eraser"], [1, "whiteout"], [3, "stapler"], [4, "tape"]]