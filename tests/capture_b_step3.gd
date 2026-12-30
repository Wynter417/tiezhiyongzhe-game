extends Node

const MainScene: PackedScene = preload("res://scenes/main.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")

var _out_root: String = ""
var _main: Node = null
var _tmp_mobs: Array = []

func _ready() -> void:
	_out_root = OS.get_environment("TEMP") + "/贴纸勇士/B序列帧/step3_shots"
	DirAccess.make_dir_recursive_absolute(_out_root)
	get_window().position = Vector2i(40, 20)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_run.call_deferred()
	get_tree().create_timer(65.0, true, false, true).timeout.connect(func() -> void:
		print("STEP3 TIMEOUT GUARD QUIT")
		get_tree().quit(1)
	)

func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _wait_real(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func _snap_rect(file_path: String, r: Rect2) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var x0: int = clampi(int(r.position.x), 0, img.get_width() - 1)
	var y0: int = clampi(int(r.position.y), 0, img.get_height() - 1)
	var w: int = clampi(int(r.size.x), 1, img.get_width() - x0)
	var h: int = clampi(int(r.size.y), 1, img.get_height() - y0)
	img.get_region(Rect2i(x0, y0, w, h)).save_png(file_path)

func _snap_player_crop(file_path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var center_c: Vector2 = Vector2(640, 330)
	var pl_now: Node2D = _find_player()
	if pl_now != null:
		center_c = pl_now.get_global_transform_with_canvas().origin + Vector2(0, -20)
	var w: int = 580
	var h: int = 380
	var x0: int = int(clampf(center_c.x - w * 0.5, 0.0, float(maxi(1, img.get_width() - w))))
	var y0: int = int(clampf(center_c.y - h * 0.5, 0.0, float(maxi(1, img.get_height() - h))))
	img.get_region(Rect2i(x0, y0, w, h)).save_png(file_path)

func _find_player() -> Node2D:
	for node: Node in get_tree().get_nodes_in_group("player"):
		if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
			return node as Node2D
	return null

func _panel_rect(panel: Control) -> Rect2:
	var xf: Transform2D = panel.get_global_transform_with_canvas()
	var sc: Vector2 = xf.get_scale()
	return Rect2(xf.origin, panel.size * sc)

func _run() -> void:
	await _wait_frames(6)
	var cs: Node = get_tree().current_scene
	if cs != null and cs.get_script() == preload("res://scripts/main.gd"):
		_main = cs
	else:
		_main = MainScene.instantiate()
		get_tree().root.add_child(_main)
		await _wait_frames(6)

	var mode: String = OS.get_environment("CAP_MODE")
	if mode == "select":
		await _run_select()
	else:
		await _run_play(OS.get_environment("CAP_CHAR"))

	Engine.time_scale = 1.0
	get_tree().paused = false
	print("STEP3 DONE mode=", mode)
	get_tree().quit(0)

func _run_select() -> void:
	_main.call("_open_character_select_page")
	await _wait_frames(6)
	var cs: Node = _main.get("_character_select")
	cs.call("open_select", "swordsman")
	var panel: Control = cs.get("_preview_panel") as Control
	var pv: Node = cs.call("get_preview_visual")

	# 全屏总览：小剑客挥刀刀光帧
	pv.call("set_auto_demo", false)
	pv.call("trigger_action", "slash", Vector2(1.0, -0.18))
	await _wait_preview_frame(pv, 1)
	Engine.time_scale = 0.0
	await _snap_rect(_out_root.path_join("select_full.png"), Rect2(0, 0, 1280, 720))
	Engine.time_scale = 1.0

	var ids: Array[String] = ["swordsman", "ronin", "heavy", "puppet"]
	for cid: String in ids:
		cs.call("press_card", cid)
		await _wait_real(0.12)
		pv.call("set_auto_demo", false)
		# 挥刀姿态（刀光峰值）
		pv.call("trigger_action", "slash", Vector2.from_angle(deg_to_rad(-14.0)))
		await _wait_preview_frame(pv, 1)
		Engine.time_scale = 0.0
		await _snap_rect(_out_root.path_join("panel_%s_slash.png" % cid), _panel_rect(panel))
		Engine.time_scale = 1.0
		await _wait_real(0.05)
		# 投掷姿态（脱手帧）
		pv.call("trigger_action", "throw", Vector2.from_angle(deg_to_rad(-24.0)))
		await _wait_preview_frame(pv, 1)
		Engine.time_scale = 0.0
		await _snap_rect(_out_root.path_join("panel_%s_throw.png" % cid), _panel_rect(panel))
		Engine.time_scale = 1.0
		print("SELECT PANEL CAPTURED ", cid, " info=", pv.call("get_current_info"))
	cs.visible = false
	get_tree().paused = false

func _wait_preview_frame(pv: Node, target_frame: int) -> void:
	var sp: AnimatedSprite2D = pv.call("get_sprite") as AnimatedSprite2D
	var guard: int = 0
	while guard < 400:
		if sp != null and int(sp.frame) >= target_frame:
			return
		guard += 1
		await get_tree().process_frame
		# 刀光只活到 0.17~0.27s，避免循环过久错过
	print("WARN preview frame guard hit, frame=", sp.frame if sp != null else -99)

func _reset_pl(pl: Node2D) -> void:
	Engine.time_scale = 1.0
	pl.global_position = Vector2(560, 360)
	pl.set("velocity", Vector2.ZERO)
	pl.set("_attack_cd_remaining", 0.0)
	pl.set("_dash_cooldown_remaining", 0.0)
	pl.set("_dash_remaining", 0.0)
	pl.set("_hurt_remaining", 0.0)
	pl.set("_invincible_remaining", 0.0)
	pl.set("_prefer_mouse_aim", true)
	pl.set("_action_anim_remaining", 0.0)
	pl.set("_action_kind", "")
	var st: String = str(pl.get("state_machine").get("current_state"))
	pl.get("state_machine").set("current_state", 0)
	pl.get("state_machine").set("state_time", 0.0)
	if pl.has_method("get"):
		var mh: float = float(pl.get("max_hearts"))
		pl.set("hearts", mh)
	await _wait_frames(3)

func _clear_mobs() -> void:
	for m: Variant in _tmp_mobs:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_tmp_mobs.clear()
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node):
			(node as Node2D).global_position = Vector2(2200, 2200)
	await _wait_frames(2)

func _place_mobs_around(pl: Node2D, aim_angle: float) -> void:
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and node is Node2D:
			(node as Node2D).global_position = Vector2(2200, 2200)
	var offsets: Array[Vector2] = [
		Vector2.from_angle(aim_angle) * 64.0,
		Vector2.from_angle(aim_angle + 0.19) * 78.0,
		Vector2.from_angle(aim_angle - 0.21) * 82.0
	]
	for off: Vector2 in offsets:
		var mob: Node2D = EraserScene.instantiate() as Node2D
		pl.get_parent().add_child(mob)
		mob.global_position = pl.global_position + off
		mob.add_to_group("enemy")
		_tmp_mobs.append(mob)

func _freeze_and_snap(pl: Node2D, path: String) -> void:
	Engine.time_scale = 0.0
	var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
	sp.modulate.a = 1.0
	var fx: Node2D = pl.get("_slash_fx") as Node2D
	var fx_vis: bool = fx != null and is_instance_valid(fx) and fx.visible
	print("SNAP ", path.get_file(), " anim=", sp.animation, " frame=", sp.frame, " flip=", sp.flip_h, " fx_vis=", fx_vis)
	await _snap_player_crop(path)
	Engine.time_scale = 1.0

func _run_play(cid: String) -> void:
	var char_dir: String = _out_root.path_join(cid)
	DirAccess.make_dir_recursive_absolute(char_dir)
	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", cid)
	_main.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
	get_tree().paused = false
	await _wait_frames(24)
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		cam.position_smoothing_enabled = false
	var pl: Node2D = _find_player()

	# 8 方向挥刀（验证刀光在敌人下层）
	var degs: Array[float] = [0.0, 40.0, 90.0, 135.0, 180.0, -135.0, -90.0, -40.0]
	for i: int in range(degs.size()):
		await _reset_pl(pl)
		await _clear_mobs()
		var deg: float = degs[i]
		pl.set("_prefer_mouse_aim", false)
		pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(deg)))
		_place_mobs_around(pl, deg_to_rad(deg))
		await _wait_frames(2)
		pl.set("_invincible_remaining", 0.0)
		pl.call("_try_slap")
		var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		var t0: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 900:
			if int(sp.frame) >= 1 and str(pl.get("_action_kind")) == "attack":
				break
			await get_tree().process_frame
		await _freeze_and_snap(pl, char_dir.path_join("atk_%d.png" % i))

	# 基础动作 5 个
	await _clear_mobs()
	await _reset_pl(pl)
	await _wait_real(0.22)
	await _freeze_and_snap(pl, char_dir.path_join("st_0_idle.png"))

	await _reset_pl(pl)
	if InputMap.has_action(&"move_right"):
		Input.action_press(&"move_right")
	await _wait_real(0.17)
	await _freeze_and_snap(pl, char_dir.path_join("st_1_mover.png"))
	Input.action_release(&"move_right")

	await _reset_pl(pl)
	if InputMap.has_action(&"move_left"):
		Input.action_press(&"move_left")
	await _wait_real(0.17)
	await _freeze_and_snap(pl, char_dir.path_join("st_2_movel.png"))
	Input.action_release(&"move_left")

	await _reset_pl(pl)
	pl.call("_try_start_dash", Vector2.RIGHT)
	await _wait_real(0.055)
	await _freeze_and_snap(pl, char_dir.path_join("st_3_dash.png"))

	await _reset_pl(pl)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	pl.set("_invincible_remaining", 0.0)
	await _wait_real(0.085)
	pl.set("_invincible_remaining", 0.0)
	await _freeze_and_snap(pl, char_dir.path_join("st_4_hurt.png"))

	# 4 个投掷方向（手槽贴纸真实投掷）
	var tdegs: Array[float] = [0.0, -40.0, 40.0, 90.0]
	var tnames: Array[String] = ["r", "ur", "dr", "d"]
	for i: int in range(tdegs.size()):
		await _reset_pl(pl)
		await _clear_mobs()
		pl.set("_prefer_mouse_aim", false)
		pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(tdegs[i])))
		pl.call("try_attach_sticker", "fire")
		await _wait_frames(2)
		pl.set("_prefer_mouse_aim", false)
		pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(tdegs[i])))
		var ok_t: bool = bool(pl.call("_try_throw_hand"))
		if not ok_t:
			# 用撕出背槽或直接锁组兜底（真实手槽投掷优先）
			pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(tdegs[i])))
			pl.call("_lock_action_direction", "throw", deg_to_rad(tdegs[i]))
			pl.set("_action_anim_remaining", 4.0 / 15.0)
		var sp2: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		var t1: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 900:
			if int(sp2.frame) >= 1 and str(pl.get("_action_kind")) == "throw":
				break
			await get_tree().process_frame
		print("THROW deg=", tdegs[i], " ok=", ok_t, " anim=", sp2.animation, " frame=", sp2.frame)
		await _freeze_and_snap(pl, char_dir.path_join("th_%s.png" % tnames[i]))

	await _clear_mobs()
