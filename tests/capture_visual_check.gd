extends Node
## 非无头真实渲染截图自检（B 方案：AI 逐帧序列帧 + 专属月牙刀光）。运行（不带 --headless）：
## godot --path . res://tests/capture_visual_check.tscn -- --progress-file=<临时cfg> --out-dir=<截图目录>

const MainScene: PackedScene = preload("res://scenes/main.tscn")
const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const CharacterSpriteFrames = preload("res://scripts/player/character_sprite_frames.gd")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")

var _out_dir: String = ""
var _main: Node = null
var _tmp_mobs: Array = []

func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.trim_prefix("--out-dir=")
	if _out_dir.is_empty():
		_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/截图_B版"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(50, 30)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(50.0, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		get_tree().paused = false
		print("CAPTURE TIMEOUT FALLBACK QUIT")
		get_tree().quit(1)
	)

func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _wait_real(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func _snap(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = _out_dir.path_join(file_name)
	var err: Error = img.save_png(path)
	print("SAVED: " + path + " err=" + str(err))

func _clear_mobs(pl: Node2D) -> void:
	for m: Variant in _tmp_mobs:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_tmp_mobs.clear()
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and node is Node2D:
			(node as Node2D).global_position = Vector2(2400, 2400)

func _place_mobs(pl: Node2D, aim_angle: float) -> void:
	var offsets: Array[Vector2] = [
		Vector2.from_angle(aim_angle) * 64.0,
		Vector2.from_angle(aim_angle + 0.20) * 80.0,
		Vector2.from_angle(aim_angle - 0.22) * 82.0
	]
	for off: Vector2 in offsets:
		var mob: Node2D = EraserScene.instantiate() as Node2D
		pl.get_parent().add_child(mob)
		mob.global_position = pl.global_position + off
		mob.add_to_group("enemy")
		_tmp_mobs.append(mob)

func _run() -> void:
	await _wait_frames(6)
	var cs: Node = get_tree().current_scene
	if cs != null and cs != self and cs.get_script() == preload("res://scripts/main.gd"):
		_main = cs
	else:
		_main = MainScene.instantiate()
		get_tree().root.add_child(_main)
		await _wait_frames(6)

	var rs: Node = get_node("/root/RunState")

	# 1. 开始页（默认小剑客）
	rs.call("set_character", "swordsman")
	_main.call("_enter_start_page")
	get_tree().paused = false
	await _wait_real(0.2)
	await _snap("01_开始页_角色栏.png")

	# 2~5. 角色选择页四个角色（新序列帧预览，确定性推进到第 2 帧峰值）
	var showcase: Array = [
		["swordsman", "slash", Vector2(0.98, -0.18), "02_角色选择_小剑客_蓝白星芒刀光.png"],
		["ronin", "slash", Vector2(0.94, -0.34), "03_角色选择_浪客_金色流光刀光.png"],
		["heavy", "slash", Vector2(0.95, 0.30), "04_角色选择_重装手_橙色重劈刀光.png"],
		["puppet", "slash", Vector2(0.96, -0.28), "05_角色选择_纸偶_青绿裁纸刀光.png"]
	]
	var cs_node: Control = _main.get("_character_select") as Control
	for item: Array in showcase:
		var cid: String = str(item[0])
		if not cs_node.visible:
			_main.call("_on_start_character_select_requested")
			await _wait_frames(4)
		cs_node.call("select_character", cid)
		await _wait_real(0.08)
		var pv: Node = cs_node.call("get_preview_visual") as Node
		pv.call("setup_character", cid, null, true)
		pv.call("set_auto_demo", false)
		pv.set_process(false)
		pv.set("_swing_count", 0)
		var dir: Vector2 = (item[2] as Vector2).normalized()
		pv.call("trigger_action", str(item[1]), dir)
		var mid_frame_sec: float = 1.5 / CharacterSpriteFrames.attack_fps_for(cid)
		pv.call("advance_simulation", mid_frame_sec)
		Engine.time_scale = 0.0
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await _snap(str(item[3]))
		Engine.time_scale = 1.0
		pv.set_process(true)

	# 6. 贴纸自选页顶部角色栏（角色显示重装手）
	_main.call("_open_loadout_select", "endless", "")
	rs.call("set_character", "heavy")
	if _main.get("_loadout_select") != null:
		(_main.get("_loadout_select") as Node).call("open_select", ["fire", "spike", "tape", "board"])
	get_tree().paused = true
	await _wait_real(0.12)
	await _snap("06_贴纸自选_角色栏.png")
	get_tree().paused = false

	# 7~10. 四角色实战画面（无限模式，真实 slap 触发序列帧与刀光，抓第 2 帧峰值冻结，带敌人验证层级）
	var combat_ids: Array[String] = ["swordsman", "ronin", "heavy", "puppet"]
	var combat_angles: Array[float] = [-10.0, -32.0, 28.0, -45.0]
	for i: int in range(combat_ids.size()):
		var cid: String = combat_ids[i]
		rs.call("set_character", cid)
		_main.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
		get_tree().paused = false
		await _wait_frames(24)
		var cam: Camera2D = get_viewport().get_camera_2d()
		if cam != null:
			cam.position_smoothing_enabled = false
		var pl: Node2D = null
		for node: Node in get_tree().get_nodes_in_group("player"):
			if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
				pl = node as Node2D
				break
		if pl != null:
			pl.global_position = Vector2(560, 370)
			pl.set("velocity", Vector2.ZERO)
			pl.set("_prefer_mouse_aim", false)
			pl.set("_invincible_remaining", 0.0)
			pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(combat_angles[i])))
			_clear_mobs(pl)
			await _wait_frames(3)
			_place_mobs(pl, deg_to_rad(combat_angles[i]))
			await _wait_frames(2)
			pl.set("_invincible_remaining", 0.0)
			pl.call("_try_slap")
			var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
			var t0: int = Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 800:
				if sp != null and int(sp.frame) >= 1:
					break
				await get_tree().process_frame
			Engine.time_scale = 0.0
			if sp != null:
				sp.modulate.a = 1.0
			print("COMBAT SNAP ", cid, " anim=", sp.animation if sp != null else "null", " frame=", sp.frame if sp != null else -1)
		await _snap("%02d_实战_%s.png" % [7 + i, cid])
		Engine.time_scale = 1.0
		_clear_mobs(pl)

	print("ALL CAPTURES DONE")
	get_tree().paused = false
	get_tree().quit(0)
