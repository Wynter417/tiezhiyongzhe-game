extends Node
## 全局贴纸/关卡数据库与输入映射初始化（Autoload: GameData）。
## 启动时加载 res://resources/stickers/ 与 res://resources/levels/ 下所有 .tres，并确保键位已注册到 InputMap。
## 键位约定：WASD 移动、鼠标仅瞄准（左右键不触发任何攻击）、J 拍击（长按投掷）、K 投掷、L 闪避、E 撕出并甩出、
## U I O P 贴当前携带的 4 张贴纸（开局前自选）。

const STICKER_DIR: String = "res://resources/stickers"
const LEVEL_DIR: String = "res://resources/levels"
## 4 个贴纸热键：U I O P（顺序对应本局自选的 4 张贴纸）。
const STICKER_HOTKEY_KEYS: Array[int] = [KEY_U, KEY_I, KEY_O, KEY_P]
## 图鉴与默认排序用的固定贴纸顺序（未列出的贴纸按 id 追加在后）。
const STICKER_ORDER: Array[String] = ["fire", "spike", "tape", "board", "heavy", "dot", "staple", "magnet"]

var _stickers: Dictionary = {}
var _levels: Dictionary = {}
var _level_order: Array[String] = []

func _ready() -> void:
	_load_stickers()
	_load_levels()
	_setup_input_map()

func get_sticker(id: String) -> StickerDef:
	return _stickers.get(id, null) as StickerDef

func get_all_stickers() -> Array[StickerDef]:
	var result: Array[StickerDef] = []
	for id: String in STICKER_ORDER:
		if _stickers.has(id):
			result.append(_stickers[id] as StickerDef)
	for value: Variant in _stickers.values():
		var sticker_def: StickerDef = value as StickerDef
		if sticker_def != null and not result.has(sticker_def):
			result.append(sticker_def)
	return result

func get_level(id: String) -> LevelDef:
	return _levels.get(id, null) as LevelDef

func get_all_levels() -> Array[LevelDef]:
	var result: Array[LevelDef] = []
	for id: String in _level_order:
		if _levels.has(id):
			result.append(_levels[id] as LevelDef)
	return result

func get_next_level(id: String) -> LevelDef:
	var idx: int = _level_order.find(id)
	if idx < 0 or idx + 1 >= _level_order.size():
		return null
	return _levels.get(_level_order[idx + 1], null) as LevelDef

func get_level_index(id: String) -> int:
	return _level_order.find(id) + 1

func _setup_input_map() -> void:
	# 键位映射：统一在启动时注册，保证编辑器运行、独立 exe 与无头测试行为一致。
	# 每次注册先清空该动作已有事件，避免旧键位/鼠标绑定残留；鼠标左右键不绑定任何动作（仅用于瞄准）。
	_bind_keys("move_left", [KEY_A, KEY_LEFT])
	_bind_keys("move_right", [KEY_D, KEY_RIGHT])
	_bind_keys("move_up", [KEY_W, KEY_UP])
	_bind_keys("move_down", [KEY_S, KEY_DOWN])
	_bind_keys("attack", [KEY_J])
	_bind_keys("throw", [KEY_K])
	_bind_keys("dash", [KEY_L])
	_bind_keys("peel", [KEY_E])
	_bind_keys("interact", [KEY_F])
	_bind_keys("help_toggle", [KEY_H])
	for i: int in range(STICKER_HOTKEY_KEYS.size()):
		_bind_keys("attach_%d" % (i + 1), [STICKER_HOTKEY_KEYS[i]])

func _bind_keys(action: String, keycodes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	else:
		InputMap.action_erase_events(action)
	for code: Variant in keycodes:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = int(code)
		InputMap.action_add_event(action, event)

func _load_stickers() -> void:
	_stickers.clear()
	var file_names: PackedStringArray = DirAccess.get_files_at(STICKER_DIR)
	file_names.sort()
	for raw_file_name: String in file_names:
		var file_name: String = raw_file_name
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var resource_path: String = STICKER_DIR.path_join(file_name)
		if not ResourceLoader.exists(resource_path):
			continue
		var resource: Resource = ResourceLoader.load(resource_path) as Resource
		if resource is StickerDef:
			var sticker_def: StickerDef = resource as StickerDef
			if sticker_def.id.is_empty():
				push_warning("贴纸资源缺少 id，已跳过：%s" % resource_path)
				continue
			_stickers[sticker_def.id] = sticker_def
		else:
			push_warning("忽略非 StickerDef 资源：%s" % resource_path)

func _load_levels() -> void:
	_levels.clear()
	_level_order.clear()
	var file_names: PackedStringArray = DirAccess.get_files_at(LEVEL_DIR)
	file_names.sort()
	var loaded: Array[LevelDef] = []
	for raw_file_name: String in file_names:
		var file_name: String = raw_file_name
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var resource_path: String = LEVEL_DIR.path_join(file_name)
		if not ResourceLoader.exists(resource_path):
			continue
		var resource: Resource = ResourceLoader.load(resource_path) as Resource
		if resource is LevelDef:
			var level_def: LevelDef = resource as LevelDef
			if level_def.id.is_empty():
				push_warning("关卡资源缺少 id，已跳过：%s" % resource_path)
				continue
			loaded.append(level_def)
		else:
			push_warning("忽略非 LevelDef 资源：%s" % resource_path)
	loaded.sort_custom(func(a: LevelDef, b: LevelDef) -> bool:
		if a.order == b.order:
			return a.id < b.id
		return a.order < b.order
	)
	for level_def: LevelDef in loaded:
		_levels[level_def.id] = level_def
		_level_order.append(level_def.id)
