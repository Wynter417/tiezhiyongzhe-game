extends Node
## 闯关进度与贴纸解锁存档（Autoload: Progress），保存到 user://progress.cfg。
## 监听 Events.campaign_level_cleared 自动记录通关并解锁对应贴纸；启动时把上次携带的 4 张贴纸同步给 RunState。
## 测试/黑盒验证可用命令行用户参数 `-- --progress-file=<路径>` 重定向存档位置。

signal progress_changed
signal sticker_unlocked(sticker_id: String)

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const DEFAULT_SAVE_PATH: String = "user://progress.cfg"
const SECTION: String = "progress"
const INITIAL_UNLOCKED: Array[String] = ["fire", "spike", "tape", "board"]
const DEFAULT_LOADOUT: Array[String] = ["fire", "spike", "tape", "board"]
const LOADOUT_SIZE: int = 4

var save_path: String = DEFAULT_SAVE_PATH
var cleared_levels: Array[String] = []
var unlocked_stickers: Array[String] = []
var last_loadout: Array[String] = []
var last_character: String = CharacterCatalog.DEFAULT_CHARACTER_ID
var tutorial_seen: bool = false

var _last_clear_unlocks: Array[String] = []
var _last_clear_level_id: String = ""

func _ready() -> void:
	save_path = _resolve_save_path()
	load_progress()
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node != null and events_node.has_signal("campaign_level_cleared"):
		if not events_node.is_connected("campaign_level_cleared", Callable(self, "_on_campaign_level_cleared")):
			events_node.connect("campaign_level_cleared", Callable(self, "_on_campaign_level_cleared"))
	_sync_loadout_to_run_state()
	_sync_character_to_run_state()

func _resolve_save_path() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--progress-file="):
			var custom_path: String = arg.trim_prefix("--progress-file=").strip_edges()
			if not custom_path.is_empty():
				return custom_path
	return DEFAULT_SAVE_PATH

func _apply_defaults() -> void:
	cleared_levels.clear()
	unlocked_stickers = INITIAL_UNLOCKED.duplicate()
	last_loadout = DEFAULT_LOADOUT.duplicate()
	last_character = CharacterCatalog.DEFAULT_CHARACTER_ID
	tutorial_seen = false
	_last_clear_unlocks.clear()
	_last_clear_level_id = ""

func load_progress() -> void:
	_apply_defaults()
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(save_path)
	if err != OK:
		return
	cleared_levels = _to_string_array(cfg.get_value(SECTION, "cleared_levels", []))
	tutorial_seen = bool(cfg.get_value(SECTION, "tutorial_seen", false))
	var saved_unlocked: Array[String] = _to_string_array(cfg.get_value(SECTION, "unlocked_stickers", []))
	for id: String in INITIAL_UNLOCKED:
		if not saved_unlocked.has(id):
			saved_unlocked.append(id)
	for id: String in saved_unlocked:
		if GameData.get_sticker(id) != null and not unlocked_stickers.has(id):
			unlocked_stickers.append(id)
	var saved_loadout: Array[String] = _to_string_array(cfg.get_value(SECTION, "last_loadout", []))
	var normalized: Array[String] = _normalize_loadout(saved_loadout)
	if normalized.size() == LOADOUT_SIZE:
		last_loadout = normalized
	last_character = CharacterCatalog.normalize_id(str(cfg.get_value(SECTION, "last_character", CharacterCatalog.DEFAULT_CHARACTER_ID)))

func save_progress() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SECTION, "cleared_levels", _to_plain_array(cleared_levels))
	cfg.set_value(SECTION, "unlocked_stickers", _to_plain_array(unlocked_stickers))
	cfg.set_value(SECTION, "last_loadout", _to_plain_array(last_loadout))
	cfg.set_value(SECTION, "last_character", last_character)
	cfg.set_value(SECTION, "tutorial_seen", tutorial_seen)
	var base_dir: String = save_path.get_base_dir()
	if not base_dir.is_empty():
		var abs_dir: String = ProjectSettings.globalize_path(base_dir)
		if not DirAccess.dir_exists_absolute(abs_dir):
			DirAccess.make_dir_recursive_absolute(abs_dir)
	var err: Error = cfg.save(save_path)
	if err != OK:
		push_warning("保存闯关进度失败（%s）：%s" % [save_path, error_string(err)])

func reset_progress() -> void:
	_apply_defaults()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	save_progress()
	_sync_loadout_to_run_state()
	_sync_character_to_run_state()
	progress_changed.emit()

func is_level_cleared(level_id: String) -> bool:
	return cleared_levels.has(level_id)

func is_level_unlocked(level_id: String) -> bool:
	var level: LevelDef = GameData.get_level(level_id)
	if level == null:
		return false
	if level.required_level.is_empty():
		return true
	return cleared_levels.has(level.required_level)

func get_cleared_count() -> int:
	return cleared_levels.size()

func is_sticker_unlocked(sticker_id: String) -> bool:
	return unlocked_stickers.has(sticker_id)

func get_unlocked_stickers() -> Array[String]:
	var copy: Array[String] = []
	for id: String in unlocked_stickers:
		copy.append(id)
	return copy

func get_unlocked_count() -> int:
	return unlocked_stickers.size()

## 找到解锁该贴纸所需的关卡；初始贴纸返回 null。
func get_unlock_level_for(sticker_id: String) -> LevelDef:
	for level: LevelDef in GameData.get_all_levels():
		if level.unlock_sticker == sticker_id:
			return level
	return null

## 未解锁贴纸的解锁条件文案（如“通关「第一页 · 贴纸初试」”）；已解锁或初始贴纸返回空串。
func get_unlock_requirement_text(sticker_id: String) -> String:
	var level: LevelDef = get_unlock_level_for(sticker_id)
	if level == null:
		return ""
	return "通关「%s」" % level.display_name

## 记录通关：写入 cleared_levels，解锁该关奖励贴纸并保存；返回本次新解锁的贴纸 id 列表。
func mark_level_cleared(level_id: String) -> Array[String]:
	_last_clear_unlocks.clear()
	_last_clear_level_id = level_id
	if not level_id.is_empty() and not cleared_levels.has(level_id):
		cleared_levels.append(level_id)
	var level: LevelDef = GameData.get_level(level_id)
	if level != null and not level.unlock_sticker.is_empty():
		var sticker_id: String = level.unlock_sticker
		if GameData.get_sticker(sticker_id) != null and not unlocked_stickers.has(sticker_id):
			unlocked_stickers.append(sticker_id)
			_last_clear_unlocks.append(sticker_id)
			_emit_sticker_unlocked(sticker_id)
	save_progress()
	progress_changed.emit()
	var result: Array[String] = []
	for id: String in _last_clear_unlocks:
		result.append(id)
	return result

func get_last_clear_unlocks() -> Array[String]:
	var copy: Array[String] = []
	for id: String in _last_clear_unlocks:
		copy.append(id)
	return copy

func get_last_clear_level_id() -> String:
	return _last_clear_level_id

func get_last_loadout() -> Array[String]:
	var copy: Array[String] = []
	for id: String in last_loadout:
		copy.append(id)
	return copy

## 记录上次开局携带的 4 张贴纸（必须恰好 4 张且均已解锁）。
func set_last_loadout(ids: Array) -> bool:
	var normalized: Array[String] = _normalize_loadout(ids)
	if normalized.size() != LOADOUT_SIZE:
		return false
	if last_loadout == normalized:
		return true
	last_loadout = normalized
	save_progress()
	return true

func set_tutorial_seen() -> void:
	if tutorial_seen:
		return
	tutorial_seen = true
	save_progress()

func _on_campaign_level_cleared(level_id: String) -> void:
	mark_level_cleared(level_id)

func _sync_loadout_to_run_state() -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("apply_saved_loadout"):
		run_state.call("apply_saved_loadout", _normalize_loadout(last_loadout))

func set_last_character(id: String) -> bool:
	if not CharacterCatalog.is_valid_id(id):
		return false
	last_character = id
	save_progress()
	_sync_character_to_run_state()
	return true

func get_last_character() -> String:
	return last_character

func _sync_character_to_run_state() -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("apply_saved_character"):
		run_state.call("apply_saved_character", last_character)

func _normalize_loadout(ids: Array) -> Array[String]:
	var result: Array[String] = []
	for item: Variant in ids:
		var id: String = str(item)
		if result.has(id):
			continue
		if not is_sticker_unlocked(id):
			continue
		if GameData.get_sticker(id) == null:
			continue
		result.append(id)
		if result.size() >= LOADOUT_SIZE:
			break
	for fallback: String in DEFAULT_LOADOUT:
		if result.size() >= LOADOUT_SIZE:
			break
		if not result.has(fallback) and is_sticker_unlocked(fallback):
			result.append(fallback)
	for fallback: String in unlocked_stickers:
		if result.size() >= LOADOUT_SIZE:
			break
		if not result.has(fallback):
			result.append(fallback)
	return result

func _emit_sticker_unlocked(sticker_id: String) -> void:
	sticker_unlocked.emit(sticker_id)
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node != null and events_node.has_signal("sticker_unlocked"):
		events_node.emit_signal("sticker_unlocked", sticker_id)

func _to_string_array(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			var text: String = str(item)
			if not text.is_empty() and not result.has(text):
				result.append(text)
	return result

func _to_plain_array(typed: Array[String]) -> Array:
	var result: Array = []
	for item: String in typed:
		result.append(item)
	return result
