class_name ItemRegistry
extends RefCounted

## Catalog registry mapping ItemEnums.RarityType and ItemDefinition IDs for runtime & SQLite persistence.

const DEFAULT_CATALOG_PATH: String = "res://data/item_catalog.tres"

var _rarities: Dictionary = {}
var _definitions: Dictionary = {}


func register_rarity(rarity: Rarity) -> void:
	if rarity == null:
		return
	_rarities[rarity.rarity_type] = rarity


func get_rarity(rarity_type: ItemEnums.RarityType) -> Rarity:
	return _rarities.get(rarity_type, null) as Rarity


func get_all_rarities_profile() -> RarityProfile:
	var list: Array[Rarity] = []
	for rarity_type: ItemEnums.RarityType in ItemEnums.all_rarity_types():
		var r: Rarity = get_rarity(rarity_type)
		if r != null:
			list.append(r)
	return RarityProfile.new(list)


func register_definition(definition: ItemDefinition) -> void:
	if definition == null or definition.id.is_empty():
		push_warning("ItemRegistry.register_definition: definition and definition.id must be non-empty.")
		return
	_definitions[definition.id] = definition


func get_definition(definition_id: String) -> ItemDefinition:
	return _definitions.get(definition_id, null) as ItemDefinition


func has_definition(definition_id: String) -> bool:
	return _definitions.has(definition_id)


func get_all_definitions() -> Array[ItemDefinition]:
	var out: Array[ItemDefinition] = []
	for def: Variant in _definitions.values():
		if def is ItemDefinition:
			out.append(def as ItemDefinition)
	return out


func create_item_from_record(
	item_id: String,
	definition_id: String,
	rarity_type: ItemEnums.RarityType,
	equipment_stats_dict: Dictionary = {}
) -> Item:
	var def: ItemDefinition = get_definition(definition_id)
	if def == null:
		push_warning("ItemRegistry: unknown definition_id '%s' while loading item '%s'." % [definition_id, item_id])
		return null

	var resolved_rarity: Rarity = null
	if def.rarity_profile != null and def.rarity_profile.rarities.size() == 1 and def.rarity_profile.rarities[0] != null:
		resolved_rarity = def.rarity_profile.rarities[0]
	elif def.rarity_profile != null:
		resolved_rarity = def.rarity_profile.get_rarity_by_type(rarity_type)
	if resolved_rarity == null:
		resolved_rarity = get_rarity(rarity_type)
	if resolved_rarity == null and def.rarity_profile != null and not def.rarity_profile.rarities.is_empty():
		resolved_rarity = def.rarity_profile.rarities[0]

	var parsed_stats: Dictionary = {}
	var parsed_rolls: Dictionary = {}
	for raw_key: Variant in equipment_stats_dict.keys():
		var key_str: String = str(raw_key)
		if key_str == "_rolls":
			var raw_rolls: Variant = equipment_stats_dict[raw_key]
			if raw_rolls is Dictionary:
				for roll_key: Variant in (raw_rolls as Dictionary).keys():
					var rk_str: String = str(roll_key)
					if not rk_str.is_valid_int():
						continue
					var r_stat_type: StatEnums.Type = int(rk_str) as StatEnums.Type
					var r_offset: int = int((raw_rolls as Dictionary)[roll_key])
					if r_offset != 0:
						parsed_rolls[r_stat_type] = r_offset
			continue
		if not key_str.is_valid_int():
			continue
		var stat_type: StatEnums.Type = int(key_str) as StatEnums.Type
		var stat_val: int = int(equipment_stats_dict[raw_key])
		if stat_val > 0:
			parsed_stats[stat_type] = stat_val
	var eq_stats: StatGroup = StatGroup.new(StatEnums.ModifierCategory.EQUIPMENT, parsed_stats)

	if def is ArmorDefinition:
		return Armor.new(def as ArmorDefinition, resolved_rarity, eq_stats, item_id, parsed_rolls)
	if def is EquipmentDefinition:
		return Equipment.new(def as EquipmentDefinition, resolved_rarity, eq_stats, item_id, parsed_rolls)
	if def is MaterialDefinition:
		return MaterialItem.new(def as MaterialDefinition, resolved_rarity, item_id)
	if def is ConsumableDefinition:
		return Consumable.new(def as ConsumableDefinition, resolved_rarity, item_id)
	if def is RuneDefinition:
		return RuneItem.new(def as RuneDefinition, resolved_rarity, item_id)
	return Item.new(def, resolved_rarity, item_id)


func load_catalog(catalog: ItemCatalog) -> void:
	if catalog == null:
		return
	for rarity: Rarity in catalog.rarities:
		if rarity != null:
			register_rarity(rarity)
	for def: ItemDefinition in catalog.definitions:
		if def != null:
			register_definition(def)


static func load_default_catalog() -> ItemCatalog:
	if not ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		return null
	return ResourceLoader.load(DEFAULT_CATALOG_PATH) as ItemCatalog


static func from_catalog(catalog: ItemCatalog) -> ItemRegistry:
	var registry: ItemRegistry = ItemRegistry.new()
	if catalog != null:
		registry.load_catalog(catalog)
	if registry._rarities.is_empty():
		var defaults: ItemRegistry = create_default()
		for r: Variant in defaults._rarities.values():
			if r is Rarity:
				registry.register_rarity(r as Rarity)
	return registry


static func create_default() -> ItemRegistry:
	var registry: ItemRegistry = ItemRegistry.new()
	registry.register_rarity(Rarity.new(ItemEnums.RarityType.COMMON, 0.5, [], 1.0, 1.0))
	registry.register_rarity(Rarity.new(ItemEnums.RarityType.UNCOMMON, 0.4, [], 1.1, 2.0))
	registry.register_rarity(Rarity.new(ItemEnums.RarityType.RARE, 0.3, [], 1.2, 3.0))
	registry.register_rarity(Rarity.new(ItemEnums.RarityType.EPIC, 0.15, [], 1.45, 4.0))
	registry.register_rarity(Rarity.new(
		ItemEnums.RarityType.LEGENDARY,
		0.05,
		[RarityStatModifier.new(StatEnums.Type.MAX_HEALTH, 1.9)],
		1.8,
		6.0
	))
	registry.register_rarity(Rarity.new(
		ItemEnums.RarityType.MYTHIC,
		0.01,
		[RarityStatModifier.new(StatEnums.Type.MAX_HEALTH, 2.5)],
		2.3,
		10.0
	))
	return registry
