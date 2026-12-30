extends Node
## 全局信号总线（Autoload: Events）：跨模块解耦通信，所有跨模块事件统一在此声明。

# 经济与基础状态
signal glue_changed(current: int, delta: int)
signal stickers_changed(stickers: Array, layers: int)
signal page_changed(current_page: int)
signal player_hp_changed(current: float, maximum: float)
signal run_reset

# 玩家与贴纸堆叠
signal player_died
signal player_hurt(amount: float, current_hp: float)
signal sticker_attached(sticker: Variant, slot: String)
signal sticker_peeled(sticker: Variant, slot: String)
signal layers_changed(total_layers: int)
signal layer_full(total_layers: int)
signal sticker_thrown(sticker: Variant, direction: Vector2)

# 战斗与敌人
signal sticker_projectile_hit(sticker_id: String, body: Variant)
signal enemy_sticker_applied(enemy: Node, sticker_id: String)
signal enemy_damaged(enemy: Node, amount: float)
signal enemy_died(enemy: Node)
signal damage_dealt(amount: float, world_position: Vector2)
## 打击感反馈：敌人受到非持续伤害（灼烧跳伤不发）时由 EnemyBase 发出，Main 用来做顿帧/震屏/冲击星。
signal hit_impact(world_position: Vector2, amount: float, heavy: bool)
signal combo_triggered(combo_id: String, position: Vector2)
signal boss_phase_changed(new_phase: int, old_phase: int)

# 房间与页面流程（参数个数与 Room / RoomManager 发射严格一致）
signal room_cleared
signal door_entered
signal page_cleared(page_number: int)
## 清房并选完升级后在右侧出口生成传送门（action_text：进入下一房 / 进入下一页 / 完成闯关）。
signal portal_spawned(page_number: int, room_in_page: int, action_text: String)
## 玩家站进传送门范围按 F（interact）进入：RoomManager 据此推进下一房 / 下一页 / 通关结算。
signal portal_entered()
signal run_started(page_number: int)
signal run_ended(reason: String)
signal game_over
signal upgrade_choice_requested(options: Array)
signal page_rules_changed(rules: Dictionary)
signal room_changed(page_number: int, room_in_page: int)

# 升级系统
signal upgrade_selected(upgrade: Variant)
signal upgrade_applied(effect_id: String, upgrade: Variant)
signal page_rule_changed(effect_id: String, upgrade: Variant)
signal notice_requested(text: String, color: Color)

# 模式分流 / 开局携带 / 闯关解锁
signal loadout_changed(loadout: Array)
signal character_changed(character_id: String)
signal campaign_level_cleared(level_id: String)
signal sticker_unlocked(sticker_id: String)
