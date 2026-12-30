extends Node
## 本局运行时状态（Autoload: RunState）：胶水、贴纸记录、页面规则、升级拥有记录、击杀统计，
## 以及模式分流（无限 / 闯关）、当前闯关关卡与开局自选的 4 张贴纸（loadout）。

const BASE_RULES: Dictionary = {
	"base_enemies": 5,
	"enemies_per_page": 2,
	"boss_interval": 5,
}
const STARTING_GLUE: int = 5
const MODE_ENDLESS: String = "endless"
const MODE_CAMPAIGN: String = "campaign"
const LOADOUT_SIZE: int = 4
const DEFAULT_LOADOUT: Array[String] = ["fire", "spike", "tape", "board"]
const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")

var glue: int = STARTING_GLUE
var current_page: int = 1
var stickers: Array = []
var room_cleared: bool = false
var kills: int = 0
var rooms_cleared_count: int = 0
var owned_upgrades: Array = []

## 模式："endless" 无限模式 / "campaign" 闯关模式。
var game_mode: String = MODE_ENDLESS
## 当前闯关关卡 id（无限模式为空字符串）。
var campaign_level_id: String = ""
## 本局携带的 4 张贴纸（按 U I O P 顺序）；reset_run 不会清空，重开本局沿用。
var loadout: Array[String] = ["fire", "spike", "tape", "board"]
## 当前选中的小书角色 id；reset_run 不会清空，重开本局沿用。
var character_id: String = CharacterCatalog.DEFAULT_CHARACTER_ID

func _ready() -> void:
	_clear_run_meta()

func reset_run() -> void:
	glue = STARTING_GLUE
	current_page = 1
	stickers.clear()
	room_cleared = false
	kills = 0
	rooms_cleared_count = 0
	owned_upgrades.clear()
	_clear_run_meta()
	Events.glue_changed.emit(glue, 0)
	Events.stickers_changed.emit(stickers.duplicate(), stickers.size())
	Events.page_changed.emit(current_page)
	Events.run_reset.emit()

func _clear_run_meta() -> void:
	for meta_key: String in ["upgrade_effects", "owned_upgrades", "max_layers_limit", "max_layers_bonus"]:
		if has_meta(meta_key):
			remove_meta(meta_key)

func set_game_mode(mode: String, level_id: String = "") -> void:
	game_mode = MODE_CAMPAIGN if mode == MODE_CAMPAIGN else MODE_ENDLESS
	campaign_level_id = level_id if game_mode == MODE_CAMPAIGN else ""

func is_campaign_mode() -> bool:
	return game_mode == MODE_CAMPAIGN

## 校验并设置本局携带的 4 张贴纸；必须恰好 4 张、互不重复且都存在。
func set_loadout(ids: Array) -> bool:
	if ids.size() != LOADOUT_SIZE:
		return false
	var result: Array[String] = []
	for item: Variant in ids:
		var id: String = str(item)
		if result.has(id) or GameData.get_sticker(id) == null:
			return false
		result.append(id)
	loadout = result
	Events.loadout_changed.emit(loadout.duplicate())
	return true

## 由 Progress 存档在启动时调用：有效则写入并广播，无效则保留默认 4 张。
func apply_saved_loadout(ids: Array) -> void:
	var normalized: Array[String] = normalize_loadout(ids)
	if normalized.size() != LOADOUT_SIZE:
		return
	if normalized == loadout:
		return
	loadout = normalized
	Events.loadout_changed.emit(loadout.duplicate())

func get_loadout() -> Array[String]:
	var copy: Array[String] = []
	for id: String in loadout:
		copy.append(id)
	return copy

## 玩家主动切换角色：非法 id 拒绝且不改原值。
func set_character(new_id: String) -> bool:
	if not CharacterCatalog.is_valid_id(new_id):
		return false
	if character_id != new_id:
		character_id = new_id
		Events.character_changed.emit(character_id)
	return true

## 启动时由 Progress 写入存档角色：非法值回退默认角色。
func apply_saved_character(saved_id: String) -> void:
	character_id = CharacterCatalog.normalize_id(saved_id)

func get_character_id() -> String:
	return character_id

## 过滤非法/重复 id，并按默认顺序补齐到 4 张（用于容错，不用于校验用户输入）。
func normalize_loadout(ids: Array) -> Array[String]:
	var result: Array[String] = []
	for item: Variant in ids:
		var id: String = str(item)
		if result.has(id):
			continue
		if GameData.get_sticker(id) == null:
			continue
		result.append(id)
		if result.size() >= LOADOUT_SIZE:
			break
	for fallback: String in DEFAULT_LOADOUT:
		if result.size() >= LOADOUT_SIZE:
			break
		if not result.has(fallback) and GameData.get_sticker(fallback) != null:
			result.append(fallback)
	return result

func layers() -> int:
	return stickers.size()

func add_glue(amount: int) -> void:
	var before: int = glue
	glue = maxi(0, glue + amount)
	Events.glue_changed.emit(glue, glue - before)

func spend_glue(amount: int) -> bool:
	if amount < 0 or glue < amount:
		return false
	if amount == 0:
		return true
	glue -= amount
	Events.glue_changed.emit(glue, -amount)
	return true

func add_sticker(sticker_or_id: Variant) -> void:
	var sticker_id: String = ""
	if sticker_or_id is String:
		sticker_id = String(sticker_or_id)
	elif sticker_or_id != null and sticker_or_id is Resource:
		sticker_id = str((sticker_or_id as Resource).get("id"))
	if sticker_id.is_empty():
		return
	if GameData.get_sticker(sticker_id) == null:
		return
	stickers.append(sticker_id)
	Events.stickers_changed.emit(stickers.duplicate(), stickers.size())

func remove_sticker_record(sticker_id: String) -> void:
	var idx: int = stickers.rfind(sticker_id)
	if idx >= 0:
		stickers.remove_at(idx)
		Events.stickers_changed.emit(stickers.duplicate(), stickers.size())

func mark_room_cleared() -> void:
	if room_cleared:
		return
	room_cleared = true
	Events.room_cleared.emit()

func advance_page() -> void:
	current_page += 1
	room_cleared = false
	Events.page_changed.emit(current_page)

func register_kill() -> void:
	kills += 1

func get_page_rules() -> Dictionary:
	var rules: Dictionary = BASE_RULES.duplicate()
	var interval: int = int(BASE_RULES["boss_interval"])
	rules["is_boss_page"] = current_page % interval == 0
	rules["enemy_count"] = int(BASE_RULES["base_enemies"]) + (current_page - 1) * int(BASE_RULES["enemies_per_page"])
	rules["hp_multiplier"] = 1.0 + float(current_page - 1) * 0.15
	rules["damage_multiplier"] = 1.0 + float(current_page - 1) * 0.1
	return rules
