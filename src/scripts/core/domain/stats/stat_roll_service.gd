class_name StatRollService
extends RefCounted

## Rolls bounded signed stat offsets for dropped equipment (by rarity) and newly recruited characters.

const EQUIPMENT_ROLL_BOUNDS: Dictionary = {
	ItemEnums.RarityType.COMMON: Vector2(-0.10, 0.10),
	ItemEnums.RarityType.UNCOMMON: Vector2(-0.20, 0.20),
	ItemEnums.RarityType.RARE: Vector2(-0.20, 0.30),
	ItemEnums.RarityType.EPIC: Vector2(-0.15, 0.35),
	ItemEnums.RarityType.LEGENDARY: Vector2(-0.10, 0.45),
	ItemEnums.RarityType.MYTHIC: Vector2(-0.05, 0.55),
}

const PRIMARY_STATS: Array[StatEnums.Type] = [
	StatEnums.Type.STRENGTH,
	StatEnums.Type.ENDURANCE,
	StatEnums.Type.INTELLIGENCE,
	StatEnums.Type.WISDOM,
	StatEnums.Type.DEXTERITY,
]


static func get_equipment_roll_bounds(rarity_type: ItemEnums.RarityType) -> Vector2:
	return EQUIPMENT_ROLL_BOUNDS.get(rarity_type, Vector2(-0.10, 0.10)) as Vector2


static func get_equipment_stat_range(base_value: int, rarity_type: ItemEnums.RarityType) -> Vector2i:
	if base_value <= 0:
		return Vector2i(0, 0)
	var bounds: Vector2 = get_equipment_roll_bounds(rarity_type)
	var min_val: int = maxi(1, int(round(float(base_value) * (1.0 + bounds.x))))
	var max_val: int = maxi(min_val, int(round(float(base_value) * (1.0 + bounds.y))))
	return Vector2i(min_val, max_val)


static func roll_equipment_stat_offsets(
	def: EquipmentDefinition,
	rarity_type: ItemEnums.RarityType,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var out: Dictionary = {}
	if def == null or def.base_stats.is_empty():
		return out
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	for raw_key: Variant in def.base_stats.keys():
		var stat_type: StatEnums.Type = int(raw_key) as StatEnums.Type
		var base_val: int = int(def.base_stats[raw_key])
		if base_val <= 0:
			continue
		var range_v: Vector2i = get_equipment_stat_range(base_val, rarity_type)
		var rolled: int = local_rng.randi_range(range_v.x, range_v.y)
		var offset: int = rolled - base_val
		if offset != 0:
			out[stat_type] = offset
	return out


static func get_character_primary_roll_range(class_id: String, stat_type: StatEnums.Type) -> Vector2i:
	var job_def: JobDefinition = JobDefinition.get_for_class_id(class_id)
	var job_bonus: int = 0
	if job_def != null and job_def.stats != null:
		var bonus_stat: Stat = job_def.stats.get_by_type(stat_type)
		if bonus_stat != null:
			job_bonus = bonus_stat.get_value()
	var baseline: int = 5 + job_bonus
	if baseline >= 8:
		return Vector2i(-2, 3)
	return Vector2i(-1, 2)


static func roll_character_stat_rolls(
	class_id: String,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var out: Dictionary = {}
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()

	for stat_type: StatEnums.Type in PRIMARY_STATS:
		var range_v: Vector2i = get_character_primary_roll_range(class_id, stat_type)
		var offset: int = local_rng.randi_range(range_v.x, range_v.y)
		if offset != 0:
			out[stat_type] = offset
	return out


static func roll_random_appearance(rng: RandomNumberGenerator = null) -> CharacterAppearance:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	var skin: CharacterAppearance.SkinTone = local_rng.randi_range(
		int(CharacterAppearance.SkinTone.FAIR),
		int(CharacterAppearance.SkinTone.DEEP)
	) as CharacterAppearance.SkinTone
	var hair_style: CharacterAppearance.HairStyle = local_rng.randi_range(
		int(CharacterAppearance.HairStyle.SHORT),
		int(CharacterAppearance.HairStyle.BOB)
	) as CharacterAppearance.HairStyle
	var hair_color: CharacterAppearance.HairColor = local_rng.randi_range(
		int(CharacterAppearance.HairColor.BLONDE),
		int(CharacterAppearance.HairColor.BLACK)
	) as CharacterAppearance.HairColor
	return CharacterAppearance.new(skin, hair_style, hair_color)
