class_name CombatRatingFormula
extends RefCounted

## Rating-based opposed combat resolution for Crit Rating vs Crit Resistance and Aim vs Evasion.

const MAX_CRIT_PROB: float = 0.95
const MAX_DODGE_PROB: float = 0.45


static func get_crit_k_for_level(defender_level: int) -> float:
	return maxf(
		1.0,
		GameConfiguration.get_crit_rating_k_base()
		+ float(maxi(1, defender_level) - 1) * GameConfiguration.get_crit_rating_k_per_level()
	)


static func get_dodge_k_for_level(attacker_level: int) -> float:
	return maxf(
		1.0,
		GameConfiguration.get_dodge_rating_k_base()
		+ float(maxi(1, attacker_level) - 1) * GameConfiguration.get_dodge_rating_k_per_level()
	)


static func calculate_crit_chance(
	attacker_crit_rating: int,
	defender_crit_resistance: int,
	defender_level: int = 1,
	bonus_crit_pct: int = 0
) -> float:
	var eff_rating: int = maxi(0, attacker_crit_rating - maxi(0, defender_crit_resistance))
	var k_val: float = get_crit_k_for_level(defender_level)
	var rating_prob: float = (float(eff_rating) / (float(eff_rating) + k_val)) if eff_rating > 0 else 0.0
	var bonus_prob: float = maxf(0.0, float(bonus_crit_pct) / 100.0)
	return clampf(rating_prob + bonus_prob, 0.0, MAX_CRIT_PROB)


static func calculate_dodge_chance(
	defender_evasion_rating: int,
	attacker_aim_rating: int,
	attacker_level: int = 1
) -> float:
	var eff_eva: int = maxi(0, defender_evasion_rating - maxi(0, attacker_aim_rating))
	if eff_eva <= 0:
		return 0.0
	var k_val: float = get_dodge_k_for_level(attacker_level)
	return clampf(float(eff_eva) / (float(eff_eva) + k_val), 0.0, MAX_DODGE_PROB)


static func calculate_hit_chance(
	attacker_aim_rating: int,
	defender_evasion_rating: int,
	attacker_level: int = 1
) -> float:
	return clampf(
		1.0 - calculate_dodge_chance(defender_evasion_rating, attacker_aim_rating, attacker_level),
		1.0 - MAX_DODGE_PROB,
		1.0
	)


static func is_rating_stat(stat_type: StatEnums.Type) -> bool:
	return (
		stat_type == StatEnums.Type.CRIT_CHANCE
		or stat_type == StatEnums.Type.CRIT_RESISTANCE
		or stat_type == StatEnums.Type.AIM
		or stat_type == StatEnums.Type.EVASION
	)


static func estimate_stage_rating_summary(
	stat_type: StatEnums.Type,
	hero_rating: int,
	hero_level: int,
	encounter: StageEncounter
) -> Dictionary:
	if not is_rating_stat(stat_type) or encounter == null or encounter.enemies.is_empty():
		return {}

	var enemy_stat_type: StatEnums.Type = StatEnums.Type.CRIT_RESISTANCE
	match stat_type:
		StatEnums.Type.CRIT_CHANCE:
			enemy_stat_type = StatEnums.Type.CRIT_RESISTANCE
		StatEnums.Type.CRIT_RESISTANCE:
			enemy_stat_type = StatEnums.Type.CRIT_CHANCE
		StatEnums.Type.AIM:
			enemy_stat_type = StatEnums.Type.EVASION
		StatEnums.Type.EVASION:
			enemy_stat_type = StatEnums.Type.AIM

	var sum_opp: int = 0
	var count_opp: int = 0
	for enemy: EnemyDefinition in encounter.enemies:
		if enemy == null:
			continue
		var e_stats: StatGroup = enemy.build_scaled_stats(encounter.map_tier, encounter.stage_number)
		var e_stat: Stat = e_stats.get_by_type(enemy_stat_type) if e_stats != null else null
		sum_opp += e_stat.get_value() if e_stat != null else 0
		count_opp += 1

	if count_opp <= 0:
		return {}

	var avg_opp: int = int(round(float(sum_opp) / float(count_opp)))
	var enemy_level: int = maxi(1, encounter.recommended_level)
	var stage_label: String = "%d-%d" % [encounter.map_tier, encounter.stage_number]
	var chance_prob: float = 0.0
	var fmt_key: String = ""

	match stat_type:
		StatEnums.Type.CRIT_CHANCE:
			chance_prob = calculate_crit_chance(hero_rating, avg_opp, enemy_level, 0)
			fmt_key = "STAT_STAGE_CRIT_ESTIMATE_FMT"
		StatEnums.Type.CRIT_RESISTANCE:
			chance_prob = calculate_crit_chance(avg_opp, hero_rating, maxi(1, hero_level), 0)
			fmt_key = "STAT_STAGE_CRIT_RES_ESTIMATE_FMT"
		StatEnums.Type.AIM:
			chance_prob = calculate_hit_chance(hero_rating, avg_opp, maxi(1, hero_level))
			fmt_key = "STAT_STAGE_AIM_ESTIMATE_FMT"
		StatEnums.Type.EVASION:
			chance_prob = calculate_dodge_chance(hero_rating, avg_opp, enemy_level)
			fmt_key = "STAT_STAGE_EVA_ESTIMATE_FMT"

	var chance_pct: float = chance_prob * 100.0
	var pct_str: String = "%.1f%%" % chance_pct
	return {
		"stat_type": stat_type,
		"stage_label": stage_label,
		"avg_enemy_rating": avg_opp,
		"chance_pct": chance_pct,
		"text": TranslationServer.translate(fmt_key) % [stage_label, pct_str],
	}
