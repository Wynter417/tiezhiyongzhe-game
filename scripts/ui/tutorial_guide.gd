class_name TutorialGuide
extends Control
## 闯关模式新手引导：
## 1) 开局分步教学卡片（暂停游戏，讲清槽位、顶层主动 / 底层被动、后进先出、组合与橡皮擦怪），可跳过；
## 2) 结束后在左侧显示不阻挡操作的「新手任务」清单，跟随玩家真实操作逐项打勾。

signal tutorial_finished(skipped: bool)

const INK: Color = Color(0.17, 0.14, 0.24)
const SUB: Color = Color(0.42, 0.39, 0.5)
const BLUE: Color = Color(0.24, 0.58, 0.84)
const CORAL: Color = Color(0.94, 0.36, 0.35)
const GREEN: Color = Color(0.2, 0.62, 0.36)
const ORANGE: Color = Color(0.9, 0.52, 0.2)

const STEP_TITLES: Array[String] = [
	"欢迎来到闯关模式",
	"贴纸有两个槽位：手槽与背槽",
	"核心规则：顶层主动，底层被动",
	"举个例子：火焰 + 尖刺",
	"给敌人叠满 3 层，触发组合",
]

const STEP_BODIES: Array[String] = [
	"你是一张贴在笔记本页上的贴纸，要清空房间、一路击败橡皮擦怪。\n\nWASD 移动 · 鼠标瞄准 · J 拍击（按住 J 超过 0.35 秒自动改为投掷）· K 投掷 · L 闪避 · E 撕出并甩出 · U I O P 贴贴纸。\n鼠标只用来瞄准方向。",
	"贴纸分为两类：\n· 手槽贴纸（火焰、尖刺、点点、订书钉）→ 贴到「手槽」\n· 背槽贴纸（胶带、纸板、重物、磁铁）→ 贴到「背槽」\n\n按 U I O P（或点击底部卡片）花胶水贴一张贴纸。每个槽最多叠 2 层，总共最多 4 层；开局携带哪 4 张，由你在开局前的贴纸自选里决定。",
	"同一个槽里的贴纸会从下往上叠起来：先贴的在下面 = 底层，后贴的在上面 = 顶层。\n\n· 顶层 → 提供「主动技能」：直接强化拍击、投掷或触发护盾。\n· 底层 → 被压住后提供「被动效果」：持续生效，不占主动位。\n\n规则只有一条：只能贴到顶层、只能撕顶层（后进先出）。",
	"手槽先贴火焰（U）→ 再贴尖刺（I）：\n· 尖刺在顶层（主动）：拍击伤害 ×1.5、击退 ×1.45。\n· 火焰被压在底层（被动）：拍击命中依然附带灼烧。\n\n这时按 E 撕下顶层尖刺并甩向敌人：尖刺被甩出造成伤害，火焰回到顶层，拍击又变回火焰拍击。\n反过来先贴尖刺再贴火焰也可以——谁在顶层，谁就提供主动技能。",
	"按 K 投掷、按 E 撕出，或长按 J，把贴纸甩到敌人身上：敌人叠满 3 层会清空并触发组合——\n火焰×3 爆炸灼烧 · 胶带×3 定身传染 · 尖刺×3 破甲 · 订书钉×3 钉死重创 · 磁铁×3 聚怪爆破，含重物还会击退眩晕。\n\n橡皮擦怪会优先擦掉你最厚槽的顶层贴纸；清空房间后记得三选一升级。",
]

const STEP_DEMOS: Array[String] = ["keys", "slots", "layers", "example", "enemy"]

const LIVE_TASK_TEXTS: Array[String] = [
	"按 U / I / O / P 贴一张贴纸",
	"拍击或投掷命中敌人",
	"给敌人累计贴上 2 层贴纸",
	"清空一个房间",
]

const DEMO_BOX_WIDTH: float = 748.0
const DEMO_BOX_HEIGHT: float = 156.0

var _dim: ColorRect = null
var _card: PanelContainer = null
var _step_label: Label = null
var _skip_button: Button = null
var _title_label: Label = null
var _demo_box: Control = null
var _body_label: Label = null
var _prev_button: Button = null
var _next_button: Button = null

var _live_panel: PanelContainer = null
var _live_title: Label = null
var _live_footer: Label = null
var _task_labels: Array[Label] = []
var _task_done: Array[bool] = [false, false, false, false]

var _modal_open: bool = false
var _current_step: int = 0
var _live_tasks_active: bool = false
var _tasks_all_done: bool = false
var _live_hide_timer: float = 0.0
var _sticker_apply_count: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_connect_events()
	visible = false

func _process(delta: float) -> void:
	if _tasks_all_done and _live_panel != null and _live_panel.visible:
		_live_hide_timer -= delta
		if _live_hide_timer <= 0.0:
			_live_panel.visible = false
			_live_tasks_active = false

func is_modal_open() -> bool:
	return _modal_open

func is_live_active() -> bool:
	return _live_tasks_active

func get_current_step() -> int:
	return _current_step

func get_step_count() -> int:
	return STEP_TITLES.size()

func show_tutorial() -> void:
	_modal_open = true
	_current_step = 0
	visible = true
	_dim.visible = true
	_card.visible = true
	_render_step()
	if is_inside_tree():
		get_tree().paused = true

func next_step() -> void:
	if not _modal_open:
		return
	if _current_step >= STEP_TITLES.size() - 1:
		_finish(false)
		return
	_current_step += 1
	_render_step()

func prev_step() -> void:
	if not _modal_open:
		return
	if _current_step <= 0:
		return
	_current_step -= 1
	_render_step()

func skip() -> void:
	if not _modal_open:
		return
	_finish(true)

func start_live_tasks() -> void:
	_reset_tasks()
	_tasks_all_done = false
	_live_hide_timer = 0.0
	_live_tasks_active = true
	visible = true
	if _live_panel != null:
		_live_panel.visible = true
	_refresh_live_tasks()

func stop_live_tasks() -> void:
	_live_tasks_active = false
	if _live_panel != null:
		_live_panel.visible = false

func hide_all() -> void:
	_modal_open = false
	_live_tasks_active = false
	_dim.visible = false
	_card.visible = false
	if _live_panel != null:
		_live_panel.visible = false
	visible = false
	_reset_tasks()

func get_task_done(index: int) -> bool:
	if index < 0 or index >= _task_done.size():
		return false
	return _task_done[index]

func _finish(skipped: bool) -> void:
	_modal_open = false
	_dim.visible = false
	_card.visible = false
	if is_inside_tree():
		get_tree().paused = false
	var progress: Node = get_node_or_null(^"/root/Progress")
	if progress != null and progress.has_method("set_tutorial_seen"):
		progress.call("set_tutorial_seen")
	visible = _live_tasks_active
	emit_signal("tutorial_finished", skipped)

func _input(event: InputEvent) -> void:
	if not _modal_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event as InputEventKey
		var code: Key = key_event.keycode
		if code == KEY_ESCAPE:
			skip()
		elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE or code == KEY_RIGHT:
			next_step()
		elif code == KEY_LEFT or code == KEY_BACKSPACE:
			prev_step()
		else:
			return
		get_viewport().set_input_as_handled()

func _reset_tasks() -> void:
	_sticker_apply_count = 0
	for i: int in range(_task_done.size()):
		_task_done[i] = false
	_tasks_all_done = false
	_refresh_live_tasks()

func _complete_task(index: int) -> void:
	if not _live_tasks_active or _tasks_all_done:
		return
	if index < 0 or index >= _task_done.size() or _task_done[index]:
		return
	_task_done[index] = true
	_refresh_live_tasks()
	var all_done: bool = true
	for done: bool in _task_done:
		if not done:
			all_done = false
			break
	if all_done:
		_tasks_all_done = true
		_live_hide_timer = 3.0
		_refresh_live_tasks()

func _refresh_live_tasks() -> void:
	for i: int in range(_task_labels.size()):
		var lbl: Label = _task_labels[i]
		if lbl == null or not is_instance_valid(lbl):
			continue
		var done: bool = i < _task_done.size() and _task_done[i]
		lbl.text = ("[已完成] " if done else "[待完成] ") + LIVE_TASK_TEXTS[i]
		lbl.add_theme_color_override("font_color", GREEN if done else INK)
	if _live_footer != null:
		if _tasks_all_done:
			_live_footer.text = "新手任务全部完成！继续冒险吧。"
			_live_footer.add_theme_color_override("font_color", GREEN)
		else:
			_live_footer.text = "完成全部任务即可上手（按 H 可随时查看帮助）"
			_live_footer.add_theme_color_override("font_color", SUB)

func _connect_events() -> void:
	var events_node: Node = get_node_or_null(^"/root/Events")
	if events_node == null:
		return
	_connect_ev(events_node, "sticker_attached", Callable(self, "_on_ev_sticker_attached"))
	_connect_ev(events_node, "damage_dealt", Callable(self, "_on_ev_damage_dealt"))
	_connect_ev(events_node, "enemy_sticker_applied", Callable(self, "_on_ev_enemy_sticker_applied"))
	_connect_ev(events_node, "room_cleared", Callable(self, "_on_ev_room_cleared"))

func _connect_ev(events_node: Node, signal_name: String, cb: Callable) -> void:
	if events_node.has_signal(signal_name) and not events_node.is_connected(signal_name, cb):
		events_node.connect(signal_name, cb)

func _on_ev_sticker_attached(_sticker: Variant = null, _slot: String = "") -> void:
	_complete_task(0)

func _on_ev_damage_dealt(amount: float = 0.0, _world_position: Vector2 = Vector2.ZERO) -> void:
	if amount > 0.0:
		_complete_task(1)

func _on_ev_enemy_sticker_applied(_enemy: Node = null, _sticker_id: String = "") -> void:
	_sticker_apply_count += 1
	if _sticker_apply_count >= 2:
		_complete_task(2)

func _on_ev_room_cleared() -> void:
	_complete_task(3)

func _render_step() -> void:
	if _step_label == null:
		return
	_step_label.text = "新手引导 · 第 %d / %d 步" % [_current_step + 1, STEP_TITLES.size()]
	_title_label.text = STEP_TITLES[_current_step]
	_body_label.text = STEP_BODIES[_current_step]
	_prev_button.visible = _current_step > 0
	_next_button.text = "开始战斗（Enter）" if _current_step >= STEP_TITLES.size() - 1 else "下一步（Enter）"
	_rebuild_demo(STEP_DEMOS[_current_step] if _current_step < STEP_DEMOS.size() else "keys")

func _rebuild_demo(kind: String) -> void:
	if _demo_box == null:
		return
	for child: Node in _demo_box.get_children():
		_demo_box.remove_child(child)
		child.queue_free()
	match kind:
		"keys":
			var keys_text: Array[String] = ["J\n拍击 / 长按投掷", "K\n投掷手槽", "E\n撕出甩出", "L\n闪避", "U I O P\n贴贴纸", "鼠标\n只瞄准"]
			for i: int in range(keys_text.size()):
				_add_demo_chip(_demo_box, keys_text[i], Color(1.0, 0.97, 0.88), Color(0.88, 0.6, 0.22), 8.0 + i * 122.0, 40.0, 114.0, 76.0, 13)
		"slots":
			_add_demo_chip(_demo_box, "手槽（手牌）\n火焰 · 尖刺 · 点点 · 订书钉\n→ 贴到「手槽」", Color(1.0, 0.93, 0.88), CORAL, 24.0, 16.0, 342.0, 122.0, 15)
			_add_demo_chip(_demo_box, "背槽（背衬）\n胶带 · 纸板 · 重物 · 磁铁\n→ 贴到「背槽」", Color(0.9, 0.95, 1.0), BLUE, 382.0, 16.0, 342.0, 122.0, 15)
		"layers":
			_add_demo_chip(_demo_box, "", Color(0.96, 0.95, 0.92), Color(0.8, 0.78, 0.74), 36.0, 26.0, 390.0, 114.0, 12)
			_add_demo_chip(_demo_box, "火焰贴纸 · 底层 → 被动：余烬之触", Color(1.0, 0.9, 0.82), CORAL, 50.0, 82.0, 262.0, 46.0, 13)
			_add_demo_chip(_demo_box, "尖刺贴纸 · 顶层 → 主动：尖刺突刺", Color(0.9, 0.97, 0.82), Color(0.46, 0.72, 0.14), 152.0, 34.0, 262.0, 46.0, 13)
			_add_demo_chip(_demo_box, "后贴的在上面 = 顶层（主动）", Color(1.0, 0.97, 0.84), Color(0.9, 0.68, 0.24), 452.0, 26.0, 280.0, 52.0, 13)
			_add_demo_chip(_demo_box, "先贴的在下面 = 底层（被动）", Color(0.9, 0.95, 1.0), BLUE, 452.0, 88.0, 280.0, 52.0, 13)
		"example":
			_add_demo_chip(_demo_box, "① 先贴火焰（底层）\n底层 → 被动：拍击附带灼烧", Color(1.0, 0.9, 0.82), CORAL, 8.0, 16.0, 236.0, 124.0, 13)
			_add_demo_chip(_demo_box, "② 再贴尖刺（顶层）\n顶层 → 主动：拍击伤害 ×1.5", Color(0.9, 0.97, 0.82), Color(0.46, 0.72, 0.14), 256.0, 16.0, 236.0, 124.0, 13)
			_add_demo_chip(_demo_box, "③ 按 E 撕出尖刺甩向敌人\n火焰回到顶层，恢复火焰拍击", Color(1.0, 0.97, 0.84), Color(0.9, 0.68, 0.24), 504.0, 16.0, 236.0, 124.0, 13)
		"enemy":
			_add_demo_chip(_demo_box, "火焰 × 3\n爆炸灼烧", Color(1.0, 0.9, 0.82), CORAL, 24.0, 10.0, 164.0, 74.0, 13)
			_add_demo_chip(_demo_box, "胶带 × 3\n定身传染", Color(1.0, 0.96, 0.8), Color(0.88, 0.66, 0.18), 198.0, 10.0, 164.0, 74.0, 13)
			_add_demo_chip(_demo_box, "订书钉 × 3\n钉死重创", Color(0.86, 0.95, 1.0), Color(0.18, 0.58, 0.74), 372.0, 10.0, 164.0, 74.0, 13)
			_add_demo_chip(_demo_box, "磁铁 × 3\n聚怪爆破", Color(1.0, 0.88, 0.92), Color(0.84, 0.26, 0.4), 546.0, 10.0, 178.0, 74.0, 13)
			_add_demo_chip(_demo_box, "叠满 3 层 → 组合爆发；含「重物」额外击退 + 眩晕 0.5 秒", Color(1.0, 0.97, 0.84), Color(0.9, 0.68, 0.24), 24.0, 96.0, 700.0, 46.0, 13)
		_:
			pass

func _add_demo_chip(parent: Control, text_value: String, bg: Color, border: Color, x: float, y: float, w: float, h: float, font_size: int) -> Panel:
	# 用 Panel + 手动定位的 Label（而非 PanelContainer），避免 autowrap Label 在宽度未定时把容器最小高度撑大、溢出演示框。
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	p.position = Vector2(x, y)
	p.size = Vector2(w, h)
	var lbl := Label.new()
	lbl.text = text_value
	lbl.position = Vector2(8, 4)
	lbl.size = Vector2(w - 16, h - 8)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", INK)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

func _build_ui() -> void:
	var theme_res: Theme = load("res://resources/themes/sticker_theme.tres") as Theme
	if theme_res != null:
		theme = theme_res

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.08, 0.07, 0.14, 0.8)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	add_child(_dim)

	_card = PanelContainer.new()
	_card.position = Vector2(240, 64)
	_card.size = Vector2(800, 592)
	_card.custom_minimum_size = Vector2(800, 592)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.visible = false
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(1.0, 0.99, 0.96, 1.0)
	card_sb.border_color = Color(0.24, 0.58, 0.84, 1.0)
	card_sb.set_border_width_all(5)
	card_sb.set_corner_radius_all(20)
	card_sb.shadow_color = Color(0, 0, 0, 0.32)
	card_sb.shadow_size = 16
	card_sb.shadow_offset = Vector2(0, 6)
	_card.add_theme_stylebox_override("panel", card_sb)
	add_child(_card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)
	_step_label = _make_label(top_row, "新手引导 · 第 1 / 5 步", 15, BLUE)
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_button = Button.new()
	_skip_button.name = "SkipButton"
	_skip_button.text = "跳过引导（Esc）"
	_skip_button.custom_minimum_size = Vector2(150, 34)
	_skip_button.add_theme_font_size_override("font_size", 15)
	_skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip_button.pressed.connect(skip)
	top_row.add_child(_skip_button)

	_title_label = _make_label(vbox, "", 28, INK)

	_demo_box = Control.new()
	_demo_box.name = "DemoBox"
	_demo_box.custom_minimum_size = Vector2(DEMO_BOX_WIDTH, DEMO_BOX_HEIGHT)
	_demo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_demo_box)

	_body_label = _make_label(vbox, "", 16, Color(0.22, 0.2, 0.3))
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_constant_override("line_spacing", 5)
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	vbox.add_child(bottom_row)
	_prev_button = Button.new()
	_prev_button.name = "PrevButton"
	_prev_button.text = "上一步（←）"
	_prev_button.custom_minimum_size = Vector2(150, 46)
	_prev_button.add_theme_font_size_override("font_size", 18)
	_prev_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_prev_button.pressed.connect(prev_step)
	bottom_row.add_child(_prev_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(spacer)
	_next_button = Button.new()
	_next_button.name = "NextButton"
	_next_button.text = "下一步（Enter）"
	_next_button.custom_minimum_size = Vector2(220, 46)
	_next_button.add_theme_font_size_override("font_size", 20)
	_next_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_next_button.pressed.connect(next_step)
	_apply_primary_style(_next_button)
	bottom_row.add_child(_next_button)

	# 实战任务清单（不阻挡操作，挂在左侧状态面板下方）
	_live_panel = PanelContainer.new()
	_live_panel.position = Vector2(22, 172)
	_live_panel.size = Vector2(334, 176)
	_live_panel.custom_minimum_size = Vector2(334, 176)
	_live_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_panel.visible = false
	var live_sb := StyleBoxFlat.new()
	live_sb.bg_color = Color(1.0, 0.992, 0.96, 0.94)
	live_sb.border_color = BLUE
	live_sb.set_border_width_all(3)
	live_sb.set_corner_radius_all(12)
	live_sb.shadow_color = Color(0.08, 0.06, 0.14, 0.16)
	live_sb.shadow_size = 6
	live_sb.shadow_offset = Vector2(0, 3)
	_live_panel.add_theme_stylebox_override("panel", live_sb)
	add_child(_live_panel)

	var live_margin := MarginContainer.new()
	live_margin.add_theme_constant_override("margin_left", 12)
	live_margin.add_theme_constant_override("margin_right", 12)
	live_margin.add_theme_constant_override("margin_top", 8)
	live_margin.add_theme_constant_override("margin_bottom", 8)
	live_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_panel.add_child(live_margin)

	var live_vbox := VBoxContainer.new()
	live_vbox.add_theme_constant_override("separation", 2)
	live_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live_margin.add_child(live_vbox)
	_live_title = _make_label(live_vbox, "新手任务（跟着做一遍就会了）", 15, BLUE)
	_live_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i: int in range(LIVE_TASK_TEXTS.size()):
		var lbl := _make_label(live_vbox, "[待完成] " + LIVE_TASK_TEXTS[i], 13, INK)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_task_labels.append(lbl)
	_live_footer = _make_label(live_vbox, "完成全部任务即可上手（按 H 可随时查看帮助）", 12, SUB)
	_live_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _apply_primary_style(btn: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.86, 0.4, 1.0) if state != "pressed" else Color(0.98, 0.76, 0.28, 1.0)
		if state == "hover" or state == "focus":
			sb.bg_color = Color(1.0, 0.91, 0.5, 1.0)
		sb.border_color = Color(0.88, 0.46, 0.14, 1.0)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_color_override("font_color", Color(0.2, 0.14, 0.2))
	btn.add_theme_color_override("font_hover_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_pressed_color", Color(0.14, 0.1, 0.18))
	btn.add_theme_color_override("font_focus_color", Color(0.14, 0.1, 0.18))

func _make_label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text_value
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl
