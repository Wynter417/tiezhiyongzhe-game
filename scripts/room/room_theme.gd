class_name RoomTheme
extends RefCounted
## 地图模板与小环境装饰的配置与“每局随机洗牌”分配：
## - 6 套同画风地图模板（木桌 + 深藏青相框 + 文具边饰 + 不同纸面）：方格纸、横线信纸、点阵手帐、牛皮坐标纸、日历撕页、便签拼贴；
## - 每开一局（无限模式开局 / 每个闯关关卡开局）由 RoomManager 随机生成 run_seed：按 run_seed 对 6 套模板洗牌，
##   本局第 1~6 页依次各用一套（不重复），第 7~12 页重新洗牌；同一局同一页的模板与小环境完全一致，不同局顺序不同；
## - 每套模板 8 张透明小环境 PNG；每页按“run_seed + 页号”确定性抽 2~4 个，叠在四周边缘的 7 个候选槽位（不进中部战斗区、不参与碰撞）；
##   重开同一局同一页得到完全相同的模板与小环境，同一模板的不同页小环境不同。

const TEMPLATE_COUNT: int = 6
const DECAL_DIR: String = "res://assets/sprites/decals/"
const MIN_DECALS: int = 2
const MAX_DECALS: int = 4
## 缺省局种子（仅用于测试/默认调用；真实对局由 RoomManager 每局随机生成）。
const DEFAULT_RUN_SEED: int = 0

const TEMPLATES: Array[Dictionary] = [
	{
		"id": "grid", "name": "方格纸", "bg": "res://assets/sprites/paper_background.png",
		"decals": [
			"t1_washi_tape.png", "t1_paperclip.png", "t1_eraser_crumbs.png", "t1_pencil_shavings.png",
			"t1_doodle_stars.png", "t1_sticky_note.png", "t1_stamp.png", "t1_rubber_band.png",
		],
	},
	{
		"id": "lined", "name": "横线信纸", "bg": "res://assets/sprites/backgrounds/template_02_lined.png",
		"decals": [
			"t2_wax_seal.png", "t2_stamp.png", "t2_ink_bottle.png", "t2_airmail_tape.png",
			"t2_dried_flower.png", "t2_ink_blot.png", "t2_paperclip.png", "t2_mini_envelope.png",
		],
	},
	{
		"id": "dotgrid", "name": "点阵手帐纸", "bg": "res://assets/sprites/backgrounds/template_03_dotgrid.png",
		"decals": [
			"t3_tape_roll.png", "t3_dot_stickers.png", "t3_weather_sticker.png", "t3_heart_doodle.png",
			"t3_polaroid.png", "t3_ticket_stub.png", "t3_paperclip.png", "t3_bow.png",
		],
	},
	{
		"id": "kraft", "name": "牛皮坐标纸", "bg": "res://assets/sprites/backgrounds/template_04_kraft.png",
		"decals": [
			"t4_set_square.png", "t4_pencil_stub.png", "t4_push_pin.png", "t4_eraser_block.png",
			"t4_protractor.png", "t4_bolt_nut.png", "t4_coffee_ring.png", "t4_masking_tape.png",
		],
	},
	{
		"id": "calendar", "name": "日历撕页", "bg": "res://assets/sprites/backgrounds/template_05_calendar.png",
		"decals": [
			"t5_torn_scrap.png", "t5_push_pin.png", "t5_sun_doodle.png", "t5_moon_stars.png",
			"t5_paperclip.png", "t5_alarm_clock.png", "t5_loop_arrows.png", "t5_paper_plane.png",
		],
	},
	{
		"id": "sticky", "name": "便签拼贴", "bg": "res://assets/sprites/backgrounds/template_06_sticky.png",
		"decals": [
			"t6_smiley_note.png", "t6_binder_clip.png", "t6_arrow_tabs.png", "t6_flower_doodle.png",
			"t6_star_stickers.png", "t6_label_tag.png", "t6_heart_note.png", "t6_staples.png",
		],
	},
]

## 四周边缘的 7 个候选槽位（中心坐标）：全部位于中部战斗区（约 x 180..1100、y 130..590）之外，
## 并避让 HUD 面板、底部提示、玩家出生点 (170,360)、右侧传送门 (1176,360) 及其标题/提示气泡，
## 同时尽量落在模板背景自带的文具边饰（左上胶带、右上回形针与彩页、左下便签、右下橡皮屑与铅笔）之间的空白纸边。
## 顺序：顶左、顶中、顶右、右上、左中、左下、右下。
const SLOTS: Array[Vector2] = [
	Vector2(378.0, 110.0),
	Vector2(640.0, 108.0),
	Vector2(918.0, 112.0),
	Vector2(1182.0, 172.0),
	Vector2(112.0, 298.0),
	Vector2(128.0, 610.0),
	Vector2(1184.0, 604.0),
]

## 中部战斗区（禁止放小环境装饰的矩形范围）。
const BATTLE_SAFE_RECT: Rect2 = Rect2(180.0, 130.0, 920.0, 460.0)

static func _mix_seed(run_seed: int, cycle: int) -> int:
	# 纯整数混合（不消耗全局随机序列）：同一 run_seed + 同一轮次永远得到同一结果，不同轮次/种子互不相同。
	var s: int = (run_seed * 1103515245 + cycle * 2654435761 + 0x5bd1e995) & 0x7FFFFFFF
	if s == 0:
		s = 1
	return s

static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

## 每局洗牌：给定局种子与循环轮次（每 6 页为一轮）返回 6 套模板的随机排列（0..5 的排列）。
static func shuffle_order_for_cycle(run_seed: int, cycle: int) -> Array[int]:
	var raw: Array = []
	for i: int in range(TEMPLATE_COUNT):
		raw.append(i)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _mix_seed(run_seed, cycle)
	_shuffle(raw, rng)
	var out: Array[int] = []
	for item: Variant in raw:
		out.append(int(item))
	return out

## 某局第 page_number 页使用的模板下标：每 6 页一轮，各轮独立洗牌、轮内不重复。
static func template_index_for_page(page_number: int, run_seed: int = DEFAULT_RUN_SEED) -> int:
	var zero_based: int = maxi(1, page_number) - 1
	var cycle: int = zero_based / TEMPLATE_COUNT
	var order: Array[int] = shuffle_order_for_cycle(run_seed, cycle)
	return order[posmod(zero_based, TEMPLATE_COUNT)]

static func template_for_page(page_number: int, run_seed: int = DEFAULT_RUN_SEED) -> Dictionary:
	return TEMPLATES[template_index_for_page(page_number, run_seed)]

static func template_id_for_page(page_number: int, run_seed: int = DEFAULT_RUN_SEED) -> String:
	return str(template_for_page(page_number, run_seed)["id"])

## 小环境种子同时混合局种子与页号：同局同页一致，不同局/不同页不同。
static func decal_seed_for_page(page_number: int, run_seed: int = DEFAULT_RUN_SEED) -> int:
	var mixed: int = (run_seed * 7919 + maxi(1, page_number) * 104729 + 1307 * TEMPLATE_COUNT + 11) & 0x7FFFFFFF
	if mixed == 0:
		mixed = 1
	return mixed

## 按局种子与页号确定性生成小环境布局：[{path, file, pos, rot, scale, slot}]，数量 2~4 个，互不重复。
static func decal_layout_for_page(page_number: int, run_seed: int = DEFAULT_RUN_SEED) -> Array[Dictionary]:
	var tpl: Dictionary = template_for_page(page_number, run_seed)
	var names: Array = tpl["decals"] as Array
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = decal_seed_for_page(page_number, run_seed)
	var count: int = clampi(rng.randi_range(MIN_DECALS, MAX_DECALS), MIN_DECALS, mini(MAX_DECALS, names.size()))
	var order: Array = []
	for i: int in range(names.size()):
		order.append(i)
	_shuffle(order, rng)
	var slot_order: Array = []
	for i2: int in range(SLOTS.size()):
		slot_order.append(i2)
	_shuffle(slot_order, rng)
	var out: Array[Dictionary] = []
	for k: int in range(count):
		var file_name: String = str(names[int(order[k])])
		var slot_idx: int = int(slot_order[k])
		var base: Vector2 = SLOTS[slot_idx]
		var pos: Vector2 = base + Vector2(rng.randf_range(-14.0, 14.0), rng.randf_range(-10.0, 10.0))
		var rot: float = rng.randf_range(-0.12, 0.12)
		var sc: float = rng.randf_range(0.94, 1.06)
		out.append({
			"path": DECAL_DIR + file_name, "file": file_name, "pos": pos, "rot": rot, "scale": sc, "slot": slot_idx,
		})
	return out