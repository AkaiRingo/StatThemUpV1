class_name Rarity
extends Resource

## Rarity tier resource controlling drop weight, price multiplier, and stat scaling modifiers.

const DEFAULT_PROFILE_PATH: String = "res://data/rarities/all_rarities_profile.tres"

@export var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export_range(0.0, 1000.0, 0.01) var drop_weight: float = 1.0
@export var rarity_stat_modifiers: Array[RarityStatModifier] = []
@export_range(0.01, 100.0, 0.05) var default_modifier_value: float = 1.0
@export_range(0.01, 100.0, 0.1) var price_modifier: float = 1.0

static var _default_rarities_cache: Dictionary = {}


func _init(
	p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON,
	p_drop_weight: float = 1.0,
	p_rarity_stat_modifiers: Array[RarityStatModifier] = [],
	p_default_modifier_value: float = 1.0,
	p_price_modifier: float = 1.0
) -> void:
	rarity_type = p_rarity_type
	drop_weight = p_drop_weight
	rarity_stat_modifiers = p_rarity_stat_modifiers.duplicate()
	default_modifier_value = p_default_modifier_value
	price_modifier = p_price_modifier


func get_display_name() -> String:
	return ItemEnums.get_rarity_name(rarity_type)


func equals_rarity(other: Rarity) -> bool:
	return other != null and rarity_type == other.rarity_type


func apply_to_stat_group(stat_group: StatGroup) -> void:
	if stat_group == null:
		return
	for stat_obj: Stat in stat_group.values.values():
		if stat_obj != null:
			stat_obj.multiply(default_modifier_value, StatEnums.ModifierCategory.RARITY)
	for mod: RarityStatModifier in rarity_stat_modifiers:
		if mod == null:
			continue
		var target_stat: Stat = stat_group.get_by_type(mod.stat_type)
		if target_stat != null:
			target_stat.multiply(mod.value, StatEnums.ModifierCategory.RARITY)


static func get_default(p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON) -> Rarity:
	if _default_rarities_cache.is_empty():
		if ResourceLoader.exists(DEFAULT_PROFILE_PATH):
			var profile: Resource = ResourceLoader.load(DEFAULT_PROFILE_PATH)
			if profile != null:
				var raw_rarities: Variant = profile.get("rarities")
				if raw_rarities is Array:
					for entry: Variant in raw_rarities as Array:
						if entry is Rarity:
							var r: Rarity = entry as Rarity
							_default_rarities_cache[r.rarity_type] = r
		if _default_rarities_cache.is_empty():
			_default_rarities_cache[ItemEnums.RarityType.COMMON] = Rarity.new(ItemEnums.RarityType.COMMON, 0.5, [], 1.0, 1.0)
			_default_rarities_cache[ItemEnums.RarityType.UNCOMMON] = Rarity.new(ItemEnums.RarityType.UNCOMMON, 0.4, [], 1.1, 2.0)
			_default_rarities_cache[ItemEnums.RarityType.RARE] = Rarity.new(ItemEnums.RarityType.RARE, 0.3, [], 1.2, 3.0)
			_default_rarities_cache[ItemEnums.RarityType.EPIC] = Rarity.new(ItemEnums.RarityType.EPIC, 0.15, [], 1.45, 4.0)
			_default_rarities_cache[ItemEnums.RarityType.LEGENDARY] = Rarity.new(
				ItemEnums.RarityType.LEGENDARY,
				0.05,
				[RarityStatModifier.new(StatEnums.Type.MAX_HEALTH, 1.9)],
				1.8,
				6.0
			)
			_default_rarities_cache[ItemEnums.RarityType.MYTHIC] = Rarity.new(
				ItemEnums.RarityType.MYTHIC,
				0.01,
				[RarityStatModifier.new(StatEnums.Type.MAX_HEALTH, 2.5)],
				2.3,
				10.0
			)
	return _default_rarities_cache.get(
		p_rarity_type,
		_default_rarities_cache.get(ItemEnums.RarityType.COMMON, null)
	) as Rarity
