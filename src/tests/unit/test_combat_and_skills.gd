extends GutTest

## Unit tests for active class skills, status effects, icons, scaling, and EnemyDefinition TargetPreference.

const STATUS_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/status_effects_detail_view.tscn")


func test_all_4_classes_have_3_active_skills_with_icons_and_localization() -> void:
	assert_eq(SkillDefinition.all_hero_skills().size(), 24)
	assert_eq(SkillDefinition.all_enemy_skills().size(), 13)

	var prev_locale: String = TranslationServer.get_locale()
	for cid: String in ClassVisualProfile.KNOWN_CLASSES:
		var skills: Array[SkillDefinition] = SkillDefinition.get_skills_for_class(cid)
		assert_eq(skills.size(), 6, "Class '%s' should define 6 active skills." % cid)

		var ch: Character = Character.new("c_%s" % cid, cid.capitalize(), 100, "", 0, cid)
		var char_skills: Array[SkillDefinition] = ch.get_skills()
		assert_eq(char_skills.size(), 0, "Fresh Lv. 1 character should start with 0 equipped skills.")

		for i: int in range(skills.size()):
			var sk: SkillDefinition = skills[i]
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
			var en_bbcode: String = sk.get_localized_bbcode_description()
			assert_false(en_name.is_empty())
			assert_ne(en_name, sk.name_key)
			assert_false(en_desc.is_empty())
			assert_ne(en_desc, sk.description_key)
			assert_false(en_desc.contains("{") or en_desc.contains("}"))
			assert_false(en_desc.contains("[url="))
			assert_false(en_bbcode.contains("{") or en_bbcode.contains("}"))

			TranslationServer.set_locale("de")
			var de_name: String = sk.get_localized_name()
			var de_desc: String = sk.get_localized_description()
			var de_bbcode: String = sk.get_localized_bbcode_description()
			assert_false(de_name.is_empty())
			assert_ne(de_name, sk.name_key)
			assert_false(de_desc.is_empty())
			assert_ne(de_desc, sk.description_key)
			assert_false(de_desc.contains("{") or de_desc.contains("}"))
			assert_false(de_desc.contains("[url="))
			assert_false(de_bbcode.contains("{") or de_bbcode.contains("}"))

	for enemy_sk: SkillDefinition in SkillDefinition.all_enemy_skills():
		for loc: String in ["en", "de"]:
			TranslationServer.set_locale(loc)
			var plain_e: String = enemy_sk.get_localized_description()
			var bbcode_e: String = enemy_sk.get_localized_bbcode_description()
			assert_false(plain_e.contains("{") or plain_e.contains("}") or plain_e.contains("[url="))
			assert_false(bbcode_e.contains("{") or bbcode_e.contains("}"))

	var aegis: SkillDefinition = SkillDefinition.get_by_id("cleric_radiant_aegis")
	assert_not_null(aegis)
	TranslationServer.set_locale("en")
	assert_true(aegis.get_localized_description().contains("20% HP Max"))
	assert_true(aegis.get_localized_bbcode_description().contains("[url=status:regen]"))
	assert_true(aegis.get_localized_bbcode_description().contains("[url=status:shield]"))
	TranslationServer.set_locale("de")
	assert_true(aegis.get_localized_description().contains("20% LP Max"))
	assert_true(aegis.get_localized_bbcode_description().contains("[url=status:regen]"))
	assert_true(aegis.get_localized_bbcode_description().contains("[url=status:shield]"))

	var shield_bash: SkillDefinition = SkillDefinition.get_by_id("knight_shield_bash")
	assert_not_null(shield_bash)
	TranslationServer.set_locale("en")
	assert_true(shield_bash.get_localized_description().contains("60%"))
	assert_true(shield_bash.get_localized_bbcode_description().contains("[url=status:stun]"))

	# Live owner calculation (Option A: "37 (115% M.Dmg)") & target HP% staying percentage-only
	var cleric: Character = Character.new("c_cleric_preview", "Lisa", 100, "", 1, "cleric")
	var cleric_m: int = cleric.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()
	var cleric_hp: int = cleric.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var sanctuary: SkillDefinition = SkillDefinition.get_by_id("cleric_sanctuary_light")
	var holy_mend: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var sanc_val: int = maxi(1, roundi(float(cleric_m) * 1.15))
	var mend_val: int = maxi(1, roundi(float(cleric_m) * 1.45))
	var aegis_val: int = maxi(1, roundi(float(cleric_hp) * 0.20))

	TranslationServer.set_locale("en")
	assert_true(sanctuary.get_localized_description(cleric).contains("%d (115%% M.Dmg)" % sanc_val))
	assert_true(holy_mend.get_localized_description(cleric).contains("%d (145%% M.Dmg) + 15%% HP Max" % mend_val))
	assert_true(aegis.get_localized_description(cleric).contains("%d Shield (20%% HP Max, 2 turns)" % aegis_val))
	TranslationServer.set_locale("de")
	assert_true(sanctuary.get_localized_description(cleric).contains("%d (115%% M.Sch)" % sanc_val))
	assert_true(aegis.get_localized_description(cleric).contains("%d Schild (20%% LP Max, 2 Runden)" % aegis_val))

	# Stat increases dynamically update skill damage calculations
	var mage: Character = Character.new("c_mage_preview", "Aria", 100, "", 5, "mage")
	var fireball: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var fb_before: int = maxi(1, roundi(float(mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()) * 1.50))
	TranslationServer.set_locale("en")
	assert_true(fireball.get_localized_description(mage).contains("%d (150%% M.Dmg)" % fb_before))
	assert_true(fireball.get_localized_bbcode_description(mage).contains("[color=%s]%d (150%% M.Dmg)[/color]" % [SkillDescriptionFormatter.VALUE_MAGIC_DAMAGE_HEX, fb_before]))
	var guard_strike: SkillDefinition = SkillDefinition.get_by_id("knight_guard_strike")
	var knight: Character = Character.new("c_knight_preview", "Bram", 100, "", 0, "knight")
	var gs_val: int = maxi(1, roundi(float(knight.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()) * 1.25))
	assert_true(guard_strike.get_localized_bbcode_description(knight).contains("[color=%s]%d (125%% P.Dmg)[/color]" % [SkillDescriptionFormatter.VALUE_PHYS_DAMAGE_HEX, gs_val]))
	var arcane_bolt: SkillDefinition = SkillDefinition.get_by_id("mage_arcane_bolt")
	var ab_val: int = maxi(1, roundi(float(mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()) * 1.30))
	assert_true(arcane_bolt.get_localized_bbcode_description(mage).contains("[color=%s]%d (130%% M.Dmg)[/color]" % [SkillDescriptionFormatter.VALUE_MAGIC_DAMAGE_HEX, ab_val]))
	TranslationServer.set_locale("de")
	assert_true(fireball.get_localized_description(mage).contains("%d (150%% M.Sch)" % fb_before))

	mage.progression.available_stat_points += 5
	assert_true(mage.spend_stat_point(StatEnums.Type.INTELLIGENCE, 5))
	var fb_after: int = maxi(1, roundi(float(mage.get_total_stats().get_by_type(StatEnums.Type.M_DAMAGE).get_value()) * 1.50))
	assert_gt(fb_after, fb_before)
	TranslationServer.set_locale("en")
	assert_true(fireball.get_localized_description(mage).contains("%d (150%% M.Dmg)" % fb_after))

	TranslationServer.set_locale(prev_locale)


func test_all_12_status_effects_localization_icons_and_instance_lifecycle() -> void:
	var defs: Array[StatusEffectDefinition] = StatusEffectDefinition.all_definitions()
	assert_eq(defs.size(), 14)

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

	var regen_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("regen")
	assert_not_null(regen_def)
	TranslationServer.set_locale("en")
	assert_true(regen_def.get_localized_description().contains("8%"))
	assert_true(regen_def.get_localized_description().contains("25%"))
	TranslationServer.set_locale("de")
	assert_true(regen_def.get_localized_description().contains("8%"))
	assert_true(regen_def.get_localized_description().contains("25%"))
	TranslationServer.set_locale(prev_locale)

	assert_eq(buff_count, 7)
	assert_eq(debuff_count, 7)

	# Permanent stage_buff does not expire on tick_duration() and exposes is_permanent in UI dict
	var stage_buff_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("stage_buff")
	assert_not_null(stage_buff_def)
	assert_true(stage_buff_def.is_permanent)
	assert_false(stage_buff_def.is_debuff)
	var stage_buff_inst: StatusEffectInstance = StatusEffectInstance.new(stage_buff_def, -1, 10, 1, "stage_buff", "")
	assert_true(stage_buff_inst.is_permanent())
	assert_false(stage_buff_inst.is_expired())
	stage_buff_inst.tick_duration()
	assert_false(stage_buff_inst.is_expired())
	var stage_buff_ui: Dictionary = stage_buff_inst.to_ui_dict()
	assert_true(bool(stage_buff_ui.get("is_permanent", false)))
	assert_eq(int(stage_buff_ui.get("potency", 0)), 10)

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
	assert_eq(all_enemies.size(), 21)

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

	assert_eq(boss_count, 7)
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
