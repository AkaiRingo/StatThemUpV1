extends GutTest

## Unit tests for active class skills, status effects, icons, scaling, and EnemyDefinition TargetPreference.

const STATUS_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/status_effects_detail_view.tscn")


func test_all_4_classes_have_3_active_skills_with_icons_and_localization() -> void:
	assert_eq(SkillDefinition.all_hero_skills().size(), 12)
	assert_eq(SkillDefinition.all_enemy_skills().size(), 4)

	var prev_locale: String = TranslationServer.get_locale()
	for cid: String in ClassVisualProfile.KNOWN_CLASSES:
		var skills: Array[SkillDefinition] = SkillDefinition.get_skills_for_class(cid)
		assert_eq(skills.size(), 3, "Class '%s' should define 3 active skills." % cid)

		var ch: Character = Character.new("c_%s" % cid, cid.capitalize(), 100, "", 0, cid)
		var char_skills: Array[SkillDefinition] = ch.get_skills()
		assert_eq(char_skills.size(), 3)

		for i: int in range(3):
			var sk: SkillDefinition = skills[i]
			assert_eq(sk, char_skills[i])
			assert_eq(sk.class_id, cid)
			assert_eq(sk.slot_index, i)
			assert_gt(sk.mana_cost, 0)
			assert_gt(sk.cooldown_turns, 0)
			assert_false(sk.effects.is_empty())

			var tex: Texture2D = sk.get_icon_texture()
			assert_not_null(tex, "Missing skill icon at %s" % sk.icon_path)
			assert_eq(tex.get_size(), Vector2(24.0, 24.0))

			TranslationServer.set_locale("en")
			var en_name: String = sk.get_localized_name()
			var en_desc: String = sk.get_localized_description()
			assert_false(en_name.is_empty())
			assert_ne(en_name, sk.name_key)
			assert_false(en_desc.is_empty())
			assert_ne(en_desc, sk.description_key)

			TranslationServer.set_locale("de")
			var de_name: String = sk.get_localized_name()
			var de_desc: String = sk.get_localized_description()
			assert_false(de_name.is_empty())
			assert_ne(de_name, sk.name_key)
			assert_false(de_desc.is_empty())
			assert_ne(de_desc, sk.description_key)

	TranslationServer.set_locale(prev_locale)


func test_all_12_status_effects_localization_icons_and_instance_lifecycle() -> void:
	var defs: Array[StatusEffectDefinition] = StatusEffectDefinition.all_definitions()
	assert_eq(defs.size(), 12)

	var buff_count: int = 0
	var debuff_count: int = 0
	var prev_locale: String = TranslationServer.get_locale()
	for def_obj: StatusEffectDefinition in defs:
		if def_obj.is_debuff:
			debuff_count += 1
		else:
			buff_count += 1
		assert_eq(StatusEffectDefinition.get_by_id(def_obj.id), def_obj)
		assert_eq(StatusEffectDefinition.get_by_kind(def_obj.kind), def_obj)

		var tex: Texture2D = def_obj.get_icon_texture()
		assert_not_null(tex, "Missing status icon at %s" % def_obj.icon_path)
		assert_eq(tex.get_size(), Vector2(16.0, 16.0))

		TranslationServer.set_locale("en")
		assert_ne(def_obj.get_localized_name(), def_obj.name_key)
		assert_ne(def_obj.get_localized_description(), def_obj.description_key)
		TranslationServer.set_locale("de")
		assert_ne(def_obj.get_localized_name(), def_obj.name_key)
		assert_ne(def_obj.get_localized_description(), def_obj.description_key)
	TranslationServer.set_locale(prev_locale)

	assert_eq(buff_count, 6)
	assert_eq(debuff_count, 6)

	# Stackable burn DoT reaches max_stacks = 3 and refreshes duration
	var burn_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("burn")
	var burn_inst: StatusEffectInstance = StatusEffectInstance.new(burn_def, 2, 15)
	assert_eq(burn_inst.stacks, 1)
	burn_inst.refresh_or_stack(2, 18)
	burn_inst.refresh_or_stack(3, 20)
	burn_inst.refresh_or_stack(3, 25)
	assert_eq(burn_inst.stacks, 3)
	assert_eq(burn_inst.remaining_turns, 3)
	assert_eq(burn_inst.potency, 25)

	# Shield absorbs damage cleanly before expiring
	var shield_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("shield")
	var shield_inst: StatusEffectInstance = StatusEffectInstance.new(shield_def, 2, 100)
	assert_eq(shield_inst.absorb_shield(40), 0)
	assert_eq(shield_inst.potency, 60)
	assert_false(shield_inst.is_expired())
	assert_eq(shield_inst.absorb_shield(85), 25)
	assert_eq(shield_inst.potency, 0)
	assert_true(shield_inst.is_expired())

	# Haste stat delta calculation
	var haste_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("haste")
	var haste_inst: StatusEffectInstance = StatusEffectInstance.new(haste_def, 2, 0)
	assert_almost_eq(haste_inst.get_effective_stat_percent_delta(StatEnums.Type.INITIATIVE), 0.30, 0.001)
	assert_eq(haste_inst.get_effective_stat_flat_delta(StatEnums.Type.ATTACK_SPEED), 4)

	# Render serialized UI dict inside StatusEffectsDetailView
	var hero: Character = Character.new("h_status", "Kira", 100, "", 0, "cleric")
	var view: StatusEffectsDetailView = STATUS_DETAIL_SCENE.instantiate() as StatusEffectsDetailView
	add_child_autofree(view)
	view.init(hero, [burn_inst.to_ui_dict(), haste_inst.to_ui_dict()])
	await get_tree().process_frame
	assert_eq(view.get_effect_row_count(), 2)


func test_enemy_definitions_target_preferences_and_monotonic_scaling() -> void:
	var all_enemies: Array[EnemyDefinition] = EnemyDefinition.all_definitions()
	assert_eq(all_enemies.size(), 11)

	var prefs_covered: Dictionary = {}
	var boss_count: int = 0
	for enemy: EnemyDefinition in all_enemies:
		prefs_covered[int(enemy.target_preference)] = true
		if enemy.is_boss:
			boss_count += 1
			assert_false(enemy.get_skills().is_empty())
		var prev_locale: String = TranslationServer.get_locale()
		TranslationServer.set_locale("en")
		assert_ne(enemy.get_localized_name(), enemy.name_key)
		TranslationServer.set_locale("de")
		assert_ne(enemy.get_localized_name(), enemy.name_key)
		TranslationServer.set_locale(prev_locale)

	assert_eq(boss_count, 3)
	assert_eq(prefs_covered.size(), 6, "Catalog should cover all 6 TargetPreference modes.")

	var raider: EnemyDefinition = EnemyDefinition.get_by_id("goblin_raider")
	assert_not_null(raider)
	var s1: StatGroup = raider.build_scaled_stats(1, 1)
	var s10: StatGroup = raider.build_scaled_stats(1, 10)
	var t2_s1: StatGroup = raider.build_scaled_stats(2, 1)
	assert_gt(s10.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), s1.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())
	assert_gt(t2_s1.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), s1.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())
	assert_gt(raider.calculate_exp_reward(2, 10), raider.calculate_exp_reward(1, 1))
	assert_gt(raider.calculate_aurum_reward(2, 10), raider.calculate_aurum_reward(1, 1))
