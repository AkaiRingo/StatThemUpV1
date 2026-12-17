extends GutTest

## Unit & integration tests for PartyUnitCard, PartyBarView, 3x2 slot expansion,
## GameStateService live team sync, CharacterDetailView opening, and main.tscn placement.

const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const TEST_DB: String = "user://test_party_bar_unit.db"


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


func test_party_unit_card_renders_character_stats_crest_and_live_updates() -> void:
	var knight: Character = Character.new("c_k", "Mona", 100, "", 2, "knight")
	var total_stats: StatGroup = knight.get_total_stats()
	var max_hp: int = total_stats.get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var max_mp: int = total_stats.get_by_type(StatEnums.Type.MAX_MANA).get_value()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(360.0, 320.0)
	host.size = Vector2(360.0, 320.0)
	add_child_autofree(host)

	var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	host.add_child(card)
	card.bind_character(knight)
	await get_tree().process_frame

	assert_true(card.visible)
	assert_eq(card.get_character(), knight)
	assert_eq((card.get_node("%NameLabel") as Label).text, "Mona")
	assert_eq((card.get_node("%LevelLabel") as Label).text, "Lv.2")

	var crest: TextureRect = card.get_class_crest_icon()
	assert_not_null(crest)
	assert_true(crest.visible)
	assert_not_null(crest.texture)
	assert_eq(crest.texture.get_size(), Vector2(24.0, 24.0))
	assert_eq(crest.texture.resource_path, JobDefinition.get_crest_icon_path("knight"))

	var visuals: CharacterVisuals = card.get_node("%CharacterVisuals") as CharacterVisuals
	assert_not_null(visuals)
	assert_not_null(visuals.get_layer_texture("body"))

	assert_eq(card.get_hp_text(), "%d/%d" % [max_hp, max_hp])
	assert_eq(card.get_mp_text(), "%d/%d" % [max_mp, max_mp])
	assert_eq(card.get_skill_slot_count(), 3)
	var skills_col: VBoxContainer = card.get_node("%SkillsCol") as VBoxContainer
	for i: int in range(3):
		var click_btn: Button = skills_col.get_child(i).get_node("ClickButton") as Button
		assert_true(click_btn.disabled)

	# Locale change keeps LevelLabel formatted cleanly
	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((card.get_node("%LevelLabel") as Label).text, "Lv.2")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Spending a stat point updates HP bar text live via Character.changed
	assert_true(knight.spend_stat_point(StatEnums.Type.ENDURANCE, 1))
	var updated_hp: int = knight.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	assert_gt(updated_hp, max_hp)
	assert_eq(card.get_hp_text(), "%d/%d" % [updated_hp, updated_hp])

	# Binding null hides card and disables portrait button
	card.bind_character(null)
	assert_false(card.visible)
	assert_true(card.get_portrait_button().disabled)
	assert_false(knight.changed.is_connected(Callable(card, "_on_character_changed")))

	host.remove_child(card)
	card.queue_free()


func test_party_bar_3x2_slots_row_expansion_live_team_sync_detail_dialog_and_cleanup() -> void:
	var roster: Array[Member] = [
		Member.new(Character.new("h0", "Mona", 250, "", -1, "knight"), true, 0),
		Member.new(Character.new("h1", "John", 250, "", -1, "mage"), true, 1),
		Member.new(Character.new("h2", "Simon", 250, "", -1, "ranger"), true, 2),
		Member.new(Character.new("h3", "Anna", 100, "", -1, "cleric"), false, -1),
		Member.new(Character.new("h4", "Aria", 100, "", -1, "mage"), false, -1),
		Member.new(Character.new("h5", "Felix", 100, "", -1, "ranger"), false, -1),
	]
	var team: Team = Team.new(roster, "party_bar_team")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 680.0)
	host.size = Vector2(1040.0, 680.0)
	add_child_autofree(host)

	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(party_bar)
	await get_tree().process_frame

	assert_eq(party_bar.get_cards().size(), Team.MAX_ACTIVE_CHARACTERS)
	assert_eq(party_bar.get_visible_card_count(), 3)
	assert_eq(party_bar.get_visible_slot_holder_count(), 3)

	var cards: Array[PartyUnitCard] = party_bar.get_cards()
	assert_eq(cards[0].get_character().id, "h0")
	assert_eq(cards[1].get_character().id, "h1")
	assert_eq(cards[2].get_character().id, "h2")

	# Activate 4th, 5th, 6th heroes -> second row expands cleanly and cards update live
	assert_true(team.toggle_member(team.members[3]).was_activated)
	assert_eq(party_bar.get_visible_slot_holder_count(), 6)
	assert_eq(party_bar.get_visible_card_count(), 4)
	assert_eq(cards[3].get_character().id, "h3")

	assert_true(team.toggle_member(team.members[4]).was_activated)
	assert_eq(party_bar.get_visible_card_count(), 5)
	assert_eq(cards[4].get_character().id, "h4")

	assert_true(team.toggle_member(team.members[5]).was_activated)
	assert_eq(party_bar.get_visible_card_count(), 6)
	assert_eq(cards[5].get_character().id, "h5")

	# Deactivate back down to 3 -> second row collapses
	assert_true(team.toggle_member(team.members[3]).was_deactivated)
	assert_true(team.toggle_member(team.members[4]).was_deactivated)
	assert_true(team.toggle_member(team.members[5]).was_deactivated)
	assert_eq(party_bar.get_visible_slot_holder_count(), 3)
	assert_eq(party_bar.get_visible_card_count(), 3)

	# Clicking a card portrait emits character_inspected and opens CharacterDetailView
	watch_signals(party_bar)
	cards[0].get_portrait_button().pressed.emit()
	assert_signal_emitted(party_bar, "character_inspected")
	assert_eq(local_dialogs.get_stack_count(), 1)
	var detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(detail)
	assert_eq(detail.get_character(), team.members[0].character)
	local_dialogs.close_all()

	# Removing from tree disconnects Team and card signals cleanly
	host.remove_child(party_bar)
	assert_false(team.changed.is_connected(Callable(party_bar, "_on_team_changed")))
	assert_false(cards[0].character_pressed.is_connected(Callable(party_bar, "_on_card_character_pressed")))
	party_bar.queue_free()


func test_party_bar_game_state_rebind_and_main_scene_placement() -> void:
	var main_inst: Control = MAIN_SCENE.instantiate() as Control
	add_child_autofree(main_inst)
	await get_tree().process_frame

	var layout_vbox: VBoxContainer = main_inst.get_node("SafeArea/LayoutVBox") as VBoxContainer
	var party_bar: PartyBarView = main_inst.get_node_or_null("%PartyBar") as PartyBarView
	var bottom_nav: BottomNavigationView = layout_vbox.get_node_or_null("BottomNavigation") as BottomNavigationView
	assert_not_null(party_bar, "main.tscn should contain %PartyBar.")
	assert_not_null(bottom_nav)
	assert_eq(party_bar.get_parent(), layout_vbox)
	assert_eq(party_bar.get_index(), bottom_nav.get_index() - 1, "PartyBar must sit directly above BottomNavigation.")
	assert_eq(party_bar.get_visible_card_count(), GameState.get_team().active_member_count)

	# Standalone PartyBarView bound to isolated GameStateService rebinds across reset_game_state()
	var settings: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings)
	var starter: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	var gs: GameStateService = GameStateService.new(
		settings,
		null,
		"gs_party_inv",
		null,
		"gs_party_team",
		starter
	)
	add_child_autofree(gs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 680.0)
	host.size = Vector2(1040.0, 680.0)
	add_child_autofree(host)

	var bound_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	bound_bar.set_game_state(gs)
	host.add_child(bound_bar)
	await get_tree().process_frame

	var team: Team = gs.get_team()
	assert_not_null(team)
	assert_eq(bound_bar.get_team(), team)
	assert_eq(bound_bar.get_visible_card_count(), 3)

	var inactive_member: Member = null
	for m: Member in team.members:
		if not m.is_active:
			inactive_member = m
			break
	assert_not_null(inactive_member)
	assert_true(team.toggle_member(inactive_member).was_activated)
	assert_eq(bound_bar.get_visible_card_count(), 4)

	assert_true(gs.reset_game_state())
	assert_ne(bound_bar.get_team(), team)
	assert_eq(bound_bar.get_visible_card_count(), 3)
	assert_eq(bound_bar.get_visible_slot_holder_count(), 3)

	host.remove_child(bound_bar)
	assert_false(gs.team_loaded.is_connected(Callable(bound_bar, "_on_game_state_team_loaded")))
	bound_bar.queue_free()
