class_name UpgradePool
extends RefCounted
## 升级抽取池：从 res://resources/upgrades/ 加载所有 UpgradeDef。
## 按权重无放回抽取 3 个不重复升级，并支持排除已拥有的一次性升级。
## 一次性判定：优先看资源上的 repeatable / one_shot 可选属性，否则 kind == "one_shot"
## 或稀有度为 page_rule 的视为一次性；stackable 类型默认可重复出现（仍可用 exclude_ids 显式排除）。

const UPGRADE_DIR: String = "res://resources/upgrades"
const DEFAULT_DRAW_COUNT: int = 3

var owned_one_shot_ids: Array[String] = []
var owned_counts: Dictionary = {}

var rng: RandomNumberGenerator
var _by_id: Dictionary = {}
var _ordered_ids: Array[String] = []

func _init() -> void:
	rng = RandomNumberGenerator.new()
	rng.randomize()
	reload()
	_sync_owned_from_run_state()

func reload() -> void:
	_by_id.clear()
	_ordered_ids.clear()
	var file_names: PackedStringArray = DirAccess.get_files_at(UPGRADE_DIR)
	file_names.sort()
	for raw_file_name: String in file_names:
		var file_name: String = raw_file_name
		if file_name.ends_with(".remap"):
			file_name = file_name.trim_suffix(".remap")
		if not file_name.ends_with(".tres"):
			continue
		var resource_path: String = UPGRADE_DIR.path_join(file_name)
		if not ResourceLoader.exists(resource_path):
			continue
		var resource: Resource = ResourceLoader.load(resource_path) as Resource
		if not (resource is UpgradeDef):
			continue
		var upgrade_def: UpgradeDef = resource as UpgradeDef
		if upgrade_def.id.is_empty():
			push_warning("升级资源缺少 id，已跳过：%s" % resource_path)
			continue
		if _by_id.has(upgrade_def.id):
			push_warning("发现重复升级 id，已跳过后者：%s (%s)" % [upgrade_def.id, resource_path])
			continue
		_by_id[upgrade_def.id] = upgrade_def
		_ordered_ids.append(upgrade_def.id)
	_ordered_ids.sort()

func get_all() -> Array[UpgradeDef]:
	var result: Array[UpgradeDef] = []
	for id: String in _ordered_ids:
		var upgrade_def: UpgradeDef = _by_id[id] as UpgradeDef
		if upgrade_def != null:
			result.append(upgrade_def)
	return result

func get_upgrade(id: String) -> UpgradeDef:
	return _by_id.get(id, null) as UpgradeDef

func size() -> int:
	return _ordered_ids.size()

func set_seed(value: int) -> void:
	rng.seed = value

func is_one_shot(upgrade: UpgradeDef) -> bool:
	if upgrade == null:
		return false
	var repeatable_flag: Variant = upgrade.get("repeatable")
	if repeatable_flag is bool:
		return not bool(repeatable_flag)
	var one_shot_flag: Variant = upgrade.get("one_shot")
	if one_shot_flag is bool:
		return bool(one_shot_flag)
	if upgrade.kind == UpgradeDef.KIND_ONE_SHOT or upgrade.kind == "page_rule":
		return true
	return upgrade.get_normalized_rarity() == UpgradeDef.RARITY_PAGE_RULE

func is_owned(upgrade_id: String) -> bool:
	if owned_counts.has(upgrade_id):
		return true
	return _run_state_owned_map().has(upgrade_id)

func mark_owned(upgrade_or_id: Variant) -> void:
	var upgrade_id: String = ""
	if upgrade_or_id is UpgradeDef:
		upgrade_id = (upgrade_or_id as UpgradeDef).id
	elif upgrade_or_id is String:
		upgrade_id = String(upgrade_or_id)
	if upgrade_id.is_empty():
		return

	var count_before: int = int(owned_counts.get(upgrade_id, 0))
	owned_counts[upgrade_id] = count_before + 1

	var def: UpgradeDef = get_upgrade(upgrade_id)
	if (def == null or is_one_shot(def)) and not owned_one_shot_ids.has(upgrade_id):
		owned_one_shot_ids.append(upgrade_id)

	_record_owned_on_run_state(upgrade_id)

func reset_owned() -> void:
	owned_one_shot_ids.clear()
	owned_counts.clear()
	var run_state: Node = _get_run_state()
	if run_state != null:
		if "owned_upgrades" in run_state:
			run_state.set("owned_upgrades", [])
		elif run_state.has_meta("owned_upgrades"):
			run_state.remove_meta("owned_upgrades")

func is_excluded(upgrade: UpgradeDef, exclude_ids: Array = []) -> bool:
	if upgrade == null or upgrade.id.is_empty():
		return true
	if exclude_ids.has(upgrade.id):
		return true
	if is_one_shot(upgrade):
		if owned_one_shot_ids.has(upgrade.id):
			return true
		if _run_state_owned_map().has(upgrade.id):
			return true
	return false

func draw(count: int = DEFAULT_DRAW_COUNT, exclude_ids: Array = []) -> Array[UpgradeDef]:
	var candidates: Array[UpgradeDef] = []
	for id: String in _ordered_ids:
		var def: UpgradeDef = _by_id[id] as UpgradeDef
		if def == null or def.weight <= 0.0:
			continue
		if is_excluded(def, exclude_ids):
			continue
		candidates.append(def)

	var result: Array[UpgradeDef] = []
	var remaining: Array[UpgradeDef] = candidates.duplicate()
	while result.size() < count and not remaining.is_empty():
		var total_weight: float = 0.0
		for item: UpgradeDef in remaining:
			total_weight += maxf(0.0, item.weight)
		var picked_index: int = 0
		if total_weight > 0.0:
			var roll_value: float = rng.randf() * total_weight
			for i: int in range(remaining.size()):
				roll_value -= maxf(0.0, remaining[i].weight)
				if roll_value <= 0.0:
					picked_index = i
					break
		else:
			picked_index = rng.randi_range(0, remaining.size() - 1)
		result.append(remaining[picked_index])
		remaining.remove_at(picked_index)
	return result

func draw_three(exclude_ids: Array = []) -> Array[UpgradeDef]:
	return draw(DEFAULT_DRAW_COUNT, exclude_ids)

func roll(count: int = DEFAULT_DRAW_COUNT, exclude_ids: Array = []) -> Array[UpgradeDef]:
	return draw(count, exclude_ids)

func _sync_owned_from_run_state() -> void:
	var run_state: Node = _get_run_state()
	if run_state == null:
		return
	var raw: Variant = null
	if "owned_upgrades" in run_state:
		raw = run_state.get("owned_upgrades")
	elif run_state.has_meta("owned_upgrades"):
		raw = run_state.get_meta("owned_upgrades")
	if raw is Array:
		for item: Variant in raw as Array:
			var id_text: String = _extract_id_string(item)
			if id_text.is_empty():
				continue
			var def: UpgradeDef = get_upgrade(id_text)
			if def != null and is_one_shot(def) and not owned_one_shot_ids.has(id_text):
				owned_one_shot_ids.append(id_text)
	elif raw is Dictionary:
		for key: Variant in (raw as Dictionary).keys():
			var id_text: String = _extract_id_string(key)
			if id_text.is_empty():
				continue
			var def: UpgradeDef = get_upgrade(id_text)
			if def != null and is_one_shot(def) and not owned_one_shot_ids.has(id_text):
				owned_one_shot_ids.append(id_text)

func _run_state_owned_map() -> Dictionary:
	var result: Dictionary = {}
	var run_state: Node = _get_run_state()
	if run_state == null:
		return result
	var sources: Array = []
	if "owned_upgrades" in run_state:
		sources.append(run_state.get("owned_upgrades"))
	if run_state.has_meta("owned_upgrades"):
		sources.append(run_state.get_meta("owned_upgrades"))
	for source: Variant in sources:
		if source is Array:
			for item: Variant in source as Array:
				var id_text: String = _extract_id_string(item)
				if not id_text.is_empty():
					result[id_text] = true
		elif source is Dictionary:
			for key: Variant in (source as Dictionary).keys():
				var id_text: String = _extract_id_string(key)
				if not id_text.is_empty():
					result[id_text] = true
	return result

func _record_owned_on_run_state(upgrade_id: String) -> void:
	var run_state: Node = _get_run_state()
	if run_state == null:
		return
	if "owned_upgrades" in run_state:
		var current: Variant = run_state.get("owned_upgrades")
		if current is Array:
			var arr: Array = (current as Array).duplicate()
			if not arr.has(upgrade_id):
				arr.append(upgrade_id)
			run_state.set("owned_upgrades", arr)
	else:
		var meta_arr: Array = []
		if run_state.has_meta("owned_upgrades") and run_state.get_meta("owned_upgrades") is Array:
			meta_arr = (run_state.get_meta("owned_upgrades") as Array).duplicate()
		if not meta_arr.has(upgrade_id):
			meta_arr.append(upgrade_id)
		run_state.set_meta("owned_upgrades", meta_arr)

func _extract_id_string(item: Variant) -> String:
	if item is String:
		return String(item)
	if item is UpgradeDef:
		return (item as UpgradeDef).id
	if item is Dictionary and (item as Dictionary).has("id"):
		return str((item as Dictionary)["id"])
	return ""

func _get_run_state() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(^"/root/RunState")
