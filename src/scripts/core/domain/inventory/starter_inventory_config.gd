class_name StarterInventoryConfig
extends Resource

## Resource configuring starting capacity, Aurum, and initial items for fresh save files.

@export_range(1, 200, 1) var inventory_size: int = GameConfig.INVENTORY_DEFAULT_SIZE
@export_range(0, 999999999, 1) var starting_aurum: int = 0
@export var items: Array[StarterItemEntry] = []


func has_starter_content() -> bool:
	if starting_aurum > 0:
		return true
	for entry: StarterItemEntry in items:
		if entry != null and entry.definition != null and entry.quantity > 0:
			return true
	return false


func create_inventory(
	registry: ItemRegistry,
	inventory_id: String = InventoryRepository.PLAYER_INVENTORY_ID
) -> Inventory:
	var inv: Inventory = Inventory.new(
		maxi(1, inventory_size),
		Wallet.new(maxi(0, starting_aurum)),
		[],
		inventory_id
	)
	for entry: StarterItemEntry in items:
		if entry == null or entry.definition == null or entry.quantity <= 0:
			continue
		var item_obj: Item = null
		if registry != null and registry.has_definition(entry.definition.id):
			item_obj = registry.create_item_from_record("", entry.definition.id, entry.rarity_type)
		else:
			item_obj = _instantiate_from_definition(entry.definition, entry.rarity_type, registry)
		if item_obj != null:
			inv.try_add_item(ItemQuantityPair.new(item_obj, entry.quantity))
	return inv


func _instantiate_from_definition(
	def: ItemDefinition,
	rarity_type: ItemEnums.RarityType,
	registry: ItemRegistry
) -> Item:
	var resolved_rarity: Rarity = null
	if def.rarity_profile != null:
		resolved_rarity = def.rarity_profile.get_rarity_by_type(rarity_type)
	if resolved_rarity == null and registry != null:
		resolved_rarity = registry.get_rarity(rarity_type)
	if resolved_rarity == null and def.rarity_profile != null and not def.rarity_profile.rarities.is_empty():
		resolved_rarity = def.rarity_profile.rarities[0]
	if resolved_rarity == null:
		resolved_rarity = Rarity.new(rarity_type)

	if def is ArmorDefinition:
		return Armor.new(def as ArmorDefinition, resolved_rarity)
	if def is EquipmentDefinition:
		return Equipment.new(def as EquipmentDefinition, resolved_rarity)
	if def is MaterialDefinition:
		return MaterialItem.new(def as MaterialDefinition, resolved_rarity)
	if def is ConsumableDefinition:
		return Consumable.new(def as ConsumableDefinition, resolved_rarity)
	return Item.new(def, resolved_rarity)
