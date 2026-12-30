extends Node2D
## 敌人状态可视化（纯 _draw，挂在敌人本体下、不随 Boss 旋转）：
## 灼烧火苗 / 胶带缠绕与定身 / 破甲裂纹 / 眩晕星星 / 钉死银钉 / 减速旋纹。
## 只读取 EnemyBase 的状态字段，不修改任何数值与结算。

const C_FLAME_OUT: Color = Color(1.0, 0.45, 0.22, 0.92)
const C_FLAME_IN: Color = Color(1.0, 0.86, 0.42, 0.96)
const C_TAPE: Color = Color(0.98, 0.78, 0.31, 0.96)
const C_TAPE_IN: Color = Color(1.0, 0.95, 0.68, 0.95)
const C_INK: Color = Color(0.13, 0.11, 0.2)
const C_SILVER: Color = Color(0.82, 0.88, 0.94, 1.0)
const C_WHITE: Color = Color(1.0, 0.98, 0.94, 1.0)
const C_CRACK: Color = Color(1.0, 0.42, 0.24, 0.95)
const C_CRACK_CORE: Color = Color(1.0, 0.82, 0.5, 0.95)
const C_STAR: Color = Color(1.0, 0.85, 0.25, 1.0)
const C_SLOW: Color = Color(0.55, 0.85, 1.0, 0.95)
const C_SLOW_IN: Color = Color(0.92, 0.98, 1.0, 0.95)

var _enemy: Node2D = null
var _phase: float = 0.0
var _was_active: bool = false

func _ready() -> void:
	z_as_relative = true
	z_index = 0
	_enemy = get_parent() as Node2D
	set_process(true)

func _num(prop: String) -> float:
	if _enemy == null or not is_instance_valid(_enemy):
		return 0.0
	var v: Variant = _enemy.get(prop)
	if v is float or v is int:
		return float(v)
	return 0.0

func _has_any_status() -> bool:
	if _enemy == null or not is_instance_valid(_enemy):
		return false
	if _num("burn_remaining") > 0.0 or _num("root_remaining") > 0.0 or _num("sticky_remaining") > 0.0:
		return true
	if _num("stun_remaining") > 0.0 or _num("pin_remaining") > 0.0 or _num("_slow_left") > 0.0:
		return true
	return bool(_enemy.get("armor_broken"))

func _process(delta: float) -> void:
	_phase += delta
	var active: bool = _has_any_status()
	if active or _was_active:
		queue_redraw()
	_was_active = active

func _with_a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))

func _draw() -> void:
	if _enemy == null or not is_instance_valid(_enemy):
		return
	if _enemy.has_method("is_dead") and bool(_enemy.call("is_dead")):
		return
	var r: float = maxf(16.0, _num("body_radius"))
	if _num("_slow_left") > 0.0:
		_draw_slow(r)
	if bool(_enemy.get("armor_broken")):
		_draw_cracks(r)
	if _num("burn_remaining") > 0.0:
		_draw_burn(r)
	if _num("root_remaining") > 0.0 or _num("sticky_remaining") > 0.0:
		_draw_tape(r)
	if _num("pin_remaining") > 0.0:
		_draw_pins(r)
	if _num("stun_remaining") > 0.0:
		_draw_stun(r)

func _flame(base: Vector2, size: float, sway: float, out_col: Color, in_col: Color) -> void:
	if size < 3.0:
		return
	var tip: Vector2 = base + Vector2(sway * size * 0.34, -size)
	var ml: Vector2 = base + Vector2(size * 0.44, -size * 0.42)
	var mr: Vector2 = base + Vector2(-size * 0.44, -size * 0.42)
	draw_colored_polygon(PackedVector2Array([base + Vector2(size * 0.18, 0.0), mr, tip, ml]), out_col)
	var itip: Vector2 = base + Vector2(sway * size * 0.18, -size * 0.62)
	var il: Vector2 = base + Vector2(size * 0.24, -size * 0.22)
	var ir: Vector2 = base + Vector2(-size * 0.24, -size * 0.22)
	draw_colored_polygon(PackedVector2Array([base, ir, itip, il]), in_col)

## 灼烧：头顶与身体两侧的分层火苗 + 上升火星。
func _draw_burn(r: float) -> void:
	var flick: float = 0.86 + 0.14 * sin(_phase * 14.0)
	for i: int in range(4):
		var u: float = float(i) / 3.0
		var x: float = lerpf(-0.62, 0.62, u) * r
		var base: Vector2 = Vector2(x, -r * 0.74 + absf(x) * 0.32)
		var size: float = r * (0.82 + 0.24 * sin(_phase * 12.0 + float(i) * 1.9)) * flick
		var sway: float = sin(_phase * 15.0 + float(i) * 1.3)
		_flame(base, size, sway, C_FLAME_OUT, C_FLAME_IN)
	# 身体两侧小火舌
	for k: int in range(2):
		var side: float = -1.0 if k == 0 else 1.0
		var b2: Vector2 = Vector2(side * r * 0.86, r * 0.1)
		var s2: float = r * (0.42 + 0.12 * sin(_phase * 11.0 + float(k) * 2.2))
		_flame(b2, s2, side * 0.8 + sin(_phase * 13.0 + float(k)), C_FLAME_OUT, C_FLAME_IN)
	# 上升火星
	for i: int in range(5):
		var u2: float = fposmod(_phase * 1.15 + float(i) * 0.21, 1.0)
		var px: float = (float(i) * 0.37 - 0.74) * r + sin(_phase * 4.0 + float(i)) * 5.0
		var py: float = -r * 0.7 - u2 * r * 1.85
		var pr: float = lerpf(3.4, 0.9, u2)
		var col: Color = C_FLAME_IN if i % 2 == 0 else C_FLAME_OUT
		draw_circle(Vector2(px, py), pr, _with_a(col, (1.0 - u2) * 0.95))

## 胶带缠绕/定身：敌人身上交叉的两道黄色胶带 + 腰封。
func _draw_tape(r: float) -> void:
	var center: Vector2 = Vector2(0.0, -r * 0.08)
	var wob: float = sin(_phase * 3.2) * 0.04
	_draw_tape_strip(center, r * 1.12, r * 0.2, 0.62 + wob)
	_draw_tape_strip(center, r * 1.12, r * 0.2, -0.7 - wob)
	_draw_tape_strip(Vector2(0.0, r * 0.52), r * 0.95, r * 0.15, 0.06)

func _draw_tape_strip(center: Vector2, half_len: float, half_w: float, ang: float) -> void:
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	var corners: Array[Vector2] = [Vector2(-half_len, -half_w), Vector2(half_len, -half_w), Vector2(half_len, half_w), Vector2(-half_len, half_w)]
	var outer: PackedVector2Array = PackedVector2Array()
	var inner: PackedVector2Array = PackedVector2Array()
	var hi: PackedVector2Array = PackedVector2Array()
	var ol: float = half_len + 3.0
	var ow: float = half_w + 3.0
	for c: Vector2 in corners:
		var sx: float = signf(c.x)
		var sy: float = signf(c.y)
		outer.append(center + Vector2(sx * ol * ca - sy * ow * sa, sx * ol * sa + sy * ow * ca))
		inner.append(center + Vector2(c.x * ca - c.y * sa, c.x * sa + c.y * ca))
		hi.append(center + Vector2((c.x * 0.86) * ca - (c.y * 0.32) * sa, (c.x * 0.86) * sa + (c.y * 0.32) * ca))
	draw_colored_polygon(outer, Color(C_INK.r, C_INK.g, C_INK.b, 0.78))
	draw_colored_polygon(inner, C_TAPE)
	draw_colored_polygon(hi, C_TAPE_IN)

## 钉死：四枚银色大订书钉把敌人钉在地面 + 落点裂痕。
func _draw_pins(r: float) -> void:
	var bounce: float = 1.0 + 0.03 * sin(_phase * 16.0)
	for k: int in range(4):
		var side_x: float = -1.0 if (k == 0 or k == 2) else 1.0
		var top_y: float = -r * 0.5 if k < 2 else r * 0.2
		var x: float = side_x * r * 0.6
		var w: float = r * 0.2
		var y_tip: float = r * 0.98
		var y_top: float = (top_y - r * 0.18) * bounce
		var bracket: PackedVector2Array = PackedVector2Array([
			Vector2(x - w, y_tip), Vector2(x - w, y_top), Vector2(x + w, y_top), Vector2(x + w, y_tip),
		])
		draw_polyline(bracket, Color(C_INK.r, C_INK.g, C_INK.b, 0.92), 9.0, true)
		draw_polyline(bracket, C_SILVER, 5.6, true)
		draw_polyline(bracket, C_WHITE, 1.8, true)
		# 钉尖
		draw_colored_polygon(PackedVector2Array([Vector2(x - w - 3.0, y_tip), Vector2(x - w + 3.0, y_tip), Vector2(x - w, y_tip + 5.0)]), C_SILVER)
		draw_colored_polygon(PackedVector2Array([Vector2(x + w - 3.0, y_tip), Vector2(x + w + 3.0, y_tip), Vector2(x + w, y_tip + 5.0)]), C_SILVER)
	# 钉底地面小冲击
	var pulse: float = 0.5 + 0.5 * sin(_phase * 9.0)
	draw_arc(Vector2(0.0, r * 1.0), r * 1.15, PI * 0.08, PI * 0.92, 18, Color(0.82, 0.88, 0.94, 0.35 + 0.35 * pulse), 3.0, true)
	draw_arc(Vector2(0.0, r * 1.0), r * 0.9, PI * 0.16, PI * 0.84, 14, Color(0.3, 0.76, 0.92, 0.4 + 0.3 * pulse), 2.2, true)

## 破甲：橙红色裂纹 + 右侧碎裂盾牌标记与向下箭头。
func _draw_cracks(r: float) -> void:
	for i: int in range(3):
		var a0: float = float(i) * TAU / 3.0 + 0.5
		var dir: Vector2 = Vector2.from_angle(a0)
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var pts: PackedVector2Array = PackedVector2Array()
		pts.append(dir * r * 0.1)
		for s: int in range(1, 4):
			var u: float = float(s) / 3.0
			var off: float = sin(float(s) * 2.4 + float(i)) * r * 0.16
			pts.append(dir * r * lerpf(0.25, 0.95, u) + side * off)
		draw_polyline(pts, Color(C_INK.r, C_INK.g, C_INK.b, 0.62), 4.0, true)
		draw_polyline(pts, C_CRACK, 2.6, true)
		draw_polyline(PackedVector2Array([pts[0], pts[1]]), C_CRACK_CORE, 1.4, true)
	# 碎裂盾牌小图标（右侧）
	var sc: Vector2 = Vector2(r * 1.05 + 12.0, -r * 0.62)
	var shield: PackedVector2Array = PackedVector2Array([
		sc + Vector2(0, -10), sc + Vector2(9, -6), sc + Vector2(8, 4), sc + Vector2(0, 11),
		sc + Vector2(-8, 4), sc + Vector2(-9, -6),
	])
	draw_colored_polygon(shield, Color(C_INK.r, C_INK.g, C_INK.b, 0.78))
	var inner: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in shield:
		inner.append(sc + (p - sc) * 0.78)
	draw_colored_polygon(inner, C_CRACK)
	# 裂纹裂缝
	draw_line(sc + Vector2(0, -10), sc + Vector2(2, -1), C_INK, 2.4, true)
	draw_line(sc + Vector2(2, -1), sc + Vector2(-3, 3), C_INK, 2.4, true)
	draw_line(sc + Vector2(2, -1), sc + Vector2(6, 4), C_INK, 2.4, true)
	# 向下小箭头（受伤加重）
	var bob: float = sin(_phase * 6.0) * 2.0
	var at: Vector2 = sc + Vector2(0, 20.0 + bob)
	draw_polyline(PackedVector2Array([at + Vector2(-5, -4), at, at + Vector2(5, -4)]), C_CRACK, 3.0, true)

## 眩晕：头顶三颗绕转的金色小星。
func _draw_stun(r: float) -> void:
	var center: Vector2 = Vector2(0.0, -r - 20.0)
	var rx: float = r * 0.82
	var ry: float = r * 0.26
	for i: int in range(3):
		var a: float = _phase * 5.2 + float(i) * TAU / 3.0
		var p: Vector2 = center + Vector2(cos(a) * rx, sin(a) * ry)
		var depth: float = 0.75 + 0.25 * sin(a)
		_draw_star(p, 7.2 * depth, 3.1 * depth, a * 1.6, Color(C_INK.r, C_INK.g, C_INK.b, 0.85))
		_draw_star(p, 5.4 * depth, 2.3 * depth, a * 1.6, C_STAR)
		draw_circle(p, 1.5 * depth, C_WHITE)

func _draw_star(center: Vector2, outer: float, inner: float, rot: float, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(10):
		var a: float = rot + float(i) * PI / 5.0 - PI * 0.5
		var rr: float = outer if i % 2 == 0 else inner
		pts.append(center + Vector2.from_angle(a) * rr)
	draw_colored_polygon(pts, color)

## 减速：脚下的蓝白旋纹 + 冰晶碎点。
func _draw_slow(r: float) -> void:
	var feet: Vector2 = Vector2(0.0, r * 0.86)
	for k: int in range(2):
		var rr: float = r * (0.98 - float(k) * 0.24)
		var start: float = _phase * (4.2 if k == 0 else -5.4) + float(k) * 1.4
		var end: float = start + 2.0
		draw_arc(feet, rr, start, end, 12, Color(C_INK.r, C_INK.g, C_INK.b, 0.35), 4.2, true)
		draw_arc(feet, rr, start, end, 12, C_SLOW if k == 0 else C_SLOW_IN, 2.4, true)
		var tip: Vector2 = feet + Vector2.from_angle(end) * rr
		var tang: Vector2 = Vector2.from_angle(end + PI * 0.5)
		draw_line(tip, tip - tang * 6.0 - (tip - feet).normalized() * 4.0, C_SLOW_IN, 2.6, true)
	for i: int in range(3):
		var a2: float = _phase * 2.6 + float(i) * TAU / 3.0
		var p: Vector2 = feet + Vector2(cos(a2) * r * 0.78, sin(a2) * r * 0.3 - 4.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4.5), p + Vector2(3.2, 0), p + Vector2(0, 4.5), p + Vector2(-3.2, 0)]), C_SLOW_IN)