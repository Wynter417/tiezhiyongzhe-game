class_name LevelDef
extends Resource
## 闯关模式关卡静态定义：页数、难度倍率、特殊房类型、Boss 归属、通关解锁贴纸与前置关卡。
## 挑战关（unlock_sticker 为空）定位为高难挑战，通关只记录进度并解锁下一关，不新增贴纸。

@export var id: String = ""
@export var order: int = 1
@export var display_name: String = ""
@export var subtitle: String = ""
@export var description: String = ""
@export var pages: int = 1
@export var hp_multiplier: float = 1.0
@export var damage_multiplier: float = 1.0
@export var enemy_count_bonus: int = 0
@export_enum("boss", "elite", "none") var special_room_kind: String = "boss"
## 本关第 5 房（Boss 房）出场的 Boss id：eraser 橡皮擦大王 / whiteout 涂改液巨魔 / stapler 订书机重锤 / tape 胶带旋涡。
## boss_rotation 非空时优先按轮战列表逐页轮换（每局按 run_seed 随机打乱顺序，如第 8 关三 Boss 轮战）。
@export var boss_id: String = "eraser"
@export var boss_rotation: PackedStringArray = PackedStringArray()
@export var unlock_sticker: String = ""
@export var required_level: String = ""
@export var tutorial: bool = false
@export var color: Color = Color(0.24, 0.58, 0.84, 1.0)