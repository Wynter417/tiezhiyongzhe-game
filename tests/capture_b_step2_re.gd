extends Node

const MainScene: PackedScene = preload("res://scenes/main.tscn")
const EraserScene: PackedScene = preload("res://scenes/enemies/eraser_mob.tscn")

var _out_dir: String = ""
var _main: Node = null
var _tmp_mobs: Array = []

func _ready() -> void:
	_out_dir = OS.get_environment("TEMP") + "/贴纸勇士/B序列帧/swordsman/实机单帧"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	get_window().position = Vector2i(60, 40)
	get_window().size = Vector2i(1280, 720)
	get_tree().paused = false
	_run.call_deferred()
	get_tree().create_timer(40.0, true, false, true).timeout.connect(func() -> void:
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
	var cropped: Image = img.get_region(Rect2i(x0, y0, mini(w, img.get_width() - x0), mini(h, img.get_height() - y0)))
	cropped.save_png(_out_dir.path_join(file_name))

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
	pl.set("_invincible_remaining", 5.0)
	pl.set("_prefer_mouse_aim", false)
	pl.set("_action_anim_remaining", 0.0)
	pl.set("_action_kind", "")
	pl.get("state_machine").set("current_state", 0)
	pl.get("state_machine").set("state_time", 0.0)
	await _wait_frames(3)

func _clear_mobs() -> void:
	for m: Variant in _tmp_mobs:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_tmp_mobs.clear()
	await _wait_frames(2)

func _place_mobs_around(pl: Node2D, aim_angle: float) -> void:
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and node is Node2D:
			(node as Node2D).global_position = pl.global_position + Vector2(1800, 1800)
	var offsets: Array[Vector2] = [
		Vector2.from_angle(aim_angle) * 62.0,
		Vector2.from_angle(aim_angle + 0.19) * 76.0,
		Vector2.from_angle(aim_angle - 0.21) * 80.0
	]
	for off: Vector2 in offsets:
		var mob: Node2D = EraserScene.instantiate() as Node2D
		pl.get_parent().add_child(mob)
		mob.global_position = pl.global_position + off
		mob.add_to_group("enemy")
		_tmp_mobs.append(mob)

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

	var degs: Array[float] = [0.0, 40.0, 90.0, 135.0, 180.0, -135.0, -90.0, -40.0]
	var old_recs: Array = JSON.parse_string(FileAccess.get_file_as_string(_out_dir.path_join("records.json")))

	for i: int in range(degs.size()):
		await _reset_pl(pl)
		await _clear_mobs()
		var deg: float = degs[i]
		pl.set("_facing_direction", Vector2.from_angle(deg_to_rad(deg)))
		_place_mobs_around(pl, deg_to_rad(deg))
		await _wait_frames(2)
		pl.call("_try_slap")
		await _wait_game_time(0.088)
		Engine.time_scale = 0.0
		var sp: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
		var sp_now: String = String(sp.animation) + ("(镜像)" if sp.flip_h else "") + " 第" + str(sp.frame + 1) + "帧"
		var eff_i: int = int(rad_to_deg(float(pl.get("_action_eff_angle"))))
		print("STEP2 ATK v2 deg=", deg, " ", sp_now, " eff=", eff_i)
		(old_recs[i] as Dictionary)["detail"] = "实播 " + sp_now + " · 刀光朝" + str(eff_i) + "°"
		await _snap_crop("atk_%d.png" % i)
		Engine.time_scale = 1.0

	# 真按键 move_right
	await _reset_pl(pl)
	await _clear_mobs()
	if InputMap.has_action(&"move_right"):
		Input.action_press(&"move_right")
	await _wait_game_time(0.16)
	Engine.time_scale = 0.0
	var spm: AnimatedSprite2D = pl.get("_sprite") as AnimatedSprite2D
	print("STEP2 REAL MOVE anim=", spm.animation, " frame=", spm.frame, " vel=", pl.velocity.length())
	(old_recs[9] as Dictionary)["detail"] = "实播 " + String(spm.animation) + " 第" + str(spm.frame + 1) + "帧 · 按 D 真实位移"
	await _snap_crop("st_move.png")
	Input.action_release(&"move_right")
	Engine.time_scale = 1.0

	# 清掉无用小怪残留后再退
	await _clear_mobs()
	var f: FileAccess = FileAccess.open(_out_dir.path_join("records.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(old_recs))
	f.close()
	print("STEP2 RECAPTURE DONE")
	get_tree().quit(0)
