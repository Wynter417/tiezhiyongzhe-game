class_name StickerDef
extends Resource
## 贴纸静态定义资源：描述贴纸的槽位、形状、属性、耐久、胶水消耗与顶/底层效果标识。

@export var id: String = ""
@export var display_name: String = ""
@export_enum("hand", "back") var slot: String = "hand"
@export_enum("round", "spike", "long", "fold", "square") var shape: String = "round"
@export var thickness: int = 1
@export var stickiness: int = 0
@export var edge: int = 0
@export var durability: int = 3
@export var glue_cost: int = 1
@export var top_active: String = ""
@export var bottom_passive: String = ""
@export var color: Color = Color.WHITE
@export var icon: Texture2D
