class_name DropTableLoader
extends RefCounted

## Read-only loader and composer for reusable drop-table JSON files (res://data/drop_tables/<id>.json).

const DEFAULT_DIR: String = "res://data/drop_tables"
const SCHEMA_VERSION: int = 1
const DEFAULT_BASE_ROLL_COUNT: int = 2
const DEFAULT_BOSS_BONUS_ROLLS: int = 2

static var _raw_cache: Dictionary = {}
static var _in_memory_tables: Dictionary = {}


static func clear_cache() -> void:
	_raw_cache.clear()
	_in_memory_tables.clear()


static func register_memory_table(table_id: String, data: Dictionary) -> void:
	var clean_id: String = table_id.strip_edges()
	if clean_id.is_empty():
		return
	_in_memory_tables[clean_id] = data.duplicate(true)
	_raw_cache.erase(clean_id)


static func get_table_path(table_id: String) -> String:
	var clean_id: String = table_id.strip_edges()
	if clean_id.is_empty():
		return ""
	return "%s/%s.json" % [DEFAULT_DIR, clean_id]


static func table_exists(table_id: String) -> bool:
	var clean_id: String = table_id.strip_edges()
	if clean_id.is_empty():
		return false
	if _in_memory_tables.has(clean_id):
		return true
	var path: String = get_table_path(clean_id)
	return not path.is_empty() and FileAccess.file_exists(path)


static func load_table_payload(table_id: String, use_cache: bool = true) -> Dictionary:
	var clean_id: String = table_id.strip_edges()
	if clean_id.is_empty():
		return {}
	if _in_memory_tables.has(clean_id):
		return (_in_memory_tables[clean_id] as Dictionary).duplicate(true)
	if use_cache and _raw_cache.has(clean_id):
		return _raw_cache[clean_id] as Dictionary

	var path: String = get_table_path(clean_id)
	if path.is_empty() or not FileAccess.file_exists(path):
		push_warning("DropTableLoader: Drop table file not found: %s" % path)
		return {}

	var raw_text: String = FileAccess.get_file_as_string(path)
	if raw_text.strip_edges().is_empty():
		push_warning("DropTableLoader: Drop table file is empty: %s" % path)
		return {}

	var json: JSON = JSON.new()
	var err: Error = json.parse(raw_text)
	if err != OK:
		push_error("DropTableLoader: Failed to parse JSON '%s' (line %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}

	if not (json.data is Dictionary):
		push_error("DropTableLoader: Root JSON value must be an object in '%s'." % path)
		return {}

	var payload: Dictionary = json.data as Dictionary
	if use_cache:
		_raw_cache[clean_id] = payload
	return payload


static func parse_table_payload(data: Dictionary, fallback_id: String = "") -> StageDropTable:
	var _unused_id: String = str(data.get("id", fallback_id)).strip_edges()
	var entries: Array[StageDropEntry] = parse_drop_entries(data.get("entries", []))
	var char_drops: Array[CharacterDropEntry] = parse_character_drops(data.get("character_drops", []))
	var mat_chance_drops: Array[MaterialChanceDropEntry] = parse_material_chance_drops(data.get("material_chance_drops", []))
	var base_rolls: int = maxi(1, int(data.get("base_roll_count", DEFAULT_BASE_ROLL_COUNT)))
	var boss_bonus_rolls: int = maxi(0, int(data.get("boss_bonus_rolls", DEFAULT_BOSS_BONUS_ROLLS)))
	var weights_override: Dictionary = StageChapterLoader.parse_rarity_weights_dict(data.get("rarity_weights_override", {}))
	return StageDropTable.new(entries, base_rolls, boss_bonus_rolls, char_drops, [], weights_override, 30, mat_chance_drops)


static func compose_drop_table(
	drop_table_ids: Array[String],
	chapter_defaults: Dictionary = {},
	stage_extra_drops: Dictionary = {},
	default_stage_number: int = 1,
	use_cache: bool = true
) -> StageDropTable:
	var entries: Array[StageDropEntry] = []
	var rune_drops: Array[RuneDropEntry] = []
	var char_drops: Array[CharacterDropEntry] = []
	var mat_chance_drops: Array[MaterialChanceDropEntry] = []

	var has_table_base_rolls: bool = false
	var table_base_rolls: int = DEFAULT_BASE_ROLL_COUNT
	var has_table_boss_rolls: bool = false
	var table_boss_rolls: int = DEFAULT_BOSS_BONUS_ROLLS
	var table_rarity_weights: Dictionary = {}

	for raw_id: String in drop_table_ids:
		var clean_id: String = raw_id.strip_edges()
		if clean_id.is_empty():
			continue
		var payload: Dictionary = load_table_payload(clean_id, use_cache)
		if payload.is_empty():
			continue
		for e_entry: StageDropEntry in parse_drop_entries(payload.get("entries", [])):
			entries.append(e_entry)
		for c_entry: CharacterDropEntry in parse_character_drops(payload.get("character_drops", [])):
			char_drops.append(c_entry)
		for m_entry: MaterialChanceDropEntry in parse_material_chance_drops(payload.get("material_chance_drops", [])):
			mat_chance_drops.append(m_entry)
		if payload.has("base_roll_count"):
			var t_base: int = maxi(1, int(payload["base_roll_count"]))
			table_base_rolls = maxi(table_base_rolls, t_base) if has_table_base_rolls else t_base
			has_table_base_rolls = true
		if payload.has("boss_bonus_rolls"):
			var t_boss: int = maxi(0, int(payload["boss_bonus_rolls"]))
			table_boss_rolls = maxi(table_boss_rolls, t_boss) if has_table_boss_rolls else t_boss
			has_table_boss_rolls = true
		if payload.has("rarity_weights_override"):
			var t_weights: Dictionary = StageChapterLoader.parse_rarity_weights_dict(payload["rarity_weights_override"])
			if not t_weights.is_empty():
				table_rarity_weights = t_weights

	var raw_ch_extra: Variant = chapter_defaults.get("extra_drops", {})
	var ch_extra: Dictionary = raw_ch_extra as Dictionary if raw_ch_extra is Dictionary else {}
	if not ch_extra.is_empty():
		for e_entry: StageDropEntry in parse_drop_entries(ch_extra.get("entries", [])):
			entries.append(e_entry)
		for r_entry: RuneDropEntry in parse_rune_drops(ch_extra.get("rune_drops", []), default_stage_number):
			rune_drops.append(r_entry)
		for c_entry: CharacterDropEntry in parse_character_drops(ch_extra.get("character_drops", [])):
			char_drops.append(c_entry)
		for m_entry: MaterialChanceDropEntry in parse_material_chance_drops(ch_extra.get("material_chance_drops", [])):
			mat_chance_drops.append(m_entry)

	if not stage_extra_drops.is_empty():
		for e_entry: StageDropEntry in parse_drop_entries(stage_extra_drops.get("entries", [])):
			entries.append(e_entry)
		for r_entry: RuneDropEntry in parse_rune_drops(stage_extra_drops.get("rune_drops", []), default_stage_number):
			rune_drops.append(r_entry)
		for c_entry: CharacterDropEntry in parse_character_drops(stage_extra_drops.get("character_drops", [])):
			char_drops.append(c_entry)
		for m_entry: MaterialChanceDropEntry in parse_material_chance_drops(stage_extra_drops.get("material_chance_drops", [])):
			mat_chance_drops.append(m_entry)

	# Priority: stage_extra_drops > chapter_defaults.extra_drops > chapter_defaults > drop_tables > fallback
	var base_rolls: int = table_base_rolls if has_table_base_rolls else DEFAULT_BASE_ROLL_COUNT
	if chapter_defaults.has("base_roll_count"):
		base_rolls = maxi(1, int(chapter_defaults["base_roll_count"]))
	if ch_extra.has("base_roll_count"):
		base_rolls = maxi(1, int(ch_extra["base_roll_count"]))
	if stage_extra_drops.has("base_roll_count"):
		base_rolls = maxi(1, int(stage_extra_drops["base_roll_count"]))

	var boss_bonus_rolls: int = table_boss_rolls if has_table_boss_rolls else DEFAULT_BOSS_BONUS_ROLLS
	if chapter_defaults.has("boss_bonus_rolls"):
		boss_bonus_rolls = maxi(0, int(chapter_defaults["boss_bonus_rolls"]))
	if ch_extra.has("boss_bonus_rolls"):
		boss_bonus_rolls = maxi(0, int(ch_extra["boss_bonus_rolls"]))
	if stage_extra_drops.has("boss_bonus_rolls"):
		boss_bonus_rolls = maxi(0, int(stage_extra_drops["boss_bonus_rolls"]))

	var weights_override: Dictionary = table_rarity_weights.duplicate(true)
	if chapter_defaults.has("rarity_weights_override"):
		var ch_weights: Dictionary = StageChapterLoader.parse_rarity_weights_dict(chapter_defaults["rarity_weights_override"])
		if not ch_weights.is_empty():
			weights_override = ch_weights
	if ch_extra.has("rarity_weights_override"):
		var ch_ex_weights: Dictionary = StageChapterLoader.parse_rarity_weights_dict(ch_extra["rarity_weights_override"])
		if not ch_ex_weights.is_empty():
			weights_override = ch_ex_weights
	if stage_extra_drops.has("rarity_weights_override"):
		var st_ex_weights: Dictionary = StageChapterLoader.parse_rarity_weights_dict(stage_extra_drops["rarity_weights_override"])
		if not st_ex_weights.is_empty():
			weights_override = st_ex_weights

	return StageDropTable.new(entries, base_rolls, boss_bonus_rolls, char_drops, rune_drops, weights_override, 30, mat_chance_drops)


static func parse_drop_entries(raw_entries: Variant) -> Array[StageDropEntry]:
	var out: Array[StageDropEntry] = []
	if not (raw_entries is Array):
		return out
	for raw_item: Variant in raw_entries as Array:
		if not (raw_item is Dictionary):
			continue
		var d: Dictionary = raw_item as Dictionary
		var item_id: String = str(d.get("item_id", d.get("item_definition_id", ""))).strip_edges()
		if item_id.is_empty():
			continue
		var min_q: int = maxi(1, int(d.get("min_quantity", 1)))
		var max_q: int = maxi(min_q, int(d.get("max_quantity", min_q)))
		var min_r: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(d.get("min_rarity", ItemEnums.RarityType.COMMON), ItemEnums.RarityType.COMMON)
		var max_r: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(d.get("max_rarity", ItemEnums.RarityType.MYTHIC), ItemEnums.RarityType.MYTHIC)
		out.append(StageDropEntry.new({
			"item_definition_id": item_id,
			"weight": float(d.get("weight", 1.0)),
			"min_quantity": min_q,
			"max_quantity": max_q,
			"min_stage": int(d.get("min_stage", 1)),
			"boss_only": bool(d.get("boss_only", false)),
			"min_rarity": min_r,
			"max_rarity": max_r,
		}))
	return out


static func parse_rune_drops(raw_runes: Variant, default_stage_number: int = 1) -> Array[RuneDropEntry]:
	var out: Array[RuneDropEntry] = []
	if not (raw_runes is Array):
		return out
	for raw_item: Variant in raw_runes as Array:
		if not (raw_item is Dictionary):
			continue
		var d: Dictionary = raw_item as Dictionary
		var rune_id: String = str(d.get("rune_id", d.get("rune_definition_id", ""))).strip_edges()
		if rune_id.is_empty():
			continue
		var exact_s: int = int(d["exact_stage"]) if d.has("exact_stage") else default_stage_number
		out.append(RuneDropEntry.new({
			"rune_definition_id": rune_id,
			"exact_stage": maxi(1, exact_s),
			"drop_chance": float(d.get("drop_chance", 0.25)),
			"boss_drop_multiplier": float(d.get("boss_drop_multiplier", 1.0)),
		}))
	return out


static func parse_character_drops(raw_chars: Variant) -> Array[CharacterDropEntry]:
	var out: Array[CharacterDropEntry] = []
	if not (raw_chars is Array):
		return out
	for raw_item: Variant in raw_chars as Array:
		if not (raw_item is Dictionary):
			continue
		var d: Dictionary = raw_item as Dictionary
		var class_id: String = str(d.get("class_id", d.get("base_class_id", "ranger"))).strip_edges()
		var min_r: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(d.get("min_rarity", ItemEnums.RarityType.COMMON), ItemEnums.RarityType.COMMON)
		var max_r: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(d.get("max_rarity", ItemEnums.RarityType.MYTHIC), ItemEnums.RarityType.MYTHIC)
		# Explicit neutral JSON defaults override CharacterDropEntry's resource defaults (10 / true).
		var entry_cfg: Dictionary = {
			"base_class_id": class_id,
			"drop_chance": float(d.get("drop_chance", 0.25)),
			"min_stage": int(d.get("min_stage", 1)),
			"boss_only": bool(d.get("boss_only", false)),
			"starting_experience": int(d.get("starting_experience", 0)),
			"min_rarity": min_r,
			"max_rarity": max_r,
		}
		if d.has("name_pool"):
			entry_cfg["name_pool"] = d["name_pool"]
		out.append(CharacterDropEntry.new(entry_cfg))
	return out


static func parse_material_chance_drops(raw_list: Variant) -> Array[MaterialChanceDropEntry]:
	var out: Array[MaterialChanceDropEntry] = []
	if not (raw_list is Array):
		return out
	for raw_item: Variant in raw_list as Array:
		if not (raw_item is Dictionary):
			continue
		var d: Dictionary = raw_item as Dictionary
		var item_id: String = str(d.get("item_id", d.get("item_definition_id", ""))).strip_edges()
		if item_id.is_empty():
			continue
		var min_q: int = maxi(1, int(d.get("min_quantity", 1)))
		var max_q: int = maxi(min_q, int(d.get("max_quantity", min_q)))
		var rarity_val: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
			d.get("rarity", ItemEnums.RarityType.COMMON),
			ItemEnums.RarityType.COMMON
		)
		out.append(MaterialChanceDropEntry.new({
			"item_definition_id": item_id,
			"drop_chance": float(d.get("drop_chance", 0.10)),
			"min_quantity": min_q,
			"max_quantity": max_q,
			"rarity": rarity_val,
			"min_stage": int(d.get("min_stage", 1)),
			"boss_only": bool(d.get("boss_only", false)),
		}))
	return out
