class_name TeamRepository
extends RefCounted

## SQLite persistence repository for Team, Member, Character appearance/class, and equipped gear.

const PLAYER_TEAM_ID: String = "player_team"


static func save_team(db: DatabaseService, team: Team) -> bool:
	if db == null or not db.is_open() or team == null:
		return false

	var team_id: String = team.id if not team.id.is_empty() else PLAYER_TEAM_ID
	var now_utc: int = int(Time.get_unix_time_from_system())

	if not db.begin_transaction():
		return false

	var upsert_team_sql: String = (
		"INSERT INTO teams (id, updated_at_utc) VALUES (?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET updated_at_utc = excluded.updated_at_utc;"
	)
	if not db.execute(upsert_team_sql, [team_id, now_utc]):
		db.rollback()
		return false

	if not _delete_team_children(db, team_id):
		db.rollback()
		return false

	var has_rarity_col: bool = db.get_schema_version() >= 11
	var has_skill_progress_table: bool = db.get_schema_version() >= 12
	var has_skill_runes_table: bool = db.get_schema_version() >= 13
	var has_skill_tree_tables: bool = db.get_schema_version() >= 15
	var insert_skill_progress_sql: String = (
		"INSERT INTO character_skill_progress "
		+ "(character_id, skill_id, experience) "
		+ "VALUES (?, ?, ?);"
	)
	var insert_skill_rune_sql: String = (
		"INSERT INTO character_skill_runes "
		+ "(character_id, skill_id, slot_index, rune_definition_id, rarity_type) "
		+ "VALUES (?, ?, ?, ?, ?);"
	)
	var insert_tree_node_sql: String = (
		"INSERT INTO character_skill_tree_nodes "
		+ "(character_id, node_id, unlocked_at_utc) "
		+ "VALUES (?, ?, ?);"
	)
	var insert_equipped_skill_sql: String = (
		"INSERT INTO character_equipped_skills "
		+ "(character_id, kind, slot_index, target_id) "
		+ "VALUES (?, ?, ?, ?);"
	)
	var insert_member_sql: String = (
		(
			"INSERT INTO team_members "
			+ "(character_id, team_id, sort_order, display_name, experience, available_stat_points, sprite_path, is_active, position, formation_x, formation_y, base_class_id, appearance_json, spent_stats_json, skill_order_json, stat_rolls_json, rarity_type) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
		)
		if has_rarity_col
		else (
			"INSERT INTO team_members "
			+ "(character_id, team_id, sort_order, display_name, experience, available_stat_points, sprite_path, is_active, position, formation_x, formation_y, base_class_id, appearance_json, spent_stats_json, skill_order_json, stat_rolls_json) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
		)
	)
	var insert_equip_sql: String = (
		"INSERT INTO character_equipment "
		+ "(item_id, character_id, slot, definition_id, rarity_type, equipment_stats_json) "
		+ "VALUES (?, ?, ?, ?, ?, ?);"
	)

	var roster: Array[Member] = team.members
	for sort_idx: int in range(roster.size()):
		var member: Member = roster[sort_idx]
		if member == null or member.character == null:
			continue
		var character: Character = member.character
		var char_id: String = character.id if not character.id.is_empty() else GameConfig.generate_id()
		var exp_val: int = character.progression.experience if character.progression != null else 0
		var stat_pts: int = character.progression.available_stat_points if character.progression != null else 0
		var active_int: int = 1 if member.is_active else 0
		var pos_val: int = member.position if member.is_active else -1
		var class_id: String = ClassVisualProfile.normalize_class_id(character.base_class_id)
		var appearance_json: String = _serialize_appearance(character.appearance)
		var spent_stats_json: String = _serialize_spent_stats(character.get_spent_stats())
		var skill_order_json: String = _serialize_skill_order(character.get_skill_order())
		var stat_rolls_json: String = _serialize_stat_rolls(character.get_stat_rolls())

		var member_params: Array = [
			char_id,
			team_id,
			sort_idx,
			character.display_name,
			exp_val,
			stat_pts,
			character.sprite_path,
			active_int,
			pos_val,
			member.formation_position.x,
			member.formation_position.y,
			class_id,
			appearance_json,
			spent_stats_json,
			skill_order_json,
			stat_rolls_json,
		]
		if has_rarity_col:
			member_params.append(int(character.get_rarity_type()))
		var ok: bool = db.execute(insert_member_sql, member_params)
		if not ok:
			db.rollback()
			return false

		if character.equipment_group != null:
			for eq: Equipment in character.equipment_group.equipment:
				if eq == null or not (eq.definition is EquipmentDefinition):
					continue
				var eq_def: EquipmentDefinition = eq.definition as EquipmentDefinition
				var eq_id: String = eq.id if not eq.id.is_empty() else GameConfig.generate_id()
				var rarity_val: int = int(eq.rarity.rarity_type) if eq.rarity != null else int(ItemEnums.RarityType.COMMON)
				var stats_json: String = _serialize_equipment_stats(eq)
				var eq_ok: bool = db.execute(
					insert_equip_sql,
					[
						eq_id,
						char_id,
						int(eq_def.slot),
						eq_def.id,
						rarity_val,
						stats_json,
					]
				)
				if not eq_ok:
					db.rollback()
					return false

		if has_skill_progress_table:
			var skill_exp_map: Dictionary = character.get_all_skill_experience()
			for raw_sid: Variant in skill_exp_map.keys():
				var sid: String = str(raw_sid).strip_edges()
				var sk_exp: int = SkillProgression.clamp_experience(int(skill_exp_map[raw_sid]))
				if sid.is_empty() or sk_exp <= 0:
					continue
				if not db.execute(insert_skill_progress_sql, [char_id, sid, sk_exp]):
					db.rollback()
					return false

		if has_skill_runes_table:
			var all_runes: Dictionary = character.get_all_skill_runes()
			for raw_r_sid: Variant in all_runes.keys():
				var r_sid: String = str(raw_r_sid).strip_edges()
				if r_sid.is_empty():
					continue
				var slot_map: Dictionary = all_runes[raw_r_sid] as Dictionary
				for raw_slot_idx: Variant in slot_map.keys():
					var slot_idx: int = int(raw_slot_idx)
					var entry: Dictionary = slot_map[raw_slot_idx] as Dictionary
					var rune_def_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
					var r_type: int = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON)))
					if rune_def_id.is_empty():
						continue
					if not db.execute(insert_skill_rune_sql, [char_id, r_sid, slot_idx, rune_def_id, r_type]):
						db.rollback()
						return false

		if has_skill_tree_tables:
			for node_id: String in character.get_unlocked_skill_node_ids():
				if node_id.is_empty():
					continue
				if not db.execute(insert_tree_node_sql, [char_id, node_id, now_utc]):
					db.rollback()
					return false
			var active_ids: Array[String] = character.get_equipped_active_skill_ids()
			for a_idx: int in range(active_ids.size()):
				var a_sid: String = active_ids[a_idx]
				if a_sid.is_empty():
					continue
				if not db.execute(insert_equipped_skill_sql, [char_id, "active", a_idx, a_sid]):
					db.rollback()
					return false
			var passive_ids: Array[String] = character.get_equipped_passive_skill_ids()
			for p_idx: int in range(passive_ids.size()):
				var p_id: String = passive_ids[p_idx]
				if p_id.is_empty():
					continue
				if not db.execute(insert_equipped_skill_sql, [char_id, "passive", p_idx, p_id]):
					db.rollback()
					return false

	if db.get_schema_version() >= 10 and not _save_team_buff_rows(db, team_id, team):
		db.rollback()
		return false

	if not db.commit():
		db.rollback()
		return false

	return true


static func save_team_buffs(db: DatabaseService, team: Team) -> bool:
	if db == null or not db.is_open() or team == null:
		return false
	if db.get_schema_version() < 10:
		return true

	var team_id: String = team.id if not team.id.is_empty() else PLAYER_TEAM_ID
	var now_utc: int = int(Time.get_unix_time_from_system())

	if not db.begin_transaction():
		return false

	var upsert_team_sql: String = (
		"INSERT INTO teams (id, updated_at_utc) VALUES (?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET updated_at_utc = excluded.updated_at_utc;"
	)
	if not db.execute(upsert_team_sql, [team_id, now_utc]):
		db.rollback()
		return false

	if not _save_team_buff_rows(db, team_id, team):
		db.rollback()
		return false

	if not db.commit():
		db.rollback()
		return false

	return true


static func _save_team_buff_rows(db: DatabaseService, team_id: String, team: Team) -> bool:
	if not db.execute("DELETE FROM team_buffs WHERE team_id = ?;", [team_id]):
		return false

	var insert_buff_sql: String = (
		"INSERT INTO team_buffs "
		+ "(team_id, buff_id, source_item_id, name_key, description_key, icon_path, stat_bonuses_json, remaining_turns, max_duration_turns, sort_order) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
	)
	var buffs: Array[TeamBuff] = team.active_buffs
	var sort_idx: int = 0
	for buff: TeamBuff in buffs:
		if buff == null or buff.is_expired() or buff.id.is_empty():
			continue
		var bonuses_out: Dictionary = {}
		for raw_k: Variant in buff.stat_bonuses.keys():
			var val: int = int(buff.stat_bonuses[raw_k])
			if val > 0:
				bonuses_out[str(int(raw_k))] = val
		var ok: bool = db.execute(
			insert_buff_sql,
			[
				team_id,
				buff.id,
				buff.source_item_id,
				buff.name_key,
				buff.description_key,
				buff.icon_path,
				JSON.stringify(bonuses_out),
				buff.remaining_turns,
				buff.max_duration_turns,
				sort_idx,
			]
		)
		if not ok:
			return false
		sort_idx += 1
	return true


static func load_team(
	db: DatabaseService,
	team_id: String = PLAYER_TEAM_ID,
	registry: ItemRegistry = null
) -> Team:
	if db == null or not db.is_open():
		return null

	var team_row: Dictionary = db.fetch_one(
		"SELECT id FROM teams WHERE id = ? LIMIT 1;",
		[team_id]
	)
	if team_row.is_empty():
		return null

	var has_rarity_col: bool = db.get_schema_version() >= 11
	var has_skill_progress_table: bool = db.get_schema_version() >= 12
	var has_skill_runes_table: bool = db.get_schema_version() >= 13
	var has_skill_tree_tables: bool = db.get_schema_version() >= 15
	var select_cols: String = (
		"character_id, display_name, experience, available_stat_points, sprite_path, is_active, position, formation_x, formation_y, base_class_id, appearance_json, spent_stats_json, skill_order_json, stat_rolls_json, rarity_type"
		if has_rarity_col
		else "character_id, display_name, experience, available_stat_points, sprite_path, is_active, position, formation_x, formation_y, base_class_id, appearance_json, spent_stats_json, skill_order_json, stat_rolls_json"
	)
	var member_rows: Array[Dictionary] = db.fetch_all(
		"SELECT " + select_cols + " FROM team_members WHERE team_id = ? ORDER BY sort_order ASC;",
		[team_id]
	)

	var loaded_members: Array[Member] = []
	for row: Dictionary in member_rows:
		var char_id: String = str(row.get("character_id", ""))
		var disp_name: String = str(row.get("display_name", ""))
		var exp_val: int = maxi(0, int(row.get("experience", 0)))
		var stat_pts: int = maxi(0, int(row.get("available_stat_points", 0)))
		var sprite_p: String = str(row.get("sprite_path", Character.DEFAULT_SPRITE_PATH))
		var active_flag: bool = int(row.get("is_active", 0)) != 0
		var pos_val: int = int(row.get("position", -1))
		var form_pos: Vector2 = Vector2(
			float(row.get("formation_x", -1.0)),
			float(row.get("formation_y", -1.0))
		)
		var raw_class: String = str(row.get("base_class_id", ""))
		var base_class: String = ClassVisualProfile.normalize_class_id(raw_class) if not raw_class.is_empty() else ClassVisualProfile.infer_class_from_legacy_sprite(sprite_p)
		var appearance: CharacterAppearance = _parse_appearance_json(str(row.get("appearance_json", "{}")))
		var spent_stats: Dictionary = _parse_spent_stats(str(row.get("spent_stats_json", "{}")))
		var skill_order: Array[String] = _parse_skill_order(str(row.get("skill_order_json", "[]")))
		var stat_rolls: Dictionary = _parse_stat_rolls(str(row.get("stat_rolls_json", "{}")))

		var eq_list: Array[Equipment] = []
		if registry != null:
			var eq_rows: Array[Dictionary] = db.fetch_all(
				"SELECT item_id, definition_id, rarity_type, equipment_stats_json "
				+ "FROM character_equipment WHERE character_id = ? ORDER BY slot ASC;",
				[char_id]
			)
			for eq_row: Dictionary in eq_rows:
				var item_id: String = str(eq_row.get("item_id", ""))
				var def_id: String = str(eq_row.get("definition_id", ""))
				var r_type: ItemEnums.RarityType = int(eq_row.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
				var eq_stats: Dictionary = _parse_json_dict(str(eq_row.get("equipment_stats_json", "{}")))
				var item_obj: Item = registry.create_item_from_record(item_id, def_id, r_type, eq_stats)
				if item_obj is Equipment:
					eq_list.append(item_obj as Equipment)

		var char_rarity_type: ItemEnums.RarityType = (
			int(row.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
			if has_rarity_col
			else ItemEnums.RarityType.COMMON
		)
		var char_rarity: Rarity = registry.get_rarity(char_rarity_type) if registry != null else null
		if char_rarity == null:
			char_rarity = Rarity.get_default(char_rarity_type)

		var skill_exp_map: Dictionary = {}
		if has_skill_progress_table:
			var sp_rows: Array[Dictionary] = db.fetch_all(
				"SELECT skill_id, experience FROM character_skill_progress WHERE character_id = ?;",
				[char_id]
			)
			for sp_row: Dictionary in sp_rows:
				var sp_sid: String = str(sp_row.get("skill_id", "")).strip_edges()
				var sp_exp: int = SkillProgression.clamp_experience(int(sp_row.get("experience", 0)))
				if not sp_sid.is_empty() and sp_exp > 0:
					skill_exp_map[sp_sid] = sp_exp

		var skill_runes_map: Dictionary = {}
		if has_skill_runes_table:
			var sr_rows: Array[Dictionary] = db.fetch_all(
				"SELECT skill_id, slot_index, rune_definition_id, rarity_type FROM character_skill_runes WHERE character_id = ? ORDER BY skill_id ASC, slot_index ASC;",
				[char_id]
			)
			for sr_row: Dictionary in sr_rows:
				var sr_sid: String = str(sr_row.get("skill_id", "")).strip_edges()
				var sr_slot: int = int(sr_row.get("slot_index", -1))
				var sr_def_id: String = str(sr_row.get("rune_definition_id", "")).strip_edges()
				var sr_rarity: ItemEnums.RarityType = int(sr_row.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
				if sr_sid.is_empty() or sr_def_id.is_empty() or sr_slot < 0 or sr_slot >= SkillProgression.MAX_RUNE_SLOTS:
					continue
				var sr_def: RuneDefinition = null
				if registry != null:
					sr_def = registry.get_definition(sr_def_id) as RuneDefinition
				if not skill_runes_map.has(sr_sid):
					skill_runes_map[sr_sid] = {}
				(skill_runes_map[sr_sid] as Dictionary)[sr_slot] = {
					"rune_definition_id": sr_def_id,
					"rarity_type": sr_rarity,
					"definition": sr_def,
				}

		var unlocked_nodes: Array[String] = []
		var equipped_active: Array[String] = []
		var equipped_passive: Array[String] = []
		if has_skill_tree_tables:
			var node_rows: Array[Dictionary] = db.fetch_all(
				"SELECT node_id FROM character_skill_tree_nodes WHERE character_id = ?;",
				[char_id]
			)
			for n_row: Dictionary in node_rows:
				var nid: String = str(n_row.get("node_id", "")).strip_edges()
				if not nid.is_empty():
					unlocked_nodes.append(nid)
			var eq_skill_rows: Array[Dictionary] = db.fetch_all(
				"SELECT kind, slot_index, target_id FROM character_equipped_skills WHERE character_id = ? ORDER BY kind ASC, slot_index ASC;",
				[char_id]
			)
			for es_row: Dictionary in eq_skill_rows:
				var kind_str: String = str(es_row.get("kind", "")).strip_edges()
				var target_id: String = str(es_row.get("target_id", "")).strip_edges()
				if target_id.is_empty():
					continue
				if kind_str == "active":
					equipped_active.append(target_id)
				elif kind_str == "passive":
					equipped_passive.append(target_id)

		var eq_group: EquipmentGroup = EquipmentGroup.new(eq_list)
		var character: Character = Character.new(
			char_id,
			disp_name,
			exp_val,
			sprite_p,
			stat_pts,
			base_class,
			appearance,
			eq_group,
			spent_stats,
			skill_order,
			stat_rolls,
			char_rarity,
			skill_exp_map,
			skill_runes_map,
			unlocked_nodes,
			equipped_active,
			equipped_passive
		)
		loaded_members.append(Member.new(character, active_flag, pos_val, form_pos))

	var loaded_buffs: Array[TeamBuff] = []
	if db.get_schema_version() >= 10:
		var buff_rows: Array[Dictionary] = db.fetch_all(
			"SELECT buff_id, source_item_id, name_key, description_key, icon_path, stat_bonuses_json, remaining_turns, max_duration_turns "
			+ "FROM team_buffs WHERE team_id = ? ORDER BY sort_order ASC;",
			[team_id]
		)
		for b_row: Dictionary in buff_rows:
			var rem: int = int(b_row.get("remaining_turns", 0))
			if rem <= 0:
				continue
			var parsed_bonuses: Dictionary = _parse_json_dict(str(b_row.get("stat_bonuses_json", "{}")))
			var buff: TeamBuff = TeamBuff.new({
				"id": str(b_row.get("buff_id", "")),
				"source_item_id": str(b_row.get("source_item_id", "")),
				"name_key": str(b_row.get("name_key", "")),
				"description_key": str(b_row.get("description_key", "")),
				"icon_path": str(b_row.get("icon_path", "")),
				"stat_bonuses": parsed_bonuses,
				"remaining_turns": rem,
				"max_duration_turns": int(b_row.get("max_duration_turns", rem)),
			})
			if not buff.id.is_empty() and not buff.is_expired():
				loaded_buffs.append(buff)

	return Team.new(loaded_members, team_id, loaded_buffs)


static func has_team(db: DatabaseService, team_id: String = PLAYER_TEAM_ID) -> bool:
	if db == null or not db.is_open():
		return false
	var row: Dictionary = db.fetch_one(
		"SELECT 1 AS present FROM teams WHERE id = ? LIMIT 1;",
		[team_id]
	)
	return not row.is_empty()


static func delete_team(db: DatabaseService, team_id: String = PLAYER_TEAM_ID) -> bool:
	if db == null or not db.is_open():
		return false
	if not db.begin_transaction():
		return false
	if not _delete_team_children(db, team_id):
		db.rollback()
		return false
	if not db.execute("DELETE FROM teams WHERE id = ?;", [team_id]):
		db.rollback()
		return false
	if not db.commit():
		db.rollback()
		return false
	return true


static func _delete_team_children(db: DatabaseService, team_id: String) -> bool:
	if db.get_schema_version() >= 10:
		if not db.execute("DELETE FROM team_buffs WHERE team_id = ?;", [team_id]):
			return false
	if db.get_schema_version() >= 15:
		if not db.execute(
			"DELETE FROM character_equipped_skills WHERE character_id IN (SELECT character_id FROM team_members WHERE team_id = ?);",
			[team_id]
		):
			return false
		if not db.execute(
			"DELETE FROM character_skill_tree_nodes WHERE character_id IN (SELECT character_id FROM team_members WHERE team_id = ?);",
			[team_id]
		):
			return false
	if db.get_schema_version() >= 13:
		if not db.execute(
			"DELETE FROM character_skill_runes WHERE character_id IN (SELECT character_id FROM team_members WHERE team_id = ?);",
			[team_id]
		):
			return false
	if db.get_schema_version() >= 12:
		if not db.execute(
			"DELETE FROM character_skill_progress WHERE character_id IN (SELECT character_id FROM team_members WHERE team_id = ?);",
			[team_id]
		):
			return false
	if not db.execute(
		"DELETE FROM character_equipment WHERE character_id IN (SELECT character_id FROM team_members WHERE team_id = ?);",
		[team_id]
	):
		return false
	return db.execute("DELETE FROM team_members WHERE team_id = ?;", [team_id])


static func _serialize_appearance(appearance: CharacterAppearance) -> String:
	var target: CharacterAppearance = appearance if appearance != null else CharacterAppearance.new()
	return JSON.stringify(target.to_dict())


static func _parse_appearance_json(raw_json: String) -> CharacterAppearance:
	return CharacterAppearance.from_dict(_parse_json_dict(raw_json))


static func _serialize_equipment_stats(eq: Equipment) -> String:
	var out: Dictionary = {}
	if eq != null and eq.stats != null:
		for stat_obj: Stat in eq.stats.get_all_stats():
			if stat_obj != null and stat_obj.get_value() > 0:
				out[str(int(stat_obj.type))] = stat_obj.get_value()
	if eq != null and eq.has_stat_rolls():
		var rolls_out: Dictionary = {}
		var rolls: Dictionary = eq.get_stat_roll_offsets()
		for raw_k: Variant in rolls.keys():
			var offset: int = int(rolls[raw_k])
			if offset != 0:
				rolls_out[str(int(raw_k))] = offset
		if not rolls_out.is_empty():
			out["_rolls"] = rolls_out
	return JSON.stringify(out)


static func _serialize_spent_stats(spent_stats: Dictionary) -> String:
	var out: Dictionary = {}
	for raw_key: Variant in spent_stats.keys():
		var amt: int = maxi(0, int(spent_stats[raw_key]))
		if amt > 0:
			out[str(int(raw_key))] = amt
	return JSON.stringify(out)


static func _parse_spent_stats(raw_json: String) -> Dictionary:
	var out: Dictionary = {}
	var parsed: Dictionary = _parse_json_dict(raw_json)
	for raw_key: Variant in parsed.keys():
		var stat_type: StatEnums.Type = int(str(raw_key)) as StatEnums.Type
		var amt: int = maxi(0, int(parsed[raw_key]))
		if amt > 0:
			out[stat_type] = amt
	return out


static func _serialize_skill_order(order: Array[String]) -> String:
	return JSON.stringify(order)


static func _parse_skill_order(raw_json: String) -> Array[String]:
	var out: Array[String] = []
	if raw_json.strip_edges().is_empty():
		return out
	var parsed: Variant = JSON.parse_string(raw_json)
	if parsed is Array:
		for entry: Variant in parsed as Array:
			var sid: String = str(entry).strip_edges()
			if not sid.is_empty():
				out.append(sid)
	return out


static func _serialize_stat_rolls(stat_rolls: Dictionary) -> String:
	var out: Dictionary = {}
	for raw_key: Variant in stat_rolls.keys():
		var offset: int = int(stat_rolls[raw_key])
		if offset != 0:
			out[str(int(raw_key))] = offset
	return JSON.stringify(out)


static func _parse_stat_rolls(raw_json: String) -> Dictionary:
	var out: Dictionary = {}
	var parsed: Dictionary = _parse_json_dict(raw_json)
	for raw_key: Variant in parsed.keys():
		var key_str: String = str(raw_key)
		if not key_str.is_valid_int():
			continue
		var stat_type: StatEnums.Type = int(key_str) as StatEnums.Type
		var offset: int = int(parsed[raw_key])
		if offset != 0:
			out[stat_type] = offset
	return out


static func _parse_json_dict(raw_json: String) -> Dictionary:
	if raw_json.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw_json)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
