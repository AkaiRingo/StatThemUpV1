extends GutTest

## Unit & integration tests for redesigned PartyUnitCard, 4-slot horizontal PartyBarView,
## StatusEffectsDetailView, skill cooldown/Reserved visuals, EN/DE localization, and main.tscn.

const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const STATUS_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/status_effects_detail_view.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const TEST_DB: String = "user://test_party_bar.db"


func before_each() -> void:
	_remove_test_db()


func after_each() -> void:
	_remove_test_db()


func _remove_test_db() -> void:
	for suffix: String in ["", "-wal", "-shm"]:
		var path: String = "%s%s" % [TEST_DB, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_party_unit_card_layout_vitals_skills_and_reserved_localization() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(252.0, 260.0)
	host.size = Vector2(252.0, 260.0)
	add_child_autofree(host)

	var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(card)
	await get_tree().process_frame

	var mona: Character = Character.new("c_mona", "Mona", 100, "", 2, "knight")
	card.init(mona)
	await get_tree().process_frame

	# Overhanging portrait protrudes above CardFrame top edge
	assert_false(card.clip_contents)
	assert_lt(card.get_character_visuals().global_position.y, card.get_card_frame().global_position.y)
	assert_lt(card.get_character_visuals().position.y, card.get_card_frame().position.y)

	# Crest, Name, and Level + auto-populated 3 Knight skills
	assert_not_null((card.get_node("%ClassCrestIcon") as TextureRect).texture)
	assert_eq((card.get_node("%NameLabel") as Label).text, "Mona")
	assert_eq((card.get_node("%LevelLabel") as Label).text, "Lv.%d" % mona.progression.level)
	for slot_idx: int in range(PartyUnitCard.SKILL_SLOT_COUNT):
		var auto_slot: PanelContainer = card.get_skill_slot_node(slot_idx)
		assert_true((auto_slot.get_node("SlotContent/SkillIcon") as TextureRect).visible)
		assert_not_null((auto_slot.get_node("SlotContent/SkillIcon") as TextureRect).texture)

	# Continuous blue ManaBar sits directly above continuous green HpBar
	var mana_bar: ProgressBar = card.get_mana_bar()
	var hp_bar: ProgressBar = card.get_hp_bar()
	assert_lt(mana_bar.global_position.y, hp_bar.global_position.y)

	var mana_fill: StyleBoxFlat = mana_bar.get_theme_stylebox("fill") as StyleBoxFlat
	var hp_fill: StyleBoxFlat = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_not_null(mana_fill)
	assert_not_null(hp_fill)
	assert_gt(mana_fill.bg_color.b, mana_fill.bg_color.r)
	assert_gt(mana_fill.bg_color.b, mana_fill.bg_color.g)
	assert_gt(hp_fill.bg_color.g, hp_fill.bg_color.r)
	assert_gt(hp_fill.bg_color.g, hp_fill.bg_color.b)

	card.set_combat_vitals(72, 120, 35, 80)
	assert_eq(hp_bar.value, 72.0)
	assert_eq(hp_bar.max_value, 120.0)
	assert_eq((card.get_node("%HpLabel") as Label).text, "72/120")
	assert_eq(mana_bar.value, 35.0)
	assert_eq(mana_bar.max_value, 80.0)
	assert_eq((card.get_node("%ManaLabel") as Label).text, "35/80")

	# Skill slots: cooldown overlay, Reserved banner (EN/DE), and zero cost badges
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var knight_icon: Texture2D = ResourceLoader.load(JobDefinition.get_crest_icon_path("knight")) as Texture2D
	card.set_skill_slots([
		{"name": "Shield Bash", "icon": knight_icon, "cooldown": 4, "reserved": true},
		{"name": "Taunt", "icon": knight_icon, "cooldown": 0, "reserved": false},
		{},
	])
	await get_tree().process_frame

	var s0: PanelContainer = card.get_skill_slot_node(0)
	assert_true((s0.get_node("SlotContent/CooldownOverlay") as ColorRect).visible)
	assert_true((s0.get_node("SlotContent/CooldownLabel") as Label).visible)
	assert_eq((s0.get_node("SlotContent/CooldownLabel") as Label).text, "4")
	assert_true((s0.get_node("SlotContent/ReservedHighlight") as Panel).visible)
	assert_true((s0.get_node("SlotContent/ReservedBanner") as PanelContainer).visible)
	assert_eq((s0.get_node("SlotContent/ReservedBanner/ReservedLabel") as Label).text, "Reserved")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((s0.get_node("SlotContent/ReservedBanner/ReservedLabel") as Label).text, "Vorgemerkt")
	TranslationServer.set_locale(prev_locale)

	var s1: PanelContainer = card.get_skill_slot_node(1)
	assert_false((s1.get_node("SlotContent/CooldownOverlay") as ColorRect).visible)
	assert_false((s1.get_node("SlotContent/ReservedHighlight") as Panel).visible)
	assert_false((s1.get_node("SlotContent/ReservedBanner") as PanelContainer).visible)

	# Assert no cost badge/label exists inside any skill slot
	for idx: int in range(PartyUnitCard.SKILL_SLOT_COUNT):
		var slot_node: PanelContainer = card.get_skill_slot_node(idx)
		assert_eq(slot_node.find_children("*Cost*", "", true, false).size(), 0)


func test_party_unit_card_status_icons_overflow_and_detail_dialog() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1032.0, 300.0)
	host.size = Vector2(1032.0, 300.0)
	add_child_autofree(host)

	var mona: Character = Character.new("c_mona", "Mona", 100, "", 1, "knight")
	var team: Team = Team.new([Member.new(mona, true, 0)])

	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(party_bar)
	await get_tree().process_frame

	var card: PartyUnitCard = party_bar.get_card_at(0)
	assert_eq(card.get_visible_status_slot_count(), 0)
	assert_eq(card.get_status_overflow_text(), "")
	assert_false(card.get_status_button().disabled)

	# Tap status area with 0 effects -> opens StatusEffectsDetailView showing empty text
	card.get_status_button().pressed.emit()
	await get_tree().process_frame

	var top_empty: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(top_empty)
	var empty_view: StatusEffectsDetailView = top_empty.get_content_container().get_child(0) as StatusEffectsDetailView
	assert_not_null(empty_view)
	assert_eq(empty_view.get_character(), mona)
	assert_eq(empty_view.get_effect_row_count(), 0)
	assert_true((empty_view.get_node("%EmptyLabel") as Label).visible)

	local_dialogs.close_all()
	await get_tree().process_frame

	# Bind 5 effects (3 buffs + 2 debuffs) -> shows 3 slots + "+2" overflow
	var effects: Array[Dictionary] = [
		{"name": "Iron Wall", "description": "+30% DEF", "is_debuff": false, "remaining_turns": 2},
		{"name": "Haste", "description": "+20 Init", "is_debuff": false, "remaining_turns": 1},
		{"name": "Regen", "description": "Heal/turn", "is_debuff": false, "remaining_turns": 3},
		{"name": "Burn", "description": "Fire DoT", "is_debuff": true, "remaining_turns": 2},
		{"name": "Slow", "description": "-15 Init", "is_debuff": true, "remaining_turns": 1},
	]
	card.set_status_effects(effects)
	assert_eq(card.get_visible_status_slot_count(), 3)
	assert_eq(card.get_status_overflow_text(), "+2")

	var emitted_status: Array = []
	party_bar.status_effects_selected.connect(func(ch: Character, effs: Array[Dictionary]) -> void:
		emitted_status.append([ch, effs.size()])
	)

	card.get_status_button().pressed.emit()
	await get_tree().process_frame

	assert_eq(emitted_status.size(), 1)
	assert_eq(emitted_status[0][0], mona)
	assert_eq(emitted_status[0][1], 5)

	var top_filled: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(top_filled)
	var detail_view: StatusEffectsDetailView = top_filled.get_content_container().get_child(0) as StatusEffectsDetailView
	assert_not_null(detail_view)
	assert_eq(detail_view.get_effect_row_count(), 5)
	assert_false((detail_view.get_node("%EmptyLabel") as Label).visible)
	assert_true((detail_view.get_node("%BuffsSection") as Control).visible)
	assert_true((detail_view.get_node("%DebuffsSection") as Control).visible)

	# Buff rows green / debuff rows red, localized turns EN & DE
	var buff_panel: PanelContainer = detail_view.get_row_panels()[0]
	var debuff_panel: PanelContainer = detail_view.get_row_panels()[3]
	var buff_style: StyleBoxFlat = buff_panel.get_theme_stylebox("panel") as StyleBoxFlat
	var debuff_style: StyleBoxFlat = debuff_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_gt(buff_style.border_color.g, buff_style.border_color.r)
	assert_gt(debuff_style.border_color.r, debuff_style.border_color.g)

	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	await get_tree().process_frame
	var regen_row: PanelContainer = detail_view.get_row_panels()[2]
	assert_eq((regen_row.find_child("EffectDurationLabel", true, false) as Label).text, "3 turns")
	var haste_row: PanelContainer = detail_view.get_row_panels()[1]
	assert_eq((haste_row.find_child("EffectDurationLabel", true, false) as Label).text, "1 turn")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var regen_row_de: PanelContainer = detail_view.get_row_panels()[2]
	assert_eq((regen_row_de.find_child("EffectDurationLabel", true, false) as Label).text, "3 Runden")
	var haste_row_de: PanelContainer = detail_view.get_row_panels()[1]
	assert_eq((haste_row_de.find_child("EffectDurationLabel", true, false) as Label).text, "1 Runde")
	TranslationServer.set_locale(prev_locale)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_party_bar_4_slot_horizontal_layout_sync_and_signals() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var m0: Member = Member.new(Character.new("h0", "Mona", 100, "", 1, "knight"), true, 0)
	var m1: Member = Member.new(Character.new("h1", "John", 100, "", 1, "mage"), true, 1)
	var m2: Member = Member.new(Character.new("h2", "Simon", 100, "", 1, "ranger"), true, 2)
	var m3: Member = Member.new(Character.new("h3", "Anna", 100, "", 1, "cleric"), false, -1)
	var team: Team = Team.new([m0, m1, m2, m3])

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1032.0, 300.0)
	host.size = Vector2(1032.0, 300.0)
	add_child_autofree(host)

	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(party_bar)
	await get_tree().process_frame

	assert_true(party_bar is HBoxContainer)
	assert_eq(party_bar.get_slot_count(), 4)
	assert_eq(party_bar.get_visible_card_count(), 3)

	# All 4 slots remain visible and laid out horizontally (~1/4 width each)
	var holders: Array[Control] = party_bar.get_slot_holders()
	assert_eq(holders.size(), 4)
	for i: int in range(4):
		assert_true(holders[i].visible)
	assert_lt(holders[0].position.x, holders[1].position.x)
	assert_lt(holders[1].position.x, holders[2].position.x)
	assert_lt(holders[2].position.x, holders[3].position.x)
	assert_almost_eq(holders[0].size.x, holders[3].size.x, 2.0)

	# Live sync 3 -> 4
	team.toggle_member(m3)
	await get_tree().process_frame
	assert_eq(party_bar.get_visible_card_count(), 4)

	# Live sync 4 -> 2
	team.toggle_member(m2)
	team.toggle_member(m3)
	await get_tree().process_frame
	assert_eq(party_bar.get_visible_card_count(), 2)
	for i: int in range(4):
		assert_true(holders[i].visible)

	# Skill slot press emits skill_slot_selected
	var skill_clicks: Array = []
	party_bar.skill_slot_selected.connect(func(ch: Character, slot_idx: int) -> void:
		skill_clicks.append([ch, slot_idx])
	)
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	card0.get_skill_button(1).pressed.emit()
	assert_eq(skill_clicks.size(), 1)
	assert_eq(skill_clicks[0][0], m0.character)
	assert_eq(skill_clicks[0][1], 1)

	# Portrait click opens CharacterDetailView
	var selected_chars: Array[Character] = []
	party_bar.character_selected.connect(func(ch: Character) -> void:
		selected_chars.append(ch)
	)
	card0.get_portrait_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(selected_chars, [m0.character])
	var detail_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(detail_dialog)
	assert_true(detail_dialog.get_content_container().get_child(0) is CharacterDetailView)
	local_dialogs.close_all()
	await get_tree().process_frame

	# Freeing PartyBarView cleanly disconnects team.changed
	party_bar.queue_free()
	await get_tree().process_frame
	team.toggle_member(m2)
	assert_eq(team.active_member_count, 3)


func test_main_scene_party_bar_and_gamestate_reset_rebinding() -> void:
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
	assert_true(party_bar.get_visible_card_count() <= Team.MAX_ACTIVE_CHARACTERS)

	# Isolated GameStateService rebinds across reset_game_state()
	var settings: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings)
	var starter: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	var gs: GameStateService = GameStateService.new(
		settings,
		null,
		"party_bar_inv",
		null,
		"party_bar_team",
		starter
	)
	add_child_autofree(gs)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1032.0, 300.0)
	host.size = Vector2(1032.0, 300.0)
	add_child_autofree(host)

	var bound_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	bound_bar.set_game_state(gs)
	host.add_child(bound_bar)
	await get_tree().process_frame

	var team_before: Team = gs.get_team()
	assert_not_null(team_before)
	assert_eq(bound_bar.get_visible_card_count(), team_before.active_member_count)

	gs.reset_game_state()
	await get_tree().process_frame

	var team_after: Team = gs.get_team()
	assert_not_null(team_after)
	assert_eq(bound_bar.get_team(), team_after)
	assert_eq(bound_bar.get_visible_card_count(), team_after.active_member_count)
