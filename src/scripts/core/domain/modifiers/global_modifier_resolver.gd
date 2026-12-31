class_name GlobalModifierResolver
extends RefCounted

## Single aggregation point resolving all permanent account-wide and active stage modifiers.


static func _resolve_research_state(account_or_research: Variant) -> LibraryResearchState:
	if account_or_research is LibraryResearchState:
		return account_or_research as LibraryResearchState
	if account_or_research is AccountState:
		return (account_or_research as AccountState).research_state
	return null


static func _parse_stat_type(raw_key: Variant) -> int:
	if raw_key is int:
		return int(raw_key)
	var key_str: String = str(raw_key).strip_edges()
	if key_str.is_empty():
		return -1
	if key_str.is_valid_int():
		return int(key_str)
	var upper_key: String = key_str.to_upper()
	var enum_keys: Array = StatEnums.Type.keys()
	for i: int in range(enum_keys.size()):
		if str(enum_keys[i]).to_upper() == upper_key:
			return int(StatEnums.Type[str(enum_keys[i])])
	return -1


static func resolve(
	account_or_research: Variant = null,
	world_progress: WorldMapProgress = null,
	encounter: StageEncounter = null
) -> GlobalModifiers:
	var mods: GlobalModifiers = GlobalModifiers.new()
	var st: LibraryResearchState = _resolve_research_state(account_or_research)
	if st != null:
		for node: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
			if node == null or not st.is_node_completed(node.id):
				continue
			if node.bonus_effects.is_empty():
				continue
			_accumulate_research_node(mods, node)

	if world_progress != null and mods.cleared_stage_buff_pct > 0.0:
		var stage_cleared: bool = false
		if encounter != null and not encounter.map_id.is_empty():
			stage_cleared = world_progress.is_stage_prestige_cleared(
				encounter.map_id,
				encounter.stage_number,
				encounter.prestige_level
			)
		else:
			stage_cleared = world_progress.is_selected_stage_cleared()
		if stage_cleared:
			mods.active_stage_buff_pct = mods.cleared_stage_buff_pct

	return mods


static func resolve_for_stage(
	account_or_research: Variant,
	world_progress: WorldMapProgress,
	map_id: String,
	stage_number: int,
	prestige_level: int = 0
) -> GlobalModifiers:
	var mods: GlobalModifiers = resolve(account_or_research, null, null)
	if (
		world_progress != null
		and mods.cleared_stage_buff_pct > 0.0
		and not map_id.is_empty()
		and world_progress.is_stage_prestige_cleared(map_id, stage_number, prestige_level)
	):
		mods.active_stage_buff_pct = mods.cleared_stage_buff_pct
	return mods


static func sync_derived_state(
	inventory: Inventory,
	account_or_research: Variant,
	_afk_state: AfkState = null
) -> bool:
	var mods: GlobalModifiers = resolve(account_or_research)
	if inventory == null:
		return false
	return inventory.set_bonus_size(mods.inventory_slots_bonus)


static func _accumulate_research_node(mods: GlobalModifiers, node: LibraryResearchNodeDefinition) -> void:
	var fx: Dictionary = node.bonus_effects

	var exp_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_EXP_PCT, 0.0)))
	if exp_val > 0.0:
		mods.exp_bonus_pct += exp_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_EXP_PCT,
			"value": exp_val,
		})

	var aurum_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_AURUM_PCT, 0.0)))
	if aurum_val > 0.0:
		mods.aurum_bonus_pct += aurum_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_AURUM_PCT,
			"value": aurum_val,
		})

	var drop_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_DROP_CHANCE_PCT, 0.0)))
	if drop_val > 0.0:
		mods.drop_chance_bonus_pct += drop_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_DROP_CHANCE_PCT,
			"value": drop_val,
		})

	var offline_exp_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_OFFLINE_EXP_PCT, 0.0)))
	if offline_exp_val > 0.0:
		mods.offline_exp_bonus_pct += offline_exp_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_OFFLINE_EXP_PCT,
			"value": offline_exp_val,
		})

	var inv_slots_val: int = maxi(0, int(fx.get(LibraryResearchNodeDefinition.BONUS_INVENTORY_SLOTS, 0)))
	if inv_slots_val > 0:
		mods.inventory_slots_bonus += inv_slots_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_INVENTORY_SLOTS,
			"value": inv_slots_val,
		})

	var res_slots_val: int = maxi(0, int(fx.get(LibraryResearchNodeDefinition.BONUS_RESEARCH_SLOTS, 0)))
	if res_slots_val > 0:
		mods.research_slots_bonus += res_slots_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_RESEARCH_SLOTS,
			"value": res_slots_val,
		})

	var res_speed_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_RESEARCH_SPEED_PCT, 0.0)))
	if res_speed_val > 0.0:
		mods.research_speed_pct += res_speed_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_RESEARCH_SPEED_PCT,
			"value": res_speed_val,
		})

	var afk_cap_val: int = maxi(0, int(fx.get(LibraryResearchNodeDefinition.BONUS_AFK_CAP_HOURS, 0)))
	if afk_cap_val > 0:
		mods.afk_cap_bonus_hours += afk_cap_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_AFK_CAP_HOURS,
			"value": afk_cap_val,
		})

	var stage_buff_val: float = maxf(0.0, float(fx.get(LibraryResearchNodeDefinition.BONUS_CLEARED_STAGE_BUFF_PCT, 0.0)))
	if stage_buff_val > 0.0:
		mods.cleared_stage_buff_pct += stage_buff_val
		mods.sources.append({
			"source_kind": "library_research",
			"source_id": node.id,
			"key": LibraryResearchNodeDefinition.BONUS_CLEARED_STAGE_BUFF_PCT,
			"value": stage_buff_val,
		})

	var raw_flat: Variant = fx.get(LibraryResearchNodeDefinition.BONUS_HERO_STAT_FLAT, null)
	if raw_flat is Dictionary:
		var flat_dict: Dictionary = raw_flat as Dictionary
		for raw_k: Variant in flat_dict.keys():
			var stat_int: int = _parse_stat_type(raw_k)
			var delta_int: int = int(flat_dict[raw_k])
			if stat_int < 0 or delta_int == 0:
				continue
			var st_type: StatEnums.Type = stat_int as StatEnums.Type
			mods.hero_stat_flat[st_type] = int(mods.hero_stat_flat.get(st_type, 0)) + delta_int
			mods.sources.append({
				"source_kind": "library_research",
				"source_id": node.id,
				"key": LibraryResearchNodeDefinition.BONUS_HERO_STAT_FLAT,
				"stat_type": st_type,
				"value": delta_int,
			})

	var raw_pct: Variant = fx.get(LibraryResearchNodeDefinition.BONUS_HERO_STAT_PCT, null)
	if raw_pct is Dictionary:
		var pct_dict: Dictionary = raw_pct as Dictionary
		for raw_k: Variant in pct_dict.keys():
			var stat_int: int = _parse_stat_type(raw_k)
			var delta_pct: float = float(pct_dict[raw_k])
			if stat_int < 0 or is_zero_approx(delta_pct):
				continue
			var st_type: StatEnums.Type = stat_int as StatEnums.Type
			mods.hero_stat_pct[st_type] = float(mods.hero_stat_pct.get(st_type, 0.0)) + delta_pct
			mods.sources.append({
				"source_kind": "library_research",
				"source_id": node.id,
				"key": LibraryResearchNodeDefinition.BONUS_HERO_STAT_PCT,
				"stat_type": st_type,
				"value": delta_pct,
			})
