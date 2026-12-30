extends Node

const MainScene: PackedScene = preload("res://scenes/main.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")

var _out_dir: String = ""
var _main: Node = null
var _records: Array = []
var _tmp_mobs: Array = []

func _ready() -> void:
	_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/B序列帧/swordsman/实机单帧"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(60, 40)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	_run.call_deferred()
	get_tree().create_timer(45.0, true, false, true).timeout.connect(func() -> void:
		print("STEP2 CAPTURE TIMEOUT QUIT")
		get_tree().quit(1)
	)

func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame

func _wait_game_time(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func _snap_crop(file_name: String) -> void:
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
	var region: Rect2i = Rect2i(x0, y0, mini(w, img.get_width() - x0), mini(h, img.get_height() - y0))
	var cropped: Image = img.get_region(region)
	cropped.save_png(_out_dir.path_join(file_name))

func _clear_mobs() -> void:
	for m: Variant in _tmp_mobs:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_tmp_mobs.clear()
	await get_tree().process_frame

func _place_mobs_around(pl: Node2D, aim_angle: float) -> void:
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and node is Node2D:
			(node as Node2D).global_position = pl.global_position + Vector2(1800, 1800)
	var offsets: Array[Vector2] = [
		Vector2.from_angle(aim_angle) * 60.0,
		Vector2.from_angle(aim_angle + 0.20) * 74.0,
		Vector2.from_angle(aim_angle - 0.22) * 78.0
	]
	for off: Vector2 in offsets:
		var mob: Node2D = EraserScene.instantiate() as Node2D
		pl.get_parent().add_child(mob)
		mob.global_position = pl.global_position + off
		mob.add_to_group("enemy")
		_tmp_mobs.append(mob)

func _find_player() -> Node2D:
	for node: Node in get_tree().get_nodes_in_group("player"):
		if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
			return node as Node2D
	return null

func _reset_pl(pl: Node2D) -> void:
	Engine.time_scale = 1.0
	pl.global_position = Vector2(560, 360)
	pl.set("velocity", Vector2.ZERO)
	pl.set("_attack_cd_remaining", 0.0)
	pl.set("_dash_cooldown_remaining", 0.0)
	pl.set("_dash_remaining", 0.0)
	pl.set("_hurt_remaining", 0.0)
	pl.set("_invincible_remaining", 3.0)
	pl.set("_prefer_mouse_aim", false)
	pl.set("_action_anim_remaining", 0.0)
	pl.set("_action_kind", "")
	pl.get("state_machine").set("current_state", 0)
	pl.get("state_machine").set("state_time", 0.0)
	pl.set("modulate", Color(1, 1, 1, 1))
	await _wait_frames(3)

func _run() -> void:
	await _wait_frames(4)
	var cs: Node = get_tree().current_scene
	if cs != null and cs.get_script() == preload("res://scripts/main.gd"):
		_main = cs
	else:
		_main = MainScene.instantiate()
		get_tree().root.add_child(_main)

	var rs: Node = get_node("/root/RunState")
	rs.call("set_character", "swordsman")
	_main.call("_start_game_with_loadout", "endless", "", ["fire", "spike", "tape", "board"], false)
	get_tree().paused = false
	await _wait_frames(22)
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		cam.position_smoothing_enabled = false

	var pl: Node2D = _find_player()
	if pl == null:
		print("NO PLAYER FOUND")
		get_tree().quit(2)
		return

	var aim_tests: Array = [
		{"deg": 0.0, "note": "鼠标正右 0° → attack_r 组"},
		{"deg": 40.0, "note": "鼠标右下 40° → attack_dr 组"},
		{"deg": 90.0, "note": "鼠标正下 90° → attack_d 组"},
		{"deg": 135.0, "note": "鼠标左下 135° → dr 镜像"},
		{"deg": 180.0, "note": "鼠标正左 180° → r 镜像"},
		{"deg": -135.0, "note": "鼠标左上 -135° → ur 镜像"},
		{"deg": -90.0, "note": "鼠标正上 -90° → attack_u 组"},
		{"deg": -40.0, "note": "鼠标右上 -40° → attack_ur 组"}
	]
	for i: int in range(aim_tests.size()):
		await _reset_pl(pl)
		await _clear_mobs()
		var deg: float = float(aim_tests[i]["deg"])
		pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(deg)))
		_place_mobs_around(pl, deg_to_rad(deg))
		await _wait_frames(2)
		pl.call("_try_slap")
		await _wait_game_time(0.095)
		Engine.time_scale = 0.0
		var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		var fx: Node2D = pl.get("_slash_fx") as Node2D
		var sp_now: String = String(sp.animation) + ("(镜像)" if sp.flip_h else "") + " 第" + str(sp.frame + 1) + "帧"
		print("STEP2 ATK deg=", deg, " ", sp_now, " eff=", rad_to_deg(float(pl.get("_action_eff_angle"))), " fx_vis=", fx.visible)
		_records.append({
			"file": "atk_%d.png" % i,
			"title": str(aim_tests[i]["note"]),
			"detail": "实播 " + sp_now + " · 刀光朝" + str(int(rad_to_deg(float(pl.get("_action_eff_angle"))))) + "°"
		})
		await _snap_crop("atk_%d.png" % i)
		Engine.time_scale = 1.0

	await _clear_mobs()
	# idle
	await _reset_pl(pl)
	await _wait_game_time(0.10)
	Engine.time_scale = 0.0
	await _record_state(pl, "st_idle", "idle 待机（5.5 fps 循环）")

	# move：手动推进位置并播 move
	Engine.time_scale = 1.0
	var sp_m: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
	sp_m.play(&"move")
	for k: int in range(10):
		pl.global_position = Vector2(560, 360) + Vector2(k * 1.5, 0)
		pl.set("_facing_direction", Vector2.RIGHT)
		await get_tree().process_frame
	await _wait_game_time(0.12)
	Engine.time_scale = 0.0
	await _record_state(pl, "st_move", "move 奔跑（9.5 fps 循环）")

	# dash
	await _reset_pl(pl)
	pl.call("_try_start_dash", Vector2(1.0, -0.2))
	await _wait_game_time(0.05)
	Engine.time_scale = 0.0
	await _record_state(pl, "st_dash", "dash 冲刺（14 fps）")

	# hurt
	await _reset_pl(pl)
	pl.set("_invincible_remaining", 0.0)
	pl.call("take_damage", 1.0)
	await _wait_game_time(0.06)
	Engine.time_scale = 0.0
	await _record_state(pl, "st_hurt", "hurt 受击（10 fps）")
	Engine.time_scale = 1.0

	# 5 方向投掷 + 3 左半平面镜像投掷
	var throws: Array = [
		{"deg": 0.0, "title": "投掷：鼠标正右 0°"},
		{"deg": -45.0, "title": "投掷：鼠标右上 -45°"},
		{"deg": 45.0, "title": "投掷：鼠标右下 45°"},
		{"deg": -90.0, "title": "投掷：鼠标正上 -90°"},
		{"deg": 90.0, "title": "投掷：鼠标正下 90°"}
	]
	for i: int in range(throws.size()):
		await _reset_pl(pl)
		pl.call("_lock_action_direction", "throw", deg_to_rad(float(throws[i]["deg"])))
		pl.call("_play_action_anim_now")
		await _wait_game_time(0.075)
		Engine.time_scale = 0.0
		var sp_t: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		var t_now: String = String(sp_t.animation) + " 第" + str(sp_t.frame + 1) + "帧"
		_records.append({
			"file": "thr_%d.png" % i,
			"title": str(throws[i]["title"]),
			"detail": "实播 " + t_now
		})
		await _snap_crop("thr_%d.png" % i)
		Engine.time_scale = 1.0

	var flips: Array = [
		{"deg": -180.0, "title": "投掷：鼠标正左 180°"},
		{"deg": -135.0, "title": "投掷：鼠标左上 -135°"},
		{"deg": 135.0, "title": "投掷：鼠标左下 135°"}
	]
	for i: int in range(flips.size()):
		await _reset_pl(pl)
		pl.call("_lock_action_direction", "throw", deg_to_rad(float(flips[i]["deg"])))
		pl.call("_play_action_anim_now")
		await _wait_game_time(0.075)
		Engine.time_scale = 0.0
		var sp2: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		_records.append({
			"file": "thr_x%d.png" % i,
			"title": str(flips[i]["title"]),
			"detail": "实播 " + String(sp2.animation) + "(镜像) 第" + str(sp2.frame + 1) + "帧"
		})
		await _snap_crop("thr_x%d.png" % i)
		Engine.time_scale = 1.0

	pl.call("apply_character", "ronin", false)
	await _wait_frames(4)
	print("STEP2 FALLBACK ronin _has_char_frames=", pl.get("_has_char_frames"))
	pl.call("apply_character", "swordsman", false)
	await _wait_frames(4)
	print("STEP2 RESTORE swordsman _has_char_frames=", pl.get("_has_char_frames"))

	var f: FileAccess = FileAccess.open(_out_dir.path_join("records.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_records))
	f.close()
	Engine.time_scale = 1.0
	print("STEP2 CAPTURE DONE")
	get_tree().quit(0)

func _record_state(pl: Node2D, tag: String, title: String) -> void:
	var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
	_records.append({
		"file": tag + ".png",
		"title": title,
		"detail": "实播 " + String(sp.animation) + " · 第" + str(sp.frame + 1) + "帧"
	})
	print("STEP2 STATE ", tag, " -> ", sp.animation, " frame=", sp.frame)
	await _snap_crop(tag + ".png")
	Engine.time_scale = 1.0
