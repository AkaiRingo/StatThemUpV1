class_name RarityStatModifier
extends Resource

## Stat multiplier tied to a specific StatEnums.Type within a Rarity resource.

@export var stat_type: StatEnums.Type = StatEnums.Type.STRENGTH
@export_range(0.01, 100.0, 0.05) var value: float = 1.0


func _init(
	p_stat_type: StatEnums.Type = StatEnums.Type.STRENGTH,
	p_value: float = 1.0
) -> void:
	stat_type = p_stat_type
	value = p_value
