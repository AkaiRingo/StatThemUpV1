extends GutTest

## Unit & UI tests for BattleOutcomeFx (Victory dopamine celebration overlay on BattleOutcomeDialogView).
## Verifies FX mounting, layout bounds, preserved EXP bar / HeroVisuals / label / slot contracts,
## level-up sigil pulse + hop + restore, jackpot classification, grand tier, AFK claim support,
## Defeat suppression, tap-to-skip without blocking buttons/auto-close, and zero orphan leaks.

const OUTCOME_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const OutcomeFxClass: GDScript = preload("res://scripts/ui/components/battle_outcome_fx.gd")


func _make_hero(id: String, name: String, level: int, extra_xp: int, rarity_type: ItemEnums.RarityType) -> Character:
	var xp: int = ExpTable.get_xp_for_level(level) + extra_xp
	return Character.new(id, name, xp, "", 0, "knight", null, null, {}, [], {}, Rarity.get_default(rarity_type))


func _make_armor_stack(rarity_type: ItemEnums.RarityType, stack_id: String) -> ItemStack:
	var helm_def: ArmorDefinition = ResourceLoader.load("res://data/items/eq_viking_helm.tres") as ArmorDefinition
	var armor: Armor = Armor.new(helm_def, Rarity.get_default(rarity_type), null, stack_id)
	return EquipmentStack.new(armor)


func _make_rune_stack(rarity_type: ItemEnums.RarityType, stack_id: String) -> ItemStack:
	var rune_def: RuneDefinition = ResourceLoader.load("res://data/items/rune_might.tres") as RuneDefinition
	var rune: RuneItem = RuneItem.new(rune_def, Rarity.get_default(rarity_type), stack_id)
	return ItemStack.new(rune, 1)


func _make_host() -> Control:
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1050.0, 1550.0)
	host.size = Vector2(1050.0, 1550.0)
	add_child_autofree(host)
	return host


func test_victory_celebration_mounts_fx_preserves_bounds_and_exp_bar_contract() -> void:
	var host: Control = _make_host()
	var ch: Character = _make_hero("fx_h1", "Mona", 10, 180, ItemEnums.RarityType.RARE)
	var exp_before: int = ExpTable.get_xp_for_level(10) + 40
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 3,
		"exp_awarded": 140,
		"aurum_awarded": 85,
		"granted_stacks": [_make_armor_stack(ItemEnums.RarityType.COMMON, "c_helm")],
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, [{
		"character": ch,
		"exp_gained": 140,
		"exp_before": exp_before,
		"level_before": 10,
		"level_after": 10,
		"skill_exp_gained": 20,
		"skill_deltas": [],
	}])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	assert_not_null(fx)
	var backdrop: Control = fx.get_backdrop_layer()
	assert_not_null(backdrop)
	assert_eq(backdrop.get_index(), 0)
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(fx.get_index(), outcome_view.get_child_count() - 1)
	assert_eq(fx.z_index, 2)
	assert_eq(fx.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(fx.find_children("*", "Label", true, false).size(), 0)
	assert_eq(backdrop.find_children("*", "Label", true, false).size(), 0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)

	assert_true(outcome_view.is_celebration_playing())
	assert_eq(fx.get_play_count(), 1)
	assert_eq(fx.get_last_tier(), "standard")
	assert_eq(fx.get_exp_sweep_count(), 1)
	assert_eq(fx.get_level_up_hero_count(), 0)
	assert_eq(fx.get_jackpot_slot_count(), 0)
	assert_eq(fx.get_active_particle_count(), 0)
	assert_false(fx.has_persistent_visuals())

	# Victory title label stays completely untouched (no punch, glow, or color flash)
	var title_lbl: Label = outcome_view.get_node("%OutcomeTitleLabel") as Label
	assert_eq(title_lbl.scale, Vector2.ONE)
	assert_eq(title_lbl.modulate, Color.WHITE)

	# EXP DeltaProgressBar contract remains untouched during celebration
	var row0: PanelContainer = outcome_view.get_hero_rows()[0]
	var exp_progress: ExpProgressView = row0.find_child("HeroExpProgress", true, false) as ExpProgressView
	var exp_bar: DeltaProgressBar = exp_progress.get_exp_progress_bar()
	assert_eq(exp_bar.value, float(ch.progression.experience))
	assert_true(exp_bar.is_delta_visible())
	assert_eq(exp_bar.get_delta_mode(), DeltaProgressBar.DeltaMode.GAIN_HIGHLIGHT)
	assert_eq(exp_bar.get_delta_from(), float(exp_before))
	assert_eq(exp_bar.get_delta_to(), float(ch.progression.experience))

	# Visual EXP bar mask starts at from_ratio (before HERO_START_DELAY_SEC) and grows forward
	var expected_from_ratio: float = clampf((float(exp_before) - exp_bar.min_value) / maxf(0.001, exp_bar.max_value - exp_bar.min_value), 0.0, 1.0)
	assert_almost_eq(fx.get_exp_bar_visual_ratio(0), expected_from_ratio, 0.005)

	# Mid-celebration title stays untouched while EXP bar visibly grows
	await get_tree().create_timer(0.30).timeout
	assert_eq(title_lbl.scale, Vector2.ONE)
	assert_eq(title_lbl.modulate, Color.WHITE)
	assert_gt(fx.get_exp_bar_visual_ratio(0), expected_from_ratio)

	# Wait for full natural completion and verify exact resting state
	await get_tree().create_timer(fx.get_celebration_duration() + 0.15).timeout
	assert_false(outcome_view.is_celebration_playing())
	assert_eq(fx.get_exp_bar_visual_ratio(0), -1.0)
	assert_eq(title_lbl.scale, Vector2.ONE)
	assert_eq(title_lbl.modulate, Color.WHITE)
	for slot_btn: SlotButtonView in outcome_view.get_loot_grid().get_slots():
		assert_eq(slot_btn.scale, Vector2.ONE)
		assert_eq(slot_btn.modulate, Color.WHITE)


func test_level_up_hero_pulses_sigil_hops_visuals_and_restores_cleanly() -> void:
	var host: Control = _make_host()
	var ch: Character = _make_hero("fx_lu", "Bram", 11, 50, ItemEnums.RarityType.EPIC)
	var exp_before: int = ExpTable.get_xp_for_level(10) + 20
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 4,
		"exp_awarded": 350,
		"aurum_awarded": 120,
		"granted_stacks": [],
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, [{
		"character": ch,
		"exp_gained": 350,
		"exp_before": exp_before,
		"level_before": 10,
		"level_after": 11,
		"skill_exp_gained": 40,
		"skill_deltas": [],
	}])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	assert_eq(fx.get_level_up_hero_count(), 1)
	assert_eq(fx.get_exp_sweep_count(), 2)

	var row0: PanelContainer = outcome_view.get_hero_rows()[0]
	var backdrop_rect: ColorRect = row0.find_child("MagicCircleBackdrop", true, false) as ColorRect
	var mat: ShaderMaterial = backdrop_rect.material as ShaderMaterial
	var visuals: CharacterVisuals = row0.find_child("HeroVisuals", true, false) as CharacterVisuals
	assert_not_null(mat)
	assert_not_null(visuals)
	assert_false(visuals.auto_play)
	var orig_top: float = visuals.offset_top
	var orig_bottom: float = visuals.offset_bottom
	var lvl_up_lbl: Label = row0.find_child("LevelUpLabel", true, false) as Label
	assert_not_null(lvl_up_lbl)
	assert_lt(lvl_up_lbl.modulate.a, 0.05, "LEVEL UP! must stay hidden until bar hits 100%.")
	assert_lt(fx.get_exp_bar_visual_ratio(0), 0.99)

	# Hero 0 level-up impact fires at 0.16 + 0.30 = 0.46s; check peak at ~0.52s
	await get_tree().create_timer(0.52).timeout
	var mid_scale: float = float(mat.get_shader_parameter(&"sigil_scale"))
	var mid_intensity: float = float(mat.get_shader_parameter(&"sigil_intensity"))
	var mid_top: float = visuals.offset_top
	assert_true(mid_scale > 1.01 or mid_intensity > 1.05, "Expected sigil shader pulse during level-up impact.")
	assert_lt(mid_top, orig_top, "Expected HeroVisuals celebration hop offset during level-up impact.")
	assert_gt(lvl_up_lbl.modulate.a, 0.5, "LEVEL UP! should appear once bar hits 100%.")
	assert_false(visuals.auto_play)

	# skip_celebration() immediately restores exact offsets, label modulate, bar mask, and shader uniforms
	outcome_view.skip_celebration()
	assert_false(outcome_view.is_celebration_playing())
	assert_eq(lvl_up_lbl.modulate, Color.WHITE)
	assert_eq(fx.get_exp_bar_visual_ratio(0), -1.0)
	assert_almost_eq(float(mat.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	assert_almost_eq(float(mat.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(visuals.offset_top, orig_top, 0.001)
	assert_almost_eq(visuals.offset_bottom, orig_bottom, 0.001)

	# Re-trigger and verify natural completion restores cleanly too
	outcome_view.init(victory_res, [{
		"character": ch,
		"exp_gained": 350,
		"exp_before": exp_before,
		"level_before": 10,
		"level_after": 11,
		"skill_exp_gained": 40,
		"skill_deltas": [],
	}])
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(fx.get_celebration_duration() + 0.25).timeout
	assert_false(outcome_view.is_celebration_playing())
	var row0_after: PanelContainer = outcome_view.get_hero_rows()[0]
	var bd_after: ColorRect = row0_after.find_child("MagicCircleBackdrop", true, false) as ColorRect
	var mat_after: ShaderMaterial = bd_after.material as ShaderMaterial
	var vis_after: CharacterVisuals = row0_after.find_child("HeroVisuals", true, false) as CharacterVisuals
	assert_almost_eq(float(mat_after.get_shader_parameter(&"sigil_scale")), 1.0, 0.001)
	assert_almost_eq(float(mat_after.get_shader_parameter(&"sigil_intensity")), 1.0, 0.001)
	assert_almost_eq(vis_after.offset_top, orig_top, 0.001)
	assert_almost_eq(vis_after.offset_bottom, orig_bottom, 0.001)


func test_jackpot_classification_grand_tier_and_afk_celebration() -> void:
	var host: Control = _make_host()
	var ch: Character = _make_hero("fx_hero", "Kristina", 8, 20, ItemEnums.RarityType.MYTHIC)
	var recruit: Character = _make_hero("fx_rec", "Anna", 1, 0, ItemEnums.RarityType.EPIC)
	var epic_stack: ItemStack = _make_armor_stack(ItemEnums.RarityType.EPIC, "j_epic")
	var leg_stack: ItemStack = _make_armor_stack(ItemEnums.RarityType.LEGENDARY, "j_leg")
	var myth_stack: ItemStack = _make_armor_stack(ItemEnums.RarityType.MYTHIC, "j_myth")
	var new_rune_stack: ItemStack = _make_rune_stack(ItemEnums.RarityType.COMMON, "j_rune")

	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 5,
		"exp_awarded": 100,
		"aurum_awarded": 200,
		"granted_stacks": [epic_stack, leg_stack, myth_stack, new_rune_stack],
		"recruited_characters": [recruit],
		"newly_discovered_rune_ids": ["rune_might"],
		"was_first_clear": true,
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, [{
		"character": ch,
		"exp_gained": 100,
		"exp_before": ExpTable.get_xp_for_level(8),
		"level_before": 8,
		"level_after": 8,
	}])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	assert_eq(fx.get_last_tier(), "grand")
	# Epic + Legendary + Mythic + newly discovered Rune + recruited Character = 5 jackpots
	assert_eq(fx.get_jackpot_slot_count(), 5)
	assert_true(fx.has_persistent_visuals())

	# AFK claim also celebrates cleanly
	var afk_res: AfkClaimResult = AfkClaimResult.new({
		"victories_claimed": 4,
		"map_id": "map_whispering_woods",
		"stage_number": 2,
		"total_afk_seconds": 3600,
		"exp_awarded": 500,
		"aurum_awarded": 400,
		"granted_stacks": [_make_armor_stack(ItemEnums.RarityType.LEGENDARY, "afk_leg")],
	})
	outcome_view.init_afk_claim(afk_res, [{
		"character": ch,
		"exp_gained": 500,
		"exp_before": ExpTable.get_xp_for_level(8),
		"level_before": 8,
		"level_after": 8,
	}])
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(outcome_view.is_celebration_playing())
	assert_eq(fx.get_last_tier(), "grand")
	assert_eq(fx.get_jackpot_slot_count(), 1)
	assert_true(fx.has_persistent_visuals())


func test_defeat_suppresses_celebration_completely() -> void:
	var host: Control = _make_host()
	var defeat_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.DEFEAT,
		"map_id": "map_whispering_woods",
		"stage_number": 5,
		"timed_out": false,
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(defeat_res, [])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	assert_not_null(fx)
	assert_false(outcome_view.is_celebration_playing())
	assert_eq(fx.get_play_count(), 0)
	assert_false(fx.has_persistent_visuals())

	var timeout_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.DEFEAT,
		"map_id": "map_whispering_woods",
		"stage_number": 5,
		"timed_out": true,
	})
	outcome_view.init(timeout_res, [])
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(outcome_view.is_celebration_playing())
	assert_eq(fx.get_play_count(), 0)
	assert_false(fx.has_persistent_visuals())


func test_tap_to_skip_snaps_final_state_preserves_shimmer_and_does_not_block_buttons_or_auto_close() -> void:
	var host: Control = _make_host()
	var ch: Character = _make_hero("fx_skip", "Mona", 5, 10, ItemEnums.RarityType.RARE)
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 2,
		"exp_awarded": 100,
		"aurum_awarded": 50,
		"granted_stacks": [_make_armor_stack(ItemEnums.RarityType.EPIC, "skip_epic")],
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, [{
		"character": ch,
		"exp_gained": 100,
		"exp_before": ExpTable.get_xp_for_level(5),
		"level_before": 5,
		"level_after": 5,
	}])
	outcome_view.enable_auto_close(5.0)
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	assert_true(outcome_view.is_celebration_playing())

	var tap_event: InputEventMouseButton = InputEventMouseButton.new()
	tap_event.button_index = MOUSE_BUTTON_LEFT
	tap_event.pressed = true
	tap_event.position = outcome_view.global_position + outcome_view.size * 0.5
	outcome_view._input(tap_event)

	assert_false(outcome_view.is_celebration_playing())
	assert_true(fx.has_persistent_visuals())
	for slot_btn: SlotButtonView in outcome_view.get_loot_grid().get_slots():
		assert_eq(slot_btn.scale, Vector2.ONE)
		assert_eq(slot_btn.modulate, Color.WHITE)

	# Auto-close countdown continues unaffected
	var rem_before: float = outcome_view.get_auto_close_remaining()
	outcome_view._process(0.5)
	assert_true(outcome_view.is_auto_close_active())
	assert_almost_eq(outcome_view.get_auto_close_remaining(), rem_before - 0.5, 0.01)

	# Confirm button still emits confirmed cleanly
	var confirmed_count: Array[int] = [0]
	outcome_view.confirmed.connect(func() -> void: confirmed_count[0] += 1)
	outcome_view.get_confirm_button().pressed.emit()
	assert_eq(confirmed_count[0], 1)


func test_rapid_reinit_translation_change_and_exit_tree_leave_no_orphans() -> void:
	var host: Control = _make_host()
	var ch: Character = _make_hero("fx_reinit", "Anna", 4, 25, ItemEnums.RarityType.UNCOMMON)
	var vic_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 1,
		"exp_awarded": 50,
		"aurum_awarded": 25,
		"granted_stacks": [_make_armor_stack(ItemEnums.RarityType.MYTHIC, "re_myth")],
	})
	var def_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.DEFEAT,
		"map_id": "map_whispering_woods",
		"stage_number": 1,
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	var orphans_before: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	host.add_child(outcome_view)
	outcome_view.init(vic_res, [{"character": ch, "exp_gained": 50, "exp_before": ExpTable.get_xp_for_level(4), "level_before": 4, "level_after": 4}])
	outcome_view.init(def_res, [])
	outcome_view.init(vic_res, [{"character": ch, "exp_gained": 50, "exp_before": ExpTable.get_xp_for_level(4), "level_before": 4, "level_after": 4}])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	var plays_before_tr: int = fx.get_play_count()
	assert_eq(plays_before_tr, 1)

	outcome_view.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fx.get_play_count(), plays_before_tr)

	host.remove_child(outcome_view)
	outcome_view.free()
	await get_tree().process_frame
	var orphans_after: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	assert_lte(orphans_after, orphans_before)


func test_hero_exp_cascades_top_to_bottom_before_loot_pops_in() -> void:
	var host: Control = _make_host()
	var h0: Character = _make_hero("seq_h0", "John", 8, 120, ItemEnums.RarityType.RARE)
	var h1: Character = _make_hero("seq_h1", "Mona", 9, 40, ItemEnums.RarityType.EPIC)
	var h2: Character = _make_hero("seq_h2", "Anna", 7, 160, ItemEnums.RarityType.COMMON)
	var victory_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 4,
		"exp_awarded": 200,
		"aurum_awarded": 120,
		"granted_stacks": [_make_armor_stack(ItemEnums.RarityType.EPIC, "seq_epic")],
	})
	var outcome_view: BattleOutcomeDialogView = OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(victory_res, [
		{
			"character": h0,
			"exp_gained": 100,
			"exp_before": ExpTable.get_xp_for_level(8) + 20,
			"level_before": 8,
			"level_after": 8,
		},
		{
			"character": h1,
			"exp_gained": 250,
			"exp_before": ExpTable.get_xp_for_level(8) + 50,
			"level_before": 8,
			"level_after": 9,
		},
		{
			"character": h2,
			"exp_gained": 100,
			"exp_before": ExpTable.get_xp_for_level(7) + 60,
			"level_before": 7,
			"level_after": 7,
		},
	])
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: OutcomeFxClass = outcome_view.get_outcome_fx()
	var starts: Array[float] = fx.get_hero_sweep_start_times()
	assert_eq(starts.size(), 3)
	assert_lt(starts[0], starts[1])
	assert_lt(starts[1], starts[2])
	assert_gt(fx.get_loot_start_time(), fx.get_exp_phase_end_time())

	# During Hero EXP cascade (t = 0.25s), Row 0 fills while Row 2 & all loot slots wait cleanly
	var bar0: DeltaProgressBar = (outcome_view.get_hero_rows()[0].find_child("HeroExpProgress", true, false) as ExpProgressView).get_exp_progress_bar()
	var bar2: DeltaProgressBar = (outcome_view.get_hero_rows()[2].find_child("HeroExpProgress", true, false) as ExpProgressView).get_exp_progress_bar()
	var h0_from: float = clampf((bar0.get_delta_from() - bar0.min_value) / maxf(0.001, bar0.max_value - bar0.min_value), 0.0, 1.0)
	var h2_from: float = clampf((bar2.get_delta_from() - bar2.min_value) / maxf(0.001, bar2.max_value - bar2.min_value), 0.0, 1.0)
	await get_tree().create_timer(0.25).timeout
	assert_gt(fx.get_exp_bar_visual_ratio(0), h0_from)
	assert_almost_eq(fx.get_exp_bar_visual_ratio(2), h2_from, 0.005)
	for slot_btn: SlotButtonView in outcome_view.get_loot_grid().get_slots():
		assert_lt(slot_btn.modulate.a, 0.05, "Loot slots must wait until Hero EXP cascade finishes.")

	# Wait for full natural completion (both Phase A and Phase B)
	await get_tree().create_timer(fx.get_celebration_duration() + 0.15).timeout
	assert_false(outcome_view.is_celebration_playing())
	for slot_btn: SlotButtonView in outcome_view.get_loot_grid().get_slots():
		assert_eq(slot_btn.scale, Vector2.ONE)
		assert_eq(slot_btn.modulate, Color.WHITE)
	assert_true(fx.has_persistent_visuals())
