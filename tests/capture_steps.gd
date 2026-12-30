extends Node
## 新需求分步实机截图自检（非无头渲染）。运行：
## godot --path . res://tests/capture_steps.tscn -- --progress-file=<临时cfg> --out-dir=<截图目录> --mode=<chars|bg|mobs|boss|hud|all>

const StapleScene: PackedScene = preload("res://scenes/enemies/staple_mob.tscn")
const PaperballScene: PackedScene = preload("res://scenes/enemies/paperball_mob.tscn")
const CorrectionScene: PackedScene = preload("res://scenes/enemies/correction_mob.tscn")
const InkBlobScene: PackedScene = preload("res://scenes/enemies/ink_blob.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")
const TapeScene: PackedScene = preload("res://scenes/enemies/tape_mob.tscn")
const BossEraserScene: PackedScene = preload("res://scenes/enemies/boss_eraser.tscn")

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
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/截图_新需求"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(160.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE TIMEOUT FALLBACK QUIT")
		get_tree().quit(1)
	)

func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _wait_physics(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame

func _wait_real(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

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

func _start_common_game(cid: String) -> Node2D:
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", cid)
	_main.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
	get_tree().paused = false
	await _wait_frames(16)
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		cam.position_smoothing_enabled = false
	return _find_player()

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
	# 隐藏门（避免清房后开门干扰画面）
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

func _spawn_at(room: Node2D, scene: PackedScene, pos: Vector2) -> Node2D:
	var enemies_box: Node = room.get_node("Enemies")
	var node: Node2D = scene.instantiate() as Node2D
	enemies_box.add_child(node)
	node.global_position = pos
	node.set_meta("room_owner_id", room.get_instance_id())
	return node

func _run() -> void:
	await _wait_frames(6)
	await _ensure_main()
	var rs: Node = get_node("/root/RunState")

	if _mode == "chars" or _mode == "all":
		rs.call("set_character", "heavy")
		_main.call("_enter_start_page")
		await _wait_real(0.15)
		_main.call("_on_start_character_select_requested")
		await _wait_frames(6)
		await _snap("01_角色选择页_三位数数值显示.png")
		var cs_node: Control = _main.get("_character_select") as Control
		if cs_node != null and cs_node.visible:
			cs_node.call("_close")
			await _wait_frames(4)

	if _mode == "bg" or _mode == "all":
		var pl: Node2D = await _start_common_game("swordsman")
		if pl != null:
			_freeze_player(pl, Vector2(470, 390), 0.0)
		await _wait_frames(6)
		await _snap("02_新背景_实战全景.png")

	if _mode == "mobs" or _mode == "all":
		var pl2: Node2D = await _start_common_game("swordsman")
		var room: Node2D = _get_room()
		if room != null and pl2 != null:
			_clear_battlefield(room)
			_freeze_player(pl2, Vector2(330, 400), 30.0)
			_spawn_at(room, StapleScene, Vector2(650, 230))
			_spawn_at(room, PaperballScene, Vector2(930, 330))
			_spawn_at(room, CorrectionScene, Vector2(760, 560))
			_spawn_at(room, InkBlobScene, Vector2(560, 360))
			_spawn_at(room, EraserScene, Vector2(600, 590))
			_spawn_at(room, TapeScene, Vector2(1000, 560))
			# 等新怪出手：订书钉怪 ~1.55s、纸团怪 ~1.95s 出手（约第 117 物理帧）、修正带怪 ~0.55s 开始留粘带
			await _wait_physics(86)
			await _snap("03a_新怪实战_订书钉扇形弹与修正带粘带.png")
			await _wait_physics(80)
			await _snap("03b_新怪实战_纸团抛物线飞行中.png")
			await _wait_physics(72)
			await _snap("03c_新怪实战_纸团落地纸渍.png")

	if _mode == "boss" or _mode == "all":
		var pl3: Node2D = await _start_common_game("swordsman")
		var room2: Node2D = _get_room()
		if room2 != null and pl3 != null:
			_clear_battlefield(room2)
			_freeze_player(pl3, Vector2(330, 400), 30.0)
			var boss: Node2D = _spawn_at(room2, BossEraserScene, Vector2(720, 400))
			boss.set("_roll_timer", 0.05)
			await _wait_physics(10)
			await _snap("04a_Boss滚动橡皮擦冲撞_预警带.png")
			await _wait_physics(44)
			await _snap("04b_Boss滚动橡皮擦冲撞_冲锋中.png")
			await _wait_physics(70)
			await _snap("04c_Boss滚动橡皮擦冲撞_撞击后硬直.png")

	if _mode == "hud" or _mode == "all":
		var pl4: Node2D = await _start_common_game("swordsman")
		var room3: Node2D = _get_room()
		if room3 != null and pl4 != null:
			_clear_battlefield(room3)
			# HUD 遮挡测试：让角色与怪物都贴近/位于 HUD 面板下方
			_freeze_player(pl4, Vector2(150, 80), 30.0)
			_spawn_at(room3, InkBlobScene, Vector2(250, 90))
			_spawn_at(room3, TapeScene, Vector2(1120, 86))
			_spawn_at(room3, EraserScene, Vector2(640, 610))
			await _wait_physics(20)
			await _snap("05a_HUD遮挡_主角与怪物进入面板区自动淡出.png")
			_freeze_player(pl4, Vector2(600, 390), 30.0)
			var enemies_box: Node = room3.get_node("Enemies")
			if enemies_box != null:
				for ch: Node in enemies_box.get_children():
					enemies_box.remove_child(ch)
					ch.queue_free()
			await _wait_physics(24)
			await _snap("05b_HUD常态_无遮挡恢复不透明.png")

	print("CAPTURE STEPS DONE mode=" + _mode)
	get_tree().paused = false
	get_tree().quit(0)