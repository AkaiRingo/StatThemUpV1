class_name StageDropEntry
extends Resource

## Single loot pool entry within a StageDropTable with stage gating and rarity bounds.

@export var item_definition: ItemDefinition = null
@export_range(0.01, 1000.0, 0.05) var weight: float = 1.0
@export_range(1, 999, 1) var min_quantity: int = 1
@export_range(1, 999, 1) var max_quantity: int = 1
@export_range(1, 999, 1) var min_stage: int = 1
@export var boss_only: bool = false
@export var min_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export var max_rarity: ItemEnums.RarityType = ItemEnums.RarityType.MYTHIC

var _legacy_item_definition_id: String = ""

var item_definition_id: String:
	get:
		if item_definition != null and not item_definition.id.is_empty():
			return item_definition.id
		return _legacy_item_definition_id
	set(value):
		_legacy_item_definition_id = value


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	var raw_def: Variant = p_config.get("item_definition", null)
	if raw_def is ItemDefinition:
		item_definition = raw_def as ItemDefinition
	_legacy_item_definition_id = str(p_config.get("item_definition_id", ""))
	weight = maxf(0.01, float(p_config.get("weight", 1.0)))
	min_quantity = maxi(1, int(p_config.get("min_quantity", 1)))
	max_quantity = maxi(min_quantity, int(p_config.get("max_quantity", min_quantity)))
	min_stage = maxi(1, int(p_config.get("min_stage", 1)))
	boss_only = bool(p_config.get("boss_only", false))
	min_rarity = int(p_config.get("min_rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
	max_rarity = int(p_config.get("max_rarity", ItemEnums.RarityType.MYTHIC)) as ItemEnums.RarityType
	if int(max_rarity) < int(min_rarity):
		max_rarity = min_rarity
