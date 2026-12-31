class_name DatabaseMigrations
extends RefCounted

## Versioned SQLite schema migrations driven by PRAGMA user_version.

const LATEST_SCHEMA_VERSION: int = 21


static func get_default_migrations() -> Dictionary:
	return {
		1: _v1_statements(),
		2: _v2_statements(),
		3: _v3_statements(),
		4: _v4_statements(),
		5: _v5_statements(),
		6: _v6_statements(),
		7: _v7_statements(),
		8: _v8_statements(),
		9: _v9_statements(),
		10: _v10_statements(),
		11: _v11_statements(),
		12: _v12_statements(),
		13: _v13_statements(),
		14: _v14_statements(),
		15: _v15_statements(),
		16: _v16_statements(),
		17: _v17_statements(),
		18: _v18_statements(),
		19: _v19_statements(),
		20: _v20_statements(),
		21: _v21_statements(),
	}


static func get_user_version(db: SQLite) -> int:
	if db == null:
		return 0
	if not db.query("PRAGMA user_version;"):
		return 0
	var rows: Array = db.query_result
	if rows.is_empty():
		return 0
	var row: Dictionary = rows[0] as Dictionary
	return int(row.get("user_version", 0))


static func migrate_to_version(
	db: SQLite,
	target_version: int = LATEST_SCHEMA_VERSION,
	migrations_override: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"from_version": 0,
		"to_version": 0,
		"error": "",
	}
	if db == null:
		result["error"] = "SQLite instance is null."
		return result

	var migrations: Dictionary = migrations_override if not migrations_override.is_empty() else get_default_migrations()
	var max_available_version: int = 0
	for key: Variant in migrations.keys():
		if key is int:
			var ver_key: int = int(key)
			if ver_key > max_available_version:
				max_available_version = ver_key

	var current_ver: int = get_user_version(db)
	result["from_version"] = current_ver
	result["to_version"] = current_ver

	var clamped_target: int = clampi(target_version, 0, max_available_version)
	while current_ver < clamped_target:
		var next_ver: int = current_ver + 1
		var step_err: String = _run_migration_step(db, next_ver, migrations)
		if not step_err.is_empty():
			result["error"] = step_err
			return result
		current_ver = next_ver
		result["to_version"] = current_ver

	result["ok"] = true
	return result


static func _run_migration_step(db: SQLite, version: int, migrations: Dictionary) -> String:
	if not migrations.has(version):
		return "Unknown schema migration target v%d." % version

	var raw_statements: Variant = migrations.get(version)
	if not (raw_statements is Array):
		return "Invalid migration definition for v%d: expected Array." % version

	if not db.query("BEGIN IMMEDIATE;"):
		return "Failed to begin migration transaction v%d: %s" % [version, db.error_message]

	for raw_sql: Variant in (raw_statements as Array):
		var sql: String = str(raw_sql)
		if sql.strip_edges().is_empty():
			continue
		if not db.query(sql):
			var err: String = db.error_message
			db.query("ROLLBACK;")
			return "Migration v%d failed on SQL [%s]: %s" % [version, sql, err]

	if not db.query("PRAGMA user_version = %d;" % version):
		var ver_err: String = db.error_message
		db.query("ROLLBACK;")
		return "Failed setting user_version=%d: %s" % [version, ver_err]

	if not db.query("COMMIT;"):
		var commit_err: String = db.error_message
		db.query("ROLLBACK;")
		return "Failed committing migration v%d: %s" % [version, commit_err]

	return ""


static func _v1_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS kv_store (
			key TEXT PRIMARY KEY,
			value TEXT NOT NULL,
			updated_at_utc INTEGER NOT NULL
		);""",
	]


static func _v2_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS inventories (
			id TEXT PRIMARY KEY,
			size INTEGER NOT NULL,
			aurum INTEGER NOT NULL DEFAULT 0,
			updated_at_utc INTEGER NOT NULL
		);""",
		"""CREATE TABLE IF NOT EXISTS inventory_stacks (
			id TEXT PRIMARY KEY,
			inventory_id TEXT NOT NULL,
			slot_index INTEGER NOT NULL,
			item_id TEXT NOT NULL,
			definition_id TEXT NOT NULL,
			rarity_type INTEGER NOT NULL,
			quantity INTEGER NOT NULL,
			is_equipment INTEGER NOT NULL DEFAULT 0,
			equipment_stats_json TEXT NOT NULL DEFAULT '{}',
			FOREIGN KEY (inventory_id) REFERENCES inventories(id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_inventory_stacks_inventory_slot ON inventory_stacks (inventory_id, slot_index);",
	]


static func _v3_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS teams (
			id TEXT PRIMARY KEY,
			updated_at_utc INTEGER NOT NULL
		);""",
		"""CREATE TABLE IF NOT EXISTS team_members (
			character_id TEXT PRIMARY KEY,
			team_id TEXT NOT NULL,
			sort_order INTEGER NOT NULL,
			display_name TEXT NOT NULL,
			experience INTEGER NOT NULL DEFAULT 0,
			available_stat_points INTEGER NOT NULL DEFAULT 0,
			sprite_path TEXT NOT NULL DEFAULT '',
			is_active INTEGER NOT NULL DEFAULT 0,
			position INTEGER NOT NULL DEFAULT -1,
			FOREIGN KEY (team_id) REFERENCES teams(id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_team_members_team_order ON team_members (team_id, sort_order);",
	]


static func _v4_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN base_class_id TEXT NOT NULL DEFAULT 'knight';",
		"ALTER TABLE team_members ADD COLUMN appearance_json TEXT NOT NULL DEFAULT '{}';",
		"""CREATE TABLE IF NOT EXISTS character_equipment (
			item_id TEXT PRIMARY KEY,
			character_id TEXT NOT NULL,
			slot INTEGER NOT NULL,
			definition_id TEXT NOT NULL,
			rarity_type INTEGER NOT NULL,
			equipment_stats_json TEXT NOT NULL DEFAULT '{}',
			FOREIGN KEY (character_id) REFERENCES team_members(character_id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_character_equipment_char ON character_equipment (character_id, slot);",
	]


static func _v5_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN formation_x REAL NOT NULL DEFAULT -1.0;",
		"ALTER TABLE team_members ADD COLUMN formation_y REAL NOT NULL DEFAULT -1.0;",
	]


static func _v6_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN spent_stats_json TEXT NOT NULL DEFAULT '{}';",
	]


static func _v7_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS world_map_progress (
			id TEXT PRIMARY KEY,
			cleared_stages_json TEXT NOT NULL DEFAULT '{}',
			selected_map_id TEXT NOT NULL DEFAULT '',
			selected_stage INTEGER NOT NULL DEFAULT 1,
			updated_at_utc INTEGER NOT NULL
		);""",
		"""CREATE TABLE IF NOT EXISTS afk_sessions (
			id TEXT PRIMARY KEY,
			is_active INTEGER NOT NULL DEFAULT 0,
			target_map_id TEXT NOT NULL DEFAULT '',
			target_stage INTEGER NOT NULL DEFAULT 1,
			last_claim_utc INTEGER NOT NULL DEFAULT 0,
			remainder_seconds INTEGER NOT NULL DEFAULT 0,
			cap_hours INTEGER NOT NULL DEFAULT 8,
			updated_at_utc INTEGER NOT NULL
		);""",
	]


static func _v8_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN skill_order_json TEXT NOT NULL DEFAULT '[]';",
	]


static func _v9_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN stat_rolls_json TEXT NOT NULL DEFAULT '{}';",
	]


static func _v10_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS team_buffs (
			team_id TEXT NOT NULL,
			buff_id TEXT NOT NULL,
			source_item_id TEXT NOT NULL DEFAULT '',
			name_key TEXT NOT NULL DEFAULT '',
			description_key TEXT NOT NULL DEFAULT '',
			icon_path TEXT NOT NULL DEFAULT '',
			stat_bonuses_json TEXT NOT NULL DEFAULT '{}',
			remaining_turns INTEGER NOT NULL DEFAULT 1,
			max_duration_turns INTEGER NOT NULL DEFAULT 1,
			sort_order INTEGER NOT NULL DEFAULT 0,
			PRIMARY KEY (team_id, buff_id),
			FOREIGN KEY (team_id) REFERENCES teams(id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_team_buffs_team_order ON team_buffs (team_id, sort_order);",
	]


static func _v11_statements() -> Array[String]:
	return [
		"ALTER TABLE team_members ADD COLUMN rarity_type INTEGER NOT NULL DEFAULT 1;",
	]


static func _v12_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS character_skill_progress (
			character_id TEXT NOT NULL,
			skill_id TEXT NOT NULL,
			experience INTEGER NOT NULL DEFAULT 0,
			PRIMARY KEY (character_id, skill_id),
			FOREIGN KEY (character_id) REFERENCES team_members(character_id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_character_skill_progress_char ON character_skill_progress (character_id);",
	]


static func _v13_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS character_skill_runes (
			character_id TEXT NOT NULL,
			skill_id TEXT NOT NULL,
			slot_index INTEGER NOT NULL,
			rune_definition_id TEXT NOT NULL,
			rarity_type INTEGER NOT NULL,
			PRIMARY KEY (character_id, skill_id, slot_index),
			FOREIGN KEY (character_id) REFERENCES team_members(character_id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_character_skill_runes_char ON character_skill_runes (character_id);",
		"""CREATE TABLE IF NOT EXISTS discovered_runes (
			rune_definition_id TEXT PRIMARY KEY,
			discovered_at_utc INTEGER NOT NULL
		);""",
	]


static func _v14_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS account_state (
			id TEXT PRIMARY KEY,
			mastery_exp_pool INTEGER NOT NULL DEFAULT 0,
			updated_at_utc INTEGER NOT NULL
		);""",
	]


static func _v15_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS character_skill_tree_nodes (
			character_id TEXT NOT NULL,
			node_id TEXT NOT NULL,
			unlocked_at_utc INTEGER NOT NULL DEFAULT 0,
			PRIMARY KEY (character_id, node_id),
			FOREIGN KEY (character_id) REFERENCES team_members(character_id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_character_skill_tree_nodes_char ON character_skill_tree_nodes (character_id);",
		"""CREATE TABLE IF NOT EXISTS character_equipped_skills (
			character_id TEXT NOT NULL,
			kind TEXT NOT NULL,
			slot_index INTEGER NOT NULL,
			target_id TEXT NOT NULL,
			PRIMARY KEY (character_id, kind, slot_index),
			FOREIGN KEY (character_id) REFERENCES team_members(character_id) ON DELETE CASCADE
		);""",
		"CREATE INDEX IF NOT EXISTS idx_character_equipped_skills_char ON character_equipped_skills (character_id);",
	]


static func _v16_statements() -> Array[String]:
	return [
		"ALTER TABLE inventory_stacks ADD COLUMN is_new INTEGER NOT NULL DEFAULT 0;",
	]


static func _v17_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS combat_replays (
			replay_id TEXT PRIMARY KEY,
			schema_version INTEGER NOT NULL,
			battle_mode TEXT NOT NULL DEFAULT 'pve_stage',
			created_at_utc INTEGER NOT NULL,
			map_id TEXT NOT NULL DEFAULT '',
			stage_number INTEGER NOT NULL DEFAULT 1,
			is_boss_stage INTEGER NOT NULL DEFAULT 0,
			outcome INTEGER NOT NULL DEFAULT 0,
			timed_out INTEGER NOT NULL DEFAULT 0,
			turns_taken INTEGER NOT NULL DEFAULT 0,
			elapsed_seconds REAL NOT NULL DEFAULT 0.0,
			side_a_label TEXT NOT NULL DEFAULT '',
			side_b_label TEXT NOT NULL DEFAULT '',
			summary_json TEXT NOT NULL DEFAULT '{}',
			payload_encoding TEXT NOT NULL DEFAULT 'json',
			payload_data TEXT NOT NULL,
			is_pinned INTEGER NOT NULL DEFAULT 0
		);""",
		"CREATE INDEX IF NOT EXISTS idx_combat_replays_mode_created ON combat_replays (battle_mode, is_pinned DESC, created_at_utc DESC);",
	]


static func _v18_statements() -> Array[String]:
	return [
		"ALTER TABLE account_state ADD COLUMN unlocked_library_nodes_json TEXT NOT NULL DEFAULT '[]';",
	]


static func _v19_statements() -> Array[String]:
	return [
		"ALTER TABLE world_map_progress ADD COLUMN cleared_prestige_json TEXT NOT NULL DEFAULT '{}';",
		"ALTER TABLE world_map_progress ADD COLUMN selected_prestige INTEGER NOT NULL DEFAULT 0;",
		"ALTER TABLE afk_sessions ADD COLUMN target_prestige INTEGER NOT NULL DEFAULT 0;",
		"ALTER TABLE combat_replays ADD COLUMN prestige_level INTEGER NOT NULL DEFAULT 0;",
	]


static func _v20_statements() -> Array[String]:
	# Reserved no-op slot so existing local user_version=20 databases advance cleanly to v21.
	return []


static func _v21_statements() -> Array[String]:
	return [
		"""CREATE TABLE IF NOT EXISTS library_completed_research (
			node_id TEXT PRIMARY KEY,
			completed_at_utc INTEGER NOT NULL
		);""",
		"""CREATE TABLE IF NOT EXISTS library_active_research (
			slot_index INTEGER PRIMARY KEY,
			node_id TEXT NOT NULL UNIQUE,
			started_at_utc INTEGER NOT NULL,
			duration_seconds INTEGER NOT NULL,
			paid_costs_json TEXT NOT NULL DEFAULT '{}'
		);""",
		"ALTER TABLE world_map_progress ADD COLUMN unlocked_maps_json TEXT NOT NULL DEFAULT '{}';",
	]
