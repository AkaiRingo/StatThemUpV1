class_name StageDropEntry
extends RefCounted

## Single loot pool entry within a StageDropTable with stage gating and rarity bounds.

var item_definition_id: String = ""
var weight: float = 1.0
var min_quantity: int = 1
var max_quantity: int = 1
var min_stage: int = 1
var boss_only: bool = false
var min_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
var max_rarity: ItemEnums.RarityType = ItemEnums.RarityType.MYTHIC


func _init(p_config: Dictionary = {}) -> void:
	item_definition_id = str(p_config.get("item_definition_id", ""))
	weight = maxf(0.01, float(p_config.get("weight", 1.0)))
	min_quantity = maxi(1, int(p_config.get("min_quantity", 1)))
	max_quantity = maxi(min_quantity, int(p_config.get("max_quantity", min_quantity)))
	min_stage = maxi(1, int(p_config.get("min_stage", 1)))
	boss_only = bool(p_config.get("boss_only", false))
	min_rarity = int(p_config.get("min_rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
	max_rarity = int(p_config.get("max_rarity", ItemEnums.RarityType.MYTHIC)) as ItemEnums.RarityType
	if int(max_rarity) < int(min_rarity):
		max_rarity = min_rarity
