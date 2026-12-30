extends Node
## 游戏入口：开始页面（闯关 / 无限模式分流）/ 关卡选择 / 贴纸自选 / 新手引导 / 战斗 / 三选一 / 暂停 / 通关 / 失败界面总控。

const PauseMenuScene: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const StartMenuScene: PackedScene = preload("res://scenes/ui/start_menu.tscn")
const StickerCodexScene: PackedScene = preload("res://scenes/ui/sticker_codex.tscn")
const LevelSelectScene: PackedScene = preload("res://scenes/ui/level_select.tscn")
const LoadoutSelectScene: PackedScene = preload("res://scenes/ui/loadout_select.tscn")
const CharacterSelectScene: PackedScene = preload("res://scenes/ui/character_select.tscn")
const TutorialGuideScene: PackedScene = preload("res://scenes/ui/tutorial_guide.tscn")
const RoomScene: PackedScene = preload("res://scenes/room/room.tscn")
const SKIP_START_MENU_META: String = "sticker_hero_skip_start_menu_once"
const MODE_ENDLESS: String = "endless"
const MODE_CAMPAIGN: String = "campaign"

## 打击感反馈（阶段③）：命中顿帧（真实时钟计时，仅窗口模式启用）+ 分级震屏 + 冲击星。
const HITSTOP_DURATION_MS: int = 30
const HITSTOP_HEAVY_MS: int = 46
const HITSTOP_COOLDOWN_MS: int = 140
const HITSTOP_TIME_SCALE: float = 0.08

@export var show_start_menu_on_ready: bool = true

const COMBO_TITLES: Dictionary = {
	"fire_x3": "火焰三连！连环爆炸 + 灼烧",
	"tape_x3": "胶带三连！定身并传染周围",
	"spike_x3": "尖刺三连！破甲，受伤 +50%",
	"staple_x3": "订书钉三连！钉死并重创",
	"magnet_x3": "磁铁三连！聚怪并爆破",
	"fire_tape": "火胶组合！粘住并灼烧",
	"spike_tape": "刺胶组合！定身并破甲",
	"heavy": "重物压顶！击退 + 眩晕",
}

var room_manager: Node = null
var ui_layer: CanvasLayer = null
var hud: Control = null
var sticker_choice: Control = null

var _pause_menu: Control = null
var _start_menu: Control = null
var _codex: Control = null
var _level_select: Control = null
var _loadout_select: Control = null
var _character_select: Control = null
var _character_select_from: String = "start"
var _pending_sticker_draft: Array = []
var _tutorial: Control = null
var _on_start_page: bool = false
var _codex_from: String = "start"
var _game_over_panel: Control = null
var _game_over_stats_label: Label = null
var _game_over_open: bool = false
var _clear_panel: Control = null
var _clear_stats_label: Label = null
var _clear_next_button: Button = null
var _clear_open: bool = false
var _last_cleared_level_id: String = ""
var _pending_mode: String = "endless"
var _pending_level_id: String = ""
var _run_time_seconds: float = 0.0
var _shake_time: float = 0.0
var _shake_strength: float = 0.0
var _fx_items: Array[Dictionary] = []
var _fx_root: Node2D = null
var _events: Node = null
var _hitstop_until_ms: int = 0
var _hitstop_last_ms: int = -100000
var _hitstop_active: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	room_manager = get_node_or_null("RoomManager")
	ui_layer = get_node_or_null("UILayer") as CanvasLayer
	if ui_layer != null:
		ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	hud = get_node_or_null("UILayer/HUD") as Control
	sticker_choice = get_node_or_null("UILayer/StickerChoice") as Control

	_pause_menu = PauseMenuScene.instantiate() as Control
	ui_layer.add_child(_pause_menu)
	_pause_menu.visible = false
	(_pause_menu.get_node("Card/Margin/VBox/ResumeButton") as Button).pressed.connect(_resume_game)
	(_pause_menu.get_node("Card/Margin/VBox/RestartButton") as Button).pressed.connect(restart_run)
	var codex_pause_btn: Button = _pause_menu.get_node_or_null("Card/Margin/VBox/CodexButton") as Button
	if codex_pause_btn != null:
		codex_pause_btn.pressed.connect(_open_codex_from_pause)
	var menu_pause_btn: Button = _pause_menu.get_node_or_null("Card/Margin/VBox/MainMenuButton") as Button
	if menu_pause_btn != null:
		menu_pause_btn.pressed.connect(_enter_start_page)
	var quit_btn: Button = _pause_menu.get_node_or_null("Card/Margin/VBox/QuitButton") as Button
	if quit_btn != null:
		quit_btn.pressed.connect(func() -> void: get_tree().quit())

	_build_game_over_ui()
	_build_clear_ui()

	_start_menu = StartMenuScene.instantiate() as Control
	ui_layer.add_child(_start_menu)
	_start_menu.visible = false
	_start_menu.connect("campaign_requested", Callable(self, "_open_level_select"))
	_start_menu.connect("endless_requested", Callable(self, "_on_endless_requested"))
	_start_menu.connect("codex_requested", Callable(self, "_open_codex_from_start"))
	_start_menu.connect("quit_requested", func() -> void: get_tree().quit())
	if _start_menu.has_signal("character_select_requested"):
		_start_menu.connect("character_select_requested", Callable(self, "_on_start_character_select_requested"))

	_level_select = LevelSelectScene.instantiate() as Control
	ui_layer.add_child(_level_select)
	_level_select.visible = false
	_level_select.connect("level_chosen", Callable(self, "_on_level_chosen"))
	_level_select.connect("back_requested", Callable(self, "_enter_start_page"))

	_loadout_select = LoadoutSelectScene.instantiate() as Control
	ui_layer.add_child(_loadout_select)
	_loadout_select.visible = false
	_loadout_select.connect("confirmed", Callable(self, "_on_loadout_confirmed"))
	_loadout_select.connect("back_requested", Callable(self, "_on_loadout_back"))
	if _loadout_select.has_signal("change_character_requested"):
		_loadout_select.connect("change_character_requested", Callable(self, "_on_loadout_change_character_requested"))

	_character_select = CharacterSelectScene.instantiate() as Control
	ui_layer.add_child(_character_select)
	_character_select.visible = false
	_character_select.connect("confirmed", Callable(self, "_on_character_select_confirmed"))
	_character_select.connect("back_requested", Callable(self, "_on_character_select_back"))

	_codex = StickerCodexScene.instantiate() as Control
	ui_layer.add_child(_codex)
	_codex.visible = false
	_codex.connect("closed", Callable(self, "_on_codex_closed"))

	_tutorial = TutorialGuideScene.instantiate() as Control
	ui_layer.add_child(_tutorial)
	_tutorial.visible = false
	_tutorial.connect("tutorial_finished", Callable(self, "_on_tutorial_finished"))

	_connect_events()

	if room_manager is Node2D:
		_fx_root = Node2D.new()
		_fx_root.name = "WorldFX"
		_fx_root.process_mode = Node.PROCESS_MODE_PAUSABLE
		(room_manager as Node2D).add_child(_fx_root)

	get_tree().paused = false
	if _should_skip_start_menu():
		start_game_from_menu()
	else:
		_enter_start_page()

func is_on_start_page() -> bool:
	return _on_start_page

func _should_skip_start_menu() -> bool:
	var tree_root: Window = get_tree().root if get_tree() != null else null
	if tree_root != null and tree_root.has_meta(SKIP_START_MENU_META):
		tree_root.remove_meta(SKIP_START_MENU_META)
		return true
	if OS.get_cmdline_user_args().has("--no-start-menu"):
		return true
	return not show_start_menu_on_ready

func _process(delta: float) -> void:
	_update_hitstop()
	if get_tree().paused:
		return
	if not _game_over_open and not _clear_open:
		_run_time_seconds += delta
	_update_fx(delta)
	_update_shake(delta)

func _unhandled_input(event: InputEvent) -> void:
	if _tutorial != null and bool(_tutorial.call("is_modal_open")):
		return
	if _codex != null and _codex.visible:
		return
	if _clear_open:
		if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_R:
			_on_clear_replay_pressed()
			get_viewport().set_input_as_handled()
		return
	if _on_start_page:
		return
	if sticker_choice != null and bool(sticker_choice.get("is_open")):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.keycode == KEY_ESCAPE:
			if _game_over_open:
				return
			if is_instance_valid(_help_open()) and bool(_help_open().call("is_help_visible")):
				_help_open().call("toggle_help")
			elif get_tree().paused:
				_resume_game()
			else:
				_pause_game()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_H:
			if not _game_over_open and not get_tree().paused and hud != null and hud.has_method("toggle_help"):
				hud.call("toggle_help")
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_R and _game_over_open:
			restart_run()
			get_viewport().set_input_as_handled()

func _help_open() -> Node:
	return hud

func _is_tutorial_modal() -> bool:
	return _tutorial != null and bool(_tutorial.call("is_modal_open"))

func _pause_game() -> void:
	if _on_start_page or _game_over_open or _clear_open or _is_tutorial_modal() or (sticker_choice != null and bool(sticker_choice.get("is_open"))):
		return
	get_tree().paused = true
	(_pause_menu.get_node("Card/Margin/VBox/Title") as Label).text = "已暂停"
	(_pause_menu.get_node("Card/Margin/VBox/ResumeButton") as Button).visible = true
	_pause_menu.visible = true

func _resume_game() -> void:
	if _on_start_page or _game_over_open or _clear_open or _is_tutorial_modal() or (sticker_choice != null and bool(sticker_choice.get("is_open"))):
		return
	get_tree().paused = false
	_pause_menu.visible = false

func _enter_start_page() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_until_ms = 0
	_on_start_page = true
	_game_over_open = false
	_clear_open = false
	_codex_from = "start"
	_pending_mode = MODE_ENDLESS
	_pending_level_id = ""
	_last_cleared_level_id = ""
	if _pause_menu != null:
		_pause_menu.visible = false
	if _game_over_panel != null:
		_game_over_panel.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _codex != null:
		_codex.visible = false
	if _level_select != null:
		_level_select.visible = false
	if _loadout_select != null:
		_loadout_select.visible = false
	if _character_select != null:
		_character_select.visible = false
	if _tutorial != null and _tutorial.has_method("hide_all"):
		_tutorial.call("hide_all")
	if sticker_choice != null and sticker_choice.has_method("close_without_choice"):
		sticker_choice.call("close_without_choice")
	if room_manager != null:
		if bool(room_manager.get("run_active")) and room_manager.has_method("end_run"):
			room_manager.call("end_run", "main_menu")
		room_manager.set("run_active", false)
		room_manager.set("room_state", 0)
		room_manager.set("current_page", 1)
		room_manager.set("room_in_page", 1)
	_clear_fx()
	_reset_room_manager_position()
	_rebuild_clean_room()
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("reset_run"):
		run_state.call("reset_run")
	if hud != null:
		if hud.has_method("is_help_visible") and bool(hud.call("is_help_visible")):
			hud.call("toggle_help")
		hud.visible = false
	if _start_menu != null:
		_start_menu.visible = true
		_start_menu.call("show_menu")
	get_tree().paused = true

## 开始页「无限模式」：先进入贴纸自选（4 张），确认后直接开局。
func _on_endless_requested() -> void:
	_open_loadout_select(MODE_ENDLESS, "")

func _open_level_select() -> void:
	get_tree().paused = true
	_on_start_page = true
	_clear_open = false
	if _start_menu != null:
		_start_menu.visible = false
	if _loadout_select != null:
		_loadout_select.visible = false
	if _character_select != null:
		_character_select.visible = false
	if _codex != null:
		_codex.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _level_select != null and _level_select.has_method("open_select"):
		_level_select.call("open_select")

func _open_loadout_select(mode: String, level_id: String) -> void:
	_pending_mode = MODE_CAMPAIGN if mode == MODE_CAMPAIGN else MODE_ENDLESS
	_pending_level_id = level_id if _pending_mode == MODE_CAMPAIGN else ""
	get_tree().paused = true
	_on_start_page = true
	_clear_open = false
	if _start_menu != null:
		_start_menu.visible = false
	if _level_select != null:
		_level_select.visible = false
	if _codex != null:
		_codex.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _loadout_select != null and _loadout_select.has_method("open_select"):
		if _character_select != null:
			_character_select.visible = false
		_loadout_select.call("open_select", [])

func _on_level_chosen(level_id: String) -> void:
	_open_loadout_select(MODE_CAMPAIGN, level_id)

func _on_loadout_confirmed(loadout: Array) -> void:
	_start_game_with_loadout(_pending_mode, _pending_level_id, loadout)

func _on_loadout_back() -> void:
	if _pending_mode == MODE_CAMPAIGN:
		_open_level_select()
	else:
		_enter_start_page()

func _on_start_character_select_requested() -> void:
	_character_select_from = "start"
	_open_character_select_page()

func _on_loadout_change_character_requested() -> void:
	_character_select_from = "loadout"
	_pending_sticker_draft = []
	if _loadout_select != null and _loadout_select.has_method("get_selected"):
		_pending_sticker_draft = (_loadout_select.call("get_selected") as Array).duplicate()
		_loadout_select.visible = false
	_open_character_select_page()

func _open_character_select_page() -> void:
	get_tree().paused = true
	_on_start_page = true
	_clear_open = false
	if _start_menu != null:
		_start_menu.visible = false
	if _level_select != null:
		_level_select.visible = false
	if _codex != null:
		_codex.visible = false
	if _loadout_select != null:
		_loadout_select.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _character_select != null and _character_select.has_method("open_select"):
		_character_select.call("open_select", "")

func _on_character_select_confirmed(id: String) -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var progress: Node = get_node_or_null(^"/root/Progress")
	if run_state != null and run_state.has_method("set_character"):
		run_state.call("set_character", id)
	if progress != null and progress.has_method("set_last_character"):
		progress.call("set_last_character", id)
	_return_from_character_select()

func _on_character_select_back() -> void:
	_return_from_character_select()

func _return_from_character_select() -> void:
	if _character_select != null:
		_character_select.visible = false
	if _character_select_from == "loadout" and _loadout_select != null:
		_on_start_page = true
		get_tree().paused = true
		_loadout_select.visible = true
		if _loadout_select.has_method("open_select"):
			_loadout_select.call("open_select", _pending_sticker_draft.duplicate())
			# 即使草稿不足 4 张或为空也精确还原，不自动补存档里的旧选择。
			if _loadout_select.has_method("clear_selection") and _loadout_select.has_method("toggle_sticker"):
				_loadout_select.call("clear_selection")
				for item: Variant in _pending_sticker_draft:
					_loadout_select.call("toggle_sticker", str(item))
		if _loadout_select.has_method("refresh_character_bar"):
			_loadout_select.call("refresh_character_bar")
	else:
		_sync_background_player_character()
		_enter_start_page()

func _sync_background_player_character() -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state == null or not run_state.has_method("get_character_id"):
		return
	var cid: String = str(run_state.call("get_character_id"))
	for node: Node in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(node) and node.has_method("apply_character"):
			node.call("apply_character", cid, true)

## 跳过开始页直接开局（--no-start-menu / 重开本局）：按 RunState 中保留的模式、关卡与 loadout 恢复。
func start_game_from_menu() -> void:
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var mode: String = MODE_ENDLESS
	var level_id: String = ""
	var loadout: Array = []
	if run_state != null:
		mode = str(run_state.get("game_mode"))
		level_id = str(run_state.get("campaign_level_id"))
		if run_state.has_method("get_loadout"):
			loadout = run_state.call("get_loadout") as Array
	if mode == MODE_CAMPAIGN and _get_level_def(level_id) == null:
		mode = MODE_ENDLESS
		level_id = ""
	_start_game_with_loadout(mode, level_id, loadout)

func _start_game_with_loadout(mode: String, level_id: String, loadout: Array, allow_tutorial: bool = true) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_until_ms = 0
	_on_start_page = false
	_game_over_open = false
	_clear_open = false
	_run_time_seconds = 0.0
	_pending_mode = MODE_CAMPAIGN if mode == MODE_CAMPAIGN else MODE_ENDLESS
	_pending_level_id = level_id if _pending_mode == MODE_CAMPAIGN else ""
	_hide_all_menus()
	if _tutorial != null and _tutorial.has_method("hide_all"):
		_tutorial.call("hide_all")
	if hud != null:
		if hud.has_method("is_help_visible") and bool(hud.call("is_help_visible")):
			hud.call("toggle_help")
		hud.visible = true
	_clear_fx()
	_reset_room_manager_position()
	_rebuild_clean_room()

	var run_state: Node = get_node_or_null(^"/root/RunState")
	var progress: Node = get_node_or_null(^"/root/Progress")
	var applied_loadout: Array = loadout.duplicate()
	if run_state != null:
		if run_state.has_method("set_game_mode"):
			run_state.call("set_game_mode", _pending_mode, _pending_level_id)
		if run_state.has_method("set_loadout"):
			if not bool(run_state.call("set_loadout", applied_loadout)):
				applied_loadout = run_state.call("get_loadout") as Array
		if run_state.has_method("reset_run"):
			run_state.call("reset_run")
	if progress != null and progress.has_method("set_last_loadout"):
		progress.call("set_last_loadout", applied_loadout)

	var started_campaign: bool = false
	if room_manager != null:
		room_manager.set("current_page", 1)
		room_manager.set("room_in_page", 1)
		if _pending_mode == MODE_CAMPAIGN and room_manager.has_method("start_campaign_level"):
			started_campaign = bool(room_manager.call("start_campaign_level", _pending_level_id))
		if not started_campaign:
			if room_manager.has_method("start_endless"):
				room_manager.call("start_endless")
			else:
				room_manager.call("start_run", 1)

	if hud != null and hud.has_method("show_notice"):
		hud.call("show_notice", "按 U I O P 贴上贴纸强化自己！K 或长按 J 把贴纸丢向敌人叠满 3 层触发组合", Color(1, 0.98, 0.88))

	# 闯关模式首次进入带引导的关卡（第 1 关）时弹出分步教学卡片并暂停游戏。
	if started_campaign and allow_tutorial:
		var level_def: LevelDef = _get_level_def(_pending_level_id)
		if level_def != null and level_def.tutorial:
			var tutorial_seen: bool = false
			if progress != null:
				tutorial_seen = bool(progress.get("tutorial_seen"))
			if not tutorial_seen and _tutorial != null and _tutorial.has_method("show_tutorial"):
				_tutorial.call("show_tutorial")

func _on_tutorial_finished(_skipped: bool) -> void:
	if _tutorial != null and _tutorial.has_method("start_live_tasks"):
		_tutorial.call("start_live_tasks")
	if hud != null and hud.has_method("show_notice"):
		hud.call("show_notice", "跟着左侧「新手任务」试一试：先按 U 贴一张贴纸，再按 J 拍击敌人！", Color(1, 0.98, 0.88))

func _hide_all_menus() -> void:
	if _start_menu != null:
		_start_menu.visible = false
	if _codex != null:
		_codex.visible = false
	if _pause_menu != null:
		_pause_menu.visible = false
	if _game_over_panel != null:
		_game_over_panel.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _level_select != null:
		_level_select.visible = false
	if _loadout_select != null:
		_loadout_select.visible = false
	if _character_select != null:
		_character_select.visible = false
	if sticker_choice != null and sticker_choice.has_method("close_without_choice"):
		sticker_choice.call("close_without_choice")

func _get_level_def(level_id: String) -> LevelDef:
	var gd: Node = get_node_or_null(^"/root/GameData")
	if gd == null or not gd.has_method("get_level"):
		return null
	return gd.call("get_level", level_id) as LevelDef

func _get_next_level_def(level_id: String) -> LevelDef:
	var gd: Node = get_node_or_null(^"/root/GameData")
	if gd == null or not gd.has_method("get_next_level"):
		return null
	return gd.call("get_next_level", level_id) as LevelDef

func _rebuild_clean_room() -> void:
	if room_manager == null or not is_instance_valid(room_manager):
		return
	var old_room: Node = room_manager.get("room") as Node
	if old_room != null and is_instance_valid(old_room):
		if old_room.get_parent() != null:
			old_room.get_parent().remove_child(old_room)
		old_room.queue_free()
	var new_room: Node2D = RoomScene.instantiate() as Node2D
	if new_room == null:
		return
	new_room.name = "Room"
	new_room.process_mode = Node.PROCESS_MODE_PAUSABLE
	room_manager.add_child(new_room)
	room_manager.set("room", new_room)

func _open_codex_from_start() -> void:
	_codex_from = "start"
	if _start_menu != null:
		_start_menu.visible = false
	if _codex != null and _codex.has_method("open_codex"):
		_codex.call("open_codex")
	get_tree().paused = true

func _open_codex_from_pause() -> void:
	if _on_start_page or _game_over_open or _clear_open or _is_tutorial_modal() or (sticker_choice != null and bool(sticker_choice.get("is_open"))):
		return
	_codex_from = "pause"
	_pause_menu.visible = false
	if _codex != null and _codex.has_method("open_codex"):
		_codex.call("open_codex")
	get_tree().paused = true

func _on_codex_closed() -> void:
	if _codex_from == "pause" and not _on_start_page and not _game_over_open and not _clear_open:
		if _pause_menu != null:
			_pause_menu.visible = true
		get_tree().paused = true
	elif _codex_from == "start":
		_on_start_page = true
		if _start_menu != null:
			_start_menu.call("show_menu")
		get_tree().paused = true

func restart_run() -> void:
	get_tree().root.set_meta(SKIP_START_MENU_META, true)
	get_tree().paused = false
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_until_ms = 0
	_on_start_page = false
	_game_over_open = false
	_clear_open = false
	if _pause_menu != null:
		_pause_menu.visible = false
	if _game_over_panel != null:
		_game_over_panel.visible = false
	if _clear_panel != null:
		_clear_panel.visible = false
	if _codex != null:
		_codex.visible = false
	if sticker_choice != null and sticker_choice.has_method("close_without_choice"):
		sticker_choice.call("close_without_choice")
	if _tutorial != null and _tutorial.has_method("hide_all"):
		_tutorial.call("hide_all")
	_clear_fx()
	_reset_room_manager_position()
	var run_state: Node = get_node_or_null(^"/root/RunState")
	if run_state != null and run_state.has_method("reset_run"):
		run_state.call("reset_run")
	_restart_scene_deferred.call_deferred()

func _restart_scene_deferred() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	tree.paused = false
	if tree.current_scene != null:
		tree.reload_current_scene()
	else:
		# 兜底：非标准场景启动（如无头测试直接 add_child 挂载）时原地重建本场景实例。
		var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
		if packed != null:
			var next_main: Node = packed.instantiate()
			tree.root.add_child(next_main)
			tree.current_scene = next_main
		queue_free()

func _connect_events() -> void:
	_events = get_node_or_null(^"/root/Events")
	if _events == null:
		return
	_connect_ev("player_died", Callable(self, "_on_player_died"))
	_connect_ev("game_over", Callable(self, "_on_game_over"))
	_connect_ev("damage_dealt", Callable(self, "_on_damage_dealt"))
	_connect_ev("hit_impact", Callable(self, "_on_hit_impact"))
	_connect_ev("combo_triggered", Callable(self, "_on_combo_triggered"))
	_connect_ev("sticker_attached", Callable(self, "_on_sticker_attached"))
	_connect_ev("sticker_peeled", Callable(self, "_on_sticker_peeled"))
	_connect_ev("player_hurt", Callable(self, "_on_player_hurt"))
	_connect_ev("boss_phase_changed", Callable(self, "_on_boss_phase_changed"))
	_connect_ev("page_cleared", Callable(self, "_on_page_cleared"))
	_connect_ev("upgrade_applied", Callable(self, "_on_upgrade_applied"))
	_connect_ev("notice_requested", Callable(self, "_on_notice_requested"))
	_connect_ev("campaign_level_cleared", Callable(self, "_on_campaign_level_cleared"))

func _connect_ev(signal_name: String, cb: Callable) -> void:
	if _events.has_signal(signal_name) and not _events.is_connected(signal_name, cb):
		_events.connect(signal_name, cb)

func _on_player_died() -> void:
	_trigger_game_over()

func _on_game_over() -> void:
	_trigger_game_over()

func _trigger_game_over() -> void:
	if _game_over_open or _on_start_page or _clear_open:
		return
	_game_over_open = true
	_show_game_over_after_delay.call_deferred()

func _show_game_over_after_delay() -> void:
	await get_tree().create_timer(0.65, true, false).timeout
	if not _game_over_open or _on_start_page or _clear_open:
		return
	get_tree().paused = true
	if _pause_menu != null:
		_pause_menu.visible = false
	if _tutorial != null and _tutorial.has_method("stop_live_tasks"):
		_tutorial.call("stop_live_tasks")
	if _game_over_panel != null:
		_game_over_panel.visible = true
		var run_state: Node = get_node_or_null(^"/root/RunState")
		var kills: int = int(run_state.get("kills")) if run_state != null else 0
		var page_num: int = int(run_state.get("current_page")) if run_state != null else 1
		var room_num: int = int(room_manager.get("room_in_page")) if room_manager != null else 1
		var place_text: String = "倒在第 %d 页 · 第 %d 房" % [page_num, room_num]
		if run_state != null and str(run_state.get("game_mode")) == MODE_CAMPAIGN:
			var lv: LevelDef = _get_level_def(str(run_state.get("campaign_level_id")))
			if lv != null:
				place_text = "倒在「%s」第 %d 页 · 第 %d 房" % [lv.display_name, page_num, room_num]
		_game_over_stats_label.text = "%s\n击杀敌人：%d 只 · 存活时间：%d 秒\n\n小提示：先贴的在底层给被动、后贴的在顶层给主动；按 E 可撕出顶层甩向敌人！" % [place_text, kills, int(_run_time_seconds)]

func _on_campaign_level_cleared(level_id: String) -> void:
	if _clear_open or _game_over_open or _on_start_page:
		return
	_clear_open = true
	_last_cleared_level_id = level_id
	_show_clear_panel_after_delay.call_deferred()

func _show_clear_panel_after_delay() -> void:
	await get_tree().create_timer(0.55, true, false).timeout
	if not _clear_open or _on_start_page:
		return
	get_tree().paused = true
	if _pause_menu != null:
		_pause_menu.visible = false
	if _game_over_panel != null:
		_game_over_panel.visible = false
	if _tutorial != null and _tutorial.has_method("stop_live_tasks"):
		_tutorial.call("stop_live_tasks")
	_refresh_clear_panel()
	if _clear_panel != null:
		_clear_panel.visible = true

func _refresh_clear_panel() -> void:
	if _clear_stats_label == null:
		return
	var level: LevelDef = _get_level_def(_last_cleared_level_id)
	var title_s: String = level.display_name if level != null else _last_cleared_level_id
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var progress: Node = get_node_or_null(^"/root/Progress")
	var kills: int = int(run_state.get("kills")) if run_state != null else 0
	var unlock_text: String = "本关没有新的贴纸解锁"
	if level != null and level.unlock_sticker.is_empty():
		unlock_text = "挑战关通关！本关无新贴纸奖励，已记录挑战进度。"
	if progress != null and progress.has_method("get_last_clear_unlocks"):
		var unlocks: Array = progress.call("get_last_clear_unlocks") as Array
		if not unlocks.is_empty():
			var names: Array[String] = []
			for item: Variant in unlocks:
				var def: StickerDef = GameData.get_sticker(str(item))
				names.append(def.display_name if def != null else str(item))
			unlock_text = "新解锁贴纸：%s\n已加入贴纸池，下次开局自选时即可携带！" % "、".join(names)
	_clear_stats_label.text = "通关关卡：%s\n用时：%d 秒 · 击杀：%d 只\n\n%s" % [title_s, int(_run_time_seconds), kills, unlock_text]

	var next_level: LevelDef = _get_next_level_def(_last_cleared_level_id)
	var next_unlocked: bool = false
	if next_level != null and progress != null and progress.has_method("is_level_unlocked"):
		next_unlocked = bool(progress.call("is_level_unlocked", next_level.id))
	if _clear_next_button != null:
		if next_level != null and next_unlocked:
			_clear_next_button.text = "继续下一关：%s" % next_level.display_name
		else:
			_clear_next_button.text = "返回关卡选择"

func _on_clear_next_pressed() -> void:
	if not _clear_open:
		return
	var next_level: LevelDef = _get_next_level_def(_last_cleared_level_id)
	var progress: Node = get_node_or_null(^"/root/Progress")
	var next_unlocked: bool = next_level != null and progress != null and bool(progress.call("is_level_unlocked", next_level.id))
	if _clear_panel != null:
		_clear_panel.visible = false
	_clear_open = false
	if next_unlocked:
		_open_loadout_select(MODE_CAMPAIGN, next_level.id)
	else:
		_open_level_select()

func _on_clear_replay_pressed() -> void:
	if not _clear_open:
		return
	var level_id: String = _last_cleared_level_id
	if _clear_panel != null:
		_clear_panel.visible = false
	_clear_open = false
	var run_state: Node = get_node_or_null(^"/root/RunState")
	var loadout: Array = []
	if run_state != null and run_state.has_method("get_loadout"):
		loadout = run_state.call("get_loadout") as Array
	_start_game_with_loadout(MODE_CAMPAIGN, level_id, loadout, false)

func _on_clear_menu_pressed() -> void:
	_clear_open = false
	_enter_start_page()

func _on_damage_dealt(amount: float, world_position: Vector2) -> void:
	if amount < 0.15 or _fx_root == null or not is_instance_valid(_fx_root):
		return
	if _fx_items.size() > 48:
		return
	# 伤害数字按量级分级：小数字（灼烧跳伤等）淡蓝小号，中数字金黄，大数字橙金更大，并带弹跳缩放。
	var font_size: int = 15
	var font_color: Color = Color(1.0, 0.94, 0.56)
	var pop_scale: float = 1.35
	if amount >= 600.0:
		font_size = 24
		font_color = Color(1.0, 0.6, 0.26)
		pop_scale = 1.75
	elif amount >= 300.0:
		font_size = 20
		font_color = Color(1.0, 0.8, 0.36)
		pop_scale = 1.6
	elif amount >= 150.0:
		font_size = 16
		font_color = Color(1.0, 0.94, 0.56)
		pop_scale = 1.4
	else:
		font_size = 14
		font_color = Color(0.86, 0.94, 1.0)
		pop_scale = 1.25
	var lbl := Label.new()
	lbl.text = ("%d" % int(round(amount))) if absf(amount - round(amount)) < 0.05 else ("%.1f" % amount)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", font_color)
	lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.1, 0.2, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.position = world_position + Vector2(randf_range(-12, 12), -24.0 - float(font_size) * 0.9)
	lbl.size = Vector2(110, 30)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.pivot_offset = lbl.size * 0.5
	lbl.scale = Vector2.ONE * pop_scale
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.z_index = 40
	_fx_root.add_child(lbl)
	var life_s: float = 0.62 if amount >= 300.0 else 0.55
	_fx_items.append({"node": lbl, "vel": Vector2(randf_range(-18, 18), -68.0), "life": life_s, "max_life": life_s, "kind": "label", "pop_scale": pop_scale})

## 打击感反馈：敌人被非持续伤害命中时触发（顿帧 + 分级震屏 + 冲击星）。
func _on_hit_impact(world_position: Vector2, amount: float, heavy: bool) -> void:
	_start_hitstop(HITSTOP_HEAVY_MS if heavy else HITSTOP_DURATION_MS)
	_shake(0.14 if heavy else 0.08, 5.2 if heavy else 2.6)
	if _fx_root == null or not is_instance_valid(_fx_root):
		return
	if _fx_items.size() > 48:
		return
	var star := Polygon2D.new()
	var pts: PackedVector2Array = PackedVector2Array()
	var outer: float = 34.0 if heavy else 24.0
	var inner: float = outer * 0.3
	var rays: int = 8
	for i: int in range(rays * 2):
		var a: float = float(i) * PI / float(rays) - PI * 0.5
		var rr: float = outer if i % 2 == 0 else inner
		pts.append(Vector2.from_angle(a) * rr)
	star.polygon = pts
	star.color = Color(1.0, 0.94, 0.66, 0.96) if heavy else Color(1.0, 0.98, 0.86, 0.92)
	# 外圈细环描边，让冲击星在浅色纸面上更清晰
	star.position = world_position
	star.rotation = randf_range(0.0, PI * 0.5)
	star.z_index = 38
	_fx_root.add_child(star)
	var ring := Line2D.new()
	ring.points = _circle_points(outer * 0.62, 16)
	ring.closed = true
	ring.width = 3.2 if heavy else 2.2
	ring.default_color = Color(1.0, 0.95, 0.72, 0.9) if heavy else Color(1.0, 0.98, 0.86, 0.82)
	ring.position = world_position
	ring.z_index = 37
	_fx_root.add_child(ring)
	var life_s: float = 0.22 if heavy else 0.18
	_fx_items.append({"node": star, "vel": Vector2.ZERO, "life": life_s, "max_life": life_s, "kind": "pop", "pop_from": 0.55, "pop_to": 1.7 if heavy else 1.35, "amount": amount})
	_fx_items.append({"node": ring, "vel": Vector2.ZERO, "life": life_s, "max_life": life_s, "kind": "pop", "pop_from": 0.5, "pop_to": 1.8 if heavy else 1.4, "amount": amount})

func _on_combo_triggered(combo_id: String, world_position: Vector2) -> void:
	var title: String = str(COMBO_TITLES.get(combo_id, "贴纸组合爆发！"))
	if hud != null and hud.has_method("show_big_banner"):
		hud.call("show_big_banner", title, 1.9, Color(1.0, 0.85, 0.35))
	# 组合爆发分级震屏：三连组合最重，重物压顶其次，其余略轻。
	var is_triple: bool = combo_id.ends_with("_x3")
	_shake(0.28 if is_triple else 0.22, 10.0 if is_triple else (8.6 if combo_id == "heavy" else 7.4))
	# 阶段④：每种组合的专属爆发特效（画在敌人之下的 StickerFxLayer 上）。
	var fx_layer: Node = get_tree().get_first_node_in_group("sticker_fx_layer")
	if fx_layer != null and fx_layer.has_method("play"):
		fx_layer.call("play", "combo_" + combo_id, world_position, Vector2.RIGHT)
	if _fx_root == null or not is_instance_valid(_fx_root):
		return
	var ring := Line2D.new()
	ring.points = _circle_points(44.0, 28)
	ring.closed = true
	ring.width = 6.0
	ring.default_color = _combo_color(combo_id)
	ring.position = world_position
	ring.z_index = 35
	_fx_root.add_child(ring)
	_fx_items.append({"node": ring, "vel": Vector2.ZERO, "life": 0.42, "max_life": 0.42, "kind": "ring"})

func _on_sticker_attached(_sticker: Variant, _slot: String) -> void:
	_shake(0.08, 2.2)
	var player_node: Node = get_tree().get_first_node_in_group("player")
	if player_node is Node2D:
		_spawn_burst((player_node as Node2D).global_position, Color(1.0, 0.92, 0.55), 34.0, 0.28)

func _on_sticker_peeled(_sticker: Variant, _slot: String) -> void:
	var player_node: Node = get_tree().get_first_node_in_group("player")
	if player_node is Node2D and _fx_root != null and is_instance_valid(_fx_root):
		var slash := Line2D.new()
		slash.points = PackedVector2Array([Vector2(-22, -14), Vector2(-8, 4), Vector2(2, -10), Vector2(14, 8), Vector2(24, -6)])
		slash.width = 4.0
		slash.default_color = Color(1.0, 0.42, 0.48)
		slash.position = (player_node as Node2D).global_position
		slash.z_index = 36
		_fx_root.add_child(slash)
		_fx_items.append({"node": slash, "vel": Vector2(0, -25), "life": 0.32, "max_life": 0.32, "kind": "fade"})
	_spawn_burst((player_node as Node2D).global_position, Color(1.0, 0.5, 0.55), 40.0, 0.3)

func _on_player_hurt(_amount: float, _hp: float) -> void:
	if hud != null and hud.has_method("flash_hurt"):
		hud.call("flash_hurt")
	_shake(0.18, 5.5)

func _on_boss_phase_changed(new_phase: int, _old_phase: int) -> void:
	var text: String = ""
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(node) and node.has_method("get_phase_number") and node.has_method("get_phase_banner_text"):
			text = str(node.call("get_phase_banner_text", new_phase))
			break
	if text.is_empty():
		text = "Boss 进入第 %d 阶段！" % new_phase
	if hud != null and hud.has_method("show_big_banner"):
		hud.call("show_big_banner", text, 2.4, Color(1.0, 0.55, 0.45))
	_shake(0.35, 8.0)

func _on_page_cleared(page_number: int) -> void:
	if hud != null and hud.has_method("show_big_banner"):
		hud.call("show_big_banner", "翻过第 %d 页！进入新的一页（回复 1 颗心，页面规则已重置）" % page_number, 2.4, Color(0.75, 1.0, 0.68))

func _on_upgrade_applied(_effect_id: String, upgrade: Variant) -> void:
	var name_s: String = "新能力"
	if upgrade is Resource:
		name_s = str((upgrade as Resource).get("display_name"))
	if hud != null and hud.has_method("show_notice"):
		hud.call("show_notice", "已贴上升级：%s" % name_s, Color(0.85, 0.96, 1.0))

func _on_notice_requested(text: String, color: Color) -> void:
	if hud != null and hud.has_method("show_notice"):
		hud.call("show_notice", text, color)

func _spawn_burst(pos: Vector2, col: Color, radius: float, life_s: float) -> void:
	if _fx_root == null or not is_instance_valid(_fx_root):
		return
	var ring := Line2D.new()
	ring.points = _circle_points(radius * 0.5, 20)
	ring.closed = true
	ring.width = 4.0
	ring.default_color = col
	ring.position = pos
	ring.z_index = 35
	_fx_root.add_child(ring)
	_fx_items.append({"node": ring, "vel": Vector2.ZERO, "life": life_s, "max_life": life_s, "kind": "ring"})

func _update_fx(delta: float) -> void:
	for i: int in range(_fx_items.size() - 1, -1, -1):
		var item: Dictionary = _fx_items[i]
		var node: Node = item.get("node") as Node
		if node == null or not is_instance_valid(node):
			_fx_items.remove_at(i)
			continue
		item["life"] = float(item.get("life", 0.0)) - delta
		var ratio: float = clampf(float(item["life"]) / maxf(0.01, float(item["max_life"])), 0.0, 1.0)
		if float(item["life"]) <= 0.0:
			node.queue_free()
			_fx_items.remove_at(i)
			continue
		var kind: String = str(item.get("kind", "label"))
		if node is Node2D and kind == "label":
			var n2: Node2D = node as Node2D
			n2.position += (item["vel"] as Vector2) * delta
			# 伤害数字弹跳：命中瞬间放大后快速回落。
			if item.has("pop_scale"):
				var age: float = float(item["max_life"]) - float(item["life"])
				var pop_s: float = lerpf(float(item["pop_scale"]), 1.0, clampf(age / 0.16, 0.0, 1.0))
				n2.scale = Vector2.ONE * pop_s
		if node is Node2D and kind == "pop":
			var n3: Node2D = node as Node2D
			var age3: float = float(item["max_life"]) - float(item["life"])
			var rise: float = clampf(age3 / maxf(0.01, float(item["max_life"])), 0.0, 1.0)
			n3.scale = Vector2.ONE * lerpf(float(item.get("pop_from", 0.5)), float(item.get("pop_to", 1.4)), ease(rise, 0.35))
			n3.rotation += delta * 5.0
		if kind == "ring":
			var target_scale: float = lerpf(2.4, 0.5, ratio)
			(node as Node2D).scale = Vector2.ONE * target_scale
		if node is CanvasItem:
			(node as CanvasItem).modulate.a = ratio

## 命中顿帧：短暂把时间流速压到 HITSTOP_TIME_SCALE，用真实时钟恢复（只在有渲染窗口时启用，无头测试直接跳过）。
func _start_hitstop(duration_ms: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if get_tree().paused or _on_start_page or _game_over_open or _clear_open:
		return
	var now: int = Time.get_ticks_msec()
	if _hitstop_active:
		# 顿帧进行中：只允许延长到更久，不重复压低。
		_hitstop_until_ms = maxi(_hitstop_until_ms, now + duration_ms)
		return
	if now - _hitstop_last_ms < HITSTOP_COOLDOWN_MS:
		return
	_hitstop_last_ms = now
	_hitstop_until_ms = now + duration_ms
	_hitstop_active = true
	Engine.time_scale = HITSTOP_TIME_SCALE

func _update_hitstop() -> void:
	if not _hitstop_active:
		return
	if get_tree().paused or Time.get_ticks_msec() >= _hitstop_until_ms:
		_end_hitstop()

func _end_hitstop() -> void:
	_hitstop_active = false
	_hitstop_until_ms = 0
	if Engine.time_scale < 1.0:
		Engine.time_scale = 1.0

func is_hitstop_active() -> bool:
	return _hitstop_active

func _shake(duration: float, strength: float) -> void:
	_shake_time = maxf(_shake_time, duration)
	_shake_strength = maxf(_shake_strength, strength)

func _update_shake(delta: float) -> void:
	if room_manager == null or not is_instance_valid(room_manager):
		return
	if _shake_time > 0.0 and not get_tree().paused:
		_shake_time = maxf(0.0, _shake_time - delta)
		var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake_strength * (_shake_time / 0.25 + 0.2)
		(room_manager as Node2D).position = offset
	else:
		_reset_room_manager_position()

func _reset_room_manager_position() -> void:
	if room_manager != null and is_instance_valid(room_manager) and room_manager is Node2D:
		(room_manager as Node2D).position = Vector2.ZERO
	_shake_time = 0.0

func _clear_fx() -> void:
	_end_hitstop()
	for item: Dictionary in _fx_items:
		var node: Node = item.get("node") as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_fx_items.clear()

func _build_game_over_ui() -> void:
	_game_over_panel = Control.new()
	_game_over_panel.name = "GameOverPanel"
	_game_over_panel.theme = load("res://resources/themes/sticker_theme.tres") as Theme
	_game_over_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_over_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_game_over_panel.visible = false
	ui_layer.add_child(_game_over_panel)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.1, 0.08, 0.16, 0.78)
	_game_over_panel.add_child(dim)

	var card := PanelContainer.new()
	card.position = Vector2(390, 122)
	card.size = Vector2(500, 470)
	card.custom_minimum_size = Vector2(500, 470)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.985, 0.95, 1)
	sb.border_color = Color(0.92, 0.36, 0.36, 1)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(18)
	card.add_theme_stylebox_override("panel", sb)
	_game_over_panel.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "贴纸被擦掉了！"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.9, 0.28, 0.3))
	vbox.add_child(title)

	_game_over_stats_label = Label.new()
	_game_over_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_stats_label.add_theme_font_size_override("font_size", 17)
	_game_over_stats_label.add_theme_color_override("font_color", Color(0.2, 0.18, 0.28))
	vbox.add_child(_game_over_stats_label)

	var again_btn := Button.new()
	again_btn.text = "再来一局（R）"
	again_btn.custom_minimum_size = Vector2(0, 50)
	again_btn.pressed.connect(restart_run)
	vbox.add_child(again_btn)

	var menu_btn := Button.new()
	menu_btn.text = "返回主菜单"
	menu_btn.custom_minimum_size = Vector2(0, 46)
	menu_btn.pressed.connect(_enter_start_page)
	vbox.add_child(menu_btn)

	var quit_btn := Button.new()
	quit_btn.text = "退出游戏"
	quit_btn.custom_minimum_size = Vector2(0, 46)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(quit_btn)

func _build_clear_ui() -> void:
	_clear_panel = Control.new()
	_clear_panel.name = "ClearPanel"
	_clear_panel.theme = load("res://resources/themes/sticker_theme.tres") as Theme
	_clear_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clear_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_clear_panel.visible = false
	ui_layer.add_child(_clear_panel)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.1, 0.14, 0.8)
	_clear_panel.add_child(dim)

	var card := PanelContainer.new()
	card.position = Vector2(380, 86)
	card.size = Vector2(520, 540)
	card.custom_minimum_size = Vector2(520, 540)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.985, 0.95, 1)
	sb.border_color = Color(0.2, 0.66, 0.4, 1)
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 5)
	card.add_theme_stylebox_override("panel", sb)
	_clear_panel.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "闯关成功！"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.18, 0.6, 0.36))
	vbox.add_child(title)

	_clear_stats_label = Label.new()
	_clear_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clear_stats_label.add_theme_font_size_override("font_size", 17)
	_clear_stats_label.add_theme_color_override("font_color", Color(0.2, 0.18, 0.28))
	_clear_stats_label.add_theme_constant_override("line_spacing", 4)
	_clear_stats_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_clear_stats_label)

	_clear_next_button = Button.new()
	_clear_next_button.name = "NextLevelButton"
	_clear_next_button.text = "继续下一关"
	_clear_next_button.custom_minimum_size = Vector2(0, 50)
	_clear_next_button.add_theme_font_size_override("font_size", 20)
	_clear_next_button.pressed.connect(_on_clear_next_pressed)
	vbox.add_child(_clear_next_button)

	var replay_btn := Button.new()
	replay_btn.name = "ReplayButton"
	replay_btn.text = "重玩本关（R）"
	replay_btn.custom_minimum_size = Vector2(0, 46)
	replay_btn.add_theme_font_size_override("font_size", 18)
	replay_btn.pressed.connect(_on_clear_replay_pressed)
	vbox.add_child(replay_btn)

	var menu_btn := Button.new()
	menu_btn.name = "MenuButton"
	menu_btn.text = "返回主菜单"
	menu_btn.custom_minimum_size = Vector2(0, 44)
	menu_btn.add_theme_font_size_override("font_size", 18)
	menu_btn.pressed.connect(_on_clear_menu_pressed)
	vbox.add_child(menu_btn)

func _circle_points(radius: float, segments: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments):
		pts.append(Vector2.from_angle(TAU * float(i) / float(segments)) * radius)
	return pts

func _combo_color(combo_id: String) -> Color:
	match combo_id:
		"fire_x3", "fire_tape":
			return Color(1.0, 0.48, 0.26)
		"tape_x3":
			return Color(0.98, 0.82, 0.3)
		"spike_x3", "spike_tape":
			return Color(0.56, 0.86, 0.22)
		"staple_x3":
			return Color(0.32, 0.72, 0.92)
		"magnet_x3":
			return Color(0.95, 0.4, 0.56)
		_:
			return Color(0.75, 0.65, 1.0)
