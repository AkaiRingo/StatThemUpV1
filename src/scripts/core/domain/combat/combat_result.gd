class_name CombatResult
extends RefCounted

## Final battle outcome payload carrying earned EXP, Aurum, ItemQuantityPairs, and ItemStacks.

enum Outcome {
	ONGOING,
	VICTORY,
	DEFEAT,
}

var outcome: Outcome = Outcome.ONGOING
var map_id: String = ""
var stage_number: int = 1
var prestige_level: int = 0
var turns_taken: int = 0
var exp_awarded: int = 0
var aurum_awarded: int = 0
var dropped_pairs: Array[ItemQuantityPair] = []
var granted_stacks: Array[ItemStack] = []
var recruited_characters: Array[Character] = []
var inventory_overflow_count: int = 0
var timed_out: bool = false
var elapsed_seconds: float = 0.0
var skill_exp_gains: Dictionary = {}
var newly_discovered_rune_ids: Array[String] = []
var was_first_clear: bool = false
var first_clear_aurum_awarded: int = 0
var first_clear_mastery_exp_awarded: int = 0
var first_clear_granted_stacks: Array[ItemStack] = []
var first_clear_recruited_characters: Array[Character] = []


func _init(p_config: Dictionary = {}) -> void:
	outcome = int(p_config.get("outcome", Outcome.ONGOING)) as Outcome
	map_id = str(p_config.get("map_id", ""))
	stage_number = maxi(1, int(p_config.get("stage_number", 1)))
	prestige_level = maxi(0, int(p_config.get("prestige_level", 0)))
	turns_taken = maxi(0, int(p_config.get("turns_taken", 0)))
	exp_awarded = maxi(0, int(p_config.get("exp_awarded", 0)))
	aurum_awarded = maxi(0, int(p_config.get("aurum_awarded", 0)))
	var raw_pairs: Variant = p_config.get("dropped_pairs", [])
	if raw_pairs is Array:
		for p: Variant in raw_pairs as Array:
			if p is ItemQuantityPair:
				dropped_pairs.append(p as ItemQuantityPair)
	var raw_stacks: Variant = p_config.get("granted_stacks", [])
	if raw_stacks is Array:
		for s: Variant in raw_stacks as Array:
			if s is ItemStack:
				granted_stacks.append(s as ItemStack)
	var raw_chars: Variant = p_config.get("recruited_characters", [])
	if raw_chars is Array:
		for ch_var: Variant in raw_chars as Array:
			if ch_var is Character:
				recruited_characters.append(ch_var as Character)
	inventory_overflow_count = maxi(0, int(p_config.get("inventory_overflow_count", 0)))
	timed_out = bool(p_config.get("timed_out", false))
	elapsed_seconds = maxf(0.0, float(p_config.get("elapsed_seconds", 0.0)))
	var raw_skill_exp: Variant = p_config.get("skill_exp_gains", {})
	if raw_skill_exp is Dictionary:
		skill_exp_gains = (raw_skill_exp as Dictionary).duplicate(true)
	var raw_new_runes: Variant = p_config.get("newly_discovered_rune_ids", [])
	if raw_new_runes is Array:
		for rid_var: Variant in raw_new_runes as Array:
			var rid: String = str(rid_var).strip_edges()
			if not rid.is_empty() and not newly_discovered_rune_ids.has(rid):
				newly_discovered_rune_ids.append(rid)
	was_first_clear = bool(p_config.get("was_first_clear", false))
	first_clear_aurum_awarded = maxi(0, int(p_config.get("first_clear_aurum_awarded", 0)))
	first_clear_mastery_exp_awarded = maxi(0, int(p_config.get("first_clear_mastery_exp_awarded", 0)))
	var raw_fc_stacks: Variant = p_config.get("first_clear_granted_stacks", [])
	if raw_fc_stacks is Array:
		for fc_s: Variant in raw_fc_stacks as Array:
			if fc_s is ItemStack:
				first_clear_granted_stacks.append(fc_s as ItemStack)
	var raw_fc_chars: Variant = p_config.get("first_clear_recruited_characters", [])
	if raw_fc_chars is Array:
		for fc_ch: Variant in raw_fc_chars as Array:
			if fc_ch is Character:
				first_clear_recruited_characters.append(fc_ch as Character)


func has_first_clear_rewards() -> bool:
	return was_first_clear and (
		first_clear_aurum_awarded > 0
		or first_clear_mastery_exp_awarded > 0
		or not first_clear_granted_stacks.is_empty()
		or not first_clear_recruited_characters.is_empty()
	)
