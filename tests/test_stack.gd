extends SceneTree
## PlayerStack 断言测试。运行：godot --headless --path . -s res://tests/test_stack.gd

class FakeRunState extends Node:
	var glue: int = 0

class FakePlayer extends Node:
	var damage_mult: float = 1.0
	var move_speed: float = 300.0
	var hitbox_scale: float = 1.0

var _ran: bool = false
var _failures: Array[String] = []
var _events_node: Node = null
var _run_state: Node = null
var _case_player: FakePlayer = null

var _attached_ids: Array[String] = []
var _peeled_ids: Array[String] = []
var _layers_changed_log: Array[int] = []
var _layer_full_count: int = 0

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true

	_setup_autoload_nodes()
	_test_attach_max_layers()
	_test_fifth_layer_fails()
	_test_peel_top_order()

	_cleanup_case()
	if _failures.is_empty():
		print("PASS: test_stack.gd 3 组断言测试全部通过")
		quit(0)
		return true
	for failure: String in _failures:
		push_error(failure)
	print("FAIL: test_stack.gd 共 %d 条断言失败" % _failures.size())
	quit(1)
	return true

func _setup_autoload_nodes() -> void:
	_events_node = root.get_node_or_null("Events")
	if _events_node == null:
		_events_node = Node.new()
		_events_node.name = "Events"
		root.add_child(_events_node)

	_ensure_signal(_events_node, &"sticker_attached", ["sticker", "slot"])
	_ensure_signal(_events_node, &"sticker_peeled", ["sticker", "slot"])
	_ensure_signal(_events_node, &"layers_changed", ["total_layers"])
	_ensure_signal(_events_node, &"layer_full", ["total_layers"])

	_events_node.connect(&"sticker_attached", _on_sticker_attached)
	_events_node.connect(&"sticker_peeled", _on_sticker_peeled)
	_events_node.connect(&"layers_changed", _on_layers_changed)
	_events_node.connect(&"layer_full", _on_layer_full)

	_run_state = root.get_node_or_null("RunState")
	if _run_state == null:
		_run_state = FakeRunState.new()
		_run_state.name = "RunState"
		root.add_child(_run_state)

func _ensure_signal(target: Node, signal_name: StringName, arguments: Array) -> void:
	if not target.has_signal(signal_name):
		target.add_user_signal(String(signal_name), arguments)

func _clear_event_records() -> void:
	_attached_ids.clear()
	_peeled_ids.clear()
	_layers_changed_log.clear()
	_layer_full_count = 0

func _cleanup_case() -> void:
	if _case_player != null and is_instance_valid(_case_player):
		_case_player.free()
	_case_player = null

func _make_case(glue_amount: int) -> Node:
	_cleanup_case()
	_clear_event_records()
	_run_state.set("glue", glue_amount)

	_case_player = FakePlayer.new()
	_case_player.name = "TestPlayer"
	root.add_child(_case_player)

	var packed_scene: PackedScene = load("res://scenes/player/player_stack.tscn") as PackedScene
	_assert(packed_scene != null, "player_stack.tscn 应能作为 PackedScene 加载")
	var stack_node: Node = packed_scene.instantiate()
	_case_player.add_child(stack_node)
	return stack_node

func _load_sticker(sticker_id: String) -> StickerDef:
	return load("res://resources/stickers/%s.tres" % sticker_id) as StickerDef

func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

func _test_attach_max_layers() -> void:
	var stack: Node = _make_case(20)
	var fire: StickerDef = _load_sticker("fire")
	var spike: StickerDef = _load_sticker("spike")
	var tape: StickerDef = _load_sticker("tape")
	var board: StickerDef = _load_sticker("board")

	_assert(stack.call("attach", fire, "hand") == true, "第 1 层 fire -> hand 应贴成功")
	_assert(stack.call("attach", spike, "hand") == true, "第 2 层 spike -> hand 应贴成功")
	_assert(stack.call("attach", tape, "back") == true, "第 3 层 tape -> back 应贴成功")
	_assert(stack.call("attach", board, "back") == true, "第 4 层 board -> back 应贴成功")

	_assert(int(stack.call("get_total_layers")) == 4, "贴满后总层数应为 4")
	_assert(stack.get("stacks")["hand"].size() == 2, "hand 槽应有 2 层")
	_assert(stack.get("stacks")["back"].size() == 2, "back 槽应有 2 层")
	_assert(int(_run_state.get("glue")) == 15, "扣胶水后应剩余 15（1+1+1+2=5）")
	_assert(stack.call("get_top", "hand") == spike, "hand 顶层应为 spike")
	_assert(stack.call("get_top", "back") == board, "back 顶层应为 board")
	_assert(stack.call("get_passives", "hand") == ["burn"], "hand 底层被动应为 burn")
	_assert(stack.call("get_passives", "back") == ["stick_attacker"], "back 底层被动应为 stick_attacker")
	_assert(_layer_full_count == 1, "达到 4 层时 layer_full 应恰好触发 1 次")
	_assert(_layers_changed_log == [1, 2, 3, 4], "layers_changed 应依次为 1,2,3,4")
	_assert(_attached_ids == ["fire", "spike", "tape", "board"], "sticker_attached 顺序应正确")

	var expected_damage_mult: float = 1.0 + 0.08 * 4.0
	var expected_move_speed: float = 300.0 * (1.0 - 0.04 * 4.0)
	var expected_hitbox_scale: float = 1.0 + 0.12 * 4.0
	_assert(is_equal_approx(_case_player.damage_mult, expected_damage_mult), "4 层 damage_mult 应为 1.32")
	_assert(is_equal_approx(_case_player.move_speed, expected_move_speed), "4 层 move_speed 应为 252")
	_assert(is_equal_approx(_case_player.hitbox_scale, expected_hitbox_scale), "4 层 hitbox_scale 应为 1.48")
	print("测试 1 完成：贴满 4 层")

func _test_fifth_layer_fails() -> void:
	var stack: Node = _make_case(20)
	stack.call("attach", _load_sticker("fire"), "hand")
	stack.call("attach", _load_sticker("spike"), "hand")
	stack.call("attach", _load_sticker("tape"), "back")
	stack.call("attach", _load_sticker("board"), "back")

	var glue_before: int = int(_run_state.get("glue"))
	var ok_hand: bool = stack.call("attach", _load_sticker("dot"), "hand")
	var ok_back: bool = stack.call("attach", _load_sticker("heavy"), "back")

	_assert(ok_hand == false, "已满 4 层后第 5 次 attach(hand) 应返回 false")
	_assert(ok_back == false, "已满 4 层后第 5 次 attach(back) 应返回 false")
	_assert(int(stack.call("get_total_layers")) == 4, "第 5 层失败后总层数仍应为 4")
	_assert(int(_run_state.get("glue")) == glue_before, "第 5 层失败不应扣除胶水")
	_assert(stack.call("get_top", "hand") == _load_sticker("spike"), "第 5 层失败后 hand 顶层不应改变")
	_assert(_layer_full_count == 1, "第 5 层失败不应重复触发 layer_full")
	_assert(_attached_ids.size() == 4, "第 5 层失败不应发出新的 sticker_attached")
	print("测试 2 完成：第 5 层失败")

func _test_peel_top_order() -> void:
	var stack: Node = _make_case(20)
	var fire: StickerDef = _load_sticker("fire")
	var spike: StickerDef = _load_sticker("spike")

	stack.call("attach", fire, "hand")
	stack.call("attach", spike, "hand")
	_assert(stack.call("get_top", "hand") == spike, "先 fire 后 spike，顶层应为 spike")
	_assert(stack.call("get_passives", "hand") == ["burn"], "两层时底层 fire 应提供 burn 被动")

	var first_peel: StickerDef = stack.call("peel", "hand") as StickerDef
	_assert(first_peel == spike, "第一次 peel 应撕下顶层 spike")
	_assert(stack.call("get_top", "hand") == fire, "撕掉 spike 后顶层应变为 fire")
	_assert(int(stack.call("get_total_layers")) == 1, "撕 1 次后总层数应为 1")
	_assert(stack.call("get_passives", "hand").is_empty(), "只剩 1 层（顶层）时不应有底层被动")

	var second_peel: StickerDef = stack.call("peel", "hand") as StickerDef
	_assert(second_peel == fire, "第二次 peel 应撕下底层 fire")
	_assert(stack.call("get_top", "hand") == null, "全部撕完后 get_top 应返回 null")
	_assert(int(stack.call("get_total_layers")) == 0, "全部撕完后总层数应为 0")

	var empty_peel: StickerDef = stack.call("peel", "hand") as StickerDef
	_assert(empty_peel == null, "空槽 peel 应返回 null")
	_assert(_peeled_ids == ["spike", "fire"], "sticker_peeled 触发顺序应为 spike -> fire，空撕不发信号")
	_assert(_layers_changed_log == [1, 2, 1, 0], "两次贴两次撕的 layers_changed 应为 [1, 2, 1, 0]")
	_assert(is_equal_approx(_case_player.damage_mult, 1.0), "撕空后 damage_mult 应恢复 1.0")
	_assert(is_equal_approx(_case_player.move_speed, 300.0), "撕空后 move_speed 应恢复基准 300")
	_assert(is_equal_approx(_case_player.hitbox_scale, 1.0), "撕空后 hitbox_scale 应恢复 1.0")
	print("测试 3 完成：撕顶层顺序正确")

func _on_sticker_attached(sticker: StickerDef, _slot: String) -> void:
	_attached_ids.append(sticker.id)

func _on_sticker_peeled(sticker: StickerDef, _slot: String) -> void:
	_peeled_ids.append(sticker.id)

func _on_layers_changed(total_layers: int) -> void:
	_layers_changed_log.append(total_layers)

func _on_layer_full(_total_layers: int) -> void:
	_layer_full_count += 1
