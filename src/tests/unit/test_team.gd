extends GutTest

## Unit & integration tests for Team domain, ProgressionComponent, StarterTeamConfig,
## SQLite schema v5 TeamRepository persistence, BottomNavigationView wiring, free-positioning FormationView, and TeamView UI.

const TEAM_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/team_view.tscn")
const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const TEST_DB: String = "user://test_team_unit.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func _make_test_team() -> Team:
	var m_zoe: Member = Member.new(Character.new("c_zoe", "Zoe", 3333, "res://assets/sprites/hero_knight.png"), true, 0)
	var m_amy: Member = Member.new(Character.new("c_amy", "Amy", 1500, "res://assets/sprites/hero_mage.png"), true, 2)
	var m_ben: Member = Member.new(Character.new("c_ben", "Ben", 600, "res://assets/sprites/hero_ranger.png"), false, -1)
	var m_cat: Member = Member.new(Character.new("c_cat", "Cat", 200, "res://assets/sprites/hero_cleric.png"), false, -1)
	return Team.new([m_zoe, m_ben, m_amy, m_cat], "test_team")


func test_exp_table_and_progression_component() -> void:
	assert_eq(ExpTable.get_xp_for_level(1), 0)
	assert_eq(ExpTable.get_xp_for_level(2), 100)
	assert_eq(ExpTable.get_level(0), 1)
	assert_eq(ExpTable.get_level(99), 1)
	assert_eq(ExpTable.get_level(100), 2)

	var restored: ProgressionComponent = ProgressionComponent.new(100, 3)
	assert_eq(restored.level, 2)
	assert_eq(restored.available_stat_points, 3, "Explicitly restored stat points must not be overwritten.")

	var prog: ProgressionComponent = ProgressionComponent.new(0)
	assert_eq(prog.level, 1)
	assert_eq(prog.available_stat_points, 0)
	watch_signals(prog)

	prog.add_experience(100)
	assert_eq(prog.level, 2)
	assert_eq(prog.available_stat_points, GameConfig.CHARACTER_STATS_PER_LEVEL)
	assert_signal_emitted(prog, "level_up")
	assert_signal_emitted(prog, "exp_changed")
	assert_signal_emitted(prog, "stat_points_changed")

	assert_true(prog.try_spend_stat_point(2))
	assert_eq(prog.available_stat_points, GameConfig.CHARACTER_STATS_PER_LEVEL - 2)
	assert_false(prog.try_spend_stat_point(999))
	assert_eq(prog.available_stat_points, GameConfig.CHARACTER_STATS_PER_LEVEL - 2)


func test_team_domain_activation_slots_cap_and_min_floor() -> void:
	assert_eq(Team.MAX_ACTIVE_CHARACTERS, 6)

	var roster: Array[Member] = []
	for i: int in range(9):
		roster.append(Member.new(Character.new("id_%d" % i, "Hero%d" % i, 100), false, -1))
	roster[0] = Member.new(Character.new("id_0", "Hero0", 100), true, 0)

	var team: Team = Team.new(roster, "domain_team")
	watch_signals(team)

	assert_eq(team.active_member_count, 1)
	var min_res: MemberToggleResult = team.toggle_member(team.members[0])
	assert_false(min_res.was_deactivated, "Cannot deactivate the last remaining active hero.")
	assert_eq(team.active_member_count, Team.MIN_ACTIVE_CHARACTERS)

	var dup_char: Character = team.members[0].character
	assert_null(team.add_character(dup_char), "Duplicate character IDs must be ignored.")

	var extra_char: Character = Character.new("extra_hero", "Extra", 0)
	var extra_member: Member = team.add_character(extra_char)
	assert_not_null(extra_member)
	assert_eq(team.members.size(), 10)
	assert_signal_emitted(team, "changed")

	# Fill remaining 5 slots (slots 1..5, total 6 active)
	for slot_expected: int in range(1, Team.MAX_ACTIVE_CHARACTERS):
		var m: Member = team.members[slot_expected]
		var res: MemberToggleResult = team.toggle_member(m)
		assert_true(res.was_activated)
		assert_eq(res.activated_position, slot_expected)
		assert_true(m.is_active)
		assert_eq(m.position, slot_expected)
		assert_true(m.has_formation_position())
		assert_true(m.formation_position.x >= 0.0 and m.formation_position.x <= 1.0)
		assert_true(m.formation_position.y >= 0.0 and m.formation_position.y <= 1.0)

	assert_eq(team.active_member_count, Team.MAX_ACTIVE_CHARACTERS)

	# Adding a 7th active hero must fail cleanly
	var over_res: MemberToggleResult = team.toggle_member(team.members[6])
	assert_false(over_res.was_activated)
	assert_false(over_res.was_deactivated)
	assert_eq(team.active_member_count, Team.MAX_ACTIVE_CHARACTERS)

	# Deactivate slot 2, then reactivate another inactive hero -> should reuse slot 2 (lowest free)
	var deact_res: MemberToggleResult = team.toggle_member(team.members[2])
	assert_true(deact_res.was_deactivated)
	assert_false(team.members[2].is_active)
	assert_eq(team.members[2].position, -1)

	var reuse_res: MemberToggleResult = team.toggle_member(team.members[6])
	assert_true(reuse_res.was_activated)
	assert_eq(reuse_res.activated_position, 2)
	assert_true(team.members[6].has_formation_position())

	# Free formation coordinates clamp into [0, 1] x [0, 1] and emit team.changed
	assert_true(team.set_member_formation_position(team.members[0], Vector2(-0.5, 1.8)))
	assert_almost_eq(team.members[0].formation_position.x, 0.0, 0.001)
	assert_almost_eq(team.members[0].formation_position.y, 1.0, 0.001)
	assert_signal_emitted(team, "changed")

	# Legacy cap trimming: constructing Team with 8 active members trims to MAX_ACTIVE_CHARACTERS (6)
	var legacy_roster: Array[Member] = []
	for j: int in range(8):
		legacy_roster.append(Member.new(Character.new("legacy_%d" % j, "Legacy%d" % j, 100), true, j))
	var legacy_team: Team = Team.new(legacy_roster, "legacy_team")
	assert_eq(legacy_team.active_member_count, Team.MAX_ACTIVE_CHARACTERS)
	assert_false(legacy_team.members[6].is_active)
	assert_eq(legacy_team.members[6].position, -1)
	assert_false(legacy_team.members[7].is_active)
	assert_eq(legacy_team.members[7].position, -1)
	for m_active: Member in legacy_team.active_members:
		assert_true(m_active.has_formation_position())

	assert_true(team.remove_character(extra_char))
	assert_eq(team.members.size(), 9)


func test_starter_team_config_resource() -> void:
	assert_true(ResourceLoader.exists(STARTER_TEAM_PATH))
	var config: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	assert_not_null(config)
	assert_true(config.has_starter_content())

	var team: Team = config.create_team("check_starter")
	assert_eq(team.members.size(), 10)
	assert_eq(team.active_member_count, 3)
	var active_positions: Array[int] = []
	for m: Member in team.active_members:
		active_positions.append(m.position)
		assert_true(m.has_formation_position())
	active_positions.sort()
	assert_eq(active_positions, [0, 1, 2])

	var entry: StarterMemberEntry = StarterMemberEntry.new()
	var found_class_prop: bool = false
	for prop: Dictionary in entry.get_property_list():
		if str(prop.get("name", "")) == "base_class_id":
			found_class_prop = true
			assert_eq(int(prop.get("hint", -1)), PROPERTY_HINT_ENUM)
			assert_eq(str(prop.get("hint_string", "")), "knight,mage,ranger,cleric")
			break
	assert_true(found_class_prop)


func test_sqlite_v3_team_repository_round_trip() -> void:
	var db_w: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_w.open())
	assert_eq(db_w.get_schema_version(), DatabaseMigrations.LATEST_SCHEMA_VERSION)
	var tables: Array[Dictionary] = db_w.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('teams', 'team_members') ORDER BY name ASC;"
	)
	assert_eq(tables.size(), 2)

	var orig: Team = _make_test_team()
	orig.members[0].character.progression.try_spend_stat_point(4)
	orig.set_member_formation_position(orig.members[0], Vector2(0.75, 0.35))
	orig.set_member_formation_position(orig.members[2], Vector2(0.25, 0.80))
	assert_true(TeamRepository.save_team(db_w, orig))
	assert_true(TeamRepository.has_team(db_w, "test_team"))
	db_w.close()

	var db_r: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_r.open())
	var loaded: Team = TeamRepository.load_team(db_r, "test_team")
	assert_not_null(loaded)
	assert_eq(loaded.id, "test_team")
	assert_eq(loaded.members.size(), 4)
	assert_eq(loaded.active_member_count, 2)
	assert_eq(loaded.members[0].character.id, "c_zoe")
	assert_eq(loaded.members[0].character.display_name, "Zoe")
	assert_eq(loaded.members[0].character.progression.experience, 3333)
	assert_eq(loaded.members[0].character.progression.available_stat_points, orig.members[0].character.progression.available_stat_points)
	assert_eq(loaded.members[0].character.sprite_path, "res://assets/sprites/hero_knight.png")
	assert_true(loaded.members[0].is_active)
	assert_eq(loaded.members[0].position, 0)
	assert_almost_eq(loaded.members[0].formation_position.x, 0.75, 0.001)
	assert_almost_eq(loaded.members[0].formation_position.y, 0.35, 0.001)
	assert_eq(loaded.members[2].character.display_name, "Amy")
	assert_true(loaded.members[2].is_active)
	assert_eq(loaded.members[2].position, 2)
	assert_almost_eq(loaded.members[2].formation_position.x, 0.25, 0.001)
	assert_almost_eq(loaded.members[2].formation_position.y, 0.80, 0.001)
	assert_false(loaded.members[1].is_active)
	assert_eq(loaded.members[1].position, -1)

	assert_true(TeamRepository.delete_team(db_r, "test_team"))
	assert_false(TeamRepository.has_team(db_r, "test_team"))
	db_r.close()


func test_game_state_service_team_autosave_and_reset() -> void:
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)

	var starter: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		null,
		"gs_test_inv",
		null,
		"gs_test_team",
		starter
	)
	add_child_autofree(gs_a)

	var team_a: Team = gs_a.get_team()
	assert_not_null(team_a)
	assert_eq(team_a.members.size(), 10)
	assert_eq(team_a.active_member_count, 3)

	# Move Mona to custom free coordinates -> auto-saves immediately
	assert_true(team_a.set_member_formation_position(team_a.members[0], Vector2(0.62, 0.44)))
	assert_false(gs_a.is_team_dirty(), "Auto-save should persist immediately on formation move.")

	# Activate Kristina (first inactive member)
	var inactive_target: Member = null
	for m: Member in team_a.members:
		if not m.is_active:
			inactive_target = m
			break
	assert_not_null(inactive_target)
	var activated_name: String = inactive_target.character.display_name
	var toggle_res: MemberToggleResult = team_a.toggle_member(inactive_target)
	assert_true(toggle_res.was_activated)
	assert_false(gs_a.is_team_dirty(), "Auto-save should persist immediately on team.changed.")

	# Reopen in a fresh GameStateService instance
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		null,
		"gs_test_inv",
		null,
		"gs_test_team",
		starter
	)
	add_child_autofree(gs_b)

	var team_b: Team = gs_b.get_team()
	assert_eq(team_b.active_member_count, 4)
	assert_almost_eq(team_b.members[0].formation_position.x, 0.62, 0.001)
	assert_almost_eq(team_b.members[0].formation_position.y, 0.44, 0.001)
	var reloaded_member: Member = null
	for m: Member in team_b.active_members:
		if m.character.display_name == activated_name:
			reloaded_member = m
			break
	assert_not_null(reloaded_member, "Activated member should remain active across GameStateService restart.")

	assert_true(gs_b.reset_game_state())
	var team_after_reset: Team = gs_b.get_team()
	assert_eq(team_after_reset.members.size(), 10)
	assert_eq(team_after_reset.active_member_count, 3)
	assert_almost_eq(team_after_reset.members[0].formation_position.x, 0.84, 0.001)
	assert_almost_eq(team_after_reset.members[0].formation_position.y, 0.50, 0.001)


func test_bottom_navigation_opens_team_view_with_injected_team_and_dialog_service() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var custom_team: Team = _make_test_team()
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	nav.set_team(custom_team)
	add_child_autofree(nav)
	watch_signals(nav)

	(nav.get_node("%TeamButton") as BaseButton).pressed.emit()
	assert_signal_emitted(nav, "team_requested")
	assert_eq(local_dialogs.get_stack_count(), 1)

	var content: TeamView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as TeamView
	assert_not_null(content)
	assert_eq(content.get_team(), custom_team)
	local_dialogs.close_all()


func test_team_view_sorting_formation_detail_dialog_setup_mode_and_cleanup() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("TEAM_SETUP_SQUAD"), "Setup Squad")
	assert_eq(TranslationServer.translate("BTN_DONE"), "Done")
	assert_eq(TranslationServer.translate("TEAM_SETUP_SELECT"), "Select")
	assert_eq(TranslationServer.translate("TEAM_LEVEL_PREFIX"), "Lv.")
	assert_eq(TranslationServer.translate("CHARACTER_DETAIL_TITLE"), "Character Details")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_BACKLINE"), "Backline")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_FRONTLINE"), "Frontline")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_HINT"), "Drag heroes to position")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("TEAM_SETUP_SQUAD"), "Trupp aufstellen")
	assert_eq(TranslationServer.translate("BTN_DONE"), "Fertig")
	assert_eq(TranslationServer.translate("TEAM_SETUP_SELECT"), "Auswählen")
	assert_eq(TranslationServer.translate("TEAM_LEVEL_PREFIX"), "Lv.")
	assert_eq(TranslationServer.translate("CHARACTER_DETAIL_TITLE"), "Charakterdetails")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_BACKLINE"), "Hinten")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_FRONTLINE"), "Front")
	assert_eq(TranslationServer.translate("TEAM_FORMATION_HINT"), "Helden zum Positionieren ziehen")
	TranslationServer.set_locale("en")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1720.0)
	host.size = Vector2(1040.0, 1720.0)
	add_child_autofree(host)

	var team: Team = _make_test_team()
	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.set_dialog_service(local_dialogs)
	team_view.init(team)
	host.add_child(team_view)
	await get_tree().process_frame

	var formation: FormationView = team_view.get_formation_view()
	assert_not_null(formation)
	assert_eq((team_view.get_node("%TitleLabel") as Label).text, "NAV_TEAM")
	assert_null(team_view.get_node_or_null("%ActiveCountLabel"))
	assert_eq((formation.get_node("%ActiveCountLabel") as Label).text, "2/6")
	assert_eq(formation.get_active_count_label(), formation.get_node("%ActiveCountLabel") as Label)
	assert_false((team_view.get_node("%SetupIndicator") as Control).visible)
	assert_eq(team_view.get_state(), TeamView.State.DEFAULT)

	var header_container: PanelContainer = formation.get_node("%FormationHeaderContainer") as PanelContainer
	assert_not_null(header_container)
	assert_true(header_container.get_theme_stylebox(&"panel") is StyleBoxFlat)
	assert_eq(header_container.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var header_margin: MarginContainer = header_container.get_node("FormationHeaderMargin") as MarginContainer
	var header_row: HBoxContainer = header_margin.get_node("FormationHeaderRow") as HBoxContainer
	assert_eq(header_margin.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(header_row.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var backline_lbl: Label = formation.get_node("%BacklineLabel") as Label
	var active_count_lbl: Label = formation.get_node("%ActiveCountLabel") as Label
	var frontline_lbl: Label = formation.get_node("%FrontlineLabel") as Label
	assert_true(header_container.is_ancestor_of(backline_lbl))
	assert_true(header_container.is_ancestor_of(active_count_lbl))
	assert_true(header_container.is_ancestor_of(frontline_lbl))
	assert_eq(backline_lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(active_count_lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(frontline_lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_lt(backline_lbl.global_position.x, active_count_lbl.global_position.x)
	assert_lt(active_count_lbl.global_position.x, frontline_lbl.global_position.x)
	var header_center_x: float = header_container.global_position.x + header_container.size.x * 0.5
	var count_center_x: float = active_count_lbl.global_position.x + active_count_lbl.size.x * 0.5
	assert_almost_eq(count_center_x, header_center_x, 8.0)

	var hint_lbl: Label = formation.get_node("%HintLabel") as Label
	assert_not_null(hint_lbl)
	assert_eq(hint_lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var hint_color: Color = hint_lbl.get_theme_color(&"font_color")
	assert_gte(hint_color.r, 0.88)
	assert_gte(hint_color.g, 0.88)
	assert_gte(hint_color.b, 0.88)
	assert_gte(hint_color.a, 0.90)
	assert_gte(hint_lbl.get_theme_constant(&"outline_size"), 4)

	# Sorted: Active alphabetical (Amy, Zoe) then Inactive alphabetical (Ben, Cat)
	var views: Array[MemberView] = team_view.get_member_views()
	assert_eq(views.size(), 4)
	assert_eq(team_view.get_roster_list_view().get_members_container().columns, 4)
	assert_gte((views[0].get_node("%CharacterContainer") as PanelContainer).custom_minimum_size.y, 176.0)
	assert_gte((views[0].get_node("%CharacterVisuals") as CharacterVisuals).size.y, 166.0)
	var ordered_names: Array[String] = []
	for mv: MemberView in views:
		ordered_names.append(mv.display_name)
	assert_eq(ordered_names, ["Amy", "Zoe", "Ben", "Cat"])

	# Verify FormationView lives outside any ScrollContainer and renders visible CharacterVisuals tokens
	var curr_parent: Node = formation.get_parent()
	while curr_parent != null:
		assert_false(curr_parent is ScrollContainer, "FormationView must not be wrapped in a ScrollContainer.")
		curr_parent = curr_parent.get_parent()

	assert_eq(formation.get_member_token_count(), 2)
	var zoe_token: Control = formation.get_member_token("c_zoe")
	assert_not_null(zoe_token)
	assert_null(zoe_token.get_node_or_null("Ground"), "Ground pad must not be rendered.")
	assert_lt((zoe_token.get_node("NameLabel") as Label).position.y, (zoe_token.get_node("VisualsHost") as Control).position.y)
	var zoe_vis: CharacterVisuals = formation.get_member_visuals("c_zoe")
	var amy_vis: CharacterVisuals = formation.get_member_visuals("c_amy")
	assert_not_null(zoe_vis)
	assert_not_null(amy_vis)
	assert_not_null(zoe_vis.get_layer_texture("body"))
	assert_eq(FormationView.TOKEN_SPRITE_SIZE, Vector2(160.0, 160.0))
	assert_eq((zoe_token.get_node("VisualsHost") as Control).size, Vector2(160.0, 160.0))
	assert_eq(zoe_vis.size, Vector2(160.0, 160.0))

	var formation_backdrop: Control = formation.get_node("%FormationBackdrop") as Control
	var backdrop_tex: TextureRect = formation.get_node("%BackdropTexture") as TextureRect
	var backdrop_light: ColorRect = formation.get_node("%BackdropLightOverlay") as ColorRect
	var fg_atmo: ColorRect = formation.get_node("%ForegroundAtmosphere") as ColorRect
	assert_true(formation_backdrop.clip_contents)
	assert_true(backdrop_tex.visible)
	assert_eq(backdrop_tex.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(backdrop_tex.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	assert_not_null(backdrop_tex.texture)
	assert_eq(backdrop_tex.texture.resource_path, "res://assets/backgrounds/bg_formation.png")
	assert_eq(backdrop_tex.texture.get_size(), Vector2(479.0, 205.0))
	assert_true(backdrop_light.visible)
	assert_true(backdrop_light.material is ShaderMaterial)
	assert_true(fg_atmo.visible)
	assert_true(fg_atmo.material is ShaderMaterial)
	var zoe_shadow: ColorRect = formation.get_member_ground_shadow("c_zoe")
	assert_not_null(zoe_shadow)
	assert_true(zoe_shadow.visible)
	assert_true(zoe_shadow.material is ShaderMaterial)
	assert_true(zoe_vis.is_arena_lighting_enabled())

	# Simulate touch press -> drag -> release on Zoe's visible character token
	var moved_stats: Dictionary = {"count": 0}
	formation.member_formation_moved.connect(func(_m: Member, _pos: Vector2) -> void:
		moved_stats["count"] = int(moved_stats["count"]) + 1
	)

	var zoe_grab: Vector2 = formation.get_member_foot_center("c_zoe") - Vector2(0.0, 24.0)
	var drag_target: Vector2 = Vector2(formation.size.x * 0.28, formation.size.y * 0.68)

	var t_down: InputEventScreenTouch = InputEventScreenTouch.new()
	t_down.index = 0
	t_down.pressed = true
	t_down.position = zoe_grab
	formation._gui_input(t_down)

	var t_drag: InputEventScreenDrag = InputEventScreenDrag.new()
	t_drag.index = 0
	t_drag.position = drag_target
	formation._gui_input(t_drag)
	assert_lt(zoe_shadow.scale.x, 1.0)

	var t_up: InputEventScreenTouch = InputEventScreenTouch.new()
	t_up.index = 0
	t_up.pressed = false
	t_up.position = drag_target
	formation._gui_input(t_up)
	assert_eq(zoe_shadow.scale, Vector2.ONE)

	assert_eq(int(moved_stats["count"]), 1)
	var dragged_norm: Vector2 = team.members[0].formation_position
	assert_true(dragged_norm.x >= 0.0 and dragged_norm.x <= 1.0)
	assert_true(dragged_norm.y >= 0.0 and dragged_norm.y <= 1.0)
	var expected_foot: Vector2 = formation.world_to_local(dragged_norm)
	assert_almost_eq(formation.get_member_foot_center("c_zoe").x, expected_foot.x, 2.0)
	assert_almost_eq(formation.get_member_foot_center("c_zoe").y, expected_foot.y, 2.0)

	# Emulated pointer events must be ignored to prevent duplicate touch + mouse triggers
	var emu_mb: InputEventMouseButton = InputEventMouseButton.new()
	emu_mb.device = InputEvent.DEVICE_ID_EMULATION
	emu_mb.button_index = MOUSE_BUTTON_LEFT
	emu_mb.pressed = true
	emu_mb.position = Vector2(formation.size.x * 0.80, formation.size.y * 0.40)
	formation._gui_input(emu_mb)
	assert_eq(int(moved_stats["count"]), 1)

	# Clicking/tapping empty ground must NOT move any hero (Drag & Drop only)
	var empty_tap_pos: Vector2 = Vector2(formation.size.x * 0.72, formation.size.y * 0.42)
	var tap_mb: InputEventMouseButton = InputEventMouseButton.new()
	tap_mb.button_index = MOUSE_BUTTON_LEFT
	tap_mb.pressed = true
	tap_mb.position = empty_tap_pos
	formation._gui_input(tap_mb)
	var tap_up: InputEventMouseButton = InputEventMouseButton.new()
	tap_up.button_index = MOUSE_BUTTON_LEFT
	tap_up.pressed = false
	tap_up.position = empty_tap_pos
	formation._gui_input(tap_up)
	assert_eq(int(moved_stats["count"]), 1)
	assert_almost_eq(team.members[0].formation_position.x, dragged_norm.x, 0.001)
	assert_almost_eq(team.members[0].formation_position.y, dragged_norm.y, 0.001)

	# Clicking & releasing directly on Zoe without dragging must NOT emit move
	var no_drag_pos: Vector2 = formation.get_member_foot_center("c_zoe") - Vector2(0.0, 20.0)
	var click_down: InputEventMouseButton = InputEventMouseButton.new()
	click_down.button_index = MOUSE_BUTTON_LEFT
	click_down.pressed = true
	click_down.position = no_drag_pos
	formation._gui_input(click_down)
	var click_up: InputEventMouseButton = InputEventMouseButton.new()
	click_up.button_index = MOUSE_BUTTON_LEFT
	click_up.pressed = false
	click_up.position = no_drag_pos
	formation._gui_input(click_up)
	assert_eq(int(moved_stats["count"]), 1)

	# Mouse drag (press -> motion -> release) on Zoe moves Zoe cleanly
	var m_start: Vector2 = formation.get_member_foot_center("c_zoe") - Vector2(0.0, 24.0)
	var m_target: Vector2 = Vector2(formation.size.x * 0.72, formation.size.y * 0.42)
	var m_down: InputEventMouseButton = InputEventMouseButton.new()
	m_down.button_index = MOUSE_BUTTON_LEFT
	m_down.pressed = true
	m_down.position = m_start
	formation._gui_input(m_down)
	var m_move: InputEventMouseMotion = InputEventMouseMotion.new()
	m_move.position = m_target
	formation._gui_input(m_move)
	var m_up: InputEventMouseButton = InputEventMouseButton.new()
	m_up.button_index = MOUSE_BUTTON_LEFT
	m_up.pressed = false
	m_up.position = m_target
	formation._gui_input(m_up)
	assert_eq(int(moved_stats["count"]), 2)
	var expected_mouse_norm: Vector2 = formation.local_to_world(m_target + (formation.world_to_local(dragged_norm) - m_start))
	assert_almost_eq(team.members[0].formation_position.x, expected_mouse_norm.x, 0.01)
	assert_almost_eq(team.members[0].formation_position.y, expected_mouse_norm.y, 0.01)

	# Clicking a member in DEFAULT mode opens CharacterDetailView dialog
	watch_signals(team_view)
	var amy_view: MemberView = views[0]
	(amy_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_signal_emitted(team_view, "character_detail_requested")
	assert_eq(local_dialogs.get_stack_count(), 1)
	var detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(detail)
	assert_eq(detail.get_character().display_name, "Amy")
	assert_eq((detail.get_node("%NameLabel") as Label).text, "Amy")
	local_dialogs.close_all()

	# Toggle into SETUP mode
	var toggle_btn: Button = team_view.get_node("%ToggleStateButton") as Button
	toggle_btn.pressed.emit()
	assert_eq(team_view.get_state(), TeamView.State.SETUP)
	assert_true((team_view.get_node("%SetupIndicator") as Control).visible)
	assert_eq(toggle_btn.text, "BTN_DONE")
	assert_eq(toggle_btn.theme_type_variation, &"AccentButton")

	# Click inactive Ben -> activates into lowest free slot (1), formation adds visible token (3/6)
	var ben_view: MemberView = views[2]
	(ben_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_true(ben_view.is_active)
	assert_eq(team.active_member_count, 3)
	assert_eq((formation.get_node("%ActiveCountLabel") as Label).text, "3/6")
	assert_eq(formation.get_member_token_count(), 3)
	assert_not_null(formation.get_member_visuals("c_ben"))

	# Deactivate Ben & Amy -> Zoe remains (floor = 1); clicking Zoe keeps floor = 1
	(ben_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	(amy_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_eq(team.active_member_count, 1)
	assert_eq(formation.get_member_token_count(), 1)
	var zoe_view: MemberView = views[1]
	(zoe_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_eq(team.active_member_count, 1)

	# Activate Ben again, then press Done -> re-sorts active-first (Ben, Zoe, Amy, Cat)
	(ben_view.get_node("%TextureButton") as TextureButton).pressed.emit()
	toggle_btn.pressed.emit()
	assert_eq(team_view.get_state(), TeamView.State.DEFAULT)
	assert_false((team_view.get_node("%SetupIndicator") as Control).visible)
	assert_eq(toggle_btn.text, "TEAM_SETUP_SQUAD")
	assert_eq(toggle_btn.theme_type_variation, &"")

	var reordered_names: Array[String] = []
	for mv: MemberView in team_view.get_member_views():
		reordered_names.append(mv.display_name)
	assert_eq(reordered_names, ["Ben", "Zoe", "Amy", "Cat"])

	# Verify clean signal disconnect on _exit_tree
	var roster_list: CharacterRosterListView = team_view.get_roster_list_view()
	host.remove_child(team_view)
	assert_false(toggle_btn.pressed.is_connected(Callable(team_view, "_on_toggle_state_pressed")))
	assert_false(roster_list.member_clicked.is_connected(Callable(team_view, "_on_member_clicked")))
	assert_false(ben_view.clicked.is_connected(Callable(roster_list, "_on_member_clicked")))
	assert_false(formation.member_formation_moved.is_connected(Callable(team_view, "_on_formation_member_moved")))
	team_view.queue_free()


func test_team_view_class_filter_bar_filtering_empty_state_and_cleanup() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("TEAM_FILTER_ALL"), "All")
	assert_eq(TranslationServer.translate("TEAM_FILTER_EMPTY"), "No heroes in this class.")
	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("TEAM_FILTER_ALL"), "Alle")
	assert_eq(TranslationServer.translate("TEAM_FILTER_EMPTY"), "Keine Helden in dieser Klasse.")
	TranslationServer.set_locale("en")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1720.0)
	host.size = Vector2(1040.0, 1720.0)
	add_child_autofree(host)

	var team: Team = _make_test_team()
	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.set_dialog_service(local_dialogs)
	team_view.init(team)
	host.add_child(team_view)
	await get_tree().process_frame

	var actions: HBoxContainer = team_view.get_node("%Actions") as HBoxContainer
	var filter_bar: ClassFilterBarView = team_view.get_class_filter_bar()
	var toggle_btn: Button = team_view.get_node("%ToggleStateButton") as Button
	assert_not_null(filter_bar)
	assert_eq(filter_bar.get_parent(), actions)
	assert_lt(filter_bar.get_index(), toggle_btn.get_index())

	var expected_order: Array[String] = [JobDefinition.FILTER_ALL, "knight", "mage", "ranger", "cleric"]
	var buttons: Array[Button] = filter_bar.get_filter_buttons()
	assert_eq(buttons.size(), 5)
	for cid: String in expected_order:
		var btn: Button = filter_bar.get_filter_button(cid)
		assert_not_null(btn, "Missing class filter button for '%s'" % cid)
		assert_not_null(btn.icon)
		assert_eq(btn.icon.get_size(), Vector2(24.0, 24.0))
		assert_eq(btn.tooltip_text, JobDefinition.get_filter_label(cid))

	# Live locale change updates tooltips
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(filter_bar.get_filter_button("knight").tooltip_text, "Ritter")
	assert_eq(filter_bar.get_filter_button(JobDefinition.FILTER_ALL).tooltip_text, "Alle")
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	assert_eq(filter_bar.get_filter_button("knight").tooltip_text, "Knight")

	# Filter to 'mage' in DEFAULT mode -> only Amy shown in roster, formation keeps 2 active tokens
	var formation: FormationView = team_view.get_formation_view()
	filter_bar.get_filter_button("mage").pressed.emit()
	assert_eq(team_view.get_selected_class_filter(), "mage")
	var mage_views: Array[MemberView] = team_view.get_member_views()
	assert_eq(mage_views.size(), 1)
	assert_eq(mage_views[0].display_name, "Amy")
	assert_eq(formation.get_member_token_count(), 2)

	# Switch to SETUP mode and filter to 'ranger' -> Ben shown; clicking Ben activates him
	toggle_btn.pressed.emit()
	assert_eq(team_view.get_state(), TeamView.State.SETUP)
	filter_bar.get_filter_button("ranger").pressed.emit()
	var ranger_views: Array[MemberView] = team_view.get_member_views()
	assert_eq(ranger_views.size(), 1)
	assert_eq(ranger_views[0].display_name, "Ben")
	(ranger_views[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_eq(team.active_member_count, 3)
	assert_eq((formation.get_node("%ActiveCountLabel") as Label).text, "3/6")
	assert_eq(formation.get_member_token_count(), 3)

	# Reset filter to All -> all 4 members restored in sorted order (active Amy, Ben, Zoe then inactive Cat)
	filter_bar.get_filter_button(JobDefinition.FILTER_ALL).pressed.emit()
	var restored_names: Array[String] = []
	for mv: MemberView in team_view.get_member_views():
		restored_names.append(mv.display_name)
	assert_eq(restored_names, ["Amy", "Ben", "Zoe", "Cat"])

	# Verify clean signal disconnect on _exit_tree
	host.remove_child(team_view)
	assert_false(filter_bar.class_selected.is_connected(Callable(team_view, "_on_class_filter_selected")))
	team_view.queue_free()

	# Empty class filter state on a 1-knight team
	var solo_team: Team = Team.new([Member.new(Character.new("c_solo", "Solo", 100, "", -1, "knight"), true, 0)], "solo_team")
	var solo_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	solo_view.set_dialog_service(local_dialogs)
	solo_view.init(solo_team)
	host.add_child(solo_view)
	await get_tree().process_frame

	var solo_filter_bar: ClassFilterBarView = solo_view.get_class_filter_bar()
	var solo_roster: CharacterRosterListView = solo_view.get_roster_list_view()
	var empty_lbl: Label = solo_roster.get_empty_label()
	var members_scroll: ScrollContainer = solo_roster.get_scroll_container()
	solo_filter_bar.get_filter_button("cleric").pressed.emit()
	assert_eq(solo_view.get_selected_class_filter(), "cleric")
	assert_true(solo_view.get_member_views().is_empty())
	assert_true(empty_lbl.visible)
	assert_false(members_scroll.visible)
	assert_eq(solo_view.get_formation_view().get_member_token_count(), 1)

	solo_filter_bar.get_filter_button(JobDefinition.FILTER_ALL).pressed.emit()
	assert_eq(solo_view.get_member_views().size(), 1)
	assert_false(empty_lbl.visible)
	assert_true(members_scroll.visible)

	host.remove_child(solo_view)
	solo_view.queue_free()


func test_member_view_displays_opaque_class_crest_behind_character_visuals() -> void:
	assert_eq(MemberView.ACTIVE_CREST_MODULATE.a, 1.0)
	assert_eq(MemberView.INACTIVE_CREST_MODULATE.a, 1.0)

	var raw_mv: MemberView = TeamView.MEMBER_SCENE.instantiate() as MemberView
	var raw_crest: TextureRect = raw_mv.get_node("%ClassCrestIcon") as TextureRect
	assert_eq(raw_crest.modulate, Color.WHITE)
	raw_mv.free()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1720.0)
	host.size = Vector2(1040.0, 1720.0)
	add_child_autofree(host)

	var team: Team = _make_test_team()
	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.init(team)
	host.add_child(team_view)
	await get_tree().process_frame

	var views: Array[MemberView] = team_view.get_member_views()
	assert_eq(views.size(), 4)

	var expected_classes: Array[String] = ["mage", "knight", "ranger", "cleric"]
	for i: int in range(views.size()):
		var mv: MemberView = views[i]
		var member: Member = mv.get_member()
		assert_not_null(member)
		assert_eq(member.character.base_class_id, expected_classes[i])

		var crest: TextureRect = mv.get_class_crest_icon()
		assert_not_null(crest)
		assert_eq(crest, mv.get_node("%ClassCrestIcon") as TextureRect)
		assert_true(crest.visible)
		assert_eq(crest.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(crest.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(crest.custom_minimum_size, Vector2(56.0, 56.0))
		assert_eq(crest.size, Vector2(56.0, 56.0))
		assert_eq(crest.size_flags_horizontal, Control.SIZE_SHRINK_BEGIN)
		assert_eq(crest.size_flags_vertical, Control.SIZE_SHRINK_BEGIN)
		assert_not_null(crest.texture)
		assert_eq(crest.texture.resource_path, JobDefinition.get_crest_icon_path(member.character.base_class_id))

		var char_container: PanelContainer = mv.get_node("%CharacterContainer") as PanelContainer
		assert_lt(crest.global_position.x + crest.size.x, char_container.global_position.x + char_container.size.x * 0.5)
		assert_lt(crest.global_position.y + crest.size.y, char_container.global_position.y + char_container.size.y * 0.5)
		var crest_margin: Node = crest.get_parent()
		var visuals_margin: Node = (mv.get_node("%CharacterVisuals") as CharacterVisuals).get_parent()
		assert_eq(crest_margin.get_parent(), char_container)
		assert_eq(visuals_margin.get_parent(), char_container)
		assert_lt(crest_margin.get_index(), visuals_margin.get_index(), "Class crest must render behind CharacterVisuals.")

		var expected_modulate: Color = MemberView.ACTIVE_CREST_MODULATE if mv.is_active else MemberView.INACTIVE_CREST_MODULATE
		assert_eq(crest.modulate.a, 1.0)
		assert_eq(crest.modulate, expected_modulate)

	# Toggling active state updates crest modulation live
	var ben_view: MemberView = views[2]
	var ben_member: Member = ben_view.get_member()
	assert_false(ben_member.is_active)
	assert_eq(ben_view.get_class_crest_icon().modulate, MemberView.INACTIVE_CREST_MODULATE)
	var toggle_res: MemberToggleResult = team.toggle_member(ben_member)
	assert_true(toggle_res.was_activated)
	assert_eq(ben_view.get_class_crest_icon().modulate, MemberView.ACTIVE_CREST_MODULATE)

	# Initializing with null hides the crest and clears its texture
	ben_view.init(null)
	assert_null(ben_view.get_class_crest_icon().texture)
	assert_false(ben_view.get_class_crest_icon().visible)

	host.remove_child(team_view)
	team_view.queue_free()


func test_team_view_roster_height_shows_two_and_half_rows_in_dialog_viewport() -> void:
	var roster: Array[Member] = []
	for i: int in range(12):
		var is_act: bool = (i < 3)
		var slot: int = i if is_act else -1
		roster.append(Member.new(Character.new("c_row_%d" % i, "Hero%02d" % i, 100), is_act, slot))
	var team: Team = Team.new(roster, "roster_height_team")

	var prev_sim: bool = SafeAreaContainer.is_desktop_simulation_enabled()
	var prev_insets: Vector4i = SafeAreaContainer.get_desktop_simulation_insets()
	SafeAreaContainer.set_desktop_simulation(true, Vector4i(0, 140, 0, 84), get_tree())

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.set_dialog_service(local_dialogs)
	team_view.init(team)
	var dlg: DialogView = local_dialogs.open(team_view, false)
	await get_tree().process_frame
	await get_tree().process_frame

	var roster_list: CharacterRosterListView = team_view.get_roster_list_view()
	var members_scroll: ScrollContainer = roster_list.get_scroll_container()
	var members_grid: GridContainer = roster_list.get_members_container()
	var empty_lbl: Label = roster_list.get_empty_label()
	var views: Array[MemberView] = team_view.get_member_views()
	assert_eq(views.size(), 12)
	assert_eq(members_grid.columns, 4)

	var row_h: float = views[0].size.y
	var v_sep: float = float(members_grid.get_theme_constant(&"v_separation"))
	var expected_visible_h: float = 2.5 * row_h + 2.0 * v_sep
	assert_almost_eq(members_scroll.size.y, expected_visible_h, 4.0)
	assert_eq(empty_lbl.custom_minimum_size.y, members_scroll.custom_minimum_size.y)

	var dlg_safe: SafeAreaContainer = dlg.get_node("SafeArea") as SafeAreaContainer
	var team_rect: Rect2 = team_view.get_global_rect()
	var vp_rect: Rect2 = dlg_safe.get_viewport_rect()
	assert_gte(team_rect.position.y, 0.0)
	assert_lte(team_rect.end.y, vp_rect.end.y)

	local_dialogs.close_all()
	SafeAreaContainer.set_desktop_simulation(prev_sim, prev_insets, get_tree())


func test_member_view_and_team_view_stat_and_empty_equipment_slot_hints() -> void:
	var catalog: ItemCatalog = ItemRegistry.load_default_catalog()
	var registry: ItemRegistry = ItemRegistry.from_catalog(catalog)
	var rarity_profile: RarityProfile = registry.get_all_rarities_profile()
	var common: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var rare: Rarity = registry.get_rarity(ItemEnums.RarityType.RARE)

	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"hint_helm",
		"Hint Helm",
		"",
		1,
		10,
		20,
		null,
		{StatEnums.Type.P_DEFENSE: 5},
		ItemEnums.EquipmentSlot.HEAD,
		"",
		rarity_profile
	)
	var chest_def: ArmorDefinition = ArmorDefinition.new(
		"hint_chest",
		"Hint Chest",
		"",
		1,
		10,
		20,
		null,
		{StatEnums.Type.P_DEFENSE: 8},
		ItemEnums.EquipmentSlot.CHEST,
		"",
		rarity_profile
	)
	var helm_a: Armor = Armor.new(helm_def, common, null, "h_helm_a")
	var helm_b: Armor = Armor.new(helm_def, rare, null, "h_helm_b")
	var chest_a: Armor = Armor.new(chest_def, common, null, "h_chest_a")
	var chest_equipped: Armor = Armor.new(chest_def, common, null, "h_chest_eq")
	var helm_equipped: Armor = Armor.new(helm_def, common, null, "h_helm_eq")

	var inv: Inventory = Inventory.new(12, Wallet.new(0), [
		EquipmentStack.new(helm_a),
		EquipmentStack.new(helm_b),
		EquipmentStack.new(chest_a),
	])

	# c_both: active, 3 stat points, all slots empty -> stat "+3", equip "2" (HEAD + CHEST, not 3 items)
	var c_both: Character = Character.new("h_both", "Aria", 0, "", 3, "mage")
	# c_none: active, 0 stat points, HEAD + CHEST occupied -> neither hint
	var c_none: Character = Character.new("h_none", "Bram", 0, "", 0, "knight")
	c_none.equipment_group.swap_or_add_equipment(helm_equipped)
	c_none.equipment_group.swap_or_add_equipment(chest_equipped)
	# c_stat: active, 2 stat points, HEAD + CHEST occupied -> stat "+2" only
	var c_stat: Character = Character.new("h_stat", "Cora", 0, "", 2, "ranger")
	c_stat.equipment_group.swap_or_add_equipment(Armor.new(helm_def, common, null, "h_helm_eq2"))
	c_stat.equipment_group.swap_or_add_equipment(Armor.new(chest_def, common, null, "h_chest_eq2"))
	# c_equip: active, 0 stat points, all slots empty -> equip "2" only
	var c_equip: Character = Character.new("h_equip", "Dusk", 0, "", 0, "cleric")
	# c_skill: active, Lv. 3 (1 unspent skill point), 0 stat points, HEAD + CHEST occupied -> skill point hint only
	var c_skill: Character = Character.new("h_skill", "Eira", ExpTable.get_xp_for_level(3), "", 0, "mage")
	c_skill.equipment_group.swap_or_add_equipment(Armor.new(helm_def, common, null, "h_helm_eq3"))
	c_skill.equipment_group.swap_or_add_equipment(Armor.new(chest_def, common, null, "h_chest_eq3"))
	# c_inactive: inactive, unspent stat & skill points, all slots empty -> hints hidden while benched
	var c_inactive: Character = Character.new("h_inactive", "Faye", ExpTable.get_xp_for_level(3), "", 2, "knight")
	var inactive_member: Member = Member.new(c_inactive, false, -1)

	var team: Team = Team.new([
		Member.new(c_both, true, 0),
		Member.new(c_none, true, 1),
		Member.new(c_stat, true, 2),
		Member.new(c_equip, true, 3),
		Member.new(c_skill, true, 4),
		inactive_member,
	], "hint_team")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1720.0)
	host.size = Vector2(1040.0, 1720.0)
	add_child_autofree(host)

	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.set_dialog_service(local_dialogs)
	team_view.set_inventory(inv)
	team_view.init(team)
	host.add_child(team_view)
	await get_tree().process_frame

	var by_id: Dictionary = {}
	for mv: MemberView in team_view.get_member_views():
		by_id[mv.get_member().character.id] = mv
		assert_almost_eq(mv.size.y, 276.0, 0.5)

	var mv_both: MemberView = by_id["h_both"] as MemberView
	var mv_none: MemberView = by_id["h_none"] as MemberView
	var mv_stat: MemberView = by_id["h_stat"] as MemberView
	var mv_equip: MemberView = by_id["h_equip"] as MemberView
	var mv_skill: MemberView = by_id["h_skill"] as MemberView
	var mv_inactive: MemberView = by_id["h_inactive"] as MemberView

	assert_false(mv_inactive.is_active)
	assert_false(mv_inactive.has_stat_points_hint())
	assert_false(mv_inactive.has_skill_points_hint())
	assert_false(mv_inactive.has_equipment_hint())
	assert_false(mv_inactive.has_any_hint())
	assert_false(mv_inactive.get_hint_icon().visible)
	assert_eq(mv_inactive.get_equippable_empty_slot_count(), 0)

	assert_true(mv_both.has_stat_points_hint())
	assert_true(mv_both.has_equipment_hint())
	assert_true(mv_both.has_any_hint())
	assert_eq(mv_both.get_equippable_empty_slot_count(), 2)
	assert_null(mv_both.get_node_or_null("%StatPointsHintBadge"))
	assert_null(mv_both.get_node_or_null("%EquipmentHintBadge"))

	var hint_icon_both: TextureRect = mv_both.get_hint_icon()
	assert_not_null(hint_icon_both)
	assert_true(hint_icon_both.visible)
	assert_not_null(hint_icon_both.texture)
	assert_eq(hint_icon_both.texture.resource_path, "res://assets/icons/icon_hint_exclamation.png")
	assert_eq(hint_icon_both.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(hint_icon_both.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(hint_icon_both.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	assert_false(mv_none.has_stat_points_hint())
	assert_false(mv_none.has_skill_points_hint())
	assert_false(mv_none.has_equipment_hint())
	assert_false(mv_none.has_any_hint())
	assert_false(mv_none.get_hint_icon().visible)

	assert_false(mv_skill.has_stat_points_hint())
	assert_false(mv_skill.has_equipment_hint())
	assert_true(mv_skill.has_skill_points_hint())
	assert_true(mv_skill.has_any_hint())
	assert_true(mv_skill.get_hint_icon().visible)

	assert_true(mv_stat.has_stat_points_hint())
	assert_false(mv_stat.has_equipment_hint())
	assert_true(mv_stat.has_any_hint())
	assert_true(mv_stat.get_hint_icon().visible)

	assert_false(mv_equip.has_stat_points_hint())
	assert_true(mv_equip.has_equipment_hint())
	assert_true(mv_equip.has_any_hint())
	assert_true(mv_equip.get_hint_icon().visible)
	assert_eq(mv_equip.get_equippable_empty_slot_count(), 2)

	# Hint icon stays in top-right quadrant without overlapping ClassCrestIcon
	var char_container: PanelContainer = mv_both.get_node("%CharacterContainer") as PanelContainer
	var crest: TextureRect = mv_both.get_class_crest_icon()
	var mid_x: float = char_container.global_position.x + char_container.size.x * 0.5
	var mid_y: float = char_container.global_position.y + char_container.size.y * 0.5
	assert_gte(hint_icon_both.global_position.x, mid_x)
	assert_lt(hint_icon_both.global_position.y, mid_y)
	assert_false(crest.get_global_rect().intersects(hint_icon_both.get_global_rect()))

	# Live reactivity: spending all stat points keeps icon visible because empty slots still have gear
	assert_true(c_both.spend_stat_point(StatEnums.Type.STRENGTH, 3))
	await get_tree().process_frame
	assert_false(mv_both.has_stat_points_hint())
	assert_true(mv_both.has_equipment_hint())
	assert_true(mv_both.get_hint_icon().visible)

	# Live reactivity: unlocking the available skill node clears skill point hint and hides icon
	assert_true(SkillTreeService.try_unlock_node(c_skill, "mage_base_active_1").is_success)
	await get_tree().process_frame
	assert_false(mv_skill.has_skill_points_hint())
	assert_false(mv_skill.has_any_hint())
	assert_false(mv_skill.get_hint_icon().visible)

	# Live reactivity: equipping chest updates both c_both and c_equip (inventory now has only helms)
	var eq_ctrl: CharacterEquipmentController = CharacterEquipmentController.new(inv)
	assert_true(eq_ctrl.equip(c_both, chest_a))
	await get_tree().process_frame
	assert_eq(mv_both.get_equippable_empty_slot_count(), 1)
	assert_true(mv_both.get_hint_icon().visible)
	assert_eq(mv_equip.get_equippable_empty_slot_count(), 1)
	assert_true(mv_equip.get_hint_icon().visible)

	# Equipping helm on c_both leaves 1 helm in inventory, so c_both hides icon while c_equip keeps it visible
	assert_true(eq_ctrl.equip(c_both, helm_a))
	await get_tree().process_frame
	assert_false(mv_both.has_equipment_hint())
	assert_false(mv_both.get_hint_icon().visible)
	assert_eq(mv_both.get_equippable_empty_slot_count(), 0)
	assert_true(mv_equip.has_equipment_hint())
	assert_true(mv_equip.get_hint_icon().visible)
	assert_eq(mv_equip.get_equippable_empty_slot_count(), 1)

	# Dequipping chest restores chest hint and icon for both c_both and c_equip
	assert_true(eq_ctrl.dequip(c_both, EquipmentStack.new(chest_a)))
	await get_tree().process_frame
	assert_true(mv_both.has_equipment_hint())
	assert_true(mv_both.get_hint_icon().visible)
	assert_eq(mv_both.get_equippable_empty_slot_count(), 1)
	assert_eq(mv_equip.get_equippable_empty_slot_count(), 2)

	# Live reactivity: activating benched hero reveals hints, deactivating hides them again
	assert_gte(team.try_activate_member(inactive_member), 0)
	await get_tree().process_frame
	assert_true(mv_inactive.is_active)
	assert_true(mv_inactive.has_stat_points_hint())
	assert_true(mv_inactive.has_skill_points_hint())
	assert_true(mv_inactive.has_equipment_hint())
	assert_true(mv_inactive.has_any_hint())
	assert_true(mv_inactive.get_hint_icon().visible)
	assert_true(team.deactivate_member(inactive_member))
	await get_tree().process_frame
	assert_false(mv_inactive.is_active)
	assert_false(mv_inactive.has_any_hint())
	assert_false(mv_inactive.get_hint_icon().visible)

	# Clicking hero in TeamView passes TeamView's inventory into CharacterDetailView
	(mv_equip.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var opened_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(opened_detail)
	assert_eq(opened_detail.get_equipment_controller().get_inventory(), inv)
	assert_eq(
		opened_detail.get_equipment_container().get_hinted_empty_slots(),
		[ItemEnums.EquipmentSlot.HEAD, ItemEnums.EquipmentSlot.CHEST]
	)
	local_dialogs.close_all()
	await get_tree().process_frame

	# BottomNavigationView.open_team() injects Inventory into TeamView
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	nav.set_team(team)
	nav.set_inventory(inv)
	add_child_autofree(nav)
	nav.open_team()
	await get_tree().process_frame
	var nav_team_view: TeamView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as TeamView
	assert_not_null(nav_team_view)
	assert_eq(nav_team_view.get_inventory(), inv)
	local_dialogs.close_all()

	# init(null) hides both badges
	mv_equip.init(null)
	assert_false(mv_equip.has_skill_points_hint())
	assert_false(mv_equip.has_any_hint())
	assert_eq(mv_equip.get_equippable_empty_slot_count(), 0)

	# Clean signal disconnect on _exit_tree
	host.remove_child(team_view)
	assert_false(inv.changed.is_connected(Callable(mv_both, "_on_inventory_changed")))
	assert_false(c_both.changed.is_connected(Callable(mv_both, "_on_character_changed")))
	team_view.queue_free()


func test_member_view_reference_card_frame_plaques_magic_circle_and_no_stars() -> void:
	# All 6 rarities produce distinct frame, plaque, and sigil colors.
	var rarity_types: Array[ItemEnums.RarityType] = ItemEnums.all_rarity_types()
	assert_eq(rarity_types.size(), 6)
	var expected_sigil_points: Dictionary = {
		ItemEnums.RarityType.COMMON: 0,
		ItemEnums.RarityType.UNCOMMON: 2,
		ItemEnums.RarityType.RARE: 3,
		ItemEnums.RarityType.EPIC: 4,
		ItemEnums.RarityType.LEGENDARY: 5,
		ItemEnums.RarityType.MYTHIC: 8,
	}
	var seen_frames: Dictionary = {}
	var seen_plaques: Dictionary = {}
	var seen_sigils: Dictionary = {}
	for r_type: ItemEnums.RarityType in rarity_types:
		var pal_active: MemberCardPalette = MemberCardPalette.for_rarity_type(r_type, true)
		var pal_inactive: MemberCardPalette = MemberCardPalette.for_rarity_type(r_type, false)
		assert_false(seen_frames.has(pal_active.frame_mid), "Duplicate frame_mid for rarity %d" % int(r_type))
		assert_false(seen_plaques.has(pal_active.plaque_bg), "Duplicate plaque_bg for rarity %d" % int(r_type))
		assert_false(seen_sigils.has(pal_active.sigil_color), "Duplicate sigil_color for rarity %d" % int(r_type))
		seen_frames[pal_active.frame_mid] = true
		seen_plaques[pal_active.plaque_bg] = true
		seen_sigils[pal_active.sigil_color] = true
		assert_eq(pal_active.sigil_intensity, 1.0)
		assert_eq(pal_inactive.sigil_intensity, 0.0)
		assert_eq(pal_active.sigil_points, int(expected_sigil_points[r_type]))
		assert_eq(pal_inactive.sigil_points, int(expected_sigil_points[r_type]))
		assert_ne(pal_active.frame_mid, pal_inactive.frame_mid)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1720.0)
	host.size = Vector2(1040.0, 1720.0)
	add_child_autofree(host)

	var c_myth: Character = Character.new("ref_kristina", "Kristina", ExpTable.get_xp_for_level(15), "", 0, "cleric", null, null, {}, [], {}, Rarity.get_default(ItemEnums.RarityType.MYTHIC))
	var c_leg: Character = Character.new("ref_mona", "Mona", ExpTable.get_xp_for_level(16), "", 0, "knight", null, null, {}, [], {}, Rarity.get_default(ItemEnums.RarityType.LEGENDARY))
	var c_unc: Character = Character.new("ref_bram", "Bram", ExpTable.get_xp_for_level(8), "", 0, "ranger", null, null, {}, [], {}, Rarity.get_default(ItemEnums.RarityType.UNCOMMON))
	var c_com: Character = Character.new("ref_anna", "Anna", ExpTable.get_xp_for_level(9), "", 0, "mage", null, null, {}, [], {}, Rarity.get_default(ItemEnums.RarityType.COMMON))

	var team: Team = Team.new([
		Member.new(c_myth, true, 0),
		Member.new(c_leg, true, 1),
		Member.new(c_unc, false, -1),
		Member.new(c_com, false, -1),
	], "ref_card_team")

	var team_view: TeamView = TEAM_VIEW_SCENE.instantiate() as TeamView
	team_view.init(team)
	host.add_child(team_view)
	await get_tree().process_frame
	await get_tree().process_frame

	var views: Array[MemberView] = team_view.get_member_views()
	assert_eq(views.size(), 4)
	var seen_materials: Array[Material] = []
	for mv: MemberView in views:
		assert_almost_eq(mv.size.y, 276.0, 0.5)
		var card_frame: MemberCardFrame = mv.get_card_frame()
		var inner_trim: MemberCardFrame = mv.get_inner_trim()
		var backdrop: ColorRect = mv.get_magic_circle_backdrop()
		var level_plaque: MemberCardPlaque = mv.get_level_plaque()
		var name_plaque: MemberCardPlaque = mv.get_name_plaque()
		var char_visuals: CharacterVisuals = mv.get_node("%CharacterVisuals") as CharacterVisuals
		assert_not_null(card_frame)
		assert_not_null(inner_trim)
		assert_not_null(backdrop)
		assert_not_null(level_plaque)
		assert_not_null(name_plaque)
		assert_eq(card_frame.draw_layer, MemberCardFrame.DrawLayer.OUTER_FRAME)
		assert_eq(inner_trim.draw_layer, MemberCardFrame.DrawLayer.INNER_TRIM)
		assert_eq(level_plaque.plaque_style, MemberCardPlaque.PlaqueStyle.LEVEL_BADGE)
		assert_eq(name_plaque.plaque_style, MemberCardPlaque.PlaqueStyle.NAME_BANNER)
		assert_eq(card_frame.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(inner_trim.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(level_plaque.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(name_plaque.mouse_filter, Control.MOUSE_FILTER_IGNORE)

		var mat: ShaderMaterial = backdrop.material as ShaderMaterial
		assert_not_null(mat)
		assert_not_null(mat.shader)
		assert_eq(mat.shader.resource_path, "res://assets/shaders/member_card_backdrop.gdshader")
		assert_false(seen_materials.has(mat), "Each MemberView must own a unique ShaderMaterial instance.")
		seen_materials.append(mat)
		var card_sz_param: Vector2 = mat.get_shader_parameter(&"card_size") as Vector2
		assert_almost_eq(card_sz_param.x, backdrop.size.x, 1.0)
		assert_almost_eq(card_sz_param.y, backdrop.size.y, 1.0)

		var pal: MemberCardPalette = mv.get_card_palette()
		var expected_intensity: float = 1.0 if mv.is_active else 0.0
		assert_almost_eq(float(mat.get_shader_parameter(&"sigil_intensity")), expected_intensity, 0.001)
		assert_eq(int(mat.get_shader_parameter(&"sigil_points")), pal.sigil_points)
		assert_eq((mv.get_node("%LevelPrefix") as Label).text, "TEAM_LEVEL_PREFIX")
		assert_eq((mv.get_node("%Level") as Label).text, str(mv.get_member().character.progression.level))
		assert_eq((mv.get_node("%Name") as Label).text, mv.display_name.to_upper())
		assert_eq((mv.get_node("%Name") as Label).get_theme_color(&"font_color"), pal.plaque_text)
		assert_lt(level_plaque.global_position.y, char_visuals.global_position.y + char_visuals.size.y * 0.25)
		assert_gt(name_plaque.global_position.y, char_visuals.global_position.y + char_visuals.size.y * 0.7)

		# Verify no star nodes exist anywhere in the MemberView subtree.
		var stack: Array[Node] = [mv]
		while not stack.is_empty():
			var node: Node = stack.pop_back() as Node
			assert_false(node.name.to_lower().contains("star"), "MemberView must not contain star node: %s" % node.name)
			for child: Node in node.get_children():
				stack.append(child)

	# Toggling active state live-updates sigil intensity and frame palette.
	var bram_mv: MemberView = views[2]
	assert_eq(bram_mv.display_name, "Bram")
	assert_false(bram_mv.is_active)
	var bram_mat: ShaderMaterial = bram_mv.get_magic_circle_backdrop().material as ShaderMaterial
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	var old_frame: Color = bram_mv.get_card_palette().frame_mid
	assert_true(team.toggle_member(bram_mv.get_member()).was_activated)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	assert_ne(bram_mv.get_card_palette().frame_mid, old_frame)

	# play_wobble fades and scales in the background sigil from SIGIL_WOBBLE_START_SCALE to 1.0.
	bram_mv.play_wobble()
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), MemberView.SIGIL_WOBBLE_START_SCALE, 0.001)
	await get_tree().create_timer(MemberView.SIGIL_WOBBLE_FADE_DURATION + 0.08).timeout
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)

	# Deactivating mid-wobble cancels the sigil tween and keeps intensity at 0.0.
	bram_mv.play_wobble()
	assert_true(team.toggle_member(bram_mv.get_member()).was_deactivated)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	await get_tree().create_timer(0.06).timeout
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)

	# Deactivating via TeamView Setup click triggers play_sigil_fade_out() (1.0 -> 0.0, scale 1.0 -> 0.85 -> snap 1.0).
	var toggle_btn: Button = team_view.get_node("%ToggleStateButton") as Button
	toggle_btn.pressed.emit()
	assert_eq(team_view.get_state(), TeamView.State.SETUP)
	(bram_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_true(bram_mv.is_active)
	await get_tree().create_timer(MemberView.SIGIL_WOBBLE_FADE_DURATION + 0.08).timeout
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)

	(bram_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_false(bram_mv.is_active)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	await get_tree().create_timer(MemberView.SIGIL_FADEOUT_DURATION * 0.45).timeout
	var mid_intensity: float = float(bram_mat.get_shader_parameter(&"sigil_intensity"))
	var mid_scale: float = float(bram_mat.get_shader_parameter(&"sigil_scale"))
	assert_lt(mid_intensity, 1.0)
	assert_gt(mid_intensity, 0.0)
	assert_lt(mid_scale, 1.0)
	assert_gt(mid_scale, MemberView.SIGIL_FADEOUT_END_SCALE)
	await get_tree().create_timer(MemberView.SIGIL_FADEOUT_DURATION + 0.08).timeout
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)

	# Re-activating mid-fadeout cancels fade-out cleanly and plays fade-in to 1.0.
	(bram_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().create_timer(MemberView.SIGIL_WOBBLE_FADE_DURATION + 0.08).timeout
	(bram_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_false(bram_mv.is_active)
	await get_tree().create_timer(0.04).timeout
	(bram_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	assert_true(bram_mv.is_active)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 0.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), MemberView.SIGIL_WOBBLE_START_SCALE, 0.001)
	await get_tree().create_timer(MemberView.SIGIL_WOBBLE_FADE_DURATION + 0.08).timeout
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(float(bram_mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)

	# CharacterPickerDialogView & LibraryView reuse the upgraded MemberView cleanly.
	var picker_scene: PackedScene = preload("res://scenes/ui/dialogs/character_picker_dialog_view.tscn")
	var picker: CharacterPickerDialogView = picker_scene.instantiate() as CharacterPickerDialogView
	picker.init(c_myth, team)
	host.add_child(picker)
	await get_tree().process_frame
	var picker_mvs: Array[MemberView] = picker.get_roster_list_view().get_member_views()
	assert_eq(picker_mvs.size(), 3)
	assert_not_null(picker_mvs[0].get_card_frame())
	assert_not_null(picker_mvs[0].get_name_plaque())
	host.remove_child(picker)
	picker.queue_free()

	var lib_scene: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")
	var lib_view: LibraryView = lib_scene.instantiate() as LibraryView
	c_myth.add_skill_experience("cleric_holy_mend", 100)
	var acct: AccountState = AccountState.new(0, "ref_card_acct")
	acct.unlock_library_node("lib_skill_reset")
	acct.unlock_library_node("lib_tree_reset")
	lib_view.set_services(null, team, null, acct)
	host.add_child(lib_view)
	await get_tree().process_frame
	lib_view.get_skill_reset_tab_button().pressed.emit()
	await get_tree().process_frame
	var lib_skill_mvs: Array[MemberView] = lib_view.get_skill_reset_member_views()
	assert_eq(lib_skill_mvs.size(), 1)
	assert_not_null(lib_skill_mvs[0].get_card_frame())
	assert_not_null(lib_skill_mvs[0].get_magic_circle_backdrop().material as ShaderMaterial)
	host.remove_child(lib_view)
	lib_view.queue_free()

	host.remove_child(team_view)
	team_view.queue_free()
