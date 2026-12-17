class_name ScrapProfile
extends Resource

## Computes rarity-scaled material yields when an Equipment item is scrapped.

@export var base_entries: Array[ScrapYieldEntry] = []
@export_range(1.0, 5.0, 0.05) var yield_increase_by_rarity: float = GameConfig.RECIPE_YIELD_INCREASE_BY_RARITY

var _legacy_base_yield: Array[ItemStack] = []


func _init(
	p_base_yield: Array = [],
	p_yield_increase: float = GameConfig.RECIPE_YIELD_INCREASE_BY_RARITY
) -> void:
	yield_increase_by_rarity = p_yield_increase
	for entry: Variant in p_base_yield:
		if entry is ScrapYieldEntry:
			base_entries.append(entry as ScrapYieldEntry)
		elif entry is ItemStack:
			_legacy_base_yield.append(entry as ItemStack)


func get_yield_for_rarity(rarity_type: ItemEnums.RarityType, registry: RefCounted = null) -> Array[ItemStack]:
	var rarities: Array[ItemEnums.RarityType] = ItemEnums.all_rarity_types()
	var rarity_idx: int = maxi(0, rarities.find(rarity_type))
	var multiplier: float = pow(yield_increase_by_rarity, float(rarity_idx))

	var out: Array[ItemStack] = []

	for entry: ScrapYieldEntry in base_entries:
		if entry == null or entry.item_definition == null:
			continue
		var def: ItemDefinition = entry.item_definition
		var scaled_qty: int = clampi(int(float(entry.quantity) * multiplier), 1, def.max_stack_size)
		var item_obj: Item = _instantiate_entry_item(def, entry.rarity_type, registry)
		if item_obj != null:
			out.append(ItemStack.new(item_obj, scaled_qty))

	for stack: ItemStack in _legacy_base_yield:
		if stack == null or stack.item == null:
			continue
		var max_sz: int = stack.item.definition.max_stack_size if stack.item.definition != null else GameConfig.ITEM_MAX_STACK_SIZE
		var scaled_qty: int = clampi(int(float(stack.quantity) * multiplier), 1, max_sz)
		out.append(ItemStack.new(stack.item.clone_item(), scaled_qty))

	return out


func _instantiate_entry_item(
	def: ItemDefinition,
	target_rarity_type: ItemEnums.RarityType,
	registry: RefCounted
) -> Item:
	var resolved_rarity: Rarity = null
	if def.rarity_profile != null:
		resolved_rarity = def.rarity_profile.get_rarity_by_type(target_rarity_type)
	if resolved_rarity == null and registry != null and registry.has_method("get_rarity"):
		resolved_rarity = registry.call("get_rarity", target_rarity_type) as Rarity
	if resolved_rarity == null and def.rarity_profile != null and not def.rarity_profile.rarities.is_empty():
		resolved_rarity = def.rarity_profile.rarities[0]
	if resolved_rarity == null:
		resolved_rarity = Rarity.new(target_rarity_type)

	if def is ArmorDefinition:
		return Armor.new(def as ArmorDefinition, resolved_rarity)
	if def is EquipmentDefinition:
		return Equipment.new(def as EquipmentDefinition, resolved_rarity)
	if def is MaterialDefinition:
		return MaterialItem.new(def as MaterialDefinition, resolved_rarity)
	if def is ConsumableDefinition:
		return Consumable.new(def as ConsumableDefinition, resolved_rarity)
	return Item.new(def, resolved_rarity)
