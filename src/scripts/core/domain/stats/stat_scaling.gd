class_name StatScaling
extends RefCounted

## Defines derived stat scaling ratios bound to primary stats on a Character's total StatGroup.

# Strength
var strength_to_physical_damage: float = 1.5
var strength_to_max_health: float = 2.0
var strength_to_crit_resistance: float = 0.3

# Endurance
var endurance_to_max_health: float = 5.0
var endurance_to_physical_defense: float = 1.2
var endurance_to_health_regeneration: float = 0.2

# Intelligence
var intelligence_to_magic_damage: float = 2.0
var intelligence_to_max_mana: float = 1.0
var intelligence_to_crit_chance: float = 0.2

# Wisdom
var wisdom_to_max_mana: float = 2.0
var wisdom_to_magic_defense: float = 1.2
var wisdom_to_mana_regeneration: float = 0.2

# Dexterity
var dexterity_to_initiative: float = 1.0
var dexterity_to_aim: float = 0.5
var dexterity_to_evasion: float = 0.2


func _init(
	p_strength_to_physical_damage: float = 1.5,
	p_strength_to_max_health: float = 2.0,
	p_strength_to_crit_resistance: float = 0.3,
	p_endurance_to_max_health: float = 5.0,
	p_endurance_to_physical_defense: float = 1.2,
	p_endurance_to_health_regeneration: float = 0.2,
	p_intelligence_to_magic_damage: float = 2.0,
	p_intelligence_to_max_mana: float = 1.0,
	p_intelligence_to_crit_chance: float = 0.2,
	p_wisdom_to_max_mana: float = 2.0,
	p_wisdom_to_magic_defense: float = 1.2,
	p_wisdom_to_mana_regeneration: float = 0.2,
	p_dexterity_to_initiative: float = 1.0,
	p_dexterity_to_aim: float = 0.5,
	p_dexterity_to_evasion: float = 0.2
) -> void:
	strength_to_physical_damage = p_strength_to_physical_damage
	strength_to_max_health = p_strength_to_max_health
	strength_to_crit_resistance = p_strength_to_crit_resistance
	endurance_to_max_health = p_endurance_to_max_health
	endurance_to_physical_defense = p_endurance_to_physical_defense
	endurance_to_health_regeneration = p_endurance_to_health_regeneration
	intelligence_to_magic_damage = p_intelligence_to_magic_damage
	intelligence_to_max_mana = p_intelligence_to_max_mana
	intelligence_to_crit_chance = p_intelligence_to_crit_chance
	wisdom_to_max_mana = p_wisdom_to_max_mana
	wisdom_to_magic_defense = p_wisdom_to_magic_defense
	wisdom_to_mana_regeneration = p_wisdom_to_mana_regeneration
	dexterity_to_initiative = p_dexterity_to_initiative
	dexterity_to_aim = p_dexterity_to_aim
	dexterity_to_evasion = p_dexterity_to_evasion


func register_bindings(stats: StatGroup) -> void:
	if stats == null:
		return

	# Strength
	stats.get_by_type(StatEnums.Type.P_DAMAGE).bind(
		stats.get_by_type(StatEnums.Type.STRENGTH),
		strength_to_physical_damage
	)
	stats.get_by_type(StatEnums.Type.MAX_HEALTH).bind(
		stats.get_by_type(StatEnums.Type.STRENGTH),
		strength_to_max_health
	)
	stats.get_by_type(StatEnums.Type.CRIT_RESISTANCE).bind(
		stats.get_by_type(StatEnums.Type.STRENGTH),
		strength_to_crit_resistance
	)

	# Endurance
	stats.get_by_type(StatEnums.Type.MAX_HEALTH).bind(
		stats.get_by_type(StatEnums.Type.ENDURANCE),
		endurance_to_max_health
	)
	stats.get_by_type(StatEnums.Type.P_DEFENSE).bind(
		stats.get_by_type(StatEnums.Type.ENDURANCE),
		endurance_to_physical_defense
	)
	stats.get_by_type(StatEnums.Type.HEALTH_REGENERATION).bind(
		stats.get_by_type(StatEnums.Type.ENDURANCE),
		endurance_to_health_regeneration
	)

	# Intelligence
	stats.get_by_type(StatEnums.Type.M_DAMAGE).bind(
		stats.get_by_type(StatEnums.Type.INTELLIGENCE),
		intelligence_to_magic_damage
	)
	stats.get_by_type(StatEnums.Type.MAX_MANA).bind(
		stats.get_by_type(StatEnums.Type.INTELLIGENCE),
		intelligence_to_max_mana
	)
	stats.get_by_type(StatEnums.Type.CRIT_CHANCE).bind(
		stats.get_by_type(StatEnums.Type.INTELLIGENCE),
		intelligence_to_crit_chance
	)

	# Wisdom
	stats.get_by_type(StatEnums.Type.MAX_MANA).bind(
		stats.get_by_type(StatEnums.Type.WISDOM),
		wisdom_to_max_mana
	)
	stats.get_by_type(StatEnums.Type.M_DEFENSE).bind(
		stats.get_by_type(StatEnums.Type.WISDOM),
		wisdom_to_magic_defense
	)
	stats.get_by_type(StatEnums.Type.MANA_REGENERATION).bind(
		stats.get_by_type(StatEnums.Type.WISDOM),
		wisdom_to_mana_regeneration
	)

	# Dexterity
	stats.get_by_type(StatEnums.Type.INITIATIVE).bind(
		stats.get_by_type(StatEnums.Type.DEXTERITY),
		dexterity_to_initiative
	)
	stats.get_by_type(StatEnums.Type.AIM).bind(
		stats.get_by_type(StatEnums.Type.DEXTERITY),
		dexterity_to_aim
	)
	stats.get_by_type(StatEnums.Type.EVASION).bind(
		stats.get_by_type(StatEnums.Type.DEXTERITY),
		dexterity_to_evasion
	)


func get_derived_bonus_from_primaries(stat_type: StatEnums.Type, primary_values: Dictionary) -> int:
	var str_v: float = float(primary_values.get(StatEnums.Type.STRENGTH, 0))
	var end_v: float = float(primary_values.get(StatEnums.Type.ENDURANCE, 0))
	var int_v: float = float(primary_values.get(StatEnums.Type.INTELLIGENCE, 0))
	var wis_v: float = float(primary_values.get(StatEnums.Type.WISDOM, 0))
	var dex_v: float = float(primary_values.get(StatEnums.Type.DEXTERITY, 0))
	match stat_type:
		StatEnums.Type.P_DAMAGE:
			return int(round(str_v * strength_to_physical_damage))
		StatEnums.Type.MAX_HEALTH:
			return int(round(str_v * strength_to_max_health)) + int(round(end_v * endurance_to_max_health))
		StatEnums.Type.CRIT_RESISTANCE:
			return int(round(str_v * strength_to_crit_resistance))
		StatEnums.Type.P_DEFENSE:
			return int(round(end_v * endurance_to_physical_defense))
		StatEnums.Type.HEALTH_REGENERATION:
			return int(round(end_v * endurance_to_health_regeneration))
		StatEnums.Type.M_DAMAGE:
			return int(round(int_v * intelligence_to_magic_damage))
		StatEnums.Type.MAX_MANA:
			return int(round(int_v * intelligence_to_max_mana)) + int(round(wis_v * wisdom_to_max_mana))
		StatEnums.Type.CRIT_CHANCE:
			return int(round(int_v * intelligence_to_crit_chance))
		StatEnums.Type.M_DEFENSE:
			return int(round(wis_v * wisdom_to_magic_defense))
		StatEnums.Type.MANA_REGENERATION:
			return int(round(wis_v * wisdom_to_mana_regeneration))
		StatEnums.Type.INITIATIVE:
			return int(round(dex_v * dexterity_to_initiative))
		StatEnums.Type.AIM:
			return int(round(dex_v * dexterity_to_aim))
		StatEnums.Type.EVASION:
			return int(round(dex_v * dexterity_to_evasion))
	return 0