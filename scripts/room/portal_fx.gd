extends Node2D
## 纸页漩涡传送门（纯 _draw 绘制，挂在 ExitDoor 内，位置固定为右侧出口 (1176, 360)）。
## - 清房并选完升级后由 Room.show_portal(action_text, title_text) 激活；
## - 玩家走进门内（Room 判定距离）时 prompt_visible=true，显示「按 F 进入下一房 / 下一页 / 完成闯关」；
## - 纯视觉节点、不参与碰撞（碰撞/感应仍由父节点 ExitDoor 的矩形体负责）。

const C_INK: Color = Color(0.13, 0.11, 0.2)
const C_CREAM: Color = Color(0.99, 0.96, 0.88)
const C_GOLD: Color = Color(1.0, 0.82, 0.42)
const C_MINT: Color = Color(0.32, 0.88, 0.78)
const C_LAVENDER: Color = Color(0.72, 0.58, 0.98)
const C_CORAL: Color = Color(0.98, 0.52, 0.42)

const RX_OUTER: float = 40.0
const RY_OUTER: float = 62.0
const APPEAR_TIME: float = 0.34

var portal_active: bool = false
var prompt_visible: bool = false
var action_text: String = "进入下一房"
var title_text: String = "下一房传送门"

var _time: float = 0.0
var _appear: float = 0.0
var _prompt_anim: float = 0.0

func _ready() -> void:
	z_as_relative = false
	z_index = 1
	visible = false
	set_process(true)

func set_portal_active(active: bool, p_action_text: String = "", p_title_text: String = "") -> void:
	portal_active = active
	if not p_action_text.is_empty():
		action_text = p_action_text
	if not p_title_text.is_empty():
		title_text = p_title_text
	visible = active
	if active:
		_time = 0.0
		_appear = 0.0
		_prompt_anim = 0.0
		prompt_visible = false
	else:
		prompt_visible = false
		_prompt_anim = 0.0
	queue_redraw()

func set_prompt_visible(v: bool) -> void:
	if prompt_visible == v:
		return
	prompt_visible = v
	queue_redraw()

func is_portal_active() -> bool:
	return portal_active

func is_prompt_visible() -> bool:
	return prompt_visible and portal_active

func get_action_text() -> String:
	return action_text

func get_title_text() -> String:
	return title_text

func get_elapsed() -> float:
	return _time

func get_appear_ratio() -> float:
	return _appear

func _process(delta: float) -> void:
	if not portal_active:
		return
	_time += delta
	_appear = minf(1.0, _appear + delta / APPEAR_TIME)
	var target: float = 1.0 if prompt_visible else 0.0
	_prompt_anim = move_toward(_prompt_anim, target, delta * 6.5)
	queue_redraw()

# ============================== 绘制 ==============================

func _ellipse_pts(rx: float, ry: float, start: float, sweep: float, segs: int = 18) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segs + 1):
		var a: float = start + sweep * float(i) / float(segs)
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _ellipse_arc(rx: float, ry: float, start: float, sweep: float, color: Color, width: float, segs: int = 20) -> void:
	if color.a <= 0.01:
		return
	draw_polyline(_ellipse_pts(rx, ry, start, sweep, segs), color, width, true)

func _ellipse_fill(rx: float, ry: float, color: Color) -> void:
	if color.a <= 0.01:
		return
	var pts: PackedVector2Array = _ellipse_pts(rx, ry, 0.0, TAU, 36)
	if pts.size() > 1:
		pts.remove_at(pts.size() - 1)
	draw_colored_polygon(pts, color)

func _ca(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))

func _spark(center: Vector2, r: float, color: Color, rot: float) -> void:
	if r <= 0.4 or color.a <= 0.01:
		return
	for k: int in range(4):
		var a: float = rot + float(k) * PI * 0.5
		var rr: float = r if k % 2 == 0 else r * 0.42
		draw_line(center, center + Vector2.from_angle(a) * rr, color, maxf(1.4, r * 0.3), true)

func _draw() -> void:
	if not portal_active:
		return
	var ap: float = clampf(_appear, 0.0, 1.0)
	if ap <= 0.001:
		return
	var ease_ap: float = 1.0 - pow(1.0 - ap, 3.0)
	var pop: float = 0.62 + 0.38 * ease_ap + 0.06 * sin(ap * PI)
	var alpha: float = ease_ap
	_draw_ground_glow(alpha)
	_draw_vortex(pop, alpha)
	_draw_orbiting_pages(pop, alpha)
	_draw_title(alpha)
	_draw_prompt()

func _draw_ground_glow(a: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 3.2)
	# 两层柔和地面光晕（薄荷绿 + 暖金）
	_ellipse_fill(RX_OUTER * 1.62, RY_OUTER * 1.38, Color(C_MINT.r, C_MINT.g, C_MINT.b, (0.10 + 0.05 * pulse) * a))
	_ellipse_fill(RX_OUTER * 1.30, RY_OUTER * 1.18, Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, (0.12 + 0.06 * pulse) * a))

func _draw_vortex(pop: float, a: float) -> void:
	var rx: float = RX_OUTER * pop
	var ry: float = RY_OUTER * pop
	# 1) 墨色外描边 + 米白纸边
	_ellipse_fill(rx + 7.0, ry + 7.0, Color(C_INK.r, C_INK.g, C_INK.b, 0.9 * a))
	_ellipse_fill(rx + 3.0, ry + 3.0, Color(C_CREAM.r, C_CREAM.g, C_CREAM.b, 0.98 * a))
	# 2) 门内深色旋涡底
	_ellipse_fill(rx - 1.5, ry - 1.5, Color(0.10, 0.09, 0.17, 0.96 * a))
	_ellipse_fill(rx - 7.0, ry - 7.0, Color(0.16, 0.15, 0.27, 0.95 * a))
	_ellipse_fill(rx - 15.0, ry - 15.0, Color(0.13, 0.22, 0.30, 0.92 * a))
	# 3) 螺旋弧：三层反向旋转的纸页漩涡
	var spins: Array[float] = [_time * 2.6, -_time * 1.9 + 1.3, _time * 3.4 + 2.7]
	var cols: Array[Color] = [C_MINT, C_GOLD, C_LAVENDER]
	for k: int in range(3):
		var lr: float = rx - 11.0 - float(k) * 6.5
		var lry: float = ry - 13.0 - float(k) * 8.0
		if lr <= 6.0 or lry <= 8.0:
			continue
		var start: float = spins[k]
		var sweep: float = PI * (1.05 + 0.25 * float(k))
		_ellipse_arc(lr, lry, start, sweep, Color(C_INK.r, C_INK.g, C_INK.b, 0.55 * a), 6.0, 20)
		_ellipse_arc(lr, lry, start, sweep, _ca(cols[k], 0.95 * a), 3.2, 20)
		_ellipse_arc(lr, lry, start + PI, sweep * 0.72, _ca(C_CREAM, 0.55 * a), 1.8, 16)
	# 4) 门心亮点（呼吸）
	var pulse: float = 0.5 + 0.5 * sin(_time * 5.0)
	_ellipse_fill(rx * (0.26 + 0.05 * pulse), ry * (0.20 + 0.04 * pulse), Color(C_CREAM.r, C_CREAM.g, C_CREAM.b, (0.55 + 0.3 * pulse) * a))
	_ellipse_fill(rx * 0.15, ry * 0.11, Color(1.0, 1.0, 1.0, 0.85 * a))
	_spark(Vector2(0.0, 0.0), 9.0 + 3.0 * pulse, _ca(C_GOLD, 0.9 * a), _time * 1.4)
	# 5) 门框上的 6 颗渐变小圆点（沿外沿分布）
	for i: int in range(6):
		var ang: float = float(i) * TAU / 6.0 + _time * 0.8
		var p: Vector2 = Vector2(cos(ang) * (rx + 3.0), sin(ang) * (ry + 3.0))
		draw_circle(p, 3.0, _ca(C_GOLD if i % 2 == 0 else C_MINT, 0.95 * a))

func _draw_orbiting_pages(pop: float, a: float) -> void:
	# 两张小纸页沿椭圆轨道公转（翻页感），加 4 颗环绕星点
	for k: int in range(2):
		var ang: float = _time * 2.0 + float(k) * PI
		var orbit_rx: float = (RX_OUTER + 20.0) * pop
		var orbit_ry: float = (RY_OUTER + 12.0) * pop
		var pos: Vector2 = Vector2(cos(ang) * orbit_rx, sin(ang) * orbit_ry * 0.72)
		var rot: float = _time * 2.4 + float(k) * 0.9
		var s: float = 8.0 * pop
		var corners: Array[Vector2] = [Vector2(-s * 0.72, -s), Vector2(s * 0.72, -s), Vector2(s * 0.72, s), Vector2(-s * 0.72, s)]
		var pts_out: PackedVector2Array = PackedVector2Array()
		var pts_in: PackedVector2Array = PackedVector2Array()
		for c: Vector2 in corners:
			pts_out.append(pos + c.rotated(rot))
			pts_in.append(pos + (c * 0.68).rotated(rot))
		draw_colored_polygon(pts_out, Color(C_INK.r, C_INK.g, C_INK.b, 0.92 * a))
		draw_colored_polygon(pts_in, _ca(C_CREAM, 0.98 * a))
		# 纸页上的两条小横线
		var line_dir: Vector2 = Vector2.RIGHT.rotated(rot)
		var line_c: Vector2 = pos + Vector2(0.0, 0.0)
		draw_line(line_c - line_dir * s * 0.36, line_c + line_dir * s * 0.36, _ca(C_INK, 0.65 * a), 1.6, true)
		draw_line(line_c - line_dir * s * 0.18 + Vector2(0, 3.2), line_c + line_dir * s * 0.12 + Vector2(0, 3.2), _ca(C_INK, 0.45 * a), 1.4, true)
	for i: int in range(4):
		var ang2: float = -_time * 1.5 + float(i) * TAU / 4.0 + 0.5
		var d: float = (RX_OUTER + 30.0 + 5.0 * sin(_time * 4.0 + float(i))) * pop
		var sp: Vector2 = Vector2(cos(ang2) * d * 0.85, sin(ang2) * (RY_OUTER + 22.0) * pop * 0.62)
		_spark(sp, 5.0 + 1.6 * sin(_time * 6.0 + float(i) * 1.3), _ca(C_GOLD if i % 2 == 0 else C_MINT, 0.9 * a), ang2)

func _draw_title(a: float) -> void:
	if title_text.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var fs: int = 17
	var text_w: float = font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad_x: float = 14.0
	var pill_w: float = text_w + pad_x * 2.0
	var pill_h: float = 28.0
	var base_y: float = -104.0 * (0.7 + 0.3 * a) + 4.0 * sin(_time * 2.6)
	var rect: Rect2 = Rect2(-pill_w * 0.5, base_y - pill_h * 0.5, pill_w, pill_h)
	_draw_pill(rect, Color(C_INK.r, C_INK.g, C_INK.b, 0.82 * a), _ca(C_GOLD, 0.95 * a), 2.0)
	var baseline: Vector2 = Vector2(-text_w * 0.5, base_y + float(fs) * 0.36)
	draw_string(font, baseline, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _ca(C_CREAM, a))

func _draw_prompt() -> void:
	if _prompt_anim <= 0.02:
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var pa: float = clampf(_prompt_anim, 0.0, 1.0)
	var fs: int = 19
	var text: String = "按 F %s" % action_text
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad_x: float = 16.0
	var pill_w: float = text_w + pad_x * 2.0
	var pill_h: float = 36.0
	var base_y: float = 100.0 + (1.0 - pa) * 8.0 + 2.0 * sin(_time * 5.5)
	var rect: Rect2 = Rect2(-pill_w * 0.5, base_y - pill_h * 0.5, pill_w, pill_h)
	_draw_pill(rect, Color(C_INK.r, C_INK.g, C_INK.b, 0.9 * pa), _ca(C_GOLD, 0.98 * pa), 2.4)
	var baseline: Vector2 = Vector2(-text_w * 0.5, base_y + float(fs) * 0.36)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _ca(C_CREAM, pa))
	# 金色小箭头提示（胶囊右端外的小三角，强调可交互）
	var tip_x: float = pill_w * 0.5 + 12.0 + 3.0 * sin(_time * 6.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(tip_x - 6.0, base_y - 7.0), Vector2(tip_x + 4.0, base_y), Vector2(tip_x - 6.0, base_y + 7.0)
	]), _ca(C_GOLD, pa))

## 圆角胶囊底：主矩形 + 两端半圆。
func _draw_pill(rect: Rect2, bg: Color, border: Color, border_w: float, radius: float = -1.0) -> void:
	var r: float = radius if radius > 0.0 else rect.size.y * 0.5
	if bg.a > 0.01:
		draw_rect(Rect2(rect.position + Vector2(r, 0.0), Vector2(rect.size.x - r * 2.0, rect.size.y)), bg, true)
		draw_circle(rect.position + Vector2(r, r), r, bg)
		draw_circle(rect.position + Vector2(rect.size.x - r, r), r, bg)
	if border.a > 0.01 and border_w > 0.0:
		var h: float = rect.size.y - border_w
		var w: float = rect.size.x - border_w * 2.0
		var top: float = rect.position.y + border_w * 0.5
		draw_line(Vector2(rect.position.x + r, top), Vector2(rect.position.x + rect.size.x - r, top), border, border_w, true)
		draw_line(Vector2(rect.position.x + r, top + h), Vector2(rect.position.x + rect.size.x - r, top + h), border, border_w, true)
		draw_arc(Vector2(rect.position.x + r, rect.position.y + rect.size.y * 0.5), r - border_w * 0.5, PI * 0.5, PI * 1.5, 16, border, border_w, true)
		draw_arc(Vector2(rect.position.x + rect.size.x - r, rect.position.y + rect.size.y * 0.5), r - border_w * 0.5, -PI * 0.5, PI * 0.5, 16, border, border_w, true)