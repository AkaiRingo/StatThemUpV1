extends GutTest

## Unit & integration tests for redesigned PartyUnitCard, 6-slot 2x3 grid PartyBarView,
## StatusEffectsDetailView, skill cooldown/Reserved visuals, EN/DE localization, and main.tscn.

const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const STATUS_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/status_effects_detail_view.tscn")
const BATTLE_TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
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
	host.custom_minimum_size = Vector2(340.0, 292.0)
	host.size = Vector2(340.0, 292.0)
	add_child_autofree(host)

	var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(card)
	await get_tree().process_frame

	var mona: Character = Character.new(
		"c_mona", "Mona", 100, "", 2, "knight", null, null, {}, [], {}, null, {}, {},
		[], ["knight_shield_bash", "knight_iron_bastion", "knight_valiant_cleave"]
	)
	card.init(mona)
	await get_tree().process_frame

	# Character portrait zooms onto the face/head+shoulders inside clipped PortraitClip centered in PortraitBg
	var portrait_clip: Control = card.get_node("%PortraitClip") as Control
	var visuals_ctrl: CharacterVisuals = card.get_character_visuals()
	var portrait_bg: Panel = card.get_node("%PortraitBg") as Panel
	assert_not_null(portrait_clip)
	assert_true(portrait_clip.clip_contents)
	assert_true(portrait_clip.is_ancestor_of(visuals_ctrl))
	var clip_rect: Rect2 = portrait_clip.get_global_rect()
	var bg_rect: Rect2 = portrait_bg.get_global_rect()
	assert_gte(clip_rect.position.y, bg_rect.position.y - 0.5)
	assert_almost_eq(clip_rect.get_center().y, bg_rect.get_center().y, 2.0)
	assert_gte(visuals_ctrl.size.x, 150.0)
	assert_gte(visuals_ctrl.size.y, 150.0)
	assert_lt(visuals_ctrl.position.x, 0.0)
	assert_lt(visuals_ctrl.position.y, 0.0)
	assert_false(visuals_ctrl.auto_play, "PartyUnitCard portrait animation must be disabled.")

	var crest_icon: TextureRect = card.get_node("%ClassCrestIcon") as TextureRect
	assert_not_null(crest_icon.texture)
	assert_gte(crest_icon.custom_minimum_size.x, 36.0)
	assert_gte(crest_icon.custom_minimum_size.y, 36.0)
	assert_eq((card.get_node("%NameLabel") as Label).text, "Mona")
	assert_null(card.get_node_or_null("%LevelLabel"))

	var status_slot0: PanelContainer = card.get_node("%StatusSlot0") as PanelContainer
	assert_gte(status_slot0.custom_minimum_size.x, 44.0)
	assert_gte(status_slot0.custom_minimum_size.y, 44.0)
	var status_area: PanelContainer = card.get_node("%StatusArea") as PanelContainer
	var mana_bar: ProgressBar = card.get_mana_bar()
	var hp_bar: ProgressBar = card.get_hp_bar()
	assert_lte(status_area.global_position.y + status_area.size.y, mana_bar.global_position.y + 0.5)

	for slot_idx: int in range(PartyUnitCard.SKILL_SLOT_COUNT):
		var auto_slot: PanelContainer = card.get_skill_slot_node(slot_idx)
		assert_gte(auto_slot.custom_minimum_size.x, 80.0)
		assert_gte(auto_slot.custom_minimum_size.y, 80.0)
		assert_true((auto_slot.get_node("SlotContent/SkillIcon") as TextureRect).visible)
		assert_not_null((auto_slot.get_node("SlotContent/SkillIcon") as TextureRect).texture)

	# CardFrame has no outline/frame when inactive and content is inset by CONTENT_PADDING_PX
	assert_true(card.get_card_frame().get_theme_stylebox(&"panel") is StyleBoxEmpty)
	var portrait_area: Control = card.get_node("%PortraitArea") as Control
	var skills_row_top: Control = card.get_node("%SkillsRow") as Control
	assert_almost_eq(portrait_area.global_position.x, card.global_position.x + PartyUnitCard.CONTENT_PADDING_PX, 0.5)
	assert_almost_eq(portrait_area.global_position.y, card.global_position.y + PartyUnitCard.CONTENT_PADDING_PX, 0.5)
	assert_almost_eq(skills_row_top.global_position.y + skills_row_top.size.y, card.global_position.y + card.size.y - PartyUnitCard.CONTENT_PADDING_PX, 0.5)

	# Active-turn highlight border stays strictly outside padded inner outlines
	card.set_active_turn_highlight(true)
	var highlight_style: StyleBoxFlat = card.get_card_frame().get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(highlight_style)
	assert_eq(highlight_style.border_width_left, PartyUnitCard.ACTIVE_TURN_BORDER_WIDTH)
	assert_lt(float(highlight_style.border_width_left), PartyUnitCard.CONTENT_PADDING_PX)
	card.set_active_turn_highlight(false)
	assert_true(card.get_card_frame().get_theme_stylebox(&"panel") is StyleBoxEmpty)

	# Continuous blue ManaBar sits directly above continuous green HpBar and spans padded card width
	assert_almost_eq(mana_bar.global_position.x, card.global_position.x + PartyUnitCard.CONTENT_PADDING_PX, 0.5)
	assert_almost_eq(mana_bar.size.x, card.size.x - PartyUnitCard.CONTENT_PADDING_PX * 2.0, 0.5)
	assert_lt(mana_bar.global_position.y, hp_bar.global_position.y)

	var mana_fill: StyleBoxFlat = mana_bar.get_theme_stylebox("fill") as StyleBoxFlat
	var hp_fill: StyleBoxFlat = hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_not_null(mana_fill)
	assert_not_null(hp_fill)
	assert_gt(mana_fill.bg_color.b, mana_fill.bg_color.r)
	assert_gt(mana_fill.bg_color.b, mana_fill.bg_color.g)
	assert_gt(hp_fill.bg_color.g, hp_fill.bg_color.r)
	assert_gt(hp_fill.bg_color.g, hp_fill.bg_color.b)

	var hp_delta: DeltaProgressBar = card.get_hp_delta_bar()
	assert_not_null(hp_delta)
	hp_delta.trail_hold_sec = 0.02
	hp_delta.trail_decay_sec = 0.04
	card.set_combat_vitals(120, 120, 80, 80, true)
	assert_false(hp_delta.is_delta_visible())

	card.set_combat_vitals(72, 120, 35, 80)
	assert_eq(hp_bar.value, 72.0)
	assert_eq(hp_bar.max_value, 120.0)
	assert_eq((card.get_node("%HpLabel") as Label).text, "72/120")
	assert_eq(mana_bar.value, 35.0)
	assert_eq(mana_bar.max_value, 80.0)
	assert_eq((card.get_node("%ManaLabel") as Label).text, "35/80")
	assert_true(hp_delta.is_delta_visible())
	assert_eq(hp_delta.get_delta_mode(), DeltaProgressBar.DeltaMode.DAMAGE_TRAIL)
	assert_almost_eq(hp_delta.get_delta_from(), 72.0, 0.01)
	assert_almost_eq(hp_delta.get_delta_to(), 120.0, 0.01)
	assert_eq(hp_delta.get_delta_panel().get_index(), 0)
	assert_lt(hp_delta.get_delta_panel().get_index(), (card.get_node("%HpLabel") as Label).get_index())

	await get_tree().create_timer(0.14).timeout
	assert_false(hp_delta.is_delta_visible())

	# Action Gauge bar sits padded-width below HpBar and above SkillsRow, clamps, and resets cleanly
	var gauge_bar: ProgressBar = card.get_action_gauge_bar()
	assert_not_null(gauge_bar)
	var skills_row: Control = card.get_node("%SkillsRow") as Control
	assert_almost_eq(gauge_bar.global_position.x, card.global_position.x + PartyUnitCard.CONTENT_PADDING_PX, 0.5)
	assert_almost_eq(gauge_bar.size.x, card.size.x - PartyUnitCard.CONTENT_PADDING_PX * 2.0, 0.5)
	assert_lt(hp_bar.global_position.y, gauge_bar.global_position.y)
	assert_lte(gauge_bar.global_position.y + gauge_bar.size.y, skills_row.global_position.y + 0.5)
	var gauge_fill: StyleBoxFlat = gauge_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_not_null(gauge_fill)
	assert_gt(gauge_fill.bg_color.r, gauge_fill.bg_color.b)
	assert_gt(gauge_fill.bg_color.g, gauge_fill.bg_color.b)
	assert_eq(gauge_bar.value, 0.0)
	assert_eq(gauge_bar.max_value, CombatEngine.ACTION_GAUGE_THRESHOLD)
	card.set_action_gauge(640.0)
	assert_eq(gauge_bar.value, 640.0)
	card.set_action_gauge(1500.0)
	assert_eq(gauge_bar.value, CombatEngine.ACTION_GAUGE_THRESHOLD)
	card.set_action_gauge(-10.0)
	assert_eq(gauge_bar.value, 0.0)
	card.set_action_gauge(420.0)
	card.clear_combat_vitals()
	assert_eq(gauge_bar.value, 0.0)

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
	await get_tree().process_frame
	assert_eq(card.get_visible_status_slot_count(), 3)
	assert_eq(card.get_status_overflow_text(), "+2")
	var overflow_lbl: Label = card.get_node("%StatusOverflowLabel") as Label
	var status_slot2: PanelContainer = card.get_node("%StatusSlot2") as PanelContainer
	assert_eq(overflow_lbl.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_eq(overflow_lbl.vertical_alignment, VERTICAL_ALIGNMENT_CENTER)
	assert_almost_eq(overflow_lbl.get_global_rect().get_center().y, status_slot2.get_global_rect().get_center().y, 1.0)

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
	assert_null(detail_view.find_child("ScrollContainer", true, false))
	assert_true((detail_view.get_node("%SectionsVBox") as Control).visible)
	assert_gt(detail_view.get_combined_minimum_size().y, 380.0)
	assert_lte(detail_view.get_combined_minimum_size().y, 1550.0)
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


func test_party_bar_6_slot_2x3_grid_layout_sync_and_signals() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var m0: Member = Member.new(Character.new("h0", "Mona", 100, "", 1, "knight"), true, 0)
	var m1: Member = Member.new(Character.new("h1", "John", 100, "", 1, "mage"), true, 1)
	var m2: Member = Member.new(Character.new("h2", "Simon", 100, "", 1, "ranger"), true, 2)
	var m3: Member = Member.new(Character.new("h3", "Anna", 100, "", 1, "cleric"), false, -1)
	var m4: Member = Member.new(Character.new("h4", "Karl", 100, "", 1, "knight"), false, -1)
	var m5: Member = Member.new(Character.new("h5", "Aria", 100, "", 1, "mage"), false, -1)
	var team: Team = Team.new([m0, m1, m2, m3, m4, m5])

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 600.0)
	host.size = Vector2(1040.0, 600.0)
	add_child_autofree(host)

	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	host.add_child(party_bar)
	await get_tree().process_frame

	assert_true(party_bar is GridContainer)
	assert_eq((party_bar as GridContainer).columns, 3)
	assert_eq(party_bar.get_slot_count(), 6)
	assert_eq(party_bar.get_visible_card_count(), 3)

	# All 6 slots and their cards remain visible and laid out in a 2x3 grid (~1/3 width each)
	var holders: Array[Control] = party_bar.get_slot_holders()
	assert_eq(holders.size(), 6)
	for i: int in range(6):
		assert_true(holders[i].visible)
		assert_true(party_bar.get_card_at(i).visible)
	for i: int in range(3, 6):
		var empty_card: PartyUnitCard = party_bar.get_card_at(i)
		assert_null(empty_card.get_character())
		assert_lt(empty_card.modulate.a, 1.0)
		assert_true(empty_card.get_portrait_button().disabled)
		assert_true(empty_card.get_status_button().disabled)
		for sk_i: int in range(PartyUnitCard.SKILL_SLOT_COUNT):
			assert_true(empty_card.get_skill_button(sk_i).disabled)
		assert_eq((empty_card.get_node("%HpLabel") as Label).text, "")
		assert_eq((empty_card.get_node("%ManaLabel") as Label).text, "")
		assert_eq(empty_card.get_action_gauge_bar().value, 0.0)
	assert_lt(holders[0].position.x, holders[1].position.x)
	assert_lt(holders[1].position.x, holders[2].position.x)
	assert_almost_eq(holders[0].position.y, holders[1].position.y, 2.0)
	assert_almost_eq(holders[1].position.y, holders[2].position.y, 2.0)
	assert_lt(holders[3].position.x, holders[4].position.x)
	assert_lt(holders[4].position.x, holders[5].position.x)
	assert_gt(holders[3].position.y, holders[0].position.y)
	assert_almost_eq(holders[3].position.y, holders[4].position.y, 2.0)
	assert_almost_eq(holders[4].position.y, holders[5].position.y, 2.0)
	assert_almost_eq(holders[0].size.x, holders[5].size.x, 2.0)
	assert_almost_eq(holders[1].position.x - (holders[0].position.x + holders[0].size.x), 12.0, 1.0)
	assert_almost_eq(holders[3].position.y - (holders[0].position.y + holders[0].size.y), 10.0, 1.0)

	# Live sync 3 -> 6
	team.toggle_member(m3)
	team.toggle_member(m4)
	team.toggle_member(m5)
	await get_tree().process_frame
	assert_eq(party_bar.get_visible_card_count(), 6)

	# Live sync 6 -> 2
	team.toggle_member(m2)
	team.toggle_member(m3)
	team.toggle_member(m4)
	team.toggle_member(m5)
	await get_tree().process_frame
	assert_eq(party_bar.get_visible_card_count(), 2)
	for i: int in range(6):
		assert_true(holders[i].visible)
		assert_true(party_bar.get_card_at(i).visible)
	for i: int in range(2, 6):
		var empty_after: PartyUnitCard = party_bar.get_card_at(i)
		assert_null(empty_after.get_character())
		assert_lt(empty_after.modulate.a, 1.0)
		assert_true(empty_after.get_portrait_button().disabled)
		assert_true(empty_after.get_status_button().disabled)
		assert_eq((empty_after.get_node("%HpLabel") as Label).text, "")
		assert_eq((empty_after.get_node("%ManaLabel") as Label).text, "")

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
	var battle_stage: BattleStageView = main_inst.get_node_or_null("%BattleStage") as BattleStageView
	var party_bar: PartyBarView = main_inst.get_node_or_null("%PartyBar") as PartyBarView
	var bottom_nav: BottomNavigationView = layout_vbox.get_node_or_null("BottomNavigation") as BottomNavigationView
	assert_not_null(battle_stage, "main.tscn should contain %BattleStage.")
	assert_not_null(party_bar, "main.tscn should contain %PartyBar.")
	assert_not_null(bottom_nav)
	assert_eq(party_bar.get_parent(), battle_stage.get_party_bar_slot())
	var arena_panel: Control = battle_stage.get_node("%ArenaPanel") as Control
	var meter: CombatDamageMeterView = battle_stage.get_damage_meter()
	var hud_row: Control = battle_stage.get_node("%HudRow") as Control
	assert_lt(arena_panel.global_position.y, party_bar.global_position.y)
	assert_lt(party_bar.global_position.y, meter.global_position.y)
	assert_lt(meter.global_position.y, hud_row.global_position.y)
	assert_lt(hud_row.global_position.y, bottom_nav.global_position.y)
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


func test_party_unit_card_skill_long_press_opens_skill_detail_without_reserving() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var aria: Character = Character.new(
		"h_aria", "Aria", 100, "", 1, "mage", null, null, {}, [], {}, null, {}, {},
		[], ["mage_fireball", "mage_frost_nova", "mage_arcane_meteor"]
	)
	var mona: Character = Character.new("h_mona", "Mona", 100, "", 1, "knight")
	var lisa: Character = Character.new(
		"h_lisa", "Lisa", 100, "", 1, "cleric", null, null, {}, [], {}, null, {}, {},
		[], ["cleric_holy_mend", "cleric_radiant_aegis", "cleric_sanctuary_light"]
	)
	var team: Team = Team.new([
		Member.new(aria, true, 0),
		Member.new(mona, true, 1),
		Member.new(lisa, true, 2),
	])

	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	add_child_autofree(party_bar)
	await get_tree().process_frame

	var card: PartyUnitCard = party_bar.get_card_for_character(aria)
	assert_not_null(card)
	card.long_press_duration_sec = 0.05

	var aria_skills: Array[SkillDefinition] = aria.get_skills()
	assert_gte(aria_skills.size(), 2)
	card.set_skill_slot(0, aria_skills[0].to_card_slot_dict(2, true, false))

	var slot_selected_events: Array = []
	party_bar.skill_slot_selected.connect(func(ch: Character, slot_idx: int) -> void:
		slot_selected_events.append([ch, slot_idx])
	)
	var info_events: Array = []
	party_bar.skill_info_requested.connect(func(ch: Character, skill: SkillDefinition, slot_idx: int) -> void:
		info_events.append([ch, skill, slot_idx])
	)

	var slot0_btn: Button = card.get_skill_button(0)
	assert_not_null(slot0_btn)
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")

	# Long-press opens SkillDetailView and suppresses the trailing release pressed signal
	slot0_btn.button_down.emit()
	await get_tree().create_timer(0.12).timeout
	await get_tree().process_frame

	assert_eq(info_events.size(), 1)
	assert_eq(info_events[0][0], aria)
	assert_eq((info_events[0][1] as SkillDefinition).id, "mage_fireball")
	assert_eq(info_events[0][2], 0)
	assert_true(slot_selected_events.is_empty())

	slot0_btn.button_up.emit()
	slot0_btn.pressed.emit()
	assert_true(slot_selected_events.is_empty())

	var top_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(top_dialog)
	var skill_view: SkillDetailView = top_dialog.get_content_container().get_child(0) as SkillDetailView
	assert_not_null(skill_view)
	assert_eq(skill_view.get_skill().id, "mage_fireball")
	assert_eq(skill_view.get_owner_character(), aria)
	assert_null(skill_view.find_child("ReservedBadge", true, false))
	assert_null(skill_view.find_child("ActiveCooldownLabel", true, false))
	assert_null(skill_view.find_child("EffectsSection", true, false))
	assert_eq((skill_view.get_node("%SkillNameLabel") as Label).text, "Fireball")
	assert_eq((skill_view.get_node("%TargetLabel") as Label).text, "Target: Single Enemy")
	assert_eq((skill_view.get_node("%ManaLabel") as Label).text, "Mana: 20")
	assert_eq((skill_view.get_node("%CooldownLabel") as Label).text, "Cooldown: 2 turns")
	var fireball_rt: RichTextLabel = skill_view.get_description_rich_text()
	assert_not_null(fireball_rt)
	assert_true(fireball_rt.text.contains("[url=status:burn]"))
	assert_false(fireball_rt.get_parsed_text().contains("((") or fireball_rt.get_parsed_text().contains(") ("))
	assert_null(skill_view.find_child("EffectHintLabel", true, false))
	assert_null(skill_view.find_child("EffectInfoPanel", true, false))

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((skill_view.get_node("%SkillNameLabel") as Label).text, "Feuerball")
	assert_eq((skill_view.get_node("%TargetLabel") as Label).text, "Ziel: Einzelner Gegner")
	assert_eq((skill_view.get_node("%CooldownLabel") as Label).text, "Abklingzeit: 2 Runden")
	TranslationServer.set_locale("en")

	local_dialogs.close_all()
	await get_tree().process_frame

	# Short tap after dialog close continues to emit skill_slot_selected normally
	slot0_btn.button_down.emit()
	slot0_btn.button_up.emit()
	slot0_btn.pressed.emit()
	assert_eq(slot_selected_events.size(), 1)
	assert_eq(slot_selected_events[0][0], aria)
	assert_eq(slot_selected_events[0][1], 0)
	assert_eq(info_events.size(), 1)

	# Dragging past LONG_PRESS_DRAG_CANCEL_PX (>24px) cancels pending long-press
	var slot1_btn: Button = card.get_skill_button(1)
	assert_not_null(slot1_btn)
	var press_ev: InputEventMouseButton = InputEventMouseButton.new()
	press_ev.button_index = MOUSE_BUTTON_LEFT
	press_ev.pressed = true
	press_ev.position = Vector2(10.0, 10.0)
	slot1_btn.button_down.emit()
	slot1_btn.gui_input.emit(press_ev)

	var drag_ev: InputEventMouseMotion = InputEventMouseMotion.new()
	drag_ev.position = Vector2(40.0, 10.0)
	slot1_btn.gui_input.emit(drag_ev)
	await get_tree().create_timer(0.12).timeout
	await get_tree().process_frame
	slot1_btn.button_up.emit()

	assert_eq(info_events.size(), 1)
	assert_eq(local_dialogs.get_stack_count(), 0)

	# Cleric Radiant Aegis: clicking highlighted status keywords opens stacked keep-parent SkillEffectDetailView dialogs
	var lisa_card: PartyUnitCard = party_bar.get_card_for_character(lisa)
	assert_not_null(lisa_card)
	assert_true(lisa_card.trigger_skill_long_press(1))
	await get_tree().process_frame

	var aegis_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(aegis_dialog)
	var aegis_view: SkillDetailView = aegis_dialog.get_content_container().get_child(0) as SkillDetailView
	assert_not_null(aegis_view)
	assert_eq(aegis_view.get_skill().id, "cleric_radiant_aegis")
	assert_null(aegis_view.find_child("EffectInfoPanel", true, false))
	var aegis_rt: RichTextLabel = aegis_view.get_description_rich_text()
	assert_true(aegis_rt.text.contains("[url=status:regen]"))
	assert_true(aegis_rt.text.contains("[url=status:shield]"))
	assert_false(aegis_rt.get_parsed_text().contains("((") or aegis_rt.get_parsed_text().contains(") ("))

	var lisa_m: int = lisa.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var lisa_hp: int = lisa.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var expected_regen_bonus: int = roundi(float(lisa_m) * 0.25)
	var expected_shield: int = maxi(1, roundi(float(lisa_hp) * 0.20))

	aegis_rt.meta_clicked.emit("status:regen")
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(aegis_dialog.visible)
	var regen_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(regen_dialog)
	assert_gt(regen_dialog.layer, aegis_dialog.layer)
	assert_true(regen_dialog.is_back_button_visible())
	var regen_view: SkillEffectDetailView = regen_dialog.get_content_container().get_child(0) as SkillEffectDetailView
	assert_not_null(regen_view)
	assert_eq(regen_view.get_status_id(), "regen")
	assert_eq(regen_view.get_title_label().text, "Regeneration")
	assert_eq(regen_view.get_meta_label().text, "2 turns")
	var regen_desc: String = regen_view.get_description_label().text
	assert_true(regen_desc.contains("8%") and regen_desc.contains("+ %d (25%% M.Dmg)" % expected_regen_bonus))

	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(aegis_dialog.visible)

	aegis_rt.meta_clicked.emit("status:shield")
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	assert_true(aegis_dialog.visible)
	var shield_dialog: DialogView = local_dialogs.get_current_dialog()
	assert_not_null(shield_dialog)
	var shield_view: SkillEffectDetailView = shield_dialog.get_content_container().get_child(0) as SkillEffectDetailView
	assert_not_null(shield_view)
	assert_eq(shield_view.get_status_id(), "shield")
	assert_eq(shield_view.get_title_label().text, "Shield")
	assert_eq(shield_view.get_meta_label().text, "%d (20%% HP Max) - 2 turns" % expected_shield)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq(shield_view.get_title_label().text, "Schild")
	assert_eq(shield_view.get_meta_label().text, "%d (20%% LP Max) - 2 Runden" % expected_shield)
	TranslationServer.set_locale(prev_locale)

	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_true(aegis_dialog.visible)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_bar_contrast_proportional_shield_hatch_and_responsive_border() -> void:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(340.0, 292.0)
	host.size = Vector2(340.0, 292.0)
	add_child_autofree(host)

	var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(card)
	await get_tree().process_frame

	var hero: Character = Character.new("c_shield_test", "Anna", 100, "", 2, "mage")
	card.init(hero)
	await get_tree().process_frame

	# Option 1 bar colors & stronger label outline/shadow overrides
	var mana_label: Label = card.get_node("%ManaLabel") as Label
	var hp_label: Label = card.get_node("%HpLabel") as Label
	assert_eq(mana_label.get_theme_constant("outline_size"), 6)
	assert_eq(mana_label.get_theme_constant("shadow_offset_y"), 2)
	assert_eq(hp_label.get_theme_constant("outline_size"), 6)
	assert_eq(hp_label.get_theme_constant("shadow_offset_y"), 2)

	var mana_fill: StyleBoxFlat = card.get_mana_bar().get_theme_stylebox("fill") as StyleBoxFlat
	var hp_fill: StyleBoxFlat = card.get_hp_bar().get_theme_stylebox("fill") as StyleBoxFlat
	assert_almost_eq(mana_fill.bg_color.r, 0.12, 0.01)
	assert_almost_eq(mana_fill.bg_color.g, 0.35, 0.01)
	assert_almost_eq(mana_fill.bg_color.b, 0.83, 0.01)
	assert_almost_eq(hp_fill.bg_color.r, 0.11, 0.01)
	assert_almost_eq(hp_fill.bg_color.g, 0.51, 0.01)
	assert_almost_eq(hp_fill.bg_color.b, 0.23, 0.01)
	assert_almost_eq(BattleUnitToken.HERO_HP_COLOR.r, 0.11, 0.01)
	assert_almost_eq(BattleUnitToken.HERO_HP_COLOR.g, 0.51, 0.01)
	assert_almost_eq(BattleUnitToken.HERO_HP_COLOR.b, 0.23, 0.01)

	var hp_delta: DeltaProgressBar = card.get_hp_delta_bar()
	assert_almost_eq(hp_delta.shield_color.a, 1.0, 0.001)
	assert_almost_eq(hp_delta.shield_color.r, 0.32, 0.01)
	assert_almost_eq(hp_delta.shield_color.g, 0.39, 0.01)
	assert_almost_eq(hp_delta.shield_color.b, 0.49, 0.01)
	assert_almost_eq(hp_delta.shield_border_color.r, 0.72, 0.01)
	assert_almost_eq(hp_delta.shield_border_color.g, 0.80, 0.01)
	assert_almost_eq(hp_delta.shield_border_color.b, 0.88, 0.01)

	# Partial shield within max HP (hp=50, max=100, shield=30)
	card.set_combat_vitals(50, 100, 20, 50, true, 30)
	var shield_panel: Panel = hp_delta.get_shield_panel()
	assert_not_null(shield_panel)
	assert_true(hp_delta.is_shield_visible())
	assert_almost_eq(shield_panel.anchor_left, 0.50, 0.005)
	assert_almost_eq(shield_panel.anchor_right, 0.80, 0.005)
	assert_almost_eq(hp_delta.max_value, 100.0, 0.01)
	assert_almost_eq(hp_delta.value, 50.0, 0.01)

	# Overshield at full HP (hp=115, max=115, shield=220)
	card.set_combat_vitals(115, 115, 20, 50, true, 220)
	assert_almost_eq(shield_panel.anchor_left, 115.0 / 335.0, 0.005)
	assert_almost_eq(shield_panel.anchor_right, 1.0, 0.005)
	assert_almost_eq(hp_delta.max_value, 115.0, 0.01)
	assert_almost_eq(hp_delta.value, 115.0, 0.01)

	# Overshield at partial HP (hp=50, max=115, shield=220)
	card.set_combat_vitals(50, 115, 20, 50, true, 220)
	assert_almost_eq(shield_panel.anchor_left, 50.0 / 270.0, 0.005)
	assert_almost_eq(shield_panel.anchor_right, 1.0, 0.005)
	assert_almost_eq(hp_delta.max_value, 115.0, 0.01)
	assert_almost_eq(hp_delta.value, 50.0, 0.01)

	# Hatch overlay texture and tile mode + 2px border on 32px PartyUnitCard bar
	var hatch_rect: TextureRect = hp_delta.get_shield_hatch_rect()
	assert_not_null(hatch_rect)
	assert_true(hatch_rect.visible)
	assert_eq(hatch_rect.stretch_mode, TextureRect.STRETCH_TILE)
	assert_eq(hatch_rect.expand_mode, TextureRect.EXPAND_IGNORE_SIZE)
	assert_true(hatch_rect.texture is ImageTexture)
	assert_eq(hatch_rect.texture.get_size(), Vector2(10.0, 10.0))
	var card_shield_style: StyleBoxFlat = shield_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(card_shield_style)
	assert_eq(card_shield_style.border_width_left, 2)
	assert_eq(card_shield_style.border_width_top, 2)

	# Responsive 1px border and Emerald HP fill on thin 11px BattleUnitToken HP bar
	var token: BattleUnitToken = BATTLE_TOKEN_SCENE.instantiate() as BattleUnitToken
	add_child_autofree(token)
	var hero_unit: CombatUnit = CombatUnit.new()
	hero_unit.is_hero = true
	hero_unit.character = hero
	hero_unit.max_hp = 100
	hero_unit.current_hp = 60
	token.bind_unit(hero_unit)
	await get_tree().process_frame
	var token_bar: DeltaProgressBar = token.get_hp_bar()
	var token_fill: StyleBoxFlat = token_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_almost_eq(token_fill.bg_color.r, 0.11, 0.01)
	assert_almost_eq(token_fill.bg_color.g, 0.51, 0.01)
	assert_almost_eq(token_fill.bg_color.b, 0.23, 0.01)
	token_bar.set_shield_value(30.0)
	await get_tree().process_frame
	var token_shield_style: StyleBoxFlat = token_bar.get_shield_panel().get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(token_shield_style)
	assert_eq(token_shield_style.border_width_left, 1)
	assert_eq(token_shield_style.border_width_top, 1)
