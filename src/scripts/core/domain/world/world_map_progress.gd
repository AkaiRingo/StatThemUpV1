class_name WorldMapProgress
extends RefCounted

## Mutable progression state tracking cleared stages, unlocked chapters, and selected encounter.

signal changed()

var cleared_stage_by_map: Dictionary = {}
var cleared_prestige_by_stage: Dictionary = {}
var unlocked_map_ids: Dictionary = {}
var selected_map_id: String = ""
var selected_stage: int = 1
var selected_prestige: int = 0
var discovered_rune_ids: Dictionary = {}


func _init(
	p_cleared: Dictionary = {},
	p_selected_map_id: String = "",
	p_selected_stage: int = 1,
	p_discovered_runes: Dictionary = {},
	p_cleared_prestige: Dictionary = {},
	p_selected_prestige: int = 0,
	p_unlocked_maps: Dictionary = {}
) -> void:
	for k: Variant in p_cleared.keys():
		cleared_stage_by_map[str(k)] = maxi(0, int(p_cleared[k]))
	for raw_sk: Variant in p_cleared_prestige.keys():
		var sk: String = str(raw_sk).strip_edges()
		if not sk.is_empty():
			var val: int = int(p_cleared_prestige[raw_sk])
			if val >= 0:
				cleared_prestige_by_stage[sk] = PrestigeScaling.clamp_prestige(val)
	for raw_rune_id: Variant in p_discovered_runes.keys():
		var rid: String = str(raw_rune_id).strip_edges()
		if not rid.is_empty():
			discovered_rune_ids[rid] = maxi(0, int(p_discovered_runes[raw_rune_id]))
	for raw_map_id: Variant in p_unlocked_maps.keys():
		var mid: String = str(raw_map_id).strip_edges()
		if not mid.is_empty():
			unlocked_map_ids[mid] = maxi(0, int(p_unlocked_maps[raw_map_id]))
	var first_map: MapDefinition = MapDefinition.get_first_map()
	var default_id: String = first_map.id if first_map != null else ""
	if not p_selected_map_id.is_empty() and MapDefinition.get_by_id(p_selected_map_id) != null and is_map_unlocked(p_selected_map_id):
		selected_map_id = p_selected_map_id
	else:
		selected_map_id = default_id
	selected_stage = maxi(1, p_selected_stage)
	if not is_stage_unlocked(selected_map_id, selected_stage):
		selected_stage = 1
	var clamped_sel_p: int = PrestigeScaling.clamp_prestige(p_selected_prestige)
	if is_prestige_unlocked(selected_map_id, selected_stage, clamped_sel_p):
		selected_prestige = clamped_sel_p
	else:
		selected_prestige = 0


static func make_stage_key(map_id: String, stage_number: int) -> String:
	return "%s:%d" % [map_id.strip_edges(), maxi(1, stage_number)]


func get_highest_cleared_stage(map_id: String) -> int:
	return maxi(0, int(cleared_stage_by_map.get(map_id, 0)))


func get_highest_cleared_prestige(map_id: String, stage_number: int) -> int:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	var total_stages: int = map_def.get_effective_stage_count() if map_def != null else 0
	if map_def == null or total_stages <= 0 or stage_number < 1 or stage_number > total_stages:
		return -1
	var key: String = make_stage_key(map_id, stage_number)
	if cleared_prestige_by_stage.has(key):
		return PrestigeScaling.clamp_prestige(int(cleared_prestige_by_stage[key]))
	if stage_number <= get_highest_cleared_stage(map_id):
		return 0
	return -1


func unlock_map(map_id: String, unlocked_at_utc: int = -1) -> bool:
	var clean_id: String = map_id.strip_edges()
	if clean_id.is_empty() or MapDefinition.get_by_id(clean_id) == null:
		return false
	if unlocked_map_ids.has(clean_id):
		return false
	var ts: int = unlocked_at_utc if unlocked_at_utc >= 0 else int(Time.get_unix_time_from_system())
	unlocked_map_ids[clean_id] = maxi(0, ts)
	changed.emit()
	return true


func is_map_unlocked(map_id: String) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return false
	if map_def.unlock_mode == MapDefinition.UnlockMode.FREE:
		return true
	if unlocked_map_ids.has(map_def.id):
		return true
	if map_def.unlock_mode == MapDefinition.UnlockMode.KEY_ITEM:
		return false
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


func is_stage_prestige_cleared(map_id: String, stage_number: int, prestige_level: int = 0) -> bool:
	if prestige_level < 0:
		return false
	var highest: int = get_highest_cleared_prestige(map_id, stage_number)
	return highest >= prestige_level


func is_prestige_unlocked(
	map_id: String,
	stage_number: int,
	prestige_level: int,
	account_state: AccountState = null
) -> bool:
	if not is_stage_unlocked(map_id, stage_number):
		return false
	if prestige_level < 0 or prestige_level > GameConfiguration.get_max_prestige_level():
		return false
	if prestige_level == 0:
		return true
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null or not map_def.is_battle_stage(stage_number):
		return false
	if account_state != null and not LibraryFeatureService.is_feature_unlocked(account_state, LibraryFeatureService.FEATURE_STAGE_PRESTIGE):
		return false
	var highest: int = get_highest_cleared_prestige(map_id, stage_number)
	return highest >= 0 and prestige_level <= (highest + 1)


func get_max_selectable_prestige(
	map_id: String,
	stage_number: int,
	account_state: AccountState = null
) -> int:
	if not is_stage_unlocked(map_id, stage_number):
		return 0
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null or not map_def.is_battle_stage(stage_number):
		return 0
	if account_state != null and not LibraryFeatureService.is_feature_unlocked(account_state, LibraryFeatureService.FEATURE_STAGE_PRESTIGE):
		return 0
	var highest: int = get_highest_cleared_prestige(map_id, stage_number)
	if highest < 0:
		return 0
	return mini(GameConfiguration.get_max_prestige_level(), highest + 1)


func get_default_prestige_for_stage(
	map_id: String,
	stage_number: int,
	account_state: AccountState = null
) -> int:
	if not is_stage_unlocked(map_id, stage_number):
		return 0
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null or not map_def.is_battle_stage(stage_number):
		return 0
	if account_state != null and not LibraryFeatureService.is_feature_unlocked(account_state, LibraryFeatureService.FEATURE_STAGE_PRESTIGE):
		return 0
	return maxi(0, get_highest_cleared_prestige(map_id, stage_number))


func is_selected_stage_cleared() -> bool:
	if selected_map_id.is_empty():
		return false
	return is_stage_prestige_cleared(selected_map_id, selected_stage, selected_prestige)


func get_active_stage_buff_bonus(account_state: AccountState = null) -> float:
	if account_state == null or not is_selected_stage_cleared():
		return 0.0
	return GlobalModifierResolver.resolve(account_state, self).active_stage_buff_pct


func mark_stage_cleared(map_id: String, stage_number: int) -> void:
	mark_stage_prestige_cleared(map_id, stage_number, 0)


func mark_stage_prestige_cleared(map_id: String, stage_number: int, prestige_level: int) -> void:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return
	var total_stages: int = map_def.get_effective_stage_count()
	if total_stages <= 0:
		return
	var clamped_stage: int = clampi(stage_number, 1, total_stages)
	var clamped_prestige: int = PrestigeScaling.clamp_prestige(prestige_level)
	var did_change: bool = false

	var prev_cleared: int = get_highest_cleared_stage(map_id)
	if clamped_stage > prev_cleared:
		cleared_stage_by_map[map_id] = clamped_stage
		did_change = true

	var stage_key: String = make_stage_key(map_id, clamped_stage)
	var prev_best_p: int = int(cleared_prestige_by_stage.get(stage_key, -1))
	if clamped_prestige > prev_best_p:
		cleared_prestige_by_stage[stage_key] = clamped_prestige
		did_change = true

	if did_change:
		changed.emit()


func select_stage(map_id: String, stage_number: int, prestige_level: int = 0) -> bool:
	if not is_stage_unlocked(map_id, stage_number):
		return false
	var clamped_p: int = PrestigeScaling.clamp_prestige(prestige_level)
	if not is_prestige_unlocked(map_id, stage_number, clamped_p):
		return false
	selected_map_id = map_id
	selected_stage = stage_number
	selected_prestige = clamped_p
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
		"cleared_prestige_by_stage": cleared_prestige_by_stage.duplicate(),
		"unlocked_map_ids": unlocked_map_ids.duplicate(),
		"selected_map_id": selected_map_id,
		"selected_stage": selected_stage,
		"selected_prestige": selected_prestige,
		"discovered_rune_ids": discovered_rune_ids.duplicate(),
	}


static func from_dict(data: Dictionary) -> WorldMapProgress:
	var raw_cleared: Variant = data.get("cleared_stage_by_map", {})
	var cleared_dict: Dictionary = raw_cleared as Dictionary if raw_cleared is Dictionary else {}
	var raw_cleared_p: Variant = data.get("cleared_prestige_by_stage", {})
	var cleared_p_dict: Dictionary = raw_cleared_p as Dictionary if raw_cleared_p is Dictionary else {}
	var raw_unlocked_maps: Variant = data.get("unlocked_map_ids", {})
	var unlocked_maps_dict: Dictionary = raw_unlocked_maps as Dictionary if raw_unlocked_maps is Dictionary else {}
	var sel_map: String = str(data.get("selected_map_id", ""))
	var sel_stage: int = maxi(1, int(data.get("selected_stage", 1)))
	var sel_prestige: int = maxi(0, int(data.get("selected_prestige", 0)))
	var raw_discovered: Variant = data.get("discovered_rune_ids", {})
	var discovered_dict: Dictionary = raw_discovered as Dictionary if raw_discovered is Dictionary else {}
	return WorldMapProgress.new(cleared_dict, sel_map, sel_stage, discovered_dict, cleared_p_dict, sel_prestige, unlocked_maps_dict)
