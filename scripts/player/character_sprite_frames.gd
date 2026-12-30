extends RefCounted
## B 方案：按角色加载 AI 逐帧 PNG 序列并构建独立缓存的 SpriteFrames。
## 只有某角色 14 组共 56 帧全部存在时才启用新帧；尚未生成序列帧的角色返回 null，
## 由调用方回退到 player.tscn 自带的原版 SpriteFrames_player。

const FRAME_DIR_FMT: String = "res://assets/sprites/characters/%s/frames"

const GROUP_NAMES: Array[String] = [
	"idle", "move", "dash", "hurt",
	"attack_r", "attack_ur", "attack_dr", "attack_u", "attack_d",
	"throw_r", "throw_ur", "throw_dr", "throw_u", "throw_d"
]

static var _cache: Dictionary = {}

static func attack_fps_for(character_id: String) -> float:
	match character_id:
		"ronin":
			return 20.0
		"heavy":
			return 14.0
		"puppet":
			return 16.0
	return 17.0

static func action_duration_for(character_id: String, kind: String) -> float:
	if kind == "throw":
		return 4.0 / 15.0
	return 4.0 / attack_fps_for(character_id)

static func has_full_frames(character_id: String) -> bool:
	var dir_path: String = FRAME_DIR_FMT % character_id
	for group_name: String in GROUP_NAMES:
		for i: int in range(4):
			if not ResourceLoader.exists("%s/%s_%d.png" % [dir_path, group_name, i]):
				return false
	return true

static func build_for_character(character_id: String) -> SpriteFrames:
	if _cache.has(character_id):
		return _cache[character_id] as SpriteFrames
	if not has_full_frames(character_id):
		return null

	var dir_path: String = FRAME_DIR_FMT % character_id
	var sf: SpriteFrames = SpriteFrames.new()
	for group_name: String in GROUP_NAMES:
		var anim_name: StringName = StringName(group_name)
		if sf.has_animation(anim_name):
			sf.remove_animation(anim_name)
		sf.add_animation(anim_name)
		var fps: float = 12.0
		var do_loop: bool = false
		if group_name == "idle":
			fps = 5.5
			do_loop = true
		elif group_name == "move":
			fps = 9.5
			do_loop = true
		elif group_name == "dash":
			fps = 14.0
		elif group_name == "hurt":
			fps = 10.0
		elif group_name.begins_with("attack_"):
			fps = attack_fps_for(character_id)
		elif group_name.begins_with("throw_"):
			fps = 15.0
		sf.set_animation_speed(anim_name, fps)
		sf.set_animation_loop(anim_name, do_loop)
		for i: int in range(4):
			var tex: Texture2D = load("%s/%s_%d.png" % [dir_path, group_name, i]) as Texture2D
			if tex != null:
				sf.add_frame(anim_name, tex)
	_cache[character_id] = sf
	return sf

static func pick_direction_group(angle_rad: float) -> Dictionary:
	## 就近映射 5 个方向组；左半平面复用 r/ur/dr 并 flip_h 镜像，u/d 不翻转。
	## 返回 group（帧后缀）、flip_h、angle（该方向组在画面中的实际角度，Godot y 向下为正）。
	var a: float = wrapf(angle_rad, -PI, PI)
	var deg: float = rad_to_deg(a)
	if deg >= -22.5 and deg < 22.5:
		return {"group": "r", "flip_h": false, "angle": 0.0}
	elif deg >= 22.5 and deg < 67.5:
		return {"group": "dr", "flip_h": false, "angle": deg_to_rad(45.0)}
	elif deg >= 67.5 and deg < 112.5:
		return {"group": "d", "flip_h": false, "angle": deg_to_rad(90.0)}
	elif deg >= 112.5 and deg < 157.5:
		return {"group": "dr", "flip_h": true, "angle": deg_to_rad(135.0)}
	elif deg >= 157.5 or deg < -157.5:
		return {"group": "r", "flip_h": true, "angle": PI}
	elif deg >= -157.5 and deg < -112.5:
		return {"group": "ur", "flip_h": true, "angle": deg_to_rad(-135.0)}
	elif deg >= -112.5 and deg < -67.5:
		return {"group": "u", "flip_h": false, "angle": deg_to_rad(-90.0)}
	else:
		return {"group": "ur", "flip_h": false, "angle": deg_to_rad(-45.0)}
