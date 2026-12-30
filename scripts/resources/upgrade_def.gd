class_name UpgradeDef
extends Resource
## 升级贴纸静态定义资源：名称、描述、稀有度、抽取权重、叠放类别、效果标识与图标。
## rarity 取值："common"（普通）、"rare"（稀有）、"page_rule"（页面规则）。
## kind 取值："one_shot"（一次性，拥有后不再入池）或 "stackable"（可重复叠加）。

const RARITY_COMMON: String = "common"
const RARITY_RARE: String = "rare"
const RARITY_PAGE_RULE: String = "page_rule"

const KIND_ONE_SHOT: String = "one_shot"
const KIND_STACKABLE: String = "stackable"

const COLOR_COMMON: Color = Color("#6b7c93")
const COLOR_RARE: Color = Color("#2b6de8")
const COLOR_PAGE_RULE: Color = Color("#d9820b")

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export_enum("common", "rare", "page_rule") var rarity: String = RARITY_COMMON
@export var weight: float = 1.0
@export_enum("one_shot", "stackable") var kind: String = KIND_ONE_SHOT
@export var effect_id: String = ""
@export var icon: Texture2D

func get_normalized_rarity() -> String:
	match rarity.strip_edges():
		RARITY_RARE, "稀有":
			return RARITY_RARE
		RARITY_PAGE_RULE, "页面规则", "rule":
			return RARITY_PAGE_RULE
		_:
			return RARITY_COMMON

func get_rarity_label() -> String:
	match get_normalized_rarity():
		RARITY_RARE:
			return "稀有"
		RARITY_PAGE_RULE:
			return "页面规则"
		_:
			return "普通"

func get_rarity_color() -> Color:
	match get_normalized_rarity():
		RARITY_RARE:
			return COLOR_RARE
		RARITY_PAGE_RULE:
			return COLOR_PAGE_RULE
		_:
			return COLOR_COMMON
