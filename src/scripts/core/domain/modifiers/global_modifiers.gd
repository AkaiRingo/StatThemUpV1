class_name GlobalModifiers
extends RefCounted

## Immutable-style value object carrying resolved account-wide global modifiers and their sources.

var exp_bonus_pct: float = 0.0
var aurum_bonus_pct: float = 0.0
var drop_chance_bonus_pct: float = 0.0
var offline_exp_bonus_pct: float = 0.0
var inventory_slots_bonus: int = 0
var research_slots_bonus: int = 0
var research_speed_pct: float = 0.0
var afk_cap_bonus_hours: int = 0
var cleared_stage_buff_pct: float = 0.0
var active_stage_buff_pct: float = 0.0
var hero_stat_flat: Dictionary = {}
var hero_stat_pct: Dictionary = {}
var sources: Array[Dictionary] = []


static func empty() -> GlobalModifiers:
	return GlobalModifiers.new()


static func safe(mods: GlobalModifiers) -> GlobalModifiers:
	return mods if mods != null else GlobalModifiers.new()


func duplicate_mods() -> GlobalModifiers:
	var copy: GlobalModifiers = GlobalModifiers.new()
	copy.exp_bonus_pct = exp_bonus_pct
	copy.aurum_bonus_pct = aurum_bonus_pct
	copy.drop_chance_bonus_pct = drop_chance_bonus_pct
	copy.offline_exp_bonus_pct = offline_exp_bonus_pct
	copy.inventory_slots_bonus = inventory_slots_bonus
	copy.research_slots_bonus = research_slots_bonus
	copy.research_speed_pct = research_speed_pct
	copy.afk_cap_bonus_hours = afk_cap_bonus_hours
	copy.cleared_stage_buff_pct = cleared_stage_buff_pct
	copy.active_stage_buff_pct = active_stage_buff_pct
	copy.hero_stat_flat = hero_stat_flat.duplicate()
	copy.hero_stat_pct = hero_stat_pct.duplicate()
	for src: Dictionary in sources:
		copy.sources.append(src.duplicate(true))
	return copy


func with_active_stage_buff(pct: float) -> GlobalModifiers:
	var copy: GlobalModifiers = duplicate_mods()
	copy.active_stage_buff_pct = maxf(0.0, pct)
	return copy


func get_exp_multiplier() -> float:
	return 1.0 + maxf(0.0, exp_bonus_pct)


func get_aurum_multiplier() -> float:
	return 1.0 + maxf(0.0, aurum_bonus_pct)


func get_drop_chance_multiplier() -> float:
	return 1.0 + maxf(0.0, drop_chance_bonus_pct)


func get_effective_stage_buff_pct() -> float:
	return maxf(0.0, active_stage_buff_pct)


func get_hero_stat_flat(stat_type: StatEnums.Type) -> int:
	return int(hero_stat_flat.get(stat_type, 0))


func get_hero_stat_pct(stat_type: StatEnums.Type) -> float:
	return float(hero_stat_pct.get(stat_type, 0.0))


func has_any_hero_stat_modifiers() -> bool:
	return (not hero_stat_flat.is_empty()) or (not hero_stat_pct.is_empty())


func get_effective_hero_stat_pct(stat_type: StatEnums.Type, include_stage_buff: bool = true) -> float:
	var pct: float = get_hero_stat_pct(stat_type)
	if include_stage_buff and active_stage_buff_pct > 0.0 and StatusEffectDefinition.is_stage_buff_stat(stat_type):
		pct += active_stage_buff_pct
	return pct


func compute_hero_stat_bonus_delta(
	stat_type: StatEnums.Type,
	base_value: int,
	include_stage_buff: bool = true
) -> int:
	var pct_delta: float = get_effective_hero_stat_pct(stat_type, include_stage_buff)
	var flat_delta: int = get_hero_stat_flat(stat_type)
	if is_zero_approx(pct_delta) and flat_delta == 0:
		return 0
	var computed: int = int(round(float(base_value) * (1.0 + pct_delta))) + flat_delta
	if stat_type == StatEnums.Type.INITIATIVE or stat_type == StatEnums.Type.MAX_HEALTH:
		computed = maxi(1, computed)
	else:
		computed = maxi(0, computed)
	return computed - base_value


func get_stat_breakdown_entries(
	stat_type: StatEnums.Type,
	base_value: int,
	include_stage_buff: bool = true
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var total_delta: int = compute_hero_stat_bonus_delta(stat_type, base_value, include_stage_buff)

	var lib_pct: float = get_hero_stat_pct(stat_type)
	var lib_flat: int = get_hero_stat_flat(stat_type)
	var has_lib: bool = (not is_zero_approx(lib_pct)) or (lib_flat != 0)
	var lib_delta: int = 0
	if has_lib:
		var lib_computed: int = int(round(float(base_value) * (1.0 + lib_pct))) + lib_flat
		if stat_type == StatEnums.Type.INITIATIVE or stat_type == StatEnums.Type.MAX_HEALTH:
			lib_computed = maxi(1, lib_computed)
		else:
			lib_computed = maxi(0, lib_computed)
		lib_delta = lib_computed - base_value
		var lib_name: String = str(TranslationServer.translate("MOD_LIBRARY_RESEARCH"))
		var lib_label: String = "+ %s" % lib_name
		if not is_zero_approx(lib_pct) and lib_flat == 0:
			var pct_val: int = int(round(lib_pct * 100.0))
			var sign_str: String = "+" if pct_val >= 0 else ""
			lib_label = "+ %s (%s%d%%)" % [lib_name, sign_str, pct_val]
		entries.append({
			"node_name": "LibraryStatBonusContributionRow",
			"label": lib_label,
			"delta": lib_delta,
			"value_text": GameConfig.format_number(lib_delta),
		})

	var stage_pct: float = (
		active_stage_buff_pct
		if (include_stage_buff and active_stage_buff_pct > 0.0 and StatusEffectDefinition.is_stage_buff_stat(stat_type))
		else 0.0
	)
	if stage_pct > 0.0:
		var stage_delta: int = total_delta - lib_delta
		var stage_name: String = str(TranslationServer.translate("STATUS_STAGE_BUFF_NAME"))
		entries.append({
			"node_name": "StageBuffContributionRow",
			"label": "+ %s (+%d%%)" % [stage_name, int(round(stage_pct * 100.0))],
			"delta": stage_delta,
			"value_text": GameConfig.format_number(stage_delta),
		})

	return entries
