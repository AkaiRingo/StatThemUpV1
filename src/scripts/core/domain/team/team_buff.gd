class_name TeamBuff
extends RefCounted

## Timed team-wide buff applied from consumables, persisting across battles and feeding Character BUFF stats.

var id: String = ""
var source_item_id: String = ""
var name_key: String = ""
var description_key: String = ""
var icon_path: String = ""
var stat_bonuses: Dictionary = {}
var remaining_turns: int = 0
var max_duration_turns: int = 0


func _init(p_config: Dictionary = {}) -> void:
	id = str(p_config.get("id", ""))
	source_item_id = str(p_config.get("source_item_id", id))
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	icon_path = str(p_config.get("icon_path", ""))
	var raw_bonuses: Variant = p_config.get("stat_bonuses", {})
	if raw_bonuses is Dictionary:
		for raw_key: Variant in (raw_bonuses as Dictionary).keys():
			var key_str: String = str(raw_key)
			if not key_str.is_valid_int():
				continue
			var stat_type: StatEnums.Type = int(key_str) as StatEnums.Type
			var raw_val: Variant = (raw_bonuses as Dictionary)[raw_key]
			var val: int = (raw_val as Stat).get_value() if raw_val is Stat else int(raw_val)
			if val > 0:
				stat_bonuses[stat_type] = val
	remaining_turns = maxi(0, int(p_config.get("remaining_turns", 0)))
	max_duration_turns = maxi(remaining_turns, int(p_config.get("max_duration_turns", remaining_turns)))


static func from_consumable(def: ConsumableDefinition) -> TeamBuff:
	if def == null or not def.has_effect():
		return null
	return TeamBuff.new({
		"id": def.id,
		"source_item_id": def.id,
		"name_key": def.display_name,
		"description_key": def.description,
		"icon_path": def.get_thumbnail_path(),
		"stat_bonuses": def.stat_bonuses,
		"remaining_turns": def.duration_turns,
		"max_duration_turns": def.duration_turns,
	})


func is_expired() -> bool:
	return remaining_turns <= 0


func tick(turns: int = 1) -> bool:
	if turns <= 0 or remaining_turns <= 0:
		return false
	remaining_turns = maxi(0, remaining_turns - turns)
	return true


func refresh_from(other: TeamBuff) -> void:
	if other == null:
		return
	remaining_turns = maxi(remaining_turns, other.remaining_turns)
	max_duration_turns = maxi(max_duration_turns, other.max_duration_turns)
	if not other.source_item_id.is_empty():
		source_item_id = other.source_item_id
	if not other.name_key.is_empty():
		name_key = other.name_key
	if not other.description_key.is_empty():
		description_key = other.description_key
	if not other.icon_path.is_empty():
		icon_path = other.icon_path
	if not other.stat_bonuses.is_empty():
		stat_bonuses = other.stat_bonuses.duplicate()


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


static func format_stat_bonuses_text(bonuses: Dictionary) -> String:
	var parts: Array[String] = []
	for stat_type: StatEnums.Type in StatEnums.all_types():
		var val: int = 0
		if bonuses.has(stat_type):
			val = int(bonuses[stat_type])
		elif bonuses.has(int(stat_type)):
			val = int(bonuses[int(stat_type)])
		if val > 0:
			parts.append("+%d %s" % [val, StatEnums.get_long_name(stat_type)])
	return ", ".join(parts)


func get_localized_effect_summary() -> String:
	return format_stat_bonuses_text(stat_bonuses)


func to_ui_dict() -> Dictionary:
	return {
		"id": id,
		"source_item_id": source_item_id,
		"name_key": name_key,
		"name": get_localized_name(),
		"description": get_localized_effect_summary(),
		"stat_bonuses": stat_bonuses.duplicate(),
		"is_debuff": false,
		"is_permanent": false,
		"icon_path": icon_path,
		"remaining_turns": remaining_turns,
		"stacks": 1,
		"potency": 0,
	}


func to_dict() -> Dictionary:
	var serialized_bonuses: Dictionary = {}
	for raw_key: Variant in stat_bonuses.keys():
		var val: int = int(stat_bonuses[raw_key])
		if val > 0:
			serialized_bonuses[str(int(raw_key))] = val
	return {
		"id": id,
		"source_item_id": source_item_id,
		"name_key": name_key,
		"description_key": description_key,
		"icon_path": icon_path,
		"stat_bonuses": serialized_bonuses,
		"remaining_turns": remaining_turns,
		"max_duration_turns": max_duration_turns,
	}


static func from_dict(data: Dictionary) -> TeamBuff:
	return TeamBuff.new(data)
