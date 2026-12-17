class_name StatScaling
extends RefCounted

## Defines derived stat scaling ratios bound to primary stats on a Character's total StatGroup.

var endurance_to_max_health: float = 5.0
var wisdom_to_max_mana: float = 2.0
var strength_to_physical_damage: float = 1.0
var intelligence_to_magic_damage: float = 2.0
var endurance_to_physical_defense: float = 1.2
var wisdom_to_magic_defense: float = 1.2
var dexterity_to_initiative: float = 1.0


func _init(
	p_endurance_to_max_health: float = 5.0,
	p_wisdom_to_max_mana: float = 2.0,
	p_strength_to_physical_damage: float = 1.0,
	p_intelligence_to_magic_damage: float = 2.0,
	p_endurance_to_physical_defense: float = 1.2,
	p_wisdom_to_magic_defense: float = 1.2,
	p_dexterity_to_initiative: float = 1.0
) -> void:
	endurance_to_max_health = p_endurance_to_max_health
	wisdom_to_max_mana = p_wisdom_to_max_mana
	strength_to_physical_damage = p_strength_to_physical_damage
	intelligence_to_magic_damage = p_intelligence_to_magic_damage
	endurance_to_physical_defense = p_endurance_to_physical_defense
	wisdom_to_magic_defense = p_wisdom_to_magic_defense
	dexterity_to_initiative = p_dexterity_to_initiative


func register_bindings(stats: StatGroup) -> void:
	if stats == null:
		return
	stats.get_by_type(StatEnums.Type.MAX_HEALTH).bind(
		stats.get_by_type(StatEnums.Type.ENDURANCE),
		endurance_to_max_health
	)
	stats.get_by_type(StatEnums.Type.MAX_MANA).bind(
		stats.get_by_type(StatEnums.Type.WISDOM),
		wisdom_to_max_mana
	)
	stats.get_by_type(StatEnums.Type.P_DAMAGE).bind(
		stats.get_by_type(StatEnums.Type.STRENGTH),
		strength_to_physical_damage
	)
	stats.get_by_type(StatEnums.Type.M_DAMAGE).bind(
		stats.get_by_type(StatEnums.Type.INTELLIGENCE),
		intelligence_to_magic_damage
	)
	stats.get_by_type(StatEnums.Type.P_DEFENSE).bind(
		stats.get_by_type(StatEnums.Type.ENDURANCE),
		endurance_to_physical_defense
	)
	stats.get_by_type(StatEnums.Type.M_DEFENSE).bind(
		stats.get_by_type(StatEnums.Type.WISDOM),
		wisdom_to_magic_defense
	)
	stats.get_by_type(StatEnums.Type.INITIATIVE).bind(
		stats.get_by_type(StatEnums.Type.DEXTERITY),
		dexterity_to_initiative
	)
