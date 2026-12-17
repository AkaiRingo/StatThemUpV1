class_name TeamRepository
extends RefCounted

## SQLite persistence repository for Team, Member, and Character rows.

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

	if not db.execute("DELETE FROM team_members WHERE team_id = ?;", [team_id]):
		db.rollback()
		return false

	var insert_member_sql: String = (
		"INSERT INTO team_members "
		+ "(character_id, team_id, sort_order, display_name, experience, available_stat_points, sprite_path, is_active, position) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);"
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

		var ok: bool = db.execute(
			insert_member_sql,
			[
				char_id,
				team_id,
				sort_idx,
				character.display_name,
				exp_val,
				stat_pts,
				character.sprite_path,
				active_int,
				pos_val,
			]
		)
		if not ok:
			db.rollback()
			return false

	if not db.commit():
		db.rollback()
		return false

	return true


static func load_team(db: DatabaseService, team_id: String = PLAYER_TEAM_ID) -> Team:
	if db == null or not db.is_open():
		return null

	var team_row: Dictionary = db.fetch_one(
		"SELECT id FROM teams WHERE id = ? LIMIT 1;",
		[team_id]
	)
	if team_row.is_empty():
		return null

	var member_rows: Array[Dictionary] = db.fetch_all(
		"SELECT character_id, display_name, experience, available_stat_points, sprite_path, is_active, position "
		+ "FROM team_members WHERE team_id = ? ORDER BY sort_order ASC;",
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

		var character: Character = Character.new(char_id, disp_name, exp_val, sprite_p, stat_pts)
		loaded_members.append(Member.new(character, active_flag, pos_val))

	return Team.new(loaded_members, team_id)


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
	if not db.execute("DELETE FROM team_members WHERE team_id = ?;", [team_id]):
		db.rollback()
		return false
	if not db.execute("DELETE FROM teams WHERE id = ?;", [team_id]):
		db.rollback()
		return false
	if not db.commit():
		db.rollback()
		return false
	return true
