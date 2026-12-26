class_name WorldMapProgress
extends RefCounted

## Mutable progression state tracking cleared stages, unlocked chapters, and selected encounter.

signal changed()

var cleared_stage_by_map: Dictionary = {}
var selected_map_id: String = ""
var selected_stage: int = 1
var discovered_rune_ids: Dictionary = {}


func _init(
	p_cleared: Dictionary = {},
	p_selected_map_id: String = "",
	p_selected_stage: int = 1,
	p_discovered_runes: Dictionary = {}
) -> void:
	for k: Variant in p_cleared.keys():
		cleared_stage_by_map[str(k)] = maxi(0, int(p_cleared[k]))
	for raw_rune_id: Variant in p_discovered_runes.keys():
		var rid: String = str(raw_rune_id).strip_edges()
		if not rid.is_empty():
			discovered_rune_ids[rid] = maxi(0, int(p_discovered_runes[raw_rune_id]))
	var first_map: MapDefinition = MapDefinition.get_first_map()
	var default_id: String = first_map.id if first_map != null else ""
	if not p_selected_map_id.is_empty() and MapDefinition.get_by_id(p_selected_map_id) != null and is_map_unlocked(p_selected_map_id):
		selected_map_id = p_selected_map_id
	else:
		selected_map_id = default_id
	selected_stage = maxi(1, p_selected_stage)
	if not is_stage_unlocked(selected_map_id, selected_stage):
		selected_stage = 1


func get_highest_cleared_stage(map_id: String) -> int:
	return maxi(0, int(cleared_stage_by_map.get(map_id, 0)))


func is_map_unlocked(map_id: String) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return false
	if map_def.order_index <= 0:
		return true
	var maps: Array[MapDefinition] = MapDefinition.all_maps()
	var prev_idx: int = map_def.order_index - 1
	if prev_idx < 0 or prev_idx >= maps.size():
		return false
	var prev_map: MapDefinition = maps[prev_idx]
	var unlock_stage: int = prev_map.get_unlock_next_map_stage()
	if unlock_stage <= 0:
		return false
	return get_highest_cleared_stage(prev_map.id) >= unlock_stage


func is_stage_unlocked(map_id: String, stage_number: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	var total_stages: int = map_def.get_effective_stage_count() if map_def != null else 0
	if map_def == null or total_stages <= 0 or stage_number < 1 or stage_number > total_stages:
		return false
	if not is_map_unlocked(map_id):
		return false
	return stage_number <= (get_highest_cleared_stage(map_id) + 1)


func is_stage_cleared(map_id: String, stage_number: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	var total_stages: int = map_def.get_effective_stage_count() if map_def != null else 0
	if map_def == null or total_stages <= 0 or stage_number < 1 or stage_number > total_stages:
		return false
	return stage_number <= get_highest_cleared_stage(map_id)


func is_selected_stage_cleared() -> bool:
	if selected_map_id.is_empty():
		return false
	return is_stage_cleared(selected_map_id, selected_stage)


func get_active_stage_buff_bonus() -> float:
	if not is_selected_stage_cleared():
		return 0.0
	return GameConfiguration.get_cleared_stage_buff_bonus()


func mark_stage_cleared(map_id: String, stage_number: int) -> void:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return
	var total_stages: int = map_def.get_effective_stage_count()
	if total_stages <= 0:
		return
	var clamped: int = clampi(stage_number, 1, total_stages)
	var prev_cleared: int = get_highest_cleared_stage(map_id)
	if clamped > prev_cleared:
		cleared_stage_by_map[map_id] = clamped
		changed.emit()


func select_stage(map_id: String, stage_number: int) -> bool:
	if not is_stage_unlocked(map_id, stage_number):
		return false
	selected_map_id = map_id
	selected_stage = stage_number
	changed.emit()
	return true


func is_rune_discovered(rune_id: String) -> bool:
	var rid: String = rune_id.strip_edges()
	return not rid.is_empty() and discovered_rune_ids.has(rid)


func mark_rune_discovered(rune_id: String, discovered_at_utc: int = -1) -> bool:
	var rid: String = rune_id.strip_edges()
	if rid.is_empty() or discovered_rune_ids.has(rid):
		return false
	var ts: int = discovered_at_utc if discovered_at_utc >= 0 else int(Time.get_unix_time_from_system())
	discovered_rune_ids[rid] = maxi(0, ts)
	changed.emit()
	return true


func get_discovered_rune_ids() -> Array[String]:
	var out: Array[String] = []
	for raw_id: Variant in discovered_rune_ids.keys():
		var rid: String = str(raw_id)
		if not rid.is_empty():
			out.append(rid)
	out.sort()
	return out


func get_discovered_runes_map() -> Dictionary:
	return discovered_rune_ids.duplicate()


func to_dict() -> Dictionary:
	return {
		"cleared_stage_by_map": cleared_stage_by_map.duplicate(),
		"selected_map_id": selected_map_id,
		"selected_stage": selected_stage,
		"discovered_rune_ids": discovered_rune_ids.duplicate(),
	}


static func from_dict(data: Dictionary) -> WorldMapProgress:
	var raw_cleared: Variant = data.get("cleared_stage_by_map", {})
	var cleared_dict: Dictionary = raw_cleared as Dictionary if raw_cleared is Dictionary else {}
	var sel_map: String = str(data.get("selected_map_id", ""))
	var sel_stage: int = maxi(1, int(data.get("selected_stage", 1)))
	var raw_discovered: Variant = data.get("discovered_rune_ids", {})
	var discovered_dict: Dictionary = raw_discovered as Dictionary if raw_discovered is Dictionary else {}
	return WorldMapProgress.new(cleared_dict, sel_map, sel_stage, discovered_dict)
