class_name StickerFxLayer
extends Node2D
## 贴纸技能程序化特效层（纯 _draw 绘制）。
## 两个实例：
## - Room/StickerFxLayer（组 sticker_fx_layer，位于 Player 与 Enemies 之间）：命中点/敌人/组合爆发等特效，
##   纸背景之上、玩家之上、所有敌人之下；
## - Room/PlayerFootFx（组 player_foot_fx_layer，位于 Player 之前）：以玩家为中心的贴身特效（刀光/挥砍/护盾/震地等），
##   画在玩家角色之下，任何贴身特效都不会盖住玩家角色。
## 由 player.gd / room.gd / main.gd 通过 play(kind, pos, dir, params) 触发瞬时特效。

## 以玩家为中心的贴身特效：player.gd 会把它们优先路由到 PlayerFootFx（角色脚下层）。
const PLAYER_FOOT_KINDS: Array[String] = [
	"slash_fire", "slash_spike", "triple_echo", "ground_slam", "magnet_pulse", "shield_block",
	"tape_shot_flash", "staple_mark_flash", "swift_ring", "tape_retaliate",
	"armor_thick_flash", "armor_heavy_flash", "tape_stick",
]
## 套在玩家身上的护盾/护甲类特效：透明度整体降低 25%（alpha × 0.75），仍在角色之下。
const SHIELD_KINDS: Array[String] = ["shield_block", "armor_thick_flash", "armor_heavy_flash"]
const SHIELD_ALPHA_MUL: float = 0.75
const DEFAULT_GROUP: String = "sticker_fx_layer"

## 挂载到哪个分组：默认上层 sticker_fx_layer；PlayerFootFx 实例在场景里设为 player_foot_fx_layer。
@export var layer_group: String = DEFAULT_GROUP

const C_FIRE: Color = Color(1.0, 0.42, 0.29)
const C_FIRE_CORE: Color = Color(1.0, 0.88, 0.4)
const C_EMBER: Color = Color(0.95, 0.25, 0.18)
const C_SPIKE: Color = Color(0.54, 0.79, 0.15)
const C_SPIKE_CORE: Color = Color(0.88, 1.0, 0.62)
const C_TAPE: Color = Color(0.98, 0.78, 0.31)
const C_TAPE_CORE: Color = Color(1.0, 0.95, 0.68)
const C_BOARD: Color = Color(0.8, 0.6, 0.4)
const C_BOARD_CORE: Color = Color(0.98, 0.86, 0.62)
const C_HEAVY: Color = Color(0.42, 0.47, 0.53)
const C_HEAVY_CORE: Color = Color(0.86, 0.9, 0.94)
const C_DOT: Color = Color(0.64, 0.38, 0.94)
const C_DOT_CORE: Color = Color(0.92, 0.84, 1.0)
const C_STAPLE: Color = Color(0.3, 0.76, 0.92)
const C_STAPLE_CORE: Color = Color(0.88, 0.98, 1.0)
const C_MAGNET: Color = Color(0.92, 0.3, 0.46)
const C_MAGNET_CORE: Color = Color(1.0, 0.82, 0.86)
const C_INK: Color = Color(0.13, 0.11, 0.2)
const C_WHITE: Color = Color(1.0, 0.98, 0.94)
const C_MINT: Color = Color(0.3, 0.88, 0.78)
const C_SILVER: Color = Color(0.76, 0.82, 0.88)

const DEFAULT_LIVES: Dictionary = {
	"slash_fire": 0.30, "slash_spike": 0.26, "triple_echo": 0.34,
	"ground_slam": 0.44, "magnet_pulse": 0.42, "shield_block": 0.46,
	"tape_shot_flash": 0.24,
	"ember_touch": 0.30, "edge_up_glint": 0.26, "swift_ring": 0.26,
	"staple_mark_flash": 0.28, "tape_retaliate": 0.42, "tape_stick": 0.30,
	"armor_thick_flash": 0.36, "armor_heavy_flash": 0.36,
	"glue_magnet_pull": 0.22, "glue_bonus": 0.36,
	"combo_fire_x3": 0.62, "combo_tape_x3": 0.58, "combo_spike_x3": 0.54,
	"combo_staple_x3": 0.58, "combo_magnet_x3": 0.64, "combo_fire_tape": 0.58,
	"combo_spike_tape": 0.56, "combo_heavy": 0.52,
}

var _effects: Array[Dictionary] = []
var _time: float = 0.0
## 当前绘制中的特效透明度倍率：仅护盾类为 SHIELD_ALPHA_MUL，其余为 1.0。
var _cur_alpha_mul: float = 1.0
## 最近播放过的特效种类（供自动测试与实机脚本核对）。
var played_kinds: Array[String] = []

func _ready() -> void:
	z_as_relative = false
	z_index = 0
	add_to_group(layer_group)
	set_process(false)

func is_player_foot_kind(kind: String) -> bool:
	return PLAYER_FOOT_KINDS.has(kind)

func alpha_mul_for(kind: String) -> float:
	return SHIELD_ALPHA_MUL if SHIELD_KINDS.has(kind) else 1.0

## 查询当前在播的某个 kind 的透明度倍率（无则返回 -1）；供自动测试核对护盾类减淡。
func active_alpha_mul(kind: String) -> float:
	for e: Dictionary in _effects:
		if str(e["kind"]) == kind:
			return float(e.get("alpha_mul", 1.0))
	return -1.0

func play(kind: String, pos: Vector2, dir: Vector2 = Vector2.RIGHT, params: Dictionary = {}) -> void:
	var life: float = float(params.get("life", DEFAULT_LIVES.get(kind, 0.35)))
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	# 同一特效在极短时间内的近似位置去重，避免一帧多次叠加爆量。
	for old: Dictionary in _effects:
		if str(old["kind"]) == kind and float(old["t"]) < 0.04 and (old["pos"] as Vector2).distance_squared_to(pos) < 81.0:
			return
	var e: Dictionary = {
		"kind": kind, "pos": pos, "dir": d, "t": 0.0, "life": maxf(0.05, life),
		"params": params, "seed": _effects.size() * 37 + int(Time.get_ticks_msec() % 991),
		"alpha_mul": alpha_mul_for(kind),
	}
	_effects.append(e)
	played_kinds.append(kind)
	if played_kinds.size() > 96:
		played_kinds = played_kinds.slice(played_kinds.size() - 96)
	if _effects.size() > 48:
		_effects.pop_front()
	set_process(true)
	queue_redraw()

func active_count() -> int:
	return _effects.size()

func has_kind(kind: String) -> bool:
	for e: Dictionary in _effects:
		if str(e["kind"]) == kind:
			return true
	return false

func was_played(kind: String) -> bool:
	return played_kinds.has(kind)

func clear_fx() -> void:
	_effects.clear()
	played_kinds.clear()
	queue_redraw()
	set_process(false)

func _process(delta: float) -> void:
	_time += delta
	var i: int = _effects.size() - 1
	while i >= 0:
		var e: Dictionary = _effects[i]
		e["t"] = float(e["t"]) + delta
		if float(e["t"]) >= float(e["life"]):
			_effects.remove_at(i)
		i -= 1
	queue_redraw()
	if _effects.is_empty():
		set_process(false)

# ============================== 绘制工具 ==============================

func _with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a * _cur_alpha_mul, 0.0, 1.0))

func _rand01(e: Dictionary, i: int, salt: int) -> float:
	var n: int = (i + 11) * 92837111 + (salt + 7) * 689287499 + int(e["seed"]) * 283923
	n = absi(n % 1000003)
	return float(n % 10007) / 10007.0

func _ring(center: Vector2, radius: float, width: float, color: Color, segs: int = 36) -> void:
	if radius <= 0.5 or color.a <= 0.01:
		return
	draw_arc(center, radius, 0.0, TAU, segs, color, width, true)

func _crescent(center: Vector2, angle: float, half_w: float, r_out: float, r_in: float, color: Color, segs: int = 18) -> void:
	if color.a <= 0.01 or r_out <= r_in + 1.0:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segs + 1):
		var u: float = float(i) / float(segs)
		var a: float = angle - half_w + 2.0 * half_w * u
		pts.append(center + Vector2.from_angle(a) * r_out)
	for i: int in range(segs, -1, -1):
		var u2: float = float(i) / float(segs)
		var a2: float = angle - half_w + 2.0 * half_w * u2
		var rr: float = lerpf(r_out - 1.0, r_in, sin(PI * u2))
		pts.append(center + Vector2.from_angle(a2) * rr)
	draw_colored_polygon(pts, color)

func _rot_rect(center: Vector2, half: Vector2, ang: float) -> PackedVector2Array:
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	var corners: Array[Vector2] = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	var out: PackedVector2Array = PackedVector2Array()
	for c: Vector2 in corners:
		out.append(center + Vector2(c.x * ca - c.y * sa, c.x * sa + c.y * ca))
	return out

func _tri(a: Vector2, b: Vector2, c: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a, b, c])

func _spark(center: Vector2, r: float, color: Color, rot: float = 0.0) -> void:
	if color.a <= 0.01 or r <= 0.4:
		return
	for k: int in range(4):
		var a: float = rot + float(k) * PI * 0.5
		var long_r: float = r if k % 2 == 0 else r * 0.45
		draw_line(center, center + Vector2.from_angle(a) * long_r, color, maxf(1.5, r * 0.28), true)

func _flame_tongue(base: Vector2, size: float, up: Vector2, color: Color, inner: Color, sway: float) -> void:
	if size < 2.5:
		return
	var side: Vector2 = Vector2(-up.y, up.x)
	var tip: Vector2 = base + up * size + side * sway * size * 0.3
	var mid_l: Vector2 = base + up * size * 0.45 + side * size * 0.42
	var mid_r: Vector2 = base + up * size * 0.45 - side * size * 0.42
	draw_colored_polygon(PackedVector2Array([base, mid_l, tip, mid_r]), color)
	var inner_tip: Vector2 = base + up * size * 0.66 + side * sway * size * 0.16
	var inner_l: Vector2 = base.lerp(mid_l, 0.58)
	var inner_r: Vector2 = base.lerp(mid_r, 0.58)
	draw_colored_polygon(PackedVector2Array([base + up * size * 0.05, inner_l, inner_tip, inner_r]), inner)

func _crack(center: Vector2, angle: float, length: float, color: Color, width: float, jag: float = 0.35) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var dir: Vector2 = Vector2.from_angle(angle)
	var side: Vector2 = Vector2(-dir.y, dir.x)
	pts.append(center)
	for i: int in range(1, 5):
		var u: float = float(i) / 4.0
		var off: float = sin(float(i) * 2.7 + angle * 3.0) * length * jag * (0.35 + 0.4 * u)
		pts.append(center + dir * length * u + side * off)
	draw_polyline(pts, color, width, true)

# ============================== 主绘制分发 ==============================

func _draw() -> void:
	for e: Dictionary in _effects:
		var p: float = clampf(float(e["t"]) / maxf(0.01, float(e["life"])), 0.0, 1.0)
		_cur_alpha_mul = float(e.get("alpha_mul", 1.0))
		match str(e["kind"]):
			"slash_fire": _draw_slash_fire(e, p)
			"slash_spike": _draw_slash_spike(e, p)
			"triple_echo": _draw_triple_echo(e, p)
			"ground_slam": _draw_ground_slam(e, p)
			"magnet_pulse": _draw_magnet_pulse(e, p)
			"shield_block": _draw_shield_block(e, p)
			"tape_shot_flash": _draw_tape_shot_flash(e, p)
			"ember_touch": _draw_ember_touch(e, p)
			"edge_up_glint": _draw_edge_up_glint(e, p)
			"swift_ring": _draw_swift_ring(e, p)
			"staple_mark_flash": _draw_staple_mark_flash(e, p)
			"tape_retaliate": _draw_tape_retaliate(e, p)
			"tape_stick": _draw_tape_stick(e, p)
			"armor_thick_flash": _draw_armor_flash(e, p, C_BOARD, C_BOARD_CORE, false)
			"armor_heavy_flash": _draw_armor_flash(e, p, C_HEAVY, C_HEAVY_CORE, true)
			"glue_magnet_pull": _draw_glue_magnet_pull(e, p)
			"glue_bonus": _draw_glue_bonus(e, p)
			"combo_fire_x3": _draw_combo_fire_x3(e, p)
			"combo_tape_x3": _draw_combo_tape_x3(e, p)
			"combo_spike_x3": _draw_combo_spike_x3(e, p)
			"combo_staple_x3": _draw_combo_staple_x3(e, p)
			"combo_magnet_x3": _draw_combo_magnet_x3(e, p)
			"combo_fire_tape": _draw_combo_fire_tape(e, p)
			"combo_spike_tape": _draw_combo_spike_tape(e, p)
			"combo_heavy": _draw_combo_heavy(e, p)

# ============================== 阶段①：主动技能特效 ==============================

## 火焰拍击：橙红火焰月牙 + 沿弧跳动的火舌 + 上升火星（在角色刀光之上叠加，但仍在敌人之下）。
func _draw_slash_fire(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var ang: float = (e["dir"] as Vector2).angle()
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var sweep: float = lerpf(0.0, 0.16, 1.0 - pow(1.0 - p, 2.0))
	var c_ang: float = ang + sweep
	var r_out: float = lerpf(92.0, 108.0, 1.0 - pow(1.0 - p, 2.0))
	var r_in: float = lerpf(46.0, 62.0, p)
	var half: float = deg_to_rad(62.0) * (1.0 - 0.2 * p)
	# 外层暗描边 → 橙红火带 → 亮黄内芯
	_crescent(center, c_ang, half + 0.05, r_out + 4.0, maxf(8.0, r_in - 4.0), _with_alpha(C_INK, fade * 0.85))
	_crescent(center, c_ang, half, r_out, r_in, _with_alpha(C_FIRE, fade * 0.92))
	_crescent(center, c_ang, half * 0.88, r_out - 3.0, lerpf(r_out - 3.0, r_in, 0.5), _with_alpha(C_FIRE_CORE, fade * 0.96))
	# 沿弧的 5 条火舌
	for i: int in range(5):
		var u: float = float(i) / 4.0
		var a: float = c_ang + (u - 0.5) * half * 1.65
		var base: Vector2 = center + Vector2.from_angle(a) * lerpf(r_in + 10.0, r_out - 6.0, 0.5)
		var out_dir: Vector2 = Vector2.from_angle(a)
		var size: float = (18.0 + 10.0 * _rand01(e, i, 2)) * sin(PI * clampf(p * 1.15 + 0.08, 0.0, 1.0))
		var sway: float = sin(_time * 18.0 + float(i) * 1.7)
		_flame_tongue(base, size, out_dir, _with_alpha(C_FIRE, fade * 0.9), _with_alpha(C_FIRE_CORE, fade), sway)
	# 飞散火星
	for i: int in range(9):
		var a2: float = c_ang + (_rand01(e, i, 5) - 0.5) * 1.9
		var dist: float = lerpf(r_out - 4.0, r_out + 46.0, p * (0.5 + 0.6 * _rand01(e, i, 9)))
		var pos: Vector2 = center + Vector2.from_angle(a2) * dist + Vector2(0.0, -24.0 * p)
		var col: Color = C_FIRE_CORE if i % 3 == 0 else C_FIRE
		var rr: float = lerpf(3.4, 1.2, p)
		draw_circle(pos, rr, _with_alpha(col, fade))

## 尖刺突刺：前方多枚尖刺楔形齐刺 + 绿白速度线。
func _draw_slash_spike(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var ang: float = (e["dir"] as Vector2).angle()
	var fade: float = clampf((1.0 - p) / 0.4, 0.0, 1.0)
	var grow: float = 1.0 - pow(1.0 - p, 3.0)
	var reach: float = lerpf(40.0, 122.0, grow)
	# 5 根尖刺：中间最长，向两侧递减
	for i: int in range(5):
		var off: float = float(i - 2) * 0.23
		var a: float = ang + off
		var dir: Vector2 = Vector2.from_angle(a)
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var length: float = reach * (1.0 - absf(off) * 0.85)
		var base_r: float = 30.0
		var half_w: float = 9.0 - absf(off) * 12.0
		var base: Vector2 = center + dir * base_r
		var tip: Vector2 = center + dir * (base_r + length)
		draw_colored_polygon(PackedVector2Array([base + side * (half_w + 2.5), tip + dir * 4.0, base - side * (half_w + 2.5)]), _with_alpha(C_INK, fade * 0.85))
		draw_colored_polygon(PackedVector2Array([base + side * half_w, tip, base - side * half_w]), _with_alpha(C_SPIKE, fade))
		draw_colored_polygon(PackedVector2Array([base + side * (half_w * 0.36), tip - dir * 5.0, base - side * (half_w * 0.36)]), _with_alpha(C_SPIKE_CORE, fade))
	# 速度线
	for i: int in range(6):
		var a2: float = ang + (_rand01(e, i, 3) - 0.5) * 0.9
		var r0: float = lerpf(52.0, 86.0, _rand01(e, i, 7)) + reach * 0.2
		var r1: float = r0 + 26.0 + 22.0 * _rand01(e, i, 11)
		draw_line(center + Vector2.from_angle(a2) * r0, center + Vector2.from_angle(a2) * r1, _with_alpha(C_SPIKE_CORE, fade * 0.8), 2.4, true)
	var tip_center: Vector2 = center + Vector2.from_angle(ang) * (reach + 20.0)
	_spark(tip_center, 14.0 * fade, _with_alpha(C_SPIKE_CORE, fade), ang + 0.4)

## 三连拍余震：紫色扩散环 + 三瓣旋转残影 + 中心闪光。
func _draw_triple_echo(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var radius: float = lerpf(22.0, 98.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 7.0, _with_alpha(C_INK, fade * 0.7))
	_ring(center, radius, 4.0, _with_alpha(C_DOT, fade))
	_ring(center, radius * 0.72, 2.5, _with_alpha(C_DOT_CORE, fade * 0.85))
	for k: int in range(3):
		var a0: float = _time * 2.4 + float(k) * TAU / 3.0
		_crescent(center, a0, 0.42, radius + 11.0, radius + 2.0, _with_alpha(C_DOT_CORE, fade * 0.9), 10)
	_crescent(center, -PI * 0.5, 0.9, 34.0, 12.0, _with_alpha(C_DOT, fade * 0.75), 12)
	_spark(center, lerpf(30.0, 8.0, p), _with_alpha(C_DOT_CORE, fade), 0.3)
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + 0.4
		var d: float = radius * (0.75 + 0.2 * _rand01(e, i, 4))
		draw_circle(center + Vector2.from_angle(a) * d, 4.0 * fade + 1.0, _with_alpha(C_DOT, fade))

## 震地重击：地面冲击环 + 放射裂纹 + 尘土与碎石（params.radius 可调，默认 110）。
func _draw_ground_slam(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, 10.0)
	var params: Dictionary = e["params"] as Dictionary
	var max_r: float = float(params.get("radius", 110.0))
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(max_r * 0.22, max_r, 1.0 - pow(1.0 - p, 2.6))
	# 主角着色：橙棕厚环 + 白亮内环
	_ring(center, radius, 12.0 * fade + 3.0, _with_alpha(C_INK, fade * 0.75))
	_ring(center, radius, 7.5, _with_alpha(Color(0.96, 0.62, 0.28), fade))
	_ring(center, radius * 0.7, 3.0, _with_alpha(C_BOARD_CORE, fade * 0.9))
	# 放射裂纹
	for i: int in range(8):
		var a: float = float(i) * TAU / 8.0 + 0.22 * _rand01(e, i, 2)
		_crack(center, a, radius * 0.92, _with_alpha(C_INK, fade * 0.62), 4.5)
		_crack(center, a, radius * 0.86, _with_alpha(Color(0.96, 0.7, 0.36), fade * 0.95), 2.2)
	# 尘土圈
	for i: int in range(10):
		var a2: float = float(i) * TAU / 10.0 + 0.3
		var d: float = radius * (0.85 + 0.12 * _rand01(e, i, 6))
		var puff: Vector2 = center + Vector2.from_angle(a2) * d + Vector2(0.0, -16.0 * p)
		draw_circle(puff, lerpf(11.0, 4.0, p), _with_alpha(Color(0.78, 0.68, 0.54), fade * 0.55))
	# 飞溅碎石
	for i: int in range(7):
		var a3: float = TAU * _rand01(e, i, 13)
		var d0: float = max_r * 0.35
		var travel: float = max_r * 0.5 * p
		var chip_pos: Vector2 = center + Vector2.from_angle(a3) * (d0 + travel) + Vector2(0.0, -58.0 * p * (1.0 - p) * 2.0)
		var s: float = lerpf(7.0, 3.0, p)
		draw_colored_polygon(_rot_rect(chip_pos, Vector2(s, s * 0.7), a3 + p * 5.0), _with_alpha(Color(0.58, 0.52, 0.46), fade))

## 磁力脉冲：向内收缩的红色磁力环 + 指向玩家的箭头（params.radius 默认 190）。
func _draw_magnet_pulse(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var params: Dictionary = e["params"] as Dictionary
	var max_r: float = float(params.get("radius", 190.0))
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	# 两圈向内收的磁力线
	for k: int in range(2):
		var local_p: float = clampf(p * 1.15 - float(k) * 0.18, 0.0, 1.0)
		var radius: float = lerpf(max_r, 26.0, local_p)
		var la: float = fade * (0.95 - float(k) * 0.3)
		_ring(center, radius, 6.0, _with_alpha(C_MAGNET, la * 0.9), 40)
		_ring(center, radius + 4.0, 2.0, _with_alpha(C_MAGNET_CORE, la), 40)
		# 环上 8 个指向圆心的箭头
		for i: int in range(8):
			var a: float = float(i) * TAU / 8.0 + float(k) * 0.35 + p * 1.6
			var d: Vector2 = Vector2.from_angle(a + PI)
			var side: Vector2 = Vector2(-d.y, d.x)
			var tip: Vector2 = center + Vector2.from_angle(a) * (radius - 5.0)
			var base: Vector2 = center + Vector2.from_angle(a) * (radius + 11.0)
			draw_colored_polygon(PackedVector2Array([base + side * 8.0, tip, base - side * 8.0]), _with_alpha(C_MAGNET, la))
	# 中心磁极小圈
	var core_r: float = lerpf(16.0, 40.0, p) * fade
	_ring(center, core_r, 4.0, _with_alpha(C_MAGNET_CORE, fade))
	draw_circle(center, 6.0 * fade, _with_alpha(C_MAGNET, fade))
	# 被吸引的碎光点向内飞
	for i: int in range(10):
		var a2: float = TAU * _rand01(e, i, 5)
		var r0: float = lerpf(max_r * 0.95, 30.0, p)
		draw_circle(center + Vector2.from_angle(a2 + p * 2.0) * r0, 3.2 * fade, _with_alpha(C_MAGNET_CORE, fade))

## 纸板护盾：金棕色圆盾闪现 + 6 块纸板碎片飞散。
func _draw_shield_block(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var fade: float = clampf((1.0 - p) / 0.4, 0.0, 1.0)
	var radius: float = lerpf(34.0, 64.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 9.0, _with_alpha(C_INK, fade * 0.78))
	_ring(center, radius, 5.5, _with_alpha(C_BOARD, fade))
	_ring(center, radius * 0.82, 2.4, _with_alpha(C_BOARD_CORE, fade * 0.95))
	# 六边形护盾棱
	var hex_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(7):
		hex_pts.append(center + Vector2.from_angle(float(i % 6) * TAU / 6.0 + 0.26) * radius * 0.86)
	draw_polyline(hex_pts, _with_alpha(C_BOARD_CORE, fade * 0.85), 2.4, true)
	# 碎片
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + 0.5
		var d: float = radius + lerpf(6.0, 38.0, p)
		var pos: Vector2 = center + Vector2.from_angle(a) * d
		draw_colored_polygon(_rot_rect(pos, Vector2(8.0, 5.0), a + p * 2.2), _with_alpha(C_BOARD, fade))
		draw_colored_polygon(_rot_rect(pos, Vector2(8.0, 5.0), a + p * 2.2), _with_alpha(C_INK, fade * 0.55))
	_spark(center, lerpf(42.0, 12.0, p), _with_alpha(C_BOARD_CORE, fade), 0.2)

## 胶带射击：拍击瞬间从角色身前甩出的一小段黄色胶带闪光。
func _draw_tape_shot_flash(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var ang: float = (e["dir"] as Vector2).angle()
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var reach: float = lerpf(18.0, 62.0, 1.0 - pow(1.0 - p, 2.0))
	var out: Vector2 = Vector2.from_angle(ang)
	var pos: Vector2 = center + out * reach
	_ring(pos, lerpf(8.0, 22.0, p), 3.4, _with_alpha(C_TAPE, fade))
	draw_colored_polygon(_rot_rect(pos + Vector2.from_angle(ang + PI * 0.5) * 6.0, Vector2(18.0, 4.5), ang + 0.5), _with_alpha(C_INK, fade * 0.75))
	draw_colored_polygon(_rot_rect(pos + Vector2.from_angle(ang + PI * 0.5) * 6.0, Vector2(15.5, 2.6), ang + 0.5), _with_alpha(C_TAPE, fade))
	draw_colored_polygon(_rot_rect(pos - Vector2.from_angle(ang + PI * 0.5) * 7.0, Vector2(14.0, 4.5), ang - 0.42), _with_alpha(C_INK, fade * 0.75))
	draw_colored_polygon(_rot_rect(pos - Vector2.from_angle(ang + PI * 0.5) * 7.0, Vector2(11.5, 2.6), ang - 0.42), _with_alpha(C_TAPE_CORE, fade))
	_spark(pos, lerpf(18.0, 5.0, p), _with_alpha(C_TAPE_CORE, fade), ang)

# ============================== 阶段②：底层被动特效 ==============================

## 余烬之触：拍击命中时的小型余烬环 + 上升火星（轻量，区别于火焰拍击的大火弧）。
func _draw_ember_touch(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var radius: float = lerpf(16.0, 48.0, 1.0 - pow(1.0 - p, 2.0))
	_ring(center, radius, 4.6, _with_alpha(C_EMBER, fade))
	_ring(center, radius * 0.64, 2.4, _with_alpha(C_FIRE_CORE, fade * 0.9))
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + 0.5
		var base: Vector2 = center + Vector2.from_angle(a) * 12.0 + Vector2(0.0, 10.0)
		var size: float = (18.0 + 8.0 * _rand01(e, i, 2)) * (1.0 - p * 0.4)
		_flame_tongue(base + Vector2(0.0, -26.0 * p), size, Vector2.UP, _with_alpha(C_EMBER, fade * 0.92), _with_alpha(C_FIRE_CORE, fade), sin(_time * 16.0 + float(i)))
	for i: int in range(6):
		var sp: Vector2 = center + Vector2((_rand01(e, i, 3) - 0.5) * 54.0, -10.0 - 46.0 * p * _rand01(e, i, 5))
		draw_circle(sp, 2.8 * fade, _with_alpha(C_FIRE_CORE, fade))

## 开刃磨锋：命中处绿白十字闪 + 细弧。
func _draw_edge_up_glint(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.4, 0.0, 1.0)
	var ang: float = (e["dir"] as Vector2).angle()
	var r: float = lerpf(48.0, 20.0, 1.0 - pow(1.0 - p, 2.0))
	_crescent(center, ang, 0.72, r + 24.0 * fade, r, _with_alpha(C_SPIKE_CORE, fade * 0.95), 12)
	_spark(center, lerpf(44.0, 16.0, p), _with_alpha(C_SPIKE_CORE, fade), ang + 0.78)
	_spark(center, lerpf(30.0, 10.0, p), _with_alpha(C_SPIKE, fade), ang)
	draw_circle(center, 4.5 * fade, _with_alpha(C_WHITE, fade))

## 快手连拍：角色周围两道青紫色疾速弧环 + 速度刻度。
func _draw_swift_ring(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	for k: int in range(2):
		var r: float = lerpf(46.0, 34.0, p) - float(k) * 9.0
		var start: float = _time * 9.0 + float(k) * PI
		draw_arc(center, r, start, start + 2.1, 16, _with_alpha(C_DOT, fade * 0.95), 4.0, true)
		draw_arc(center, r + 2.0, start + PI, start + PI + 1.3, 10, _with_alpha(C_DOT_CORE, fade * 0.9), 2.2, true)
	for i: int in range(4):
		var a: float = float(i) * TAU / 4.0 + _time * 5.0
		var pos: Vector2 = center + Vector2.from_angle(a) * 52.0
		var tangent: Vector2 = Vector2.from_angle(a + PI * 0.5)
		draw_line(pos - tangent * 9.0, pos + tangent * 9.0, _with_alpha(C_DOT_CORE, fade), 2.4, true)

## 钉痕：投掷/撕出/钉弹出手时的青色钉形闪光 + 小订书钉轮廓。
func _draw_staple_mark_flash(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var ang: float = (e["dir"] as Vector2).angle()
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var r: float = lerpf(20.0, 48.0, 1.0 - pow(1.0 - p, 2.0))
	_ring(center, r, 4.0, _with_alpha(C_STAPLE, fade))
	_ring(center, r + 4.0, 1.8, _with_alpha(C_STAPLE_CORE, fade))
	# 前方两道”钉痕“斜线
	for k: int in range(2):
		var off: float = float(k - 0) * 10.0 - 5.0
		var a: Vector2 = center + Vector2.from_angle(ang + 0.5) * (16.0 + off) + Vector2.from_angle(ang) * (18.0 + 26.0 * p)
		var b: Vector2 = center + Vector2.from_angle(ang - 0.5) * (16.0 + off) + Vector2.from_angle(ang) * (18.0 + 26.0 * p)
		draw_line(a, b, _with_alpha(C_STAPLE_CORE, fade), 3.2, true)
	_spark(center + Vector2.from_angle(ang) * 20.0, lerpf(24.0, 8.0, p), _with_alpha(C_STAPLE_CORE, fade), ang)

## 反粘背胶：以玩家为圆心的黄色胶带环 + 甩向敌人的胶片（params.radius 默认 75）。
func _draw_tape_retaliate(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var params: Dictionary = e["params"] as Dictionary
	var max_r: float = float(params.get("radius", 75.0))
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(max_r * 0.3, max_r, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 10.0, _with_alpha(C_INK, fade * 0.72))
	_ring(center, radius, 6.5, _with_alpha(C_TAPE, fade))
	_ring(center, radius * 0.8, 2.0, _with_alpha(C_TAPE_CORE, fade * 0.9))
	# 环上缠绕的胶带小段
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + p * 2.2
		var pos: Vector2 = center + Vector2.from_angle(a) * radius
		draw_colored_polygon(_rot_rect(pos, Vector2(11.0, 4.0), a + PI * 0.5), _with_alpha(C_TAPE_CORE, fade))
		draw_colored_polygon(_rot_rect(pos, Vector2(11.0, 4.0), a + PI * 0.5), _with_alpha(C_INK, fade * 0.0))
	# 向外甩出的胶片
	for i: int in range(4):
		var a2: float = TAU * _rand01(e, i, 4)
		var d: float = radius + lerpf(0.0, 34.0, p)
		var pos2: Vector2 = center + Vector2.from_angle(a2) * d
		var pts: PackedVector2Array = _rot_rect(pos2, Vector2(15.0, 4.5), a2 + 0.7)
		draw_colored_polygon(pts, _with_alpha(C_INK, fade * 0.6))
		var pts_in: PackedVector2Array = _rot_rect(pos2, Vector2(12.5, 2.4), a2 + 0.7)
		draw_colored_polygon(pts_in, _with_alpha(C_TAPE, fade))

## 拍击减速：敌人身上一闪而过的黄色胶带交叉贴。
func _draw_tape_stick(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.4, 0.0, 1.0)
	var r: float = float((e["params"] as Dictionary).get("radius", 26.0))
	for k: int in range(2):
		var ang: float = (0.6 if k == 0 else -0.75) + p * 0.2
		var pts: PackedVector2Array = _rot_rect(center, Vector2(r * 1.15, 6.5), ang)
		draw_colored_polygon(pts, _with_alpha(C_INK, fade * 0.72))
		var inner: PackedVector2Array = _rot_rect(center, Vector2(r * 1.12, 4.0), ang)
		draw_colored_polygon(inner, _with_alpha(C_TAPE, fade))
		draw_colored_polygon(_rot_rect(center + Vector2.from_angle(ang + 0.2) * r * 0.35, Vector2(r * 0.32, 2.0), ang), _with_alpha(C_TAPE_CORE, fade * 0.9))
	draw_colored_polygon(_rot_rect(center, Vector2(7.0, 12.0), 0.1), _with_alpha(C_TAPE_CORE, lerpf(0.9, 0.0, p)))

## 厚甲缓冲 / 重装护体：受伤减免时角色身上的护甲闪环。
func _draw_armor_flash(e: Dictionary, p: float, main_col: Color, core_col: Color, heavy: bool) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(30.0, 56.0 if heavy else 50.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 10.0 if heavy else 8.0, _with_alpha(C_INK, fade * 0.75))
	_ring(center, radius, 6.5 if heavy else 5.0, _with_alpha(main_col, fade))
	_ring(center, radius * 0.78, 2.2, _with_alpha(core_col, fade))
	var count: int = 6 if heavy else 4
	for i: int in range(count):
		var a: float = float(i) * TAU / float(count) + p * (0.5 if heavy else 1.2)
		var pos: Vector2 = center + Vector2.from_angle(a) * radius
		if heavy:
			# 重装：小砝码方块
			draw_colored_polygon(_rot_rect(pos, Vector2(8.0, 8.0), a), _with_alpha(main_col, fade))
			draw_colored_polygon(_rot_rect(pos, Vector2(8.0, 8.0), a), _with_alpha(C_INK, fade * 0.7))
			draw_colored_polygon(_rot_rect(pos, Vector2(4.5, 4.5), a), _with_alpha(core_col, fade))
		else:
			# 厚甲：纸板小片
			draw_colored_polygon(_rot_rect(pos, Vector2(10.0, 6.0), a), _with_alpha(C_INK, fade * 0.7))
			draw_colored_polygon(_rot_rect(pos, Vector2(8.0, 4.2), a), _with_alpha(main_col, fade))
	if heavy:
		_spark(center, lerpf(34.0, 10.0, p), _with_alpha(core_col, fade), 0.4)

## 胶水磁铁：从胶水拾取物拉向玩家的粉色牵引线。
func _draw_glue_magnet_pull(e: Dictionary, p: float) -> void:
	var pos: Vector2 = e["pos"] as Vector2
	var params: Dictionary = e["params"] as Dictionary
	var target: Vector2 = params.get("target", pos + (e["dir"] as Vector2) * 60.0) as Vector2
	var fade: float = clampf((1.0 - p) / 0.4, 0.0, 1.0)
	var dir_v: Vector2 = (target - pos)
	if dir_v.length() < 4.0:
		return
	var d: Vector2 = dir_v.normalized()
	var side: Vector2 = Vector2(-d.y, d.x)
	# 两道虚线牵引 + 移动的粉色光点
	for lane: int in range(2):
		var s: float = (1.0 if lane == 0 else -1.0) * 6.0
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(7):
			var u: float = float(i) / 6.0
			var wave: float = sin(u * PI * 2.0 + _time * 12.0 + float(lane)) * 4.0
			pts.append(pos.lerp(target, u) + side * (s + wave))
		draw_polyline(pts, _with_alpha(C_MAGNET, fade * 0.55), 1.8, true)
	var travel: float = lerpf(0.25, 0.85, p)
	draw_circle(pos.lerp(target, travel), 4.2 * fade + 1.0, _with_alpha(C_MAGNET_CORE, fade))
	draw_circle(pos.lerp(target, travel), 2.2 * fade + 0.5, _with_alpha(C_MAGNET, fade))
	_ring(pos, lerpf(6.0, 16.0, p), 2.4, _with_alpha(C_MAGNET, fade))

## 胶水磁铁双倍拾取：玩家身上粉色环 + 小光点。
func _draw_glue_bonus(e: Dictionary, p: float) -> void:
	var center: Vector2 = (e["pos"] as Vector2) + Vector2(0.0, -8.0)
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(18.0, 46.0, 1.0 - pow(1.0 - p, 2.0))
	_ring(center, radius, 4.0, _with_alpha(C_MAGNET, fade))
	_ring(center, radius * 0.6, 2.4, _with_alpha(C_MAGNET_CORE, fade))
	for i: int in range(4):
		var a: float = float(i) * TAU / 4.0 + 0.4
		var q: Vector2 = center + Vector2.from_angle(a) * (radius + 4.0 + 8.0 * p)
		draw_circle(q, 4.0 * fade, _with_alpha(C_MAGNET_CORE, fade))
	_spark(center, lerpf(22.0, 8.0, p), _with_alpha(C_MAGNET_CORE, fade), 0.5)

# ============================== 阶段④：组合爆发特效 ==============================

## 火×3：连环爆炸——大冲击环 + 12 条火舌 + 浓烟 + 飞散火星（半径 110）。
func _draw_combo_fire_x3(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(22.0, 110.0, 1.0 - pow(1.0 - p, 2.4))
	# 冲击双层环
	_ring(center, radius, 13.0 * fade + 3.0, _with_alpha(C_INK, fade * 0.8))
	_ring(center, radius, 8.0, _with_alpha(C_FIRE, fade))
	_ring(center, radius * 0.76, 4.0, _with_alpha(C_FIRE_CORE, fade))
	# 中心火球
	draw_circle(center, lerpf(46.0, 14.0, p), _with_alpha(C_FIRE, fade * 0.92))
	draw_circle(center, lerpf(28.0, 8.0, p), _with_alpha(C_FIRE_CORE, fade))
	# 12 条外喷火舌
	for i: int in range(12):
		var a: float = float(i) * TAU / 12.0 + 0.2 * _rand01(e, i, 3)
		var base: Vector2 = center + Vector2.from_angle(a) * (radius * 0.55)
		var out_dir: Vector2 = Vector2.from_angle(a)
		var size: float = (36.0 + 18.0 * _rand01(e, i, 5)) * (1.0 - p * 0.55)
		_flame_tongue(base, size, out_dir, _with_alpha(C_FIRE, fade * 0.95), _with_alpha(C_FIRE_CORE, fade), sin(_time * 20.0 + float(i)))
	# 烟雾团（向上飘散）
	for i: int in range(7):
		var a2: float = TAU * _rand01(e, i, 9)
		var sp: Vector2 = center + Vector2.from_angle(a2) * radius * 0.72 * (0.6 + 0.5 * p) + Vector2(0.0, -30.0 * p)
		draw_circle(sp, lerpf(14.0, 6.0, p), _with_alpha(Color(0.36, 0.26, 0.26), fade * 0.38))
	# 火星
	for i: int in range(14):
		var a3: float = TAU * _rand01(e, i, 15)
		var d: float = lerpf(36.0, 128.0, p * (0.55 + 0.6 * _rand01(e, i, 17)))
		var sp2: Vector2 = center + Vector2.from_angle(a3) * d + Vector2(0.0, -22.0 * p)
		draw_circle(sp2, lerpf(4.0, 1.4, p), _with_alpha(C_FIRE_CORE if i % 2 == 0 else C_EMBER, fade))

## 胶×3：定身传染——黄色大环（半径 140）+ 螺旋胶带 + 飞向四周的胶带片。
func _draw_combo_tape_x3(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var radius: float = lerpf(26.0, 140.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 12.0 * fade + 3.0, _with_alpha(C_INK, fade * 0.78))
	_ring(center, radius, 7.0, _with_alpha(C_TAPE, fade))
	_ring(center, radius * 0.82, 3.0, _with_alpha(C_TAPE_CORE, fade * 0.92))
	# 三条螺旋胶带
	for k: int in range(3):
		var a0: float = float(k) * TAU / 3.0 + p * 4.2
		for i: int in range(24):
			var u: float = float(i) / 23.0
			var a: float = a0 + u * 2.3
			var rr: float = lerpf(16.0, radius * 0.94, u)
			var pos: Vector2 = center + Vector2.from_angle(a) * rr
			draw_colored_polygon(_rot_rect(pos, Vector2(13.0, 5.0), a + PI * 0.5 + 0.3), _with_alpha(C_INK, fade * (0.25 + 0.65 * u)))
			draw_colored_polygon(_rot_rect(pos, Vector2(11.0, 3.2), a + PI * 0.5 + 0.3), _with_alpha(C_TAPE, fade * (0.35 + 0.65 * u)))
	# 传染胶片向外飞
	for i: int in range(8):
		var a2: float = float(i) * TAU / 8.0 + 0.2
		var d: float = radius + lerpf(8.0, 42.0, p)
		var pos2: Vector2 = center + Vector2.from_angle(a2) * d
		draw_colored_polygon(_rot_rect(pos2, Vector2(16.0, 5.0), a2 + 0.6 + p * 1.5), _with_alpha(C_INK, fade * 0.65))
		draw_colored_polygon(_rot_rect(pos2, Vector2(13.0, 2.8), a2 + 0.6 + p * 1.5), _with_alpha(C_TAPE, fade))
	# 被粘住的“胶点”
	for i: int in range(6):
		var a3: float = TAU * _rand01(e, i, 6)
		var sp: Vector2 = center + Vector2.from_angle(a3) * radius * 0.6 * (0.5 + 0.5 * p)
		draw_circle(sp, 4.5 * fade + 1.0, _with_alpha(C_TAPE_CORE, fade))

## 刺×3：破甲——碎裂护盾环 + 向外迸射的绿色尖刺 + 破甲裂纹与向下箭头。
func _draw_combo_spike_x3(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var radius: float = lerpf(20.0, 92.0, 1.0 - pow(1.0 - p, 2.4))
	# 碎裂的护盾环（分 6 段，段间留缺口表示破甲）
	for k: int in range(6):
		var a0: float = float(k) * TAU / 6.0 + 0.16 + p * 0.5
		draw_arc(center, radius, a0, a0 + 0.66, 12, _with_alpha(C_INK, fade * 0.78), 9.0, true)
		draw_arc(center, radius, a0, a0 + 0.66, 12, _with_alpha(C_SPIKE_CORE, fade * 0.9), 4.0, true)
		draw_arc(center, radius * 0.7, a0 + 0.2, a0 + 0.5, 8, _with_alpha(C_SPIKE, fade), 3.0, true)
	# 8 根破甲尖刺放射
	for i: int in range(8):
		var a: float = float(i) * TAU / 8.0 + 0.3
		var dir: Vector2 = Vector2.from_angle(a)
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var r0: float = radius * 0.45
		var len_s: float = lerpf(20.0, 64.0, 1.0 - absf(p - 0.35) * 1.5)
		var b: Vector2 = center + dir * r0
		var tip: Vector2 = center + dir * (r0 + maxf(10.0, len_s))
		draw_colored_polygon(PackedVector2Array([b + side * 10.0, tip + dir * 4.0, b - side * 10.0]), _with_alpha(C_INK, fade * 0.85))
		draw_colored_polygon(PackedVector2Array([b + side * 7.5, tip, b - side * 7.5]), _with_alpha(C_SPIKE, fade))
		draw_colored_polygon(PackedVector2Array([b + side * 2.6, tip - dir * 5.0, b - side * 2.6]), _with_alpha(C_SPIKE_CORE, fade))
	# 破甲裂纹
	for i: int in range(3):
		var a2: float = float(i) * TAU / 3.0 + 0.5
		_crack(center, a2, radius * 0.9, _with_alpha(C_INK, fade * 0.6), 4.0)
		_crack(center, a2, radius * 0.85, _with_alpha(C_SPIKE_CORE, fade * 0.95), 2.0)
	# 向下箭头（受伤 +50%）
	for i: int in range(2):
		var off: float = float(i) * 22.0 - 11.0
		var tip2: Vector2 = center + Vector2(off, 26.0 + 26.0 * p)
		draw_polyline(PackedVector2Array([tip2 + Vector2(-10, -14), tip2, tip2 + Vector2(10, -14)]), _with_alpha(C_SPIKE_CORE, fade), 4.0, true)

## 钉×3：钉死——四枚大银钉从上方砸下钉住目标（半径约 40 的方阵）+ 冲击线。
func _draw_combo_staple_x3(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.42, 0.0, 1.0)
	var drop: float = 1.0 - pow(1.0 - clampf(p / 0.32, 0.0, 1.0), 3.0)
	# 落点冲击环
	_ring(center, lerpf(14.0, 64.0, clampf(p / 0.6, 0.0, 1.0)), 7.0 * fade + 2.0, _with_alpha(C_INK, fade * 0.72))
	_ring(center, lerpf(14.0, 62.0, clampf(p / 0.6, 0.0, 1.0)), 4.0, _with_alpha(C_STAPLE, fade))
	var offs: Array[Vector2] = [Vector2(-34, -20), Vector2(34, -20), Vector2(-34, 22), Vector2(34, 22)]
	for i: int in range(4):
		var base_pt: Vector2 = center + offs[i]
		var tip_y: float = base_pt.y - lerpf(64.0, 0.0, drop)
		var w: float = 17.0
		var h: float = 15.0
		var top_y: float = tip_y - 26.0
		# 大号订书钉 Π 形：左边竖线 + 顶横梁 + 右边竖线
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(base_pt.x - w, tip_y), Vector2(base_pt.x - w, top_y),
			Vector2(base_pt.x + w, top_y), Vector2(base_pt.x + w, tip_y),
		])
		draw_polyline(pts, _with_alpha(C_INK, fade * 0.9), 13.0, true)
		draw_polyline(pts, _with_alpha(C_SILVER, fade), 8.0, true)
		draw_polyline(pts, _with_alpha(C_WHITE, fade * 0.9), 2.8, true)
		# 钉尖向下的小尖角
		draw_colored_polygon(PackedVector2Array([Vector2(base_pt.x - w - 4.0, tip_y), Vector2(base_pt.x - w + 4.0, tip_y), Vector2(base_pt.x - w, tip_y + 6.0)]), _with_alpha(C_SILVER, fade))
		# 落地后的冲击短线
		if p > 0.3:
			var lp: float = clampf((p - 0.3) / 0.5, 0.0, 1.0)
			for k: int in range(3):
				var ang: float = -PI * 0.5 + (float(k) - 1.0) * 0.7
				var v: Vector2 = Vector2.from_angle(ang)
				var side: Vector2 = Vector2(-v.y, v.x)
				var b: Vector2 = Vector2(base_pt.x, base_pt.y) + side * (float(k - 1) * 12.0)
				draw_line(b + v * (6.0 + 12.0 * lp), b + v * (20.0 + 22.0 * lp), _with_alpha(C_STAPLE_CORE, fade * (1.0 - lp * 0.5)), 3.0, true)
		_spark(Vector2(base_pt.x, base_pt.y), lerpf(20.0, 6.0, p), _with_alpha(C_STAPLE_CORE, fade * drop), 0.4)

## 磁×3：磁力漩涡——以大圈（半径 220）旋转吸入的三条螺旋臂 + 中心黑洞 + 汇聚箭头。
func _draw_combo_magnet_x3(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var max_r: float = 220.0
	var shrink: float = 1.0 - p * 0.55
	# 外圈磁力场
	var outer_r: float = lerpf(max_r, max_r * 0.55, p)
	_ring(center, outer_r, 7.0 * fade + 2.0, _with_alpha(C_INK, fade * 0.6), 48)
	_ring(center, outer_r, 4.5, _with_alpha(C_MAGNET, fade), 48)
	_ring(center, outer_r * 0.66, 2.6, _with_alpha(C_MAGNET_CORE, fade * 0.8), 40)
	# 三条螺旋臂
	for k: int in range(3):
		var a0: float = float(k) * TAU / 3.0 + _time * 6.0
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(30):
			var u: float = float(i) / 29.0
			var rr: float = lerpf(max_r * 0.96, 24.0, u) * lerpf(1.0, shrink, 0.4)
			var a: float = a0 + u * 3.2
			pts.append(center + Vector2.from_angle(a) * rr)
		draw_polyline(pts, _with_alpha(C_INK, fade * 0.55), 11.0, true)
		draw_polyline(pts, _with_alpha(C_MAGNET, fade * 0.95), 6.5, true)
		draw_polyline(pts, _with_alpha(C_MAGNET_CORE, fade * 0.9), 2.0, true)
		# 臂端箭头指向内侧
		var head: Vector2 = center + Vector2.from_angle(a0 + 1.0) * max_r * 0.82
		var tail: Vector2 = center + Vector2.from_angle(a0 + 1.0 + 0.16) * max_r * 0.92
		draw_line(tail, head, _with_alpha(C_MAGNET_CORE, fade), 5.0, true)
		draw_circle(tail, 7.0 * fade, _with_alpha(C_MAGNET, fade))
	# 中心漩涡
	draw_circle(center, lerpf(34.0, 16.0, p), _with_alpha(C_MAGNET, fade * 0.4))
	draw_circle(center, lerpf(20.0, 10.0, p), _with_alpha(C_INK, fade * 0.78))
	draw_arc(center, lerpf(28.0, 14.0, p), _time * 10.0, _time * 10.0 + 4.4, 20, _with_alpha(C_MAGNET_CORE, fade), 4.0, true)
	# 被吸进来的碎光
	for i: int in range(12):
		var a2: float = TAU * _rand01(e, i, 4) + _time * 3.0
		var d: float = lerpf(max_r * 0.86, 30.0, p) * (0.7 + 0.35 * _rand01(e, i, 7))
		draw_circle(center + Vector2.from_angle(a2) * d, 3.6 * fade, _with_alpha(C_MAGNET_CORE, fade))

## 底层火 + 顶层胶：粘住并灼烧——橙黄交织的火焰螺旋 + 双色环。
func _draw_combo_fire_tape(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var radius: float = lerpf(22.0, 110.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 12.0 * fade + 2.0, _with_alpha(C_INK, fade * 0.74))
	_ring(center, radius, 6.5, _with_alpha(C_TAPE, fade))
	_ring(center, radius * 0.86, 4.0, _with_alpha(C_FIRE, fade))
	# 两条火焰螺旋臂 + 胶带绕圈（火舌沿螺旋朝外喷，尺寸大于敌人轮廓）
	for k: int in range(2):
		var a0: float = float(k) * PI + _time * 5.0
		for i: int in range(16):
			var u: float = float(i) / 15.0
			var a: float = a0 + u * 2.6
			var rr: float = lerpf(14.0, radius * 0.96, u)
			var pos: Vector2 = center + Vector2.from_angle(a) * rr
			var size: float = lerpf(16.0, 36.0, u) * (1.0 - p * 0.35)
			_flame_tongue(pos, size, Vector2.from_angle(a + 0.5), _with_alpha(C_FIRE, fade * 0.95), _with_alpha(C_FIRE_CORE, fade), sin(_time * 16.0 + float(i)))
	for i: int in range(8):
		var a2: float = float(i) * TAU / 8.0 + p * 1.8
		var pos2: Vector2 = center + Vector2.from_angle(a2) * radius * 0.94
		draw_colored_polygon(_rot_rect(pos2, Vector2(16.0, 5.5), a2 + PI * 0.5), _with_alpha(C_INK, fade * 0.7))
		draw_colored_polygon(_rot_rect(pos2, Vector2(14.0, 3.8), a2 + PI * 0.5), _with_alpha(C_TAPE_CORE, fade * 0.98))

## 底层刺 + 顶层胶：定身并破甲——绿色尖刺 + 黄色胶带缠绕。
func _draw_combo_spike_tape(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var radius: float = lerpf(22.0, 110.0, 1.0 - pow(1.0 - p, 2.2))
	_ring(center, radius, 12.0 * fade + 2.0, _with_alpha(C_INK, fade * 0.74))
	_ring(center, radius, 6.0, _with_alpha(C_TAPE, fade))
	_ring(center, radius * 0.84, 4.0, _with_alpha(C_SPIKE, fade))
	for k: int in range(2):
		var a0: float = float(k) * PI + p * 3.4
		for i: int in range(14):
			var u: float = float(i) / 13.0
			var a: float = a0 + u * 2.4
			var rr: float = lerpf(16.0, radius * 0.96, u)
			var pos: Vector2 = center + Vector2.from_angle(a) * rr
			draw_colored_polygon(_rot_rect(pos, Vector2(14.0, 4.4), a + PI * 0.5 + 0.25), _with_alpha(C_INK, fade * (0.25 + 0.6 * u)))
			draw_colored_polygon(_rot_rect(pos, Vector2(12.0, 2.8), a + PI * 0.5 + 0.25), _with_alpha(C_TAPE_CORE, fade * (0.35 + 0.65 * u)))
	for i: int in range(4):
		var a2: float = float(i) * TAU / 4.0 + PI * 0.25 + 0.25
		var dir: Vector2 = Vector2.from_angle(a2)
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var b: Vector2 = center + dir * radius * 0.78
		var tip: Vector2 = center + dir * (radius * 0.78 + lerpf(22.0, 68.0, 1.0 - absf(p - 0.35) * 1.5))
		draw_colored_polygon(PackedVector2Array([b + side * 11.0, tip + dir * 4.0, b - side * 11.0]), _with_alpha(C_INK, fade * 0.85))
		draw_colored_polygon(PackedVector2Array([b + side * 8.0, tip, b - side * 8.0]), _with_alpha(C_SPIKE, fade))
		draw_colored_polygon(PackedVector2Array([b + side * 2.8, tip - dir * 4.0, b - side * 2.8]), _with_alpha(C_SPIKE_CORE, fade))

## 含重物：重物压顶——三重扩散环 + 尘土 + 放射冲击线。
func _draw_combo_heavy(e: Dictionary, p: float) -> void:
	var center: Vector2 = e["pos"] as Vector2
	var fade: float = clampf((1.0 - p) / 0.45, 0.0, 1.0)
	for k: int in range(3):
		var lp: float = clampf(p * 1.25 - float(k) * 0.16, 0.0, 1.0)
		var radius: float = lerpf(24.0, 136.0 - float(k) * 24.0, 1.0 - pow(1.0 - lp, 2.4))
		_ring(center, radius, 10.0 * fade + 2.0, _with_alpha(C_INK, fade * 0.72))
		_ring(center, radius, 6.0, _with_alpha(C_HEAVY if k != 0 else Color(0.86, 0.66, 0.36), fade))
		_ring(center, radius * 0.78, 2.6, _with_alpha(C_HEAVY_CORE, fade * 0.85))
	# 中心重物块砸地（比敌人轮廓更大的大书块）
	var sq: float = clampf(p / 0.22, 0.0, 1.0)
	var block_y: float = center.y - lerpf(160.0, 0.0, 1.0 - pow(1.0 - sq, 3.0))
	draw_colored_polygon(_rot_rect(Vector2(center.x, block_y - 4.0), Vector2(56.0, 42.0), -0.06), _with_alpha(C_INK, fade * 0.88))
	draw_colored_polygon(_rot_rect(Vector2(center.x, block_y - 4.0), Vector2(50.0, 36.0), -0.06), _with_alpha(C_HEAVY, fade))
	draw_colored_polygon(_rot_rect(Vector2(center.x - 10.0, block_y - 14.0), Vector2(22.0, 7.0), -0.2), _with_alpha(C_HEAVY_CORE, fade * 0.9))
	draw_colored_polygon(_rot_rect(Vector2(center.x + 16.0, block_y + 6.0), Vector2(16.0, 5.0), -0.06), _with_alpha(Color(0.3, 0.34, 0.4), fade * 0.85))
	# 放射冲击线 + 尘土
	for i: int in range(12):
		var a: float = float(i) * TAU / 12.0 + 0.2
		var r0: float = lerpf(42.0, 118.0, p)
		draw_line(center + Vector2.from_angle(a) * r0, center + Vector2.from_angle(a) * (r0 + 24.0 * (1.0 - p)), _with_alpha(C_HEAVY_CORE, fade * 0.85), 3.6, true)
	for i: int in range(10):
		var a2: float = float(i) * TAU / 10.0 + 0.35
		var d: float = lerpf(40.0, 108.0, p)
		draw_circle(center + Vector2.from_angle(a2) * d + Vector2(0.0, -14.0 * p), lerpf(14.0, 5.0, p), _with_alpha(Color(0.76, 0.68, 0.56), fade * 0.55))