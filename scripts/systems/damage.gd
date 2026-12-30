extends RefCounted
## 伤害与贴纸叠层结算。

static func compute(base_damage: float, stickers: Array) -> Dictionary:
	var damage = base_damage
	var burn = false
	var slow = false
	var pierce = 0
	var projectiles = 1
	var size_mult = 1.0
	var speed_mult = 1.0
	var knockback = 90.0
	for sticker_id in stickers:
		match str(sticker_id):
			"fire":
				burn = true
				damage *= 1.2
			"spike":
				pierce += 1
				damage *= 1.05
			"tape":
				slow = true
			"board":
				size_mult += 0.32
				damage *= 1.1
			"heavy":
				damage *= 1.35
				knockback += 120.0
				speed_mult *= 0.94
			"dot":
				projectiles += 1
				damage *= 0.92
	return {
		"damage": damage,
		"burn": burn,
		"slow": slow,
		"pierce": pierce,
		"projectiles": projectiles,
		"size_mult": size_mult,
		"speed_mult": speed_mult,
		"knockback": knockback
	}
