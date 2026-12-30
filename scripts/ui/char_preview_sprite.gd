extends Node2D
## 角色选择页右侧实时序列帧预览组件（替代 A 方案 CharacterVisual）。
## 使用 B 方案 AI 序列帧 SpriteFrames 播放 idle/attack_*/throw_*/dash/hurt，
## 自带专属配色刀光，支持自动轮播、按钮 play_demo_action 与测试脚本兼容接口。

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const CharacterSpriteFrames = preload("res://scripts/player/character_sprite_frames.gd")
const BladeSlashFxScript = preload("res://scripts/player/blade_slash_fx.gd")

var _character_id: String = "swordsman"
var _sprite: AnimatedSprite2D = null
var _portrait: Sprite2D = null
var _fx_layer: Node2D = null
var _fx: Node2D = null

var _has_frames: bool = false
var _auto_demo: bool = true
var _auto_wait: float = 0.35
var _auto_index: int = 0
var _lock_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_duration: float = 0.22
var _dash_dir: Vector2 = Vector2.RIGHT
var _cur_dir: Vector2 = Vector2.RIGHT
var _swing_count: int = 0

const AUTO_SEQUENCE: Array = [
	{"kind": "slash", "angle": -14.0},
	{"kind": "throw", "angle": -32.0},
	{"kind": "slash", "angle": -42.0},
	{"kind": "dash", "angle": 0.0},
	{"kind": "slash", "angle": 38.0},
	{"kind": "peel", "angle": -18.0},
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_portrait = Sprite2D.new()
	_portrait.name = "FallbackPortrait"
	_portrait.centered = true
	_portrait.offset = Vector2.ZERO
	add_child(_portrait)

	_sprite = AnimatedSprite2D.new()
	_sprite.name = "PreviewFrames"
	_sprite.centered = true
	_sprite.offset = Vector2.ZERO
	_sprite.position = Vector2(0.0, -10.0)
	_sprite.scale = Vector2.ONE * 1.04
	_sprite.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sprite)

	_fx_layer = Node2D.new()
	_fx_layer.name = "PreviewFxLayer"
	_fx_layer.position = Vector2(0.0, -6.0)
	_fx_layer.scale = Vector2.ONE * 0.70
	add_child(_fx_layer)

	_fx = BladeSlashFxScript.new()
	_fx.name = "PreviewSlashFx"
	_fx_layer.add_child(_fx)
	_fx.z_as_relative = true
	_fx.z_index = 10

func get_sprite() -> AnimatedSprite2D:
	return _sprite

func get_character_id() -> String:
	return _character_id

func setup_character(id: String, _weapon_tex: Variant = null, auto_play: bool = true) -> void:
	_character_id = CharacterCatalog.normalize_id(id)
	_auto_demo = auto_play
	_auto_index = 0
	_auto_wait = 0.25
	_lock_timer = 0.0
	_dash_timer = 0.0
	_cur_dir = Vector2.RIGHT
	if _fx != null and is_instance_valid(_fx):
		_fx.call("stop_fx")

	var sf: SpriteFrames = CharacterSpriteFrames.build_for_character(_character_id)
	_has_frames = sf != null
	if _has_frames:
		_sprite.sprite_frames = sf
		_sprite.visible = true
		_sprite.flip_h = false
		_sprite.modulate.a = 1.0
		_portrait.visible = false
		_sprite.play(&"idle")
	else:
		_sprite.visible = false
		_portrait.visible = true
		_setup_portrait_fallback()
	queue_redraw()

func _setup_portrait_fallback() -> void:
	var path: String = "res://assets/sprites/characters/%s/portrait_v2.png" % _character_id
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return
	_portrait.texture = tex
	var img: Image = tex.get_image()
	var ch_est: float = 0.0
	var cx_est: float = 0.0
	var cy_est: float = 0.0
	if img != null:
		if img.is_compressed():
			img.decompress()
		var min_y: int = img.get_height()
		var max_y: int = 0
		var min_x: int = img.get_width()
		var max_x: int = 0
		for y: int in range(0, img.get_height(), 4):
			for x: int in range(0, img.get_width(), 4):
				var c: Color = img.get_pixel(x, y)
				if c.a > 0.7 and c.r > 0.74 and (c.r - c.g) > 0.32 and (c.r - c.b) > 0.22:
					min_y = mini(min_y, y)
					max_y = maxi(max_y, y)
					min_x = mini(min_x, x)
					max_x = maxi(max_x, x)
		ch_est = float(maxi(1, max_y - min_y))
		cx_est = float(min_x + max_x) * 0.5 - img.get_width() * 0.5
		cy_est = float(min_y + max_y) * 0.5 - img.get_height() * 0.5
	if ch_est < 10.0:
		ch_est = 460.0
		cx_est = 0.0
		cy_est = 0.0
	var s: float = 66.0 / ch_est
	_portrait.scale = Vector2(s, s)
	_portrait.position = Vector2(-cx_est * s, -cy_est * s - 10.0)

func set_auto_demo(enabled: bool) -> void:
	_auto_demo = enabled

func play_demo_action(action_name: String) -> void:
	match action_name:
		"slash", "attack":
			_play_attack(Vector2.from_angle(deg_to_rad(-10.0 if _swing_count % 2 == 0 else 14.0)))
		"throw":
			_play_throw(Vector2.from_angle(deg_to_rad(-22.0)))
		"peel":
			_play_throw(Vector2.from_angle(deg_to_rad(16.0)))
		"dash":
			_play_dash(Vector2.RIGHT)
		"hurt":
			trigger_action("hurt", Vector2.LEFT)
		_:
			_play_attack(Vector2.RIGHT)

func trigger_action(action_name: String, dir: Vector2) -> void:
	var d: Vector2 = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	match action_name:
		"slash", "attack", "swing":
			_play_attack(d)
		"throw":
			_play_throw(d)
		"peel":
			_play_throw(d)
		"dash":
			_play_dash(d)
		"hurt":
			_play_simple_group("hurt", d.x < -0.1 and false, CharacterCatalog.get_def(_character_id).get("accent_color", Color.WHITE), false)
		"move":
			_play_simple_group("move", d.x < 0.0, Color.WHITE, true)
		"idle":
			if _fx != null and is_instance_valid(_fx):
				_fx.call("stop_fx")
			_lock_timer = 0.0
			if _has_frames:
				_sprite.flip_h = d.x < -0.2
				_sprite.play(&"idle")
		_:
			_play_attack(d)

func _play_attack(d: Vector2) -> void:
	_cur_dir = d
	_swing_count += 1
	var info: Dictionary = CharacterSpriteFrames.pick_direction_group(d.angle())
	var anim: String = "attack_" + str(info["group"])
	var eff_angle: float = float(info["angle"])
	if _has_frames and _sprite.sprite_frames.has_animation(StringName(anim)):
		_sprite.flip_h = bool(info["flip_h"])
		_sprite.play(StringName(anim))
		_lock_timer = CharacterSpriteFrames.action_duration_for(_character_id, "attack")
		var def: Dictionary = CharacterCatalog.get_def(_character_id)
		if _fx != null and is_instance_valid(_fx):
			_fx.call("trigger", _character_id, eff_angle,
				float(def.get("slash_duration", 0.2)),
				def.get("slash_color", Color(0.4, 0.78, 1.0, 0.95)),
				def.get("slash_core_color", Color(0.86, 0.97, 1.0, 1.0)),
				def.get("accent_color", Color(0.25, 0.62, 0.92, 1.0)),
				float(def.get("slash_arc_deg", 135.0)))

func _play_throw(d: Vector2) -> void:
	_cur_dir = d
	if _fx != null and is_instance_valid(_fx):
		_fx.call("stop_fx")
	var info: Dictionary = CharacterSpriteFrames.pick_direction_group(d.angle())
	var anim: String = "throw_" + str(info["group"])
	if _has_frames and _sprite.sprite_frames.has_animation(StringName(anim)):
		_sprite.flip_h = bool(info["flip_h"])
		_sprite.play(StringName(anim))
		_lock_timer = CharacterSpriteFrames.action_duration_for(_character_id, "throw")

func _play_dash(d: Vector2) -> void:
	_cur_dir = d
	if _fx != null and is_instance_valid(_fx):
		_fx.call("stop_fx")
	_dash_dir = d
	_dash_duration = 0.24
	_dash_timer = _dash_duration
	_lock_timer = maxf(_lock_timer, _dash_duration)
	if _has_frames:
		_sprite.flip_h = d.x < -0.1
		_sprite.play(&"dash")

func _play_simple_group(group_name: String, flip: bool, _c: Color, loop_it: bool) -> void:
	if _fx != null and is_instance_valid(_fx):
		_fx.call("stop_fx")
	if not _has_frames:
		return
	_sprite.flip_h = flip
	_sprite.play(StringName(group_name))
	_lock_timer = 0.0 if loop_it else 0.45

func advance_simulation(sec: float) -> void:
	# 分小步确定性推进（临时将 AnimatedSprite2D 速度置零防止其自走帧，手动设置精确帧号与帧内进度）
	_sprite.speed_scale = 0.0
	if _fx != null and is_instance_valid(_fx):
		_fx.set_process(false)
	var remain: float = maxf(0.0, sec)
	while remain > 0.00001:
		var step_d: float = minf(remain, 1.0 / 240.0)
		_tick(step_d)
		if _fx != null and is_instance_valid(_fx) and _fx.visible:
			_fx._process(step_d)
		if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(_sprite.animation):
			var fps: float = _sprite.sprite_frames.get_animation_speed(_sprite.animation)
			var count_f: int = _sprite.sprite_frames.get_frame_count(_sprite.animation)
			var is_loop: bool = _sprite.sprite_frames.get_animation_loop(_sprite.animation)
			if fps > 0.0 and count_f > 0 and _lock_timer > 0.0:
				var cur_f: float = float(_sprite.frame) + _sprite.frame_progress + step_d * fps
				if cur_f >= float(count_f):
					cur_f = fposmod(cur_f, float(count_f)) if is_loop else float(count_f - 1)
				var nf: int = clampi(int(floor(cur_f)), 0, count_f - 1)
				var nprog: float = 0.0 if (not is_loop and cur_f >= float(count_f - 1)) else (cur_f - float(nf))
				_sprite.set_frame_and_progress(nf, nprog)
		remain -= step_d
	_sprite.speed_scale = 1.0


func _process(delta: float) -> void:
	_tick(delta)

func _tick(delta: float) -> void:
	if _sprite != null:
		_sprite.modulate.a = 1.0
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		var u: float = 1.0 - _dash_timer / maxf(0.01, _dash_duration)
		var amp: float = sin(PI * u) * 26.0
		_sprite.position = Vector2(0.0, -10.0) + _dash_dir * amp
	else:
		_sprite.position = _sprite.position.lerp(Vector2(0.0, -10.0), minf(1.0, delta * 14.0))

	if _lock_timer > 0.0:
		_lock_timer = maxf(0.0, _lock_timer - delta)
		if _lock_timer <= 0.0 and _has_frames:
			_sprite.play(&"idle")

	if _auto_demo and _lock_timer <= 0.0:
		_auto_wait -= delta
		if _auto_wait <= 0.0:
			var item: Dictionary = AUTO_SEQUENCE[_auto_index % AUTO_SEQUENCE.size()]
			_auto_index += 1
			_auto_wait = 1.15
			var d: Vector2 = Vector2.from_angle(deg_to_rad(float(item["angle"])))
			match str(item["kind"]):
				"slash":
					_play_attack(d)
				"throw":
					_play_throw(d)
				"peel":
					_play_throw(d)
				"dash":
					_play_dash(d)

func get_current_info() -> Dictionary:
	return {
		"character_id": _character_id,
		"has_frames": _has_frames,
		"animation": String(_sprite.animation) if _sprite != null else "",
		"frame": int(_sprite.frame) if _sprite != null else -1,
		"flip_h": bool(_sprite.flip_h) if _sprite != null else false,
	}
