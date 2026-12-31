class_name WorldAfkRepository
extends RefCounted

## SQLite v7 persistence repository for WorldMapProgress and AfkState sessions.

const PLAYER_WORLD_ID: String = "player_world"
const PLAYER_AFK_ID: String = "player_afk"


static func save_world_progress(
	db: DatabaseService,
	progress: WorldMapProgress,
	world_id: String = PLAYER_WORLD_ID
) -> bool:
	if db == null or not db.is_open() or progress == null:
		return false

	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	var now_utc: int = int(Time.get_unix_time_from_system())
	var cleared_json: String = JSON.stringify(progress.cleared_stage_by_map)
	var schema_ver: int = db.get_schema_version()
	var has_prestige_cols: bool = schema_ver >= 19
	var has_unlocked_maps_col: bool = schema_ver >= 21
	var cleared_prestige_json: String = JSON.stringify(progress.cleared_prestige_by_stage)
	var unlocked_maps_json: String = JSON.stringify(progress.unlocked_map_ids)

	var sql: String = (
		"INSERT INTO world_map_progress "
		+ "(id, cleared_stages_json, selected_map_id, selected_stage, updated_at_utc) "
		+ "VALUES (?, ?, ?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "cleared_stages_json = excluded.cleared_stages_json, "
		+ "selected_map_id = excluded.selected_map_id, "
		+ "selected_stage = excluded.selected_stage, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	var sql_params: Array = [
		resolved_id,
		cleared_json,
		progress.selected_map_id,
		progress.selected_stage,
		now_utc,
	]
	if has_unlocked_maps_col:
		sql = (
			"INSERT INTO world_map_progress "
			+ "(id, cleared_stages_json, selected_map_id, selected_stage, cleared_prestige_json, selected_prestige, unlocked_maps_json, updated_at_utc) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?) "
			+ "ON CONFLICT(id) DO UPDATE SET "
			+ "cleared_stages_json = excluded.cleared_stages_json, "
			+ "selected_map_id = excluded.selected_map_id, "
			+ "selected_stage = excluded.selected_stage, "
			+ "cleared_prestige_json = excluded.cleared_prestige_json, "
			+ "selected_prestige = excluded.selected_prestige, "
			+ "unlocked_maps_json = excluded.unlocked_maps_json, "
			+ "updated_at_utc = excluded.updated_at_utc;"
		)
		sql_params = [
			resolved_id,
			cleared_json,
			progress.selected_map_id,
			progress.selected_stage,
			cleared_prestige_json,
			maxi(0, progress.selected_prestige),
			unlocked_maps_json,
			now_utc,
		]
	elif has_prestige_cols:
		sql = (
			"INSERT INTO world_map_progress "
			+ "(id, cleared_stages_json, selected_map_id, selected_stage, cleared_prestige_json, selected_prestige, updated_at_utc) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?) "
			+ "ON CONFLICT(id) DO UPDATE SET "
			+ "cleared_stages_json = excluded.cleared_stages_json, "
			+ "selected_map_id = excluded.selected_map_id, "
			+ "selected_stage = excluded.selected_stage, "
			+ "cleared_prestige_json = excluded.cleared_prestige_json, "
			+ "selected_prestige = excluded.selected_prestige, "
			+ "updated_at_utc = excluded.updated_at_utc;"
		)
		sql_params = [
			resolved_id,
			cleared_json,
			progress.selected_map_id,
			progress.selected_stage,
			cleared_prestige_json,
			maxi(0, progress.selected_prestige),
			now_utc,
		]

	var has_discovered_runes_table: bool = db.get_schema_version() >= 13
	if not has_discovered_runes_table:
		return db.execute(sql, sql_params)

	if not db.begin_transaction():
		return false
	if not db.execute(sql, sql_params):
		db.rollback()
		return false
	if not db.execute("DELETE FROM discovered_runes;"):
		db.rollback()
		return false
	var discovered_map: Dictionary = progress.get_discovered_runes_map()
	var insert_rune_sql: String = (
		"INSERT INTO discovered_runes (rune_definition_id, discovered_at_utc) VALUES (?, ?);"
	)
	for raw_rid: Variant in discovered_map.keys():
		var rid: String = str(raw_rid).strip_edges()
		if rid.is_empty():
			continue
		var ts: int = maxi(0, int(discovered_map[raw_rid]))
		if not db.execute(insert_rune_sql, [rid, ts]):
			db.rollback()
			return false
	if not db.commit():
		db.rollback()
		return false
	return true


static func load_world_progress(
	db: DatabaseService,
	world_id: String = PLAYER_WORLD_ID
) -> WorldMapProgress:
	if db == null or not db.is_open():
		return null

	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	var schema_ver: int = db.get_schema_version()
	var has_prestige_cols: bool = schema_ver >= 19
	var has_unlocked_maps_col: bool = schema_ver >= 21
	var select_sql: String = (
		"SELECT cleared_stages_json, selected_map_id, selected_stage"
		+ (", cleared_prestige_json, selected_prestige" if has_prestige_cols else "")
		+ (", unlocked_maps_json" if has_unlocked_maps_col else "")
		+ " FROM world_map_progress WHERE id = ? LIMIT 1;"
	)
	var row: Dictionary = db.fetch_one(select_sql, [resolved_id])
	if row.is_empty():
		return null

	var cleared_dict: Dictionary = {}
	var raw_json: String = str(row.get("cleared_stages_json", "{}"))
	if not raw_json.is_empty():
		var parsed: Variant = JSON.parse_string(raw_json)
		if parsed is Dictionary:
			cleared_dict = parsed as Dictionary

	var cleared_prestige_dict: Dictionary = {}
	var sel_prestige: int = 0
	if has_prestige_cols:
		var raw_prestige_json: String = str(row.get("cleared_prestige_json", "{}"))
		if not raw_prestige_json.is_empty():
			var parsed_p: Variant = JSON.parse_string(raw_prestige_json)
			if parsed_p is Dictionary:
				cleared_prestige_dict = parsed_p as Dictionary
		sel_prestige = maxi(0, int(row.get("selected_prestige", 0)))

	var unlocked_maps_dict: Dictionary = {}
	if has_unlocked_maps_col:
		var raw_unlocked_json: String = str(row.get("unlocked_maps_json", "{}"))
		if not raw_unlocked_json.is_empty():
			var parsed_u: Variant = JSON.parse_string(raw_unlocked_json)
			if parsed_u is Dictionary:
				unlocked_maps_dict = parsed_u as Dictionary

	var discovered_dict: Dictionary = {}
	if schema_ver >= 13:
		var rune_rows: Array[Dictionary] = db.fetch_all(
			"SELECT rune_definition_id, discovered_at_utc FROM discovered_runes;"
		)
		for r_row: Dictionary in rune_rows:
			var rid: String = str(r_row.get("rune_definition_id", "")).strip_edges()
			if not rid.is_empty():
				discovered_dict[rid] = maxi(0, int(r_row.get("discovered_at_utc", 0)))

	return WorldMapProgress.new(
		cleared_dict,
		str(row.get("selected_map_id", "")),
		maxi(1, int(row.get("selected_stage", 1))),
		discovered_dict,
		cleared_prestige_dict,
		sel_prestige,
		unlocked_maps_dict
	)


static func delete_world_progress(
	db: DatabaseService,
	world_id: String = PLAYER_WORLD_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	var resolved_id: String = world_id if not world_id.is_empty() else PLAYER_WORLD_ID
	var ok: bool = db.execute("DELETE FROM world_map_progress WHERE id = ?;", [resolved_id])
	if db.get_schema_version() >= 13:
		ok = db.execute("DELETE FROM discovered_runes;") and ok
	return ok


static func save_afk_state(
	db: DatabaseService,
	afk_state: AfkState,
	afk_id: String = PLAYER_AFK_ID
) -> bool:
	if db == null or not db.is_open() or afk_state == null:
		return false

	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	var now_utc: int = int(Time.get_unix_time_from_system())
	var has_prestige_col: bool = db.get_schema_version() >= 19
	if has_prestige_col:
		var sql_v19: String = (
			"INSERT INTO afk_sessions "
			+ "(id, is_active, target_map_id, target_stage, target_prestige, last_claim_utc, remainder_seconds, cap_hours, updated_at_utc) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) "
			+ "ON CONFLICT(id) DO UPDATE SET "
			+ "is_active = excluded.is_active, "
			+ "target_map_id = excluded.target_map_id, "
			+ "target_stage = excluded.target_stage, "
			+ "target_prestige = excluded.target_prestige, "
			+ "last_claim_utc = excluded.last_claim_utc, "
			+ "remainder_seconds = excluded.remainder_seconds, "
			+ "cap_hours = excluded.cap_hours, "
			+ "updated_at_utc = excluded.updated_at_utc;"
		)
		return db.execute(sql_v19, [
			resolved_id,
			1 if afk_state.is_away else 0,
			afk_state.target_map_id,
			afk_state.target_stage,
			maxi(0, afk_state.target_prestige),
			afk_state.away_since_utc,
			afk_state.accumulated_seconds,
			afk_state.cap_hours,
			now_utc,
		])

	var sql: String = (
		"INSERT INTO afk_sessions "
		+ "(id, is_active, target_map_id, target_stage, last_claim_utc, remainder_seconds, cap_hours, updated_at_utc) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "is_active = excluded.is_active, "
		+ "target_map_id = excluded.target_map_id, "
		+ "target_stage = excluded.target_stage, "
		+ "last_claim_utc = excluded.last_claim_utc, "
		+ "remainder_seconds = excluded.remainder_seconds, "
		+ "cap_hours = excluded.cap_hours, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	return db.execute(sql, [
		resolved_id,
		1 if afk_state.is_away else 0,
		afk_state.target_map_id,
		afk_state.target_stage,
		afk_state.away_since_utc,
		afk_state.accumulated_seconds,
		afk_state.cap_hours,
		now_utc,
	])


static func load_afk_state(
	db: DatabaseService,
	afk_id: String = PLAYER_AFK_ID
) -> AfkState:
	if db == null or not db.is_open():
		return null

	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	var has_prestige_col: bool = db.get_schema_version() >= 19
	var select_sql: String = (
		"SELECT is_active, target_map_id, target_stage"
		+ (", target_prestige" if has_prestige_col else "")
		+ ", last_claim_utc, remainder_seconds, cap_hours FROM afk_sessions WHERE id = ? LIMIT 1;"
	)
	var row: Dictionary = db.fetch_one(select_sql, [resolved_id])
	if row.is_empty():
		return null

	return AfkState.new({
		"is_away": int(row.get("is_active", 0)) == 1,
		"target_map_id": str(row.get("target_map_id", "")),
		"target_stage": maxi(1, int(row.get("target_stage", 1))),
		"target_prestige": maxi(0, int(row.get("target_prestige", 0))),
		"away_since_utc": maxi(0, int(row.get("last_claim_utc", 0))),
		"accumulated_seconds": maxi(0, int(row.get("remainder_seconds", 0))),
		"cap_hours": clampi(int(row.get("cap_hours", AfkState.DEFAULT_CAP_HOURS)), AfkState.MIN_CAP_HOURS, AfkState.MAX_CAP_HOURS),
	})


static func delete_afk_state(
	db: DatabaseService,
	afk_id: String = PLAYER_AFK_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	var resolved_id: String = afk_id if not afk_id.is_empty() else PLAYER_AFK_ID
	return db.execute("DELETE FROM afk_sessions WHERE id = ?;", [resolved_id])
