class_name AfkClaimResult
extends RefCounted

## Settlement payload produced when claiming accumulated AFK farming rewards.

var victories_claimed: int = 0
var map_id: String = ""
var stage_number: int = 1
var prestige_level: int = 0
var elapsed_seconds_consumed: int = 0
var remainder_seconds_preserved: int = 0
var total_afk_seconds: int = 0
var was_capped: bool = false
var exp_awarded: int = 0
var aurum_awarded: int = 0
var dropped_pairs: Array[ItemQuantityPair] = []
var granted_stacks: Array[ItemStack] = []
var recruited_characters: Array[Character] = []
var inventory_overflow_count: int = 0
var skill_exp_gains: Dictionary = {}
var newly_discovered_rune_ids: Array[String] = []


func _init(p_config: Dictionary = {}) -> void:
	victories_claimed = maxi(0, int(p_config.get("victories_claimed", 0)))
	map_id = str(p_config.get("map_id", ""))
	stage_number = maxi(1, int(p_config.get("stage_number", 1)))
	prestige_level = maxi(0, int(p_config.get("prestige_level", 0)))
	elapsed_seconds_consumed = maxi(0, int(p_config.get("elapsed_seconds_consumed", 0)))
	remainder_seconds_preserved = maxi(0, int(p_config.get("remainder_seconds_preserved", 0)))
	var raw_total_sec: int = int(p_config.get("total_afk_seconds", elapsed_seconds_consumed + remainder_seconds_preserved))
	total_afk_seconds = maxi(0, raw_total_sec)
	was_capped = bool(p_config.get("was_capped", false))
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
	var raw_skill_exp: Variant = p_config.get("skill_exp_gains", {})
	if raw_skill_exp is Dictionary:
		skill_exp_gains = (raw_skill_exp as Dictionary).duplicate(true)
	var raw_new_runes: Variant = p_config.get("newly_discovered_rune_ids", [])
	if raw_new_runes is Array:
		for rid_var: Variant in raw_new_runes as Array:
			var rid: String = str(rid_var).strip_edges()
			if not rid.is_empty() and not newly_discovered_rune_ids.has(rid):
				newly_discovered_rune_ids.append(rid)
