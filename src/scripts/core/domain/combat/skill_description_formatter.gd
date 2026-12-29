class_name SkillDescriptionFormatter
extends RefCounted

## Resolves tokenized skill description templates into plain text or interactive BBCode links.

const STATUS_BUFF_HEX: String = "#6ce88c"
const STATUS_SHIELD_HEX: String = "#78c6ff"
const STATUS_DEBUFF_HEX: String = "#ff7a7a"
const VALUE_DAMAGE_HEX: String = "#f8dc78"
const VALUE_PHYS_DAMAGE_HEX: String = "#f4935a"
const VALUE_MAGIC_DAMAGE_HEX: String = "#c49bff"
const VALUE_HEAL_HEX: String = "#78eca0"
const VALUE_SHIELD_HEX: String = "#78c6ff"
const VALUE_ACCENT_HEX: String = "#f8dc78"

const DAMAGE_TYPE_COLORS: Dictionary = {
	CombatEnums.DamageType.FIRE: "#ff965a",
	CombatEnums.DamageType.ICE: "#82d8ff",
	CombatEnums.DamageType.POISON: "#8ee064",
	CombatEnums.DamageType.MAGICAL: "#c49bff",
	CombatEnums.DamageType.LIGHTNING: "#ffe066",
	CombatEnums.DamageType.PHYSICAL: "#f2dca0",
	CombatEnums.DamageType.TRUE: "#f5f0ff",
}


static func format_plain(skill: SkillDefinition, owner: Character = null, stats_override: StatGroup = null) -> String:
	return _format(skill, false, owner, stats_override)


static func format_bbcode(skill: SkillDefinition, owner: Character = null, stats_override: StatGroup = null) -> String:
	return _format(skill, true, owner, stats_override)


static func extract_status_ids(skill: SkillDefinition, owner: Character = null) -> Array[String]:
	var ids: Array[String] = []
	if skill == null:
		return ids
	var template: String = skill.get_raw_description_template()
	if not template.is_empty():
		var regex: RegEx = RegEx.create_from_string("\\{status:([^\\|\\}]+)")
		if regex != null:
			var matches: Array[RegExMatch] = regex.search_all(template)
			for m: RegExMatch in matches:
				var status_id: String = m.get_string(1).strip_edges()
				if status_id.is_empty() or ids.has(status_id):
					continue
				if StatusEffectDefinition.get_by_id(status_id) != null:
					ids.append(status_id)
	if owner != null:
		var resolved: Dictionary = SkillModifierResolver.resolve_skill(skill, owner)
		var raw_extra: Variant = resolved.get("extra_status_effects", [])
		if raw_extra is Array:
			for item: Variant in raw_extra as Array:
				if item is SkillEffectData:
					var st_id: String = (item as SkillEffectData).status_id.strip_edges()
					if not st_id.is_empty() and not ids.has(st_id) and StatusEffectDefinition.get_by_id(st_id) != null:
						ids.append(st_id)
	return ids


static func compute_owner_effect_value(
	fx: SkillEffectData,
	owner: Character,
	stats_override: StatGroup = null,
	skill_level: int = 1
) -> int:
	if fx == null or (owner == null and stats_override == null):
		return -1
	if (
		fx.kind != CombatEnums.SkillEffectKind.DAMAGE
		and fx.kind != CombatEnums.SkillEffectKind.HEAL
		and fx.kind != CombatEnums.SkillEffectKind.SHIELD
	):
		return -1
	if fx.multiplier <= 0.0 and fx.flat_value <= 0:
		return -1
	var stats: StatGroup = stats_override if stats_override != null else (owner.get_total_stats() if owner != null else null)
	if stats == null:
		return -1
	var st: Stat = stats.get_by_type(fx.scaling_stat)
	var stat_val: int = st.get_value() if st != null else 0
	var eff_mult: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
	var eff_flat: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
	return maxi(1, int(round(float(stat_val) * eff_mult)) + eff_flat)


static func format_pure_scaling(fx: SkillEffectData, skill_level: int = 1) -> String:
	if fx == null:
		return "0"
	var parts: Array[String] = []
	var owner_part: String = _format_owner_scaling_part(fx, skill_level)
	if not owner_part.is_empty():
		parts.append(owner_part)
	if fx.target_max_hp_ratio > 0.0:
		parts.append(_format_target_hp_part(fx.target_max_hp_ratio))
	return " + ".join(parts) if not parts.is_empty() else "0"


static func format_scaling_amount(
	fx: SkillEffectData,
	owner: Character = null,
	stats_override: StatGroup = null,
	skill_level: int = 1
) -> String:
	if fx == null:
		return "0"
	var parts: Array[String] = []
	var owner_part: String = _format_owner_scaling_part(fx, skill_level)
	if not owner_part.is_empty():
		var abs_val: int = compute_owner_effect_value(fx, owner, stats_override, skill_level)
		if abs_val > 0:
			parts.append("%d (%s)" % [abs_val, owner_part])
		else:
			parts.append(owner_part)
	if fx.target_max_hp_ratio > 0.0:
		parts.append(_format_target_hp_part(fx.target_max_hp_ratio))
	return " + ".join(parts) if not parts.is_empty() else "0"


static func format_regen_description(owner: Character = null, stats_override: StatGroup = null) -> String:
	if owner == null and stats_override == null:
		var regen_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("regen")
		return regen_def.get_localized_description() if regen_def != null else ""
	var stats: StatGroup = stats_override if stats_override != null else (owner.get_total_stats() if owner != null else null)
	var m_stat: Stat = stats.get_by_type(StatEnums.Type.M_DAMAGE) if stats != null else null
	var caster_m: int = m_stat.get_value() if m_stat != null else 0
	var bonus: int = int(round(float(caster_m) * 0.25))
	var hp_short: String = _get_compact_stat_name(StatEnums.Type.MAX_HEALTH)
	var m_short: String = _get_compact_stat_name(StatEnums.Type.M_DAMAGE)
	return str(TranslationServer.translate("SKILL_REGEN_OWNER_DESC_FMT")) % [hp_short, bonus, m_short]


static func format_turns(turns: int) -> String:
	if turns <= 1:
		return str(TranslationServer.translate("PARTY_STATUS_TURN"))
	return str(TranslationServer.translate("PARTY_STATUS_TURNS")) % turns


static func get_status_accent_hex(status_id: String, status_def: StatusEffectDefinition) -> String:
	if status_id == "shield":
		return STATUS_SHIELD_HEX
	if status_def != null and status_def.is_debuff:
		return STATUS_DEBUFF_HEX
	return STATUS_BUFF_HEX


static func _format(
	skill: SkillDefinition,
	use_bbcode: bool,
	owner: Character = null,
	stats_override: StatGroup = null
) -> String:
	if skill == null:
		return ""
	var template: String = skill.get_raw_description_template()
	if template.is_empty():
		return ""

	var resolved: Dictionary = {}
	var effects_source: Array[SkillEffectData] = skill.effects
	if owner != null:
		resolved = SkillModifierResolver.resolve_skill(skill, owner)
		var raw_fx: Variant = resolved.get("effects", [])
		if raw_fx is Array:
			var typed_fx: Array[SkillEffectData] = []
			for item: Variant in raw_fx as Array:
				if item is SkillEffectData:
					typed_fx.append(item as SkillEffectData)
			effects_source = typed_fx

	var out: String = template
	var regex: RegEx = RegEx.create_from_string("\\{([^\\}]+)\\}")
	if regex != null:
		var matches: Array[RegExMatch] = regex.search_all(template)
		if not matches.is_empty():
			out = ""
			var last_end: int = 0
			for m: RegExMatch in matches:
				var start_pos: int = m.get_start()
				var end_pos: int = m.get_end()
				if start_pos > last_end:
					out += template.substr(last_end, start_pos - last_end)
				out += _resolve_token(m.get_string(1), m.get_string(0), effects_source, use_bbcode, owner, stats_override)
				last_end = end_pos
			if last_end < template.length():
				out += template.substr(last_end)

	if owner != null and not resolved.is_empty():
		var extra_lines: Array[String] = _build_rune_extra_lines(template, resolved, use_bbcode)
		if not extra_lines.is_empty():
			out += "\n" + "\n".join(extra_lines)

	return out


static func _build_rune_extra_lines(
	raw_template: String,
	resolved: Dictionary,
	use_bbcode: bool
) -> Array[String]:
	var lines: Array[String] = []
	var bonus_crit: int = int(resolved.get("bonus_crit_chance", 0))
	if bonus_crit > 0 and not raw_template.contains("{crit_"):
		var crit_txt: String = "+%d%%" % bonus_crit
		var crit_fmt: String = ("[color=%s]%s[/color]" % [VALUE_ACCENT_HEX, crit_txt]) if use_bbcode else crit_txt
		lines.append(str(TranslationServer.translate("SKILL_RUNE_EXTRA_CRIT_FMT")) % crit_fmt)

	var extra_cleanse: int = int(resolved.get("extra_cleanse_without_base", 0))
	if extra_cleanse > 0:
		var cl_txt: String = (
			str(TranslationServer.translate("SKILL_RUNE_EXTRA_CLEANSE_ONE"))
			if extra_cleanse == 1
			else str(TranslationServer.translate("SKILL_RUNE_EXTRA_CLEANSE_MANY")) % extra_cleanse
		)
		lines.append(("[color=%s]%s[/color]" % [VALUE_HEAL_HEX, cl_txt]) if use_bbcode else cl_txt)

	var raw_extra_st: Variant = resolved.get("extra_status_effects", [])
	if raw_extra_st is Array:
		for item: Variant in raw_extra_st as Array:
			if not (item is SkillEffectData):
				continue
			var fx: SkillEffectData = item as SkillEffectData
			var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(fx.status_id)
			var st_name: String = st_def.get_localized_name() if st_def != null else fx.status_id.capitalize()
			var st_label: String = (
				"[url=status:%s][color=%s][u]%s[/u][/color][/url]" % [fx.status_id, get_status_accent_hex(fx.status_id, st_def), st_name]
				if use_bbcode
				else st_name
			)
			var chance_txt: String = "%d%%" % roundi(fx.status_chance * 100.0)
			var chance_fmt: String = ("[color=%s]%s[/color]" % [VALUE_ACCENT_HEX, chance_txt]) if use_bbcode else chance_txt
			lines.append(str(TranslationServer.translate("SKILL_RUNE_EXTRA_STATUS_FMT")) % [
				chance_fmt,
				st_label,
				format_turns(fx.status_duration),
			])

	var lifesteal_ratio: float = float(resolved.get("lifesteal_ratio", 0.0))
	if lifesteal_ratio > 0.0:
		var ls_txt: String = "%d%%" % roundi(lifesteal_ratio * 100.0)
		var ls_fmt: String = ("[color=%s]%s[/color]" % [VALUE_HEAL_HEX, ls_txt]) if use_bbcode else ls_txt
		lines.append(str(TranslationServer.translate("SKILL_RUNE_EXTRA_LIFESTEAL_FMT")) % ls_fmt)

	var splash_ratio: float = float(resolved.get("splash_damage_ratio", 0.0))
	if splash_ratio > 0.0:
		var sp_txt: String = "%d%%" % roundi(splash_ratio * 100.0)
		var sp_fmt: String = ("[color=%s]%s[/color]" % [VALUE_DAMAGE_HEX, sp_txt]) if use_bbcode else sp_txt
		lines.append(str(TranslationServer.translate("SKILL_RUNE_EXTRA_SPLASH_FMT")) % sp_fmt)

	return lines


static func _resolve_token(
	token_body: String,
	raw_token: String,
	effects_source: Array[SkillEffectData],
	use_bbcode: bool,
	owner: Character = null,
	stats_override: StatGroup = null
) -> String:
	if token_body.begins_with("status:"):
		var rest: String = token_body.substr(7)
		var pipe_idx: int = rest.find("|")
		var status_id: String = (rest.substr(0, pipe_idx) if pipe_idx >= 0 else rest).strip_edges()
		var custom_label: String = rest.substr(pipe_idx + 1) if pipe_idx >= 0 else ""
		var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(status_id)
		var label: String = custom_label
		if label.is_empty():
			label = st_def.get_localized_name() if st_def != null else status_id.capitalize()
		if not use_bbcode:
			return label
		var hex: String = get_status_accent_hex(status_id, st_def)
		return "[url=status:%s][color=%s][u]%s[/u][/color][/url]" % [status_id, hex, label]

	var sep: int = token_body.find("_")
	if sep <= 0:
		return raw_token
	var kind_str: String = token_body.substr(0, sep)
	var idx_str: String = token_body.substr(sep + 1)
	if not idx_str.is_valid_int():
		return raw_token
	var idx: int = idx_str.to_int()
	if idx < 0 or idx >= effects_source.size():
		return raw_token
	var fx: SkillEffectData = effects_source[idx]
	if fx == null:
		return raw_token

	var val_hex: String = _get_effect_value_hex(fx)
	match kind_str:
		"val":
			var amount_str: String = format_scaling_amount(fx, owner, stats_override, 1)
			if not use_bbcode:
				return amount_str
			return "[color=%s]%s[/color]" % [val_hex, amount_str]
		"abs":
			var abs_val: int = compute_owner_effect_value(fx, owner, stats_override, 1)
			if abs_val <= 0:
				return ""
			if not use_bbcode:
				return "%d " % abs_val
			return "[color=%s]%d[/color] " % [val_hex, abs_val]
		"scale":
			var pure_str: String = format_pure_scaling(fx, 1)
			if not use_bbcode:
				return pure_str
			return "[color=%s]%s[/color]" % [val_hex, pure_str]
		"elmdmg":
			var dmg_plain: String = CombatEnums.get_damage_type_name(fx.damage_type)
			var scale_plain: String = format_pure_scaling(fx, 1)
			var dmg_hex: String = str(DAMAGE_TYPE_COLORS.get(fx.damage_type, val_hex))
			var dmg_colored: String = ("[color=%s]%s[/color]" % [dmg_hex, dmg_plain]) if use_bbcode else dmg_plain
			var scale_colored: String = ("[color=%s]%s[/color]" % [val_hex, scale_plain]) if use_bbcode else scale_plain
			var elem_abs: int = compute_owner_effect_value(fx, owner, stats_override, 1)
			if elem_abs > 0:
				var abs_colored: String = ("[color=%s]%d[/color]" % [val_hex, elem_abs]) if use_bbcode else str(elem_abs)
				return str(TranslationServer.translate("SKILL_ELEM_DMG_WITH_VAL_FMT")) % [abs_colored, dmg_colored, scale_colored]
			return str(TranslationServer.translate("SKILL_ELEM_DMG_NO_VAL_FMT")) % [scale_colored, dmg_colored]
		"dmg":
			var dmg_str: String = CombatEnums.get_damage_type_name(fx.damage_type)
			if not use_bbcode:
				return dmg_str
			var dmg_col: String = str(DAMAGE_TYPE_COLORS.get(fx.damage_type, VALUE_DAMAGE_HEX))
			return "[color=%s]%s[/color]" % [dmg_col, dmg_str]
		"dur":
			return format_turns(fx.status_duration)
		"chance":
			var chance_str: String = "%d%%" % roundi(fx.status_chance * 100.0)
			if not use_bbcode:
				return chance_str
			return "[color=%s]%s[/color]" % [VALUE_ACCENT_HEX, chance_str]
		"crit":
			var crit_str: String = "+%d%%" % fx.bonus_crit_chance
			if not use_bbcode:
				return crit_str
			return "[color=%s]%s[/color]" % [VALUE_ACCENT_HEX, crit_str]
		"cleanse":
			var cleanse_str: String = (
				str(TranslationServer.translate("SKILL_CLEANSE_ONE"))
				if fx.cleanse_count == 1
				else str(TranslationServer.translate("SKILL_CLEANSE_MANY")) % fx.cleanse_count
			)
			if not use_bbcode:
				return cleanse_str
			return "[color=%s]%s[/color]" % [VALUE_HEAL_HEX, cleanse_str]
	return raw_token


static func _get_effect_value_hex(fx: SkillEffectData) -> String:
	if fx.kind == CombatEnums.SkillEffectKind.HEAL:
		return VALUE_HEAL_HEX
	if fx.kind == CombatEnums.SkillEffectKind.SHIELD:
		return VALUE_SHIELD_HEX
	if fx.scaling_stat == StatEnums.Type.M_DAMAGE:
		return VALUE_MAGIC_DAMAGE_HEX
	return VALUE_PHYS_DAMAGE_HEX


static func _format_owner_scaling_part(fx: SkillEffectData, skill_level: int = 1) -> String:
	var stat_name: String = _get_compact_stat_name(fx.scaling_stat)
	var eff_mult: float = SkillProgression.compute_effective_effect_multiplier(fx.multiplier, skill_level)
	var eff_flat: int = SkillProgression.compute_effective_flat_value(fx.flat_value, skill_level)
	if eff_mult > 0.0:
		var pct: int = roundi(eff_mult * 100.0)
		var base: String = "%d%% %s" % [pct, stat_name] if not stat_name.is_empty() else "%d%%" % pct
		if eff_flat > 0:
			return "%s + %d" % [base, eff_flat]
		return base
	if eff_flat > 0:
		return str(eff_flat)
	return ""


static func _format_target_hp_part(ratio: float) -> String:
	var hp_pct: int = roundi(ratio * 100.0)
	var hp_name: String = _get_compact_stat_name(StatEnums.Type.MAX_HEALTH)
	return "%d%% %s" % [hp_pct, hp_name] if not hp_name.is_empty() else "%d%%" % hp_pct


static func _get_compact_stat_name(stat_type: StatEnums.Type) -> String:
	var short_name: String = StatEnums.get_short_name(stat_type)
	if not short_name.is_empty():
		return short_name
	return StatEnums.get_long_name(stat_type)
