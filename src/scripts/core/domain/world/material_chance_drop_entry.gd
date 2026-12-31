class_name MaterialChanceDropEntry
extends Resource

## Independent percentage-based material drop entry within a StageDropTable or stage extra_drops.

@export var item_definition: ItemDefinition = null
@export_range(0.0, 1.0, 0.01) var drop_chance: float = 0.10
@export_range(1, 999, 1) var min_quantity: int = 1
@export_range(1, 999, 1) var max_quantity: int = 1
@export var rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(1, 999, 1) var min_stage: int = 1
@export var boss_only: bool = false

var _legacy_item_definition_id: String = ""

var item_definition_id: String:
	get:
		if item_definition != null and not item_definition.id.is_empty():
			return item_definition.id
		return _legacy_item_definition_id
	set(value):
		_legacy_item_definition_id = value.strip_edges()


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	var raw_def: Variant = p_config.get("item_definition", null)
	if raw_def is ItemDefinition:
		item_definition = raw_def as ItemDefinition
	var fallback_id: String = str(p_config.get("item_id", p_config.get("item_definition_id", ""))).strip_edges()
	_legacy_item_definition_id = fallback_id
	drop_chance = clampf(float(p_config.get("drop_chance", 0.10)), 0.0, 1.0)
	min_quantity = maxi(1, int(p_config.get("min_quantity", 1)))
	max_quantity = maxi(min_quantity, int(p_config.get("max_quantity", min_quantity)))
	rarity = StageChapterLoader.parse_rarity_type(
		p_config.get("rarity", ItemEnums.RarityType.COMMON),
		ItemEnums.RarityType.COMMON
	)
	min_stage = maxi(1, int(p_config.get("min_stage", 1)))
	boss_only = bool(p_config.get("boss_only", false))


func is_eligible(stage_number: int, is_boss: bool) -> bool:
	if item_definition_id.is_empty() or drop_chance <= 0.0:
		return false
	if maxi(1, stage_number) < min_stage:
		return false
	if boss_only and not is_boss:
		return false
	return true
