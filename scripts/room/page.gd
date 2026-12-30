extends Node2D
## 页面背景：按「本局种子 + 页号」随机洗牌分配 6 套地图模板（RoomTheme），并在四周边缘按局种子+页号确定性叠 2~4 个小环境装饰 Sprite。
## 同一局同一页重复调用结果完全一致；不同局（run_seed 不同）同一页可能得到不同模板与小环境。
## 纯视觉节点：小环境不参与碰撞、不进中部战斗区、不影响拾取与移动。

@onready var paper_texture: Sprite2D = $PaperTexture

var _decals_root: Node2D = null
var _current_page: int = 1
var _run_seed: int = RoomTheme.DEFAULT_RUN_SEED
var _template_id: String = "grid"
var _decal_records: Array[Dictionary] = []
var _decal_nodes: Array[Sprite2D] = []

func _ready() -> void:
	_ensure_decals_root()
	apply_page(1)

func _ensure_decals_root() -> void:
	if _decals_root != null and is_instance_valid(_decals_root):
		return
	_decals_root = get_node_or_null("Decals") as Node2D
	if _decals_root == null:
		_decals_root = Node2D.new()
		_decals_root.name = "Decals"
		add_child(_decals_root)
	_decals_root.z_index = 0
	_decals_root.z_as_relative = true

## 按页码（配合本局种子）切换模板并重排小环境（同一局同一页重复调用结果完全一致）。
func apply_page(page_number: int, run_seed: int = RoomTheme.DEFAULT_RUN_SEED) -> void:
	_ensure_decals_root()
	_current_page = maxi(1, page_number)
	_run_seed = run_seed
	var tpl: Dictionary = RoomTheme.template_for_page(_current_page, _run_seed)
	_template_id = str(tpl["id"])
	var tex: Texture2D = load(str(tpl["bg"])) as Texture2D
	if tex != null and paper_texture != null:
		paper_texture.texture = tex
	for child: Node in _decals_root.get_children():
		_decals_root.remove_child(child)
		child.queue_free()
	_decal_nodes.clear()
	_decal_records = RoomTheme.decal_layout_for_page(_current_page, _run_seed)
	for rec: Dictionary in _decal_records:
		var decal_tex: Texture2D = load(str(rec["path"])) as Texture2D
		if decal_tex == null:
			continue
		var sp: Sprite2D = Sprite2D.new()
		sp.name = "Decal_" + str(rec["file"]).get_basename()
		sp.texture = decal_tex
		sp.position = rec["pos"] as Vector2
		sp.rotation = float(rec.get("rot", 0.0))
		sp.scale = Vector2.ONE * float(rec.get("scale", 1.0))
		sp.set_meta("decal_file", str(rec["file"]))
		sp.set_meta("slot", int(rec.get("slot", -1)))
		_decals_root.add_child(sp)
		_decal_nodes.append(sp)

func get_current_page() -> int:
	return _current_page

func get_run_seed() -> int:
	return _run_seed

func get_template_id() -> String:
	return _template_id

func get_template_index() -> int:
	return RoomTheme.template_index_for_page(_current_page, _run_seed)

func get_decal_count() -> int:
	return _decal_nodes.size()

func get_decal_files() -> Array[String]:
	var out: Array[String] = []
	for sp: Sprite2D in _decal_nodes:
		out.append(str(sp.get_meta("decal_file", "")))
	return out

func get_decal_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for sp: Sprite2D in _decal_nodes:
		out.append(sp.position)
	return out

func get_decal_nodes() -> Array[Sprite2D]:
	return _decal_nodes.duplicate()