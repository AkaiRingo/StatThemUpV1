class_name StageChapterLoader
extends RefCounted

## Read-only loader and parser for 10-stage chapter JSON files with caching and explicit res:// paths.

const RARITY_NAME_TO_TYPE: Dictionary = {
	"common": ItemEnums.RarityType.COMMON,
	"uncommon": ItemEnums.RarityType.UNCOMMON,
	"rare": ItemEnums.RarityType.RARE,
	"epic": ItemEnums.RarityType.EPIC,
	"legendary": ItemEnums.RarityType.LEGENDARY,
	"mythic": ItemEnums.RarityType.MYTHIC,
}

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func load_chapter(path: String, use_cache: bool = true) -> StageChapterDefinition:
	var clean_path: String = path.strip_edges()
	if clean_path.is_empty():
		return null
	if use_cache and _cache.has(clean_path):
		return _cache[clean_path] as StageChapterDefinition

	if not FileAccess.file_exists(clean_path):
		push_warning("StageChapterLoader: Chapter file not found: %s" % clean_path)
		return null

	var raw_text: String = FileAccess.get_file_as_string(clean_path)
	if raw_text.strip_edges().is_empty():
		push_warning("StageChapterLoader: Chapter file is empty: %s" % clean_path)
		return null

	var json: JSON = JSON.new()
	var err: Error = json.parse(raw_text)
	if err != OK:
		push_error("StageChapterLoader: Failed to parse JSON '%s' (line %d): %s" % [clean_path, json.get_error_line(), json.get_error_message()])
		return null

	if not (json.data is Dictionary):
		push_error("StageChapterLoader: Root JSON value must be an object in '%s'." % clean_path)
		return null

	var chapter: StageChapterDefinition = parse_chapter_dict(json.data as Dictionary, clean_path)
	if use_cache and chapter != null:
		_cache[clean_path] = chapter
	return chapter


static func load_chapters(paths: Array[String], use_cache: bool = true) -> Array[StageChapterDefinition]:
	var chapters: Array[StageChapterDefinition] = []
	for path: String in paths:
		var chapter: StageChapterDefinition = load_chapter(path, use_cache)
		if chapter != null:
			chapters.append(chapter)
	return chapters


static func parse_chapter_dict(data: Dictionary, source_path: String = "") -> StageChapterDefinition:
	var raw_defaults: Variant = data.get("defaults", {})
	var defaults_dict: Dictionary = raw_defaults as Dictionary if raw_defaults is Dictionary else {}

	var scale_base: float = maxf(0.01, float(defaults_dict.get("scale_base", StageChapterDefinition.DEFAULT_SCALE_BASE)))
	var scale_step: float = maxf(0.0, float(defaults_dict.get("scale_step", StageChapterDefinition.DEFAULT_SCALE_STEP)))
	var boss_scale_multiplier: float = maxf(0.01, float(defaults_dict.get("boss_scale_multiplier", StageChapterDefinition.DEFAULT_BOSS_SCALE_MULTIPLIER)))
	var rarity_weights_override: Dictionary = parse_rarity_weights_dict(defaults_dict.get("rarity_weights_override", {}))
	var default_drop_table_ids: Array[String] = _parse_string_array(defaults_dict.get("drop_table_ids", []))
	var default_drop_table: StageDropTable = DropTableLoader.compose_drop_table(
		default_drop_table_ids,
		defaults_dict,
		{},
		1
	)

	var parsed_stages: Array[StageDefinition] = []
	var raw_stages: Variant = data.get("stages", [])
	if raw_stages is Array:
		for raw_stage: Variant in raw_stages as Array:
			if not (raw_stage is Dictionary):
				continue
			var stage_dict: Dictionary = raw_stage as Dictionary
			var stage_def: StageDefinition = _parse_stage_dict(
				stage_dict,
				defaults_dict,
				default_drop_table_ids,
				default_drop_table,
				source_path
			)
			parsed_stages.append(stage_def)

	return StageChapterDefinition.new({
		"schema_version": int(data.get("schema_version", StageChapterDefinition.SCHEMA_VERSION)),
		"map_id": str(data.get("map_id", "")).strip_edges(),
		"chapter_id": str(data.get("chapter_id", "")).strip_edges(),
		"chapter_index": int(data.get("chapter_index", 1)),
		"name_key": str(data.get("name_key", "")),
		"source_path": source_path,
		"scale_base": scale_base,
		"scale_step": scale_step,
		"boss_scale_multiplier": boss_scale_multiplier,
		"rarity_weights_override": rarity_weights_override,
		"default_drop_table_ids": default_drop_table_ids,
		"default_drop_table": default_drop_table,
		"stages": parsed_stages,
	})


static func parse_rarity_type(raw_val: Variant, default_val: ItemEnums.RarityType = ItemEnums.RarityType.COMMON) -> ItemEnums.RarityType:
	if raw_val is String:
		var lowered: String = str(raw_val).strip_edges().to_lower()
		if RARITY_NAME_TO_TYPE.has(lowered):
			return int(RARITY_NAME_TO_TYPE[lowered]) as ItemEnums.RarityType
		if lowered.is_valid_int():
			var parsed_int: int = int(lowered)
			if parsed_int >= int(ItemEnums.RarityType.COMMON) and parsed_int <= int(ItemEnums.RarityType.MYTHIC):
				return parsed_int as ItemEnums.RarityType
		return default_val
	if is_json_int(raw_val):
		var num_int: int = int(raw_val)
		if num_int >= int(ItemEnums.RarityType.COMMON) and num_int <= int(ItemEnums.RarityType.MYTHIC):
			return num_int as ItemEnums.RarityType
	return default_val


static func is_valid_rarity_value(raw_val: Variant) -> bool:
	if raw_val is String:
		var lowered: String = str(raw_val).strip_edges().to_lower()
		if RARITY_NAME_TO_TYPE.has(lowered):
			return true
		if lowered.is_valid_int():
			var parsed_int: int = int(lowered)
			return parsed_int >= int(ItemEnums.RarityType.COMMON) and parsed_int <= int(ItemEnums.RarityType.MYTHIC)
		return false
	if is_json_int(raw_val):
		var num_int: int = int(raw_val)
		return num_int >= int(ItemEnums.RarityType.COMMON) and num_int <= int(ItemEnums.RarityType.MYTHIC)
	return false


static func is_json_int(raw_val: Variant) -> bool:
	if raw_val is int:
		return true
	if raw_val is float:
		var f: float = float(raw_val)
		return is_finite(f) and is_equal_approx(f, round(f))
	return false


static func parse_rarity_weights_dict(raw_dict: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_dict is Dictionary):
		return out
	var src: Dictionary = raw_dict as Dictionary
	for raw_k: Variant in src.keys():
		if not is_valid_rarity_value(raw_k):
			continue
		var r_type: ItemEnums.RarityType = parse_rarity_type(raw_k)
		out[r_type] = maxf(0.0, float(src[raw_k]))
	return out


static func _parse_stage_dict(
	stage_dict: Dictionary,
	defaults_dict: Dictionary,
	default_drop_table_ids: Array[String],
	default_drop_table: StageDropTable,
	source_path: String
) -> StageDefinition:
	var stage_num: int = maxi(1, int(stage_dict.get("stage", stage_dict.get("stage_number", 1))))
	var spawns: Array[EnemySpawnSpec] = []
	var raw_enemies: Variant = stage_dict.get("enemies", [])
	if raw_enemies is Array:
		for raw_enemy: Variant in raw_enemies as Array:
			if raw_enemy is String:
				var eid: String = str(raw_enemy).strip_edges()
				if not eid.is_empty():
					# Leave enemy_def null so catalog swaps resolve dynamically in build_encounter().
					spawns.append(EnemySpawnSpec.new({"enemy_id": eid}))
			elif raw_enemy is Dictionary:
				var e_dict: Dictionary = raw_enemy as Dictionary
				var spec_id: String = str(e_dict.get("id", e_dict.get("enemy_id", ""))).strip_edges()
				if spec_id.is_empty():
					push_warning("StageChapterLoader: Empty enemy id in '%s' stage %d." % [source_path, stage_num])
					continue
				var spec_cfg: Dictionary = e_dict.duplicate(true)
				spec_cfg["enemy_id"] = spec_id
				spawns.append(EnemySpawnSpec.new(spec_cfg))

	var has_stage_ids: bool = stage_dict.has("drop_table_ids")
	var raw_stage_extra: Variant = stage_dict.get("extra_drops", {})
	var has_stage_extra: bool = stage_dict.has("extra_drops") and raw_stage_extra is Dictionary
	var resolved_drop_table_ids: Array[String] = (
		_parse_string_array(stage_dict["drop_table_ids"])
		if has_stage_ids
		else default_drop_table_ids.duplicate()
	)
	var resolved_drop_table: StageDropTable = default_drop_table
	if has_stage_ids or has_stage_extra:
		var extra_dict: Dictionary = raw_stage_extra as Dictionary if has_stage_extra else {}
		resolved_drop_table = DropTableLoader.compose_drop_table(
			resolved_drop_table_ids,
			defaults_dict,
			extra_dict,
			stage_num
		)

	var stage_cfg: Dictionary = {
		"stage_number": stage_num,
		"stage_type": str(stage_dict.get("type", StageDefinition.TYPE_BATTLE)),
		"name_key": str(stage_dict.get("name_key", "")),
		"is_boss": bool(stage_dict.get("is_boss", false)),
		"recommended_level": int(stage_dict.get("recommended_level", -1)),
		"enemy_spawns": spawns,
		"scale_multiplier": float(stage_dict.get("scale_multiplier", 1.0)),
		"effective_scale": float(stage_dict.get("effective_scale", -1.0)),
		"drop_table_ids": resolved_drop_table_ids,
		"drop_table": resolved_drop_table,
	}
	if stage_dict.has("exp_reward"):
		stage_cfg["exp_reward_override"] = int(stage_dict["exp_reward"])
	if stage_dict.has("aurum_reward"):
		stage_cfg["aurum_reward_override"] = int(stage_dict["aurum_reward"])
	var raw_fc: Variant = stage_dict.get("first_clear_rewards", {})
	if raw_fc is Dictionary:
		stage_cfg["first_clear_rewards"] = raw_fc as Dictionary
	var raw_ws: Variant = stage_dict.get("workstation", {})
	if raw_ws is Dictionary:
		stage_cfg["workstation_config"] = raw_ws as Dictionary
	if stage_dict.has("prestige_reinforcements"):
		stage_cfg["prestige_reinforcements"] = _parse_string_array(stage_dict["prestige_reinforcements"])
	var raw_prestige_fc: Variant = stage_dict.get("prestige_first_clear_overrides", {})
	if raw_prestige_fc is Dictionary:
		stage_cfg["prestige_first_clear_overrides"] = raw_prestige_fc as Dictionary

	return StageDefinition.new(stage_cfg)


static func _parse_string_array(raw_val: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw_val is Array):
		return out
	for item: Variant in raw_val as Array:
		var s: String = str(item).strip_edges()
		if not s.is_empty():
			out.append(s)
	return out
