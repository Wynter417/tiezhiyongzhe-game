extends Node2D
## 玩家随身技能光环（z_index 0，随玩家一起绘制在敌人之下、角色身体之下）：
## - 纸板护盾就绪：金棕色六边形盾罩呼吸脉动；
## - 护盾冷却中：角色周围一圈金色充能进度弧；
## - 格挡瞬间：盾罩破碎的闪光（由 player.take_damage 调用 flash_block）。
## 本轮调整：套在玩家身上的护盾类特效整体降低 25% 不透明度（ALPHA_MUL = 0.75），仍画在角色之下。

const C_BOARD: Color = Color(0.98, 0.8, 0.45)
const C_BOARD_CORE: Color = Color(1.0, 0.95, 0.72)
const C_INK: Color = Color(0.13, 0.11, 0.2)
const SHIELD_COOLDOWN_MAX: float = 5.0
## 护盾类透明度倍率：0.75 = 在原有透明度基础上再降低 25%。
const ALPHA_MUL: float = 0.75

var _player: Node = null
var _phase: float = 0.0
var _block_flash: float = 0.0

func _ready() -> void:
	z_as_relative = false
	z_index = 0
	position = Vector2(0.0, -8.0)
	_player = get_parent()
	set_process(true)

func get_alpha_mul() -> float:
	return ALPHA_MUL

func flash_block() -> void:
	_block_flash = 0.38
	visible = true
	queue_redraw()

func _process(delta: float) -> void:
	_phase += delta
	if _block_flash > 0.0:
		_block_flash = maxf(0.0, _block_flash - delta)
	var shield_on: bool = _has_shield_on()
	if visible != (shield_on or _block_flash > 0.0):
		visible = shield_on or _block_flash > 0.0
	if visible:
		queue_redraw()

func _has_shield_on() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	if not _player.has_method("_has_back_top_effect"):
		return false
	return bool(_player.call("_has_back_top_effect", "shield"))

func _hexagon(center: Vector2, radius: float, rot: float = 0.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(7):
		pts.append(center + Vector2.from_angle(float(i % 6) * TAU / 6.0 + rot) * radius)
	return pts

## 统一按护盾透明度倍率降淡（0.75）。
func _fa(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a * ALPHA_MUL, 0.0, 1.0))

func _draw() -> void:
	if _block_flash > 0.0:
		_draw_block_flash()
	if not _has_shield_on():
		return
	var cd: float = float(_player.call("get_shield_cooldown")) if _player.has_method("get_shield_cooldown") else 0.0
	if cd <= 0.0:
		# 就绪：呼吸盾罩（半透明金棕填充 + 六边形描边 + 高光点）
		var pulse: float = 0.5 + 0.5 * sin(_phase * 3.0)
		var r: float = 45.0 + 2.5 * pulse
		draw_circle(Vector2.ZERO, r, _fa(C_BOARD, 0.1 + 0.06 * pulse))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, _fa(C_INK, 0.45), 4.0, true)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, _fa(C_BOARD, 0.92), 2.4, true)
		draw_polyline(_hexagon(Vector2.ZERO, r * 0.86, _phase * 0.35), _fa(C_BOARD_CORE, 0.55 + 0.35 * pulse), 2.0, true)
		for i: int in range(3):
			var a: float = _phase * 1.4 + float(i) * TAU / 3.0
			var p: Vector2 = Vector2.from_angle(a) * r * 0.86
			draw_circle(p, 3.2, _fa(C_BOARD_CORE, 0.9))
		# 盾心小十字
		draw_line(Vector2(-6, -8), Vector2(6, -8), _fa(C_BOARD_CORE, 0.75), 2.4, true)
		draw_line(Vector2(0, -14), Vector2(0, -2), _fa(C_BOARD_CORE, 0.75), 2.4, true)
	else:
		# 冷却中：充能进度弧
		var ratio: float = clampf(1.0 - cd / SHIELD_COOLDOWN_MAX, 0.0, 1.0)
		draw_arc(Vector2.ZERO, 45.0, 0.0, TAU, 32, _fa(C_BOARD, 0.22), 3.0, true)
		draw_arc(Vector2.ZERO, 45.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, _fa(C_BOARD, 0.85), 4.0, true)
		var tip: Vector2 = Vector2.from_angle(-PI * 0.5 + TAU * ratio) * 45.0
		draw_circle(tip, 4.0, _fa(C_BOARD_CORE, 1.0))

func _draw_block_flash() -> void:
	var t: float = clampf(1.0 - _block_flash / 0.38, 0.0, 1.0)
	var fade: float = 1.0 - t
	var r: float = lerpf(42.0, 74.0, t)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, _fa(C_INK, fade * 0.7), 8.0 * fade + 2.0, true)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, _fa(C_BOARD, fade), 5.0 * fade + 1.0, true)
	draw_polyline(_hexagon(Vector2.ZERO, r * 0.84, 0.26 + t * 0.6), _fa(C_BOARD_CORE, fade), 2.6, true)
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + 0.52
		var p: Vector2 = Vector2.from_angle(a) * (r + 4.0 + 14.0 * t)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-6, -4), p + Vector2(6, -4), p + Vector2(4, 6), p + Vector2(-5, 5)
		]), _fa(C_BOARD, fade))
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-6, -4), p + Vector2(6, -4), p + Vector2(4, 6), p + Vector2(-5, 5)
		]), _fa(C_INK, fade * 0.4))