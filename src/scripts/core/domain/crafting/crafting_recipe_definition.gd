class_name CraftingRecipeDefinition
extends Resource

## Resource definition for a Smith crafting recipe gated by optional Library research.

@export var id: String = ""
@export var required_research_node_id: String = ""
@export var output_item_id: String = ""
@export_range(1, 999, 1) var output_quantity: int = 1
@export var output_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(0, 999999999, 1) var aurum_cost: int = 0
@export var ingredient_costs: Array[Dictionary] = []
@export var one_time_if_map_unlocked_id: String = ""


func get_normalized_ingredients() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_entry: Dictionary in ingredient_costs:
		var item_id: String = str(raw_entry.get("item_id", "")).strip_edges()
		var qty: int = maxi(0, int(raw_entry.get("quantity", 0)))
		if item_id.is_empty() or qty <= 0:
			continue
		var rarity_val: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
			raw_entry.get("rarity", ItemEnums.RarityType.COMMON),
			ItemEnums.RarityType.COMMON
		)
		out.append({
			"item_id": item_id,
			"quantity": qty,
			"rarity": rarity_val,
		})
	return out
