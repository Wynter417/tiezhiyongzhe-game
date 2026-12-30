extends RefCounted
## 四名可选小书角色的静态目录（通过 preload 引用，不依赖全局类缓存）。
## 角色页只展示本目录内四名角色；player.gd 的字段默认值仅作底层兼容兜底。

const DEFAULT_CHARACTER_ID: String = "swordsman"
const ORDER: Array = ["swordsman", "ronin", "heavy", "puppet"]

const CHARACTERS: Dictionary = {
	"swordsman": {
		"id": "swordsman",
		"name": "白手套小剑客",
		"role_title": "均衡近战",
		"weapon_name": "中性笔武士刀",
		"tagline": "透明笔杆化作直刃，轻巧利落、攻守兼备。",
		"trait_text": "均衡泛用：血防适中，挥刀与冲刺手感顺手",
		"portrait_path": "res://assets/sprites/characters/swordsman/portrait_v2.png",
		"slash_color": Color(0.40, 0.78, 1.0, 0.95),
		"slash_core_color": Color(0.84, 0.96, 1.0, 1.0),
		"accent_color": Color(0.25, 0.62, 0.92),
		"card_tint": Color(0.90, 0.96, 1.0, 1.0),
		"slash_duration": 0.20,
		"slash_arc_deg": 135.0,
		"stats": {
			"max_hearts": 6.0,
			"base_speed": 190.0,
			"base_damage": 224.0,
			"throw_damage": 160.0,
			"attack_cooldown": 0.32,
			"dash_cooldown": 0.70,
			"dash_speed": 470.0
		}
	},
	"ronin": {
		"id": "ronin",
		"name": "金尖墨刃浪客",
		"role_title": "脆皮快刀",
		"weapon_name": "金色钢笔尖太刀",
		"tagline": "一枚钢笔尖削铁如泥，刀出如金线流光。",
		"trait_text": "高攻快手：刀快伤害高，但只有 5 颗心",
		"portrait_path": "res://assets/sprites/characters/ronin/portrait_v2.png",
		"slash_color": Color(1.0, 0.80, 0.26, 0.96),
		"slash_core_color": Color(1.0, 0.96, 0.78, 1.0),
		"accent_color": Color(0.86, 0.58, 0.12),
		"card_tint": Color(1.0, 0.96, 0.86, 1.0),
		"slash_duration": 0.17,
		"slash_arc_deg": 145.0,
		"stats": {
			"max_hearts": 5.0,
			"base_speed": 215.0,
			"base_damage": 280.0,
			"throw_damage": 192.0,
			"attack_cooldown": 0.28,
			"dash_cooldown": 0.55,
			"dash_speed": 495.0
		}
	},
	"heavy": {
		"id": "heavy",
		"name": "硬壳铅笔重装手",
		"role_title": "血厚重刀",
		"weapon_name": "黄色六角铅笔砍刀",
		"tagline": "橡皮尾当锤、石墨作刃，沉重一劈开天裂地。",
		"trait_text": "血厚高伤：8 颗心一刀更痛，但挥刀与冲刺较慢",
		"portrait_path": "res://assets/sprites/characters/heavy/portrait_v2.png",
		"slash_color": Color(1.0, 0.68, 0.20, 0.96),
		"slash_core_color": Color(1.0, 0.94, 0.68, 1.0),
		"accent_color": Color(0.88, 0.52, 0.14),
		"card_tint": Color(1.0, 0.94, 0.88, 1.0),
		"slash_duration": 0.27,
		"slash_arc_deg": 125.0,
		"stats": {
			"max_hearts": 8.0,
			"base_speed": 158.0,
			"base_damage": 320.0,
			"throw_damage": 112.0,
			"attack_cooldown": 0.44,
			"dash_cooldown": 0.95,
			"dash_speed": 440.0
		}
	},
	"puppet": {
		"id": "puppet",
		"name": "两脚钉折纸人偶",
		"role_title": "风筝投掷",
		"weapon_name": "笔形裁纸刀",
		"tagline": "黄铜两脚钉牵动白卡纸关节，削切与飞掷同样致命。",
		"trait_text": "投掷与风筝：投掷伤害最高，移速与纸飞机冲刺最快",
		"portrait_path": "res://assets/sprites/characters/puppet/portrait_v2.png",
		"slash_color": Color(0.32, 0.88, 0.78, 0.95),
		"slash_core_color": Color(0.90, 1.0, 0.96, 1.0),
		"accent_color": Color(0.18, 0.68, 0.62),
		"card_tint": Color(0.88, 0.98, 0.95, 1.0),
		"slash_duration": 0.22,
		"slash_arc_deg": 140.0,
		"stats": {
			"max_hearts": 5.0,
			"base_speed": 205.0,
			"base_damage": 160.0,
			"throw_damage": 280.0,
			"attack_cooldown": 0.30,
			"dash_cooldown": 0.50,
			"dash_speed": 525.0
		}
	}
}

static func is_valid_id(id: String) -> bool:
	return CHARACTERS.has(id)

static func normalize_id(id: String) -> String:
	if CHARACTERS.has(id):
		return id
	return DEFAULT_CHARACTER_ID

static func get_def(id: String) -> Dictionary:
	return CHARACTERS[normalize_id(id)]

static func get_all() -> Array:
	var out: Array = []
	for key: String in ORDER:
		out.append(CHARACTERS[key])
	return out

static func get_stats(id: String) -> Dictionary:
	return (get_def(id).get("stats", {}) as Dictionary).duplicate()

static func get_display_name(id: String) -> String:
	return str(get_def(id).get("name", "白手套小剑客"))

static func get_weapon_name(id: String) -> String:
	return str(get_def(id).get("weapon_name", "中性笔武士刀"))

## 角色卡用的精确数值两行文案（保持紧凑不折行）。
static func stat_text_lines(id: String) -> Array[String]:
	var s: Dictionary = get_stats(id)
	var hp: int = int(round(float(s["max_hearts"])))
	var spd: int = int(round(float(s["base_speed"])))
	var dmg: float = float(s["base_damage"])
	var thr: float = float(s["throw_damage"])
	var cd: float = float(s["attack_cooldown"])
	var dash_cd: float = float(s["dash_cooldown"])
	var line1: String = "生命 %d ♥   移速 %d" % [hp, spd]
	var line2: String = "挥刀 %d伤 / %.2fs" % [int(round(dmg)), cd]
	var line3: String = "投掷 %d伤   冲刺CD %.2fs" % [int(round(thr)), dash_cd]
	return [line1, line2, line3]

## 角色卡上的四条能力条（label, ratio 0..1, 强调色, 数值标签）。
static func stat_bars(id: String) -> Array:
	var s: Dictionary = get_stats(id)
	return [
		{"label": "生命", "ratio": clampf(float(s["max_hearts"]) / 8.0, 0.08, 1.0), "color": Color(0.92, 0.34, 0.36), "value": "%d" % int(s["max_hearts"])},
		{"label": "移速", "ratio": clampf((float(s["base_speed"]) - 140.0) / 85.0, 0.08, 1.0), "color": Color(0.30, 0.64, 0.92), "value": "%d" % int(round(float(s["base_speed"])))},
		{"label": "挥刀", "ratio": clampf(float(s["base_damage"]) / 336.0, 0.08, 1.0), "color": Color(0.94, 0.62, 0.16), "value": "%d" % int(round(float(s["base_damage"])))},
		{"label": "投掷", "ratio": clampf(float(s["throw_damage"]) / 304.0, 0.08, 1.0), "color": Color(0.28, 0.76, 0.56), "value": "%d" % int(round(float(s["throw_damage"])))}
	]
