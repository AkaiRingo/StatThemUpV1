extends GutTest

## Unit & integration tests for Character.create_base_level_one_snapshot, CharacterRosterListView,
## CharacterDetailView Compare button, CharacterPickerDialogView, CharacterCompareView,
## Stage Buff diff consistency, Base Lv. 1 toggle, localization (EN/DE), layout bounds, and cleanup.

const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const CHARACTER_PICKER_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_picker_dialog_view.tscn")
const CHARACTER_COMPARE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_compare_view.tscn")
const ITEM_GRID_SCENE: PackedScene = preload("res://scenes/ui/components/item_grid_view.tscn")
const MAP_STAGES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")


func before_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func _make_test_equipment(stat_bonuses: Dictionary, eq_id: String = "cmp_eq") -> Equipment:
	var rarity_profile: RarityProfile = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog()).get_all_rarities_profile()
	var common: Rarity = Rarity.get_default(ItemEnums.RarityType.COMMON)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"cmp_helm_def_%s" % eq_id,
		"Compare Helm",
		"Helm for compare test",
		1,
		10,
		20,
		null,
		stat_bonuses,
		ItemEnums.EquipmentSlot.HEAD,
		"",
		rarity_profile
	)
	return Armor.new(helm_def, common, null, eq_id)


func _make_cleared_stage_progress() -> WorldMapProgress:
	var first_map: MapDefinition = MapDefinition.get_first_map()
	var prog: WorldMapProgress = WorldMapProgress.new({first_map.id: 1}, first_map.id, 1)
	return prog


func test_create_base_level_one_snapshot_preserves_rolls_and_rarity_and_strips_extras() -> void:
	var rare: Rarity = Rarity.get_default(ItemEnums.RarityType.RARE)
	var mage_tree: SkillTreeDefinition = SkillTreeDefinition.get_for_class_id("mage")
	var stat_node_id: String = ""
	var passive_id: String = ""
	var unlocked_nodes: Array[String] = []
	var equipped_passives: Array[String] = []
	if mage_tree != null:
		for node: SkillTreeNodeDefinition in mage_tree.nodes:
			if node == null:
				continue
			if stat_node_id.is_empty() and node.node_type == SkillTreeNodeDefinition.NodeType.STAT_BONUS:
				stat_node_id = node.id
				unlocked_nodes.append(node.id)
			elif passive_id.is_empty() and node.node_type == SkillTreeNodeDefinition.NodeType.PASSIVE_SKILL and not node.passive_id.is_empty():
				passive_id = node.passive_id
				unlocked_nodes.append(node.id)
				equipped_passives.append(node.passive_id)

	var stat_rolls: Dictionary = {
		StatEnums.Type.INTELLIGENCE: 3,
		StatEnums.Type.ENDURANCE: -1,
	}
	var spent_stats: Dictionary = {
		StatEnums.Type.INTELLIGENCE: 10,
		StatEnums.Type.MAX_HEALTH: 0,
	}
	var gear: Equipment = _make_test_equipment({StatEnums.Type.INTELLIGENCE: 12, StatEnums.Type.MAX_HEALTH: 80}, "snap_helm")
	var eq_group: EquipmentGroup = EquipmentGroup.new()
	eq_group.swap_or_add_equipment(gear)

	var buff_group: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BUFF, {
		StatEnums.Type.M_DAMAGE: 25,
		StatEnums.Type.INTELLIGENCE: 4,
	})
	var lv20_mage: Character = Character.new(
		"c_snap_mage",
		"Lyra",
		ExpTable.get_xp_for_level(20),
		"",
		-1,
		"mage",
		CharacterAppearance.new(CharacterAppearance.SkinTone.TAN, CharacterAppearance.HairStyle.LONG, CharacterAppearance.HairColor.BROWN),
		eq_group,
		spent_stats,
		[],
		stat_rolls,
		rare,
		{},
		{},
		unlocked_nodes,
		[],
		equipped_passives
	)
	lv20_mage.set_buff_stats(buff_group)
	var live_int_before: int = lv20_mage.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value()
	var live_mdmg_before: int = lv20_mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()

	var snapshot: Character = lv20_mage.create_base_level_one_snapshot()
	var reference: Character = Character.new("c_ref", "Ref", 0, "", 0, "mage", null, null, {}, [], stat_rolls, rare)

	assert_eq(snapshot.id, lv20_mage.id)
	assert_eq(snapshot.display_name, lv20_mage.display_name)
	assert_eq(snapshot.base_class_id, "mage")
	assert_eq(snapshot.get_rarity_type(), ItemEnums.RarityType.RARE)
	assert_eq(snapshot.progression.level, 1)
	assert_eq(snapshot.progression.available_stat_points, 0)
	assert_eq(snapshot.get_stat_rolls(), stat_rolls)
	assert_true(snapshot.get_spent_stats().is_empty())
	assert_true(snapshot.get_unlocked_skill_node_ids().is_empty())
	assert_true(snapshot.get_equipped_passives().is_empty())
	assert_null(snapshot.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))

	# Snapshot stats must exactly match a fresh Lv. 1 character with the same class, rarity, and stat rolls.
	var snap_total: StatGroup = snapshot.get_total_stats()
	var ref_total: StatGroup = reference.get_total_stats()
	for s_type: StatEnums.Type in StatEnums.all_types():
		assert_eq(
			snap_total.get_by_type(s_type).get_value(),
			ref_total.get_by_type(s_type).get_value(),
			"Snapshot stat mismatch for type %d" % int(s_type)
		)

	# Live character must remain completely untouched.
	assert_eq(lv20_mage.progression.level, 20)
	assert_eq(lv20_mage.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), live_int_before)
	assert_eq(lv20_mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value(), live_mdmg_before)
	assert_not_null(lv20_mage.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))

	# Character.get_summary_stats_for returns the exact 12 summary stats.
	var summary: Array[Stat] = Character.get_summary_stats_for(snapshot)
	assert_eq(summary.size(), 12)


func test_character_detail_compare_button_layout_and_no_others_toast() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var solo_hero: Character = Character.new("c_solo_cmp", "Mona", ExpTable.get_xp_for_level(5), "", 4, "knight")
	var solo_team: Team = Team.new([Member.new(solo_hero, true, 0)], "solo_cmp_team")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_toasts)

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1050.0, 1550.0)
	host.size = Vector2(1050.0, 1550.0)
	add_child_autofree(host)

	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.set_services(local_dialogs, null, local_toasts)
	detail.set_team(solo_team)
	detail.init(solo_hero)
	host.add_child(detail)
	await get_tree().process_frame
	await get_tree().process_frame

	var compare_btn: Button = detail.get_compare_button()
	var all_stats_btn: Button = detail.get_node("%AllStatsButton") as Button
	var skill_tree_btn: Button = detail.get_skill_tree_button()
	var action_row: Control = compare_btn.get_parent() as Control
	var gear_section: Control = detail.get_node("MarginContainer/VBoxContainer/GearSection") as Control
	assert_not_null(compare_btn)
	assert_eq(action_row, all_stats_btn.get_parent())
	assert_gt(action_row.get_index(), gear_section.get_index())
	assert_gte(action_row.get_global_rect().position.y, gear_section.get_global_rect().end.y - 0.5)
	assert_lt(compare_btn.get_index(), all_stats_btn.get_index())
	assert_lt(all_stats_btn.get_index(), skill_tree_btn.get_index())
	assert_lte(compare_btn.get_global_rect().end.x, all_stats_btn.get_global_rect().position.x + 0.5)
	assert_lte(all_stats_btn.get_global_rect().end.x, skill_tree_btn.get_global_rect().position.x + 0.5)

	# Ensure default Button styling (48px, 84px tall), badges visible, and no text/badge overlap in EN and DE.
	assert_eq(compare_btn.theme_type_variation, &"")
	assert_eq(all_stats_btn.theme_type_variation, &"")
	assert_eq(skill_tree_btn.theme_type_variation, &"")
	assert_gte(compare_btn.size.y, 84.0)
	assert_gte(all_stats_btn.size.y, 84.0)
	assert_gte(skill_tree_btn.size.y, 84.0)

	var stat_badge: Control = detail.get_node("%AvailableStatPointsBadge") as Control
	var skill_badge: Control = detail.get_available_skill_points_badge()
	assert_true(stat_badge.visible)
	assert_true(skill_badge.visible)
	assert_eq(stat_badge.anchor_left, 1.0)
	assert_eq(stat_badge.anchor_top, 0.0)
	assert_eq(skill_badge.anchor_left, 1.0)
	assert_eq(skill_badge.anchor_top, 0.0)
	assert_gte(stat_badge.z_index, 2)
	assert_gte(skill_badge.z_index, 2)
	for loc: String in ["en", "de"]:
		TranslationServer.set_locale(loc)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_lte(detail.get_combined_minimum_size().x, 1050.0, "CharacterDetailView too wide in %s" % loc)
		assert_lte(detail.get_combined_minimum_size().y, 1550.0, "CharacterDetailView too tall in %s" % loc)
		assert_eq(compare_btn.text, TranslationServer.translate("CHARACTER_COMPARE"))
		assert_lte(all_stats_btn.get_global_rect().end.x, skill_tree_btn.get_global_rect().position.x + 0.5)
		assert_lt(stat_badge.position.y, 0.0)
		assert_gt(stat_badge.position.x + stat_badge.size.x, all_stats_btn.size.x)
		assert_lt(skill_badge.position.y, 0.0)
		assert_gt(skill_badge.position.x + skill_badge.size.x, skill_tree_btn.size.x)
		assert_lte(stat_badge.get_global_rect().end.x, skill_tree_btn.get_global_rect().position.x + 0.5)

		var stat_font: Font = all_stats_btn.get_theme_font(&"font")
		var stat_font_sz: int = all_stats_btn.get_theme_font_size(&"font_size")
		var stat_text_w: float = stat_font.get_string_size(tr(all_stats_btn.text), HORIZONTAL_ALIGNMENT_LEFT, -1, stat_font_sz).x
		var stat_text_right: float = all_stats_btn.size.x * 0.5 + stat_text_w * 0.5
		assert_lte(stat_text_right, stat_badge.position.x, "AllStatsButton label overlaps badge in %s (text_right=%s, badge_x=%s)" % [loc, str(stat_text_right), str(stat_badge.position.x)])

		var skill_font: Font = skill_tree_btn.get_theme_font(&"font")
		var skill_font_sz: int = skill_tree_btn.get_theme_font_size(&"font_size")
		var skill_text_w: float = skill_font.get_string_size(tr(skill_tree_btn.text), HORIZONTAL_ALIGNMENT_LEFT, -1, skill_font_sz).x
		var skill_text_right: float = skill_tree_btn.size.x * 0.5 + skill_text_w * 0.5
		assert_lte(skill_text_right, skill_badge.position.x, "SkillTreeButton label overlaps badge in %s (text_right=%s, badge_x=%s)" % [loc, str(skill_text_right), str(skill_badge.position.x)])

	# Clicking Compare with only 1 hero shows info toast and does not open picker.
	compare_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)
	assert_true(local_toasts.is_showing())
	assert_eq(local_toasts.get_active_message(), TranslationServer.translate("CHARACTER_COMPARE_NO_OTHERS"))

	TranslationServer.set_locale(prev_locale)


func test_compare_dialog_stack_flow_picker_defaults_and_back_returns_to_picker() -> void:
	var c_mage_a: Character = Character.new("c_m1", "Aria", ExpTable.get_xp_for_level(10), "", 0, "mage")
	var c_mage_b: Character = Character.new("c_m2", "Bryn", ExpTable.get_xp_for_level(1), "", 0, "mage")
	var c_knight: Character = Character.new("c_k1", "Karl", ExpTable.get_xp_for_level(1), "", 0, "knight")
	var team: Team = Team.new([
		Member.new(c_mage_a, true, 0),
		Member.new(c_mage_b, false, -1),
		Member.new(c_knight, true, 1),
	], "cmp_flow_team")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_toasts)

	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.set_services(local_dialogs, null, local_toasts)
	detail.set_team(team)
	detail.init(c_mage_a)
	local_dialogs.open(detail, true)
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)

	# Open picker from CharacterDetailView.
	detail.get_compare_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var picker: CharacterPickerDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterPickerDialogView
	assert_not_null(picker)
	assert_eq(picker.get_source_character(), c_mage_a)
	assert_eq(picker.get_class_filter_bar().get_selected_filter(), JobDefinition.FILTER_ALL)
	assert_eq(picker.get_roster_list_view().get_member_views().size(), 2)
	for mv: MemberView in picker.get_roster_list_view().get_member_views():
		assert_ne(mv.get_member().character.id, c_mage_a.id)
		assert_false(mv.are_hints_enabled())

	# Class filtering works on picker.
	picker.get_class_filter_bar().get_filter_button("mage").pressed.emit()
	await get_tree().process_frame
	assert_eq(picker.get_roster_list_view().get_member_views().size(), 1)
	assert_eq(picker.get_roster_list_view().get_member_views()[0].get_member().character.id, "c_m2")

	# Pick Bryn -> opens CharacterCompareView on top of picker.
	(picker.get_roster_list_view().get_member_views()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var compare_view: CharacterCompareView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterCompareView
	assert_not_null(compare_view)
	assert_eq(compare_view.get_first_card().get_display_character(), c_mage_a)
	assert_eq(compare_view.get_selected_card().get_display_character(), c_mage_b)
	assert_false(compare_view.is_base_level_one_mode())
	assert_false(compare_view.get_first_card().get_simple_stat_container().get_stat_view(StatEnums.Type.INTELLIGENCE).has_compare_baseline())
	assert_true(compare_view.get_selected_card().get_simple_stat_container().get_stat_view(StatEnums.Type.INTELLIGENCE).has_compare_baseline())

	# Back returns to picker (not directly to CharacterDetailView).
	local_dialogs.close_current()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var back_content: Node = local_dialogs.get_current_dialog().get_content_container().get_child(0)
	assert_eq(back_content, picker)

	# Reset filter to All, pick Karl -> opens new CharacterCompareView.
	picker.get_class_filter_bar().get_filter_button(JobDefinition.FILTER_ALL).pressed.emit()
	await get_tree().process_frame
	var karl_mv: MemberView = null
	for mv: MemberView in picker.get_roster_list_view().get_member_views():
		if mv.get_member().character.id == "c_k1":
			karl_mv = mv
			break
	assert_not_null(karl_mv)
	(karl_mv.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 3)
	var compare_view_2: CharacterCompareView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterCompareView
	assert_not_null(compare_view_2)
	assert_eq(compare_view_2.get_selected_card().get_display_character(), c_knight)

	# Close all clears stack cleanly.
	local_dialogs.close_all()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 0)


func test_compare_current_vs_base_level_one_toggle_and_stage_buff_consistency() -> void:
	var rare: Rarity = Rarity.get_default(ItemEnums.RarityType.RARE)
	var gear: Equipment = _make_test_equipment({StatEnums.Type.INTELLIGENCE: 8, StatEnums.Type.M_DAMAGE: 15}, "lv20_helm")
	var eq_group: EquipmentGroup = EquipmentGroup.new()
	eq_group.swap_or_add_equipment(gear)

	# Lv. 20 geared Rare Mage with low INT roll (-2), but lots of spent points & gear.
	var lv20_mage: Character = Character.new(
		"c_lv20",
		"Elder",
		ExpTable.get_xp_for_level(20),
		"",
		-1,
		"mage",
		null,
		eq_group,
		{StatEnums.Type.INTELLIGENCE: 15},
		[],
		{StatEnums.Type.INTELLIGENCE: -2},
		rare
	)
	# Lv. 1 naked Rare Mage with high INT roll (+3).
	var lv1_mage: Character = Character.new(
		"c_lv1",
		"Rookie",
		0,
		"",
		0,
		"mage",
		null,
		null,
		{},
		[],
		{StatEnums.Type.INTELLIGENCE: 3},
		rare
	)
	var prog: WorldMapProgress = _make_cleared_stage_progress()
	var acct: AccountState = AccountState.new(0, "cmp_acct")
	assert_almost_eq(prog.get_active_stage_buff_bonus(acct), 0.0, 0.0001, "Locked stage buff must be 0.0.")
	acct.unlock_library_node("lib_stage_cleared_buff")
	var buff_ratio: float = prog.get_active_stage_buff_bonus(acct)
	assert_gt(buff_ratio, 0.0, "Expected cleared stage with researched lib_stage_cleared_buff to grant active stage buff.")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)
	var compare_view: CharacterCompareView = CHARACTER_COMPARE_SCENE.instantiate() as CharacterCompareView
	compare_view.set_services(local_dialogs, prog, acct)
	compare_view.init(lv20_mage, lv1_mage)
	add_child_autofree(compare_view)
	await get_tree().process_frame

	var first_card: CharacterSummaryCardView = compare_view.get_first_card()
	var selected_card: CharacterSummaryCardView = compare_view.get_selected_card()
	var toggle_btn: CheckButton = compare_view.get_base_stats_toggle()
	var toggle_panel: Control = compare_view.get_node("ToggleBarPanel") as Control
	assert_lt(first_card.get_index(), selected_card.get_index())
	assert_lt(selected_card.get_index(), toggle_panel.get_index())
	assert_gte(toggle_panel.get_global_rect().position.y, selected_card.get_global_rect().end.y - 0.5)

	# Default OFF: Current stats WITH consistent Stage Buff on BOTH cards.
	assert_false(toggle_btn.button_pressed)
	var first_mdmg_view: StatView = first_card.get_simple_stat_container().get_stat_view(StatEnums.Type.M_DAMAGE)
	var sel_mdmg_view: StatView = selected_card.get_simple_stat_container().get_stat_view(StatEnums.Type.M_DAMAGE)
	var raw_first_mdmg: int = lv20_mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var raw_sel_mdmg: int = lv1_mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var buffed_first_mdmg: int = raw_first_mdmg + StatusEffectDefinition.compute_stage_buff_delta(StatEnums.Type.M_DAMAGE, raw_first_mdmg, buff_ratio)
	var buffed_sel_mdmg: int = raw_sel_mdmg + StatusEffectDefinition.compute_stage_buff_delta(StatEnums.Type.M_DAMAGE, raw_sel_mdmg, buff_ratio)
	assert_eq(first_mdmg_view.get_display_value(), buffed_first_mdmg)
	assert_eq(sel_mdmg_view.get_display_value(), buffed_sel_mdmg)
	assert_eq(sel_mdmg_view.get_compare_delta(), buffed_sel_mdmg - buffed_first_mdmg)
	assert_lt(sel_mdmg_view.get_compare_delta(), 0)
	assert_eq((sel_mdmg_view.get_node("%PreviewDelta") as Label).get_theme_color(&"font_color"), StatView.PREVIEW_NEGATIVE_COLOR)

	var sel_int_cur: StatView = selected_card.get_simple_stat_container().get_stat_view(StatEnums.Type.INTELLIGENCE)
	assert_lt(sel_int_cur.get_compare_delta(), 0)
	assert_eq(first_card.get_level_label().text, "Lv. 20")
	assert_eq(selected_card.get_level_label().text, "Lv. 1")

	# Toggle ON: Base Lv. 1 stats (with rolls + rarity, NO gear/spent/stage-buff) flip Rookie from red -> green!
	toggle_btn.button_pressed = true
	await get_tree().process_frame
	assert_true(compare_view.is_base_level_one_mode())
	assert_eq(first_card.get_level_label().text, "Lv. 20 -> Base Lv. 1")
	assert_eq(selected_card.get_level_label().text, "Base Lv. 1")
	assert_eq(first_card.get_level_label().get_theme_color(&"font_color"), CharacterSummaryCardView.BASE_LEVEL_COLOR)

	# Portrait visuals still reference real characters (so gear stays recognizable).
	var first_vis: CharacterVisuals = first_card.get_node("%CharacterVisuals") as CharacterVisuals
	assert_eq(first_vis.get_character(), lv20_mage)

	var first_mdmg_base_view: StatView = first_card.get_simple_stat_container().get_stat_view(StatEnums.Type.M_DAMAGE)
	var sel_mdmg_base_view: StatView = selected_card.get_simple_stat_container().get_stat_view(StatEnums.Type.M_DAMAGE)
	assert_false(first_mdmg_base_view.is_stage_buff_included())
	assert_false(sel_mdmg_base_view.is_stage_buff_included())
	var expected_first_base_mdmg: int = lv20_mage.create_base_level_one_snapshot().get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var expected_sel_base_mdmg: int = lv1_mage.create_base_level_one_snapshot().get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	assert_eq(first_mdmg_base_view.get_display_value(), expected_first_base_mdmg)
	assert_eq(sel_mdmg_base_view.get_display_value(), expected_sel_base_mdmg)
	assert_gt(sel_mdmg_base_view.get_compare_delta(), 0)
	assert_eq(sel_mdmg_base_view.get_compare_delta(), expected_sel_base_mdmg - expected_first_base_mdmg)
	assert_eq((sel_mdmg_base_view.get_node("%PreviewDelta") as Label).get_theme_color(&"font_color"), StatView.PREVIEW_POSITIVE_COLOR)

	# Tapping a stat in Base Lv. 1 mode opens StatContributionsView WITHOUT stage buff row.
	(sel_mdmg_base_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var contrib_view: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_not_null(contrib_view)
	assert_null(contrib_view.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))
	local_dialogs.close_all()
	await get_tree().process_frame


func test_compare_and_picker_layout_bounds_en_de_and_signal_cleanup() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var hero_a: Character = Character.new("c_lay_a", "Seraphina", ExpTable.get_xp_for_level(20), "", 0, "mage")
	var hero_b: Character = Character.new("c_lay_b", "Maximilian", ExpTable.get_xp_for_level(12), "", 0, "knight")
	var team: Team = Team.new([Member.new(hero_a, true, 0), Member.new(hero_b, false, -1)], "lay_team")
	var prog: WorldMapProgress = _make_cleared_stage_progress()

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1050.0, 1550.0)
	host.size = Vector2(1050.0, 1550.0)
	add_child_autofree(host)

	var compare_view: CharacterCompareView = CHARACTER_COMPARE_SCENE.instantiate() as CharacterCompareView
	compare_view.set_services(null, prog)
	compare_view.init(hero_a, hero_b)
	host.add_child(compare_view)

	var picker_view: CharacterPickerDialogView = CHARACTER_PICKER_SCENE.instantiate() as CharacterPickerDialogView
	picker_view.init(hero_a, team)
	host.add_child(picker_view)

	for loc: String in ["en", "de"]:
		TranslationServer.set_locale(loc)
		compare_view.set_base_level_one_mode(false)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_lte(compare_view.get_combined_minimum_size().x, 1050.0, "Compare view too wide in %s" % loc)
		assert_lte(compare_view.get_combined_minimum_size().y, 1550.0, "Compare view too tall in %s" % loc)
		assert_lte(picker_view.get_combined_minimum_size().x, 1050.0, "Picker view too wide in %s" % loc)
		assert_lte(picker_view.get_combined_minimum_size().y, 1550.0, "Picker view too tall in %s" % loc)
		compare_view.set_base_level_one_mode(true)
		await get_tree().process_frame
		assert_lte(compare_view.get_combined_minimum_size().y, 1550.0, "Compare view (Base Lv.1) too tall in %s" % loc)

	# Verify clean signal disconnects on _exit_tree.
	var toggle_btn: CheckButton = compare_view.get_base_stats_toggle()
	var roster_list: CharacterRosterListView = picker_view.get_roster_list_view()
	var filter_bar: ClassFilterBarView = picker_view.get_class_filter_bar()
	var member_view: MemberView = roster_list.get_member_views()[0]
	host.remove_child(compare_view)
	host.remove_child(picker_view)
	assert_false(toggle_btn.toggled.is_connected(Callable(compare_view, "_on_base_stats_toggled")))
	assert_false(prog.changed.is_connected(Callable(compare_view, "_on_world_progress_changed")))
	assert_false(roster_list.member_clicked.is_connected(Callable(picker_view, "_on_member_clicked")))
	assert_false(filter_bar.class_selected.is_connected(Callable(picker_view, "_on_class_filter_selected")))
	assert_false(member_view.clicked.is_connected(Callable(roster_list, "_on_member_clicked")))
	compare_view.queue_free()
	picker_view.queue_free()
	TranslationServer.set_locale(prev_locale)


func test_compare_disabled_from_loot_and_first_clear_previews() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	# 1. General / outcome loot via ItemGridView hides & disables Compare button.
	var loot_hero: Character = Character.new("c_loot_hero", "Nora", 0, "", 0, "ranger")
	var empty_items: Array[ItemStack] = []
	var empty_currencies: Array[CurrencyRewardEntry] = []
	var grid_view: ItemGridView = ITEM_GRID_SCENE.instantiate() as ItemGridView
	grid_view.set_dialog_service(local_dialogs)
	grid_view.init(empty_items, 1, "", null, false, [loot_hero], empty_currencies)
	add_child_autofree(grid_view)
	await get_tree().process_frame

	var loot_slots: Array[SlotButtonView] = grid_view.get_slots()
	assert_eq(loot_slots.size(), 1)
	loot_slots[0].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	var loot_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(loot_detail)
	assert_false(loot_detail.is_compare_enabled())
	assert_false(loot_detail.get_compare_button().visible)
	assert_true(loot_detail.get_compare_button().disabled)
	loot_detail.get_compare_button().pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 1)
	local_dialogs.close_all()
	await get_tree().process_frame

	# 2. First-clear reward preview in MapStagesDialogView (Stage 5) hides & disables Compare button.
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var progress: WorldMapProgress = WorldMapProgress.new({"map_whispering_woods": 4}, "map_whispering_woods", 5)
	var stages_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	stages_view.init("map_whispering_woods", progress, reg, local_dialogs, 5)
	local_dialogs.open(stages_view, false)
	await get_tree().process_frame

	var first_clear_slots: Array[SlotButtonView] = stages_view.get_first_clear_slots()
	assert_gte(first_clear_slots.size(), 2)
	first_clear_slots[1].pressed.emit()
	await get_tree().process_frame
	assert_eq(local_dialogs.get_stack_count(), 2)
	var fc_detail: CharacterDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CharacterDetailView
	assert_not_null(fc_detail)
	assert_false(fc_detail.is_compare_enabled())
	assert_false(fc_detail.get_compare_button().visible)
	assert_true(fc_detail.get_compare_button().disabled)
	local_dialogs.close_all()
	await get_tree().process_frame
