extends Node2D
## B 方案：贴合当前方向组有效角度的卡通月牙刀光（深色描边 + 主色月牙带 + 白亮内芯）
## 以及 4 角色专属粒子（蓝星火花 / 金线流光 / 橙色冲击与铅笔屑 / 青绿弧与彩纸屑）。
## 纯 _draw() 绘制，无需额外贴图导入，编辑器与导出 exe 通用。

var _active: bool = false
var _elapsed: float = 0.0
var _duration: float = 0.2
var _char_id: String = "swordsman"
var _color_main: Color = Color(0.40, 0.78, 1.0, 0.95)
var _color_core: Color = Color(0.86, 0.97, 1.0, 1.0)
var _accent: Color = Color(0.25, 0.62, 0.92, 1.0)
var _arc_rad: float = deg_to_rad(135.0)
var _dir_sign: float = 1.0
var _seed_offset: int = 1

func _ready() -> void:
	z_as_relative = false
	z_index = 0
	visible = false
	set_process(false)

func trigger(char_id: String, angle_rad: float, duration: float = 0.20,
		color_main: Color = Color(0.40, 0.78, 1.0, 0.95), color_core: Color = Color(0.86, 0.97, 1.0, 1.0),
		accent_color: Color = Color(0.25, 0.62, 0.92, 1.0), arc_deg: float = 135.0) -> void:
	_char_id = char_id
	_duration = maxf(0.08, duration)
	_color_main = color_main
	_color_core = color_core
	_accent = accent_color
	_arc_rad = deg_to_rad(clampf(arc_deg, 70.0, 190.0))
	rotation = angle_rad
	# 左右挥砍交替方向感：左手系镜像时翻转扫掠旋转感
	_dir_sign = 1.0
	_elapsed = 0.0
	_active = true
	_seed_offset = int(Time.get_ticks_msec() % 997)
	visible = true
	set_process(true)
	queue_redraw()

func stop_fx() -> void:
	_active = false
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		stop_fx()
		return
	queue_redraw()

static func _crescent_points(half_w: float, center_a: float, r_out: float, r_in: float, segments: int = 24) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments + 1):
		var u: float = float(i) / float(segments)
		var a: float = center_a - half_w + 2.0 * half_w * u
		pts.append(Vector2.from_angle(a) * r_out)
	for i: int in range(segments, -1, -1):
		var u: float = float(i) / float(segments)
		var a: float = center_a - half_w + 2.0 * half_w * u
		var r_in_u: float = lerpf(r_out - 1.0, r_in, sin(PI * u))
		pts.append(Vector2.from_angle(a) * r_in_u)
	return pts

func _draw() -> void:
	if not _active:
		return
	var t: float = clampf(_elapsed / maxf(0.01, _duration), 0.0, 1.0)
	var fade: float = clampf((1.0 - t) / 0.38, 0.0, 1.0)

	# 月牙随挥砍推进并渐隐：中心角从 -0.32*arc 扫到 +0.32*arc，半径略外扩
	var sweep_dir: float = _dir_sign
	var center_a: float = lerpf(-0.20 * _arc_rad, 0.20 * _arc_rad, 1.0 - pow(1.0 - t, 2.0)) * sweep_dir
	var half_w: float = _arc_rad * 0.45 * (1.0 - 0.22 * t)
	var r_out: float = lerpf(90.0, 106.0, 1.0 - pow(1.0 - t, 2.0))
	var r_in: float = lerpf(50.0, 60.0, t)

	# 1) 深色卡通描边外圈
	var outline_pts: PackedVector2Array = _crescent_points(half_w, center_a, r_out + 3.5, maxf(8.0, r_in - 3.5))
	draw_colored_polygon(outline_pts, Color(0.13, 0.11, 0.20, fade * 0.88))
	# 2) 角色主色月牙带
	var band_pts: PackedVector2Array = _crescent_points(half_w, center_a, r_out, r_in)
	var c_main: Color = _color_main
	c_main.a *= fade
	draw_colored_polygon(band_pts, c_main)
	# 3) 白亮内芯（贴近外刃的亮锋）
	var core_pts: PackedVector2Array = _crescent_points(half_w * 0.86, center_a, r_out - 3.0, lerpf(r_out - 3.0, r_in, 0.56))
	var c_core: Color = _color_core
	c_core.a *= fade
	draw_colored_polygon(core_pts, c_core)

	_draw_particles(t, fade, center_a)

func _rand01(i: int, salt: int) -> float:
	var n: int = (i + 17) * 73856093 + (salt + _seed_offset) * 19349663
	n = absi(n % 1000003)
	return float(n % 10007) / 10007.0

func _draw_particles(t: float, fade: float, center_a: float) -> void:
	var count: int = 12
	for i: int in range(count):
		var frac: float = float(i) / float(count - 1)
		var a: float = center_a + (frac - 0.5) * _arc_rad * 0.95 + (_rand01(i, 3) - 0.5) * 0.22
		var speed: float = 40.0 + _rand01(i, 7) * 58.0
		var dist: float = lerpf(78.0, 96.0, _rand01(i, 11)) + speed * t * 0.75
		var pos: Vector2 = Vector2.from_angle(a) * dist
		var alpha: float = fade * (0.75 + 0.25 * _rand01(i, 5))
		match _char_id:
			"swordsman":
				# 蓝色十字小星火花 + 亮芯
				var col: Color = Color(0.40, 0.82, 1.0, alpha)
				var arm: float = lerpf(6.5, 2.0, t)
				draw_line(pos + Vector2(-arm, 0), pos + Vector2(arm, 0), col, 2.4)
				draw_line(pos + Vector2(0, -arm), pos + Vector2(0, arm), col, 2.4)
				draw_circle(pos, 1.8, Color(0.95, 1.0, 1.0, alpha))
			"ronin":
				# 金线流光短线 + 墨金点
				var gold: Color = Color(1.0, 0.80, 0.24, alpha)
				var tangent: Vector2 = Vector2.from_angle(a + PI * 0.5)
				var tail: Vector2 = tangent * (12.0 * (1.0 - t * 0.5))
				draw_line(pos - tail * 0.5, pos + tail * 0.5, gold, 2.4)
				draw_circle(pos, 2.2, Color(1.0, 0.93, 0.55, alpha))
			"heavy":
				# 橙色冲击粗射线 + 铅笔木屑/石墨块
				if i % 2 == 0:
					var out_col: Color = Color(1.0, 0.56, 0.16, alpha)
					var dir_v: Vector2 = Vector2.from_angle(a)
					draw_line(pos - dir_v * 4.0, pos + dir_v * 12.0, out_col, 3.6)
				else:
					var chip_col: Color = Color(0.95, 0.76, 0.42, alpha) if i % 4 == 1 else Color(0.26, 0.25, 0.30, alpha)
					var s: float = 4.5 * (1.0 - t * 0.35)
					var tri: PackedVector2Array = PackedVector2Array([
						pos + Vector2(-s, -s * 0.6), pos + Vector2(s, 0), pos + Vector2(-s * 0.4, s)
					])
					draw_colored_polygon(tri, chip_col)
			"puppet":
				# 青绿弧 + 彩色小纸屑
				if i % 3 == 0:
					draw_arc(pos, 5.0, a - 1.0, a + 0.6, 6, Color(0.30, 0.88, 0.78, alpha), 2.2)
				else:
					var palette: Array[Color] = [Color(0.32, 0.88, 0.78), Color(0.94, 0.42, 0.40), Color(1.0, 0.85, 0.36)]
					var pc: Color = palette[i % 3]
					pc.a = alpha
					var sz: float = 3.6
					var rot: float = t * 6.0 + float(i)
					var q: PackedVector2Array = PackedVector2Array()
					for k: int in range(4):
						var ka: float = rot + PI * 0.25 + k * PI * 0.5
						q.append(pos + Vector2.from_angle(ka) * sz)
					draw_colored_polygon(q, pc)
