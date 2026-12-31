extends GutTest

## Unit & integration tests for Milestone 2: Runes, skill-tag compatibility, socketing/unsocketing/replacing,
## combat & description effects, stage-exclusive rune drops & discovery, SQLite v12->v13 migration,
## InventoryFilterDialogView, SkillDetailView socketing UI, MapStagesDialogView/DropChancesDialogView,
## and BattleOutcomeDialogView discovery indicator.

const INVENTORY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const MAP_STAGES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const BATTLE_OUTCOME_SCENE: PackedScene = preload("res://scenes/ui/dialogs/battle_outcome_dialog_view.tscn")
const TEST_DB: String = "user://test_runes_and_filter_m2.db"

const STARTER_RUNE_IDS: Array[String] = [
	"rune_might",
	"rune_blessing",
	"rune_bulwark",
	"rune_precision",
	"rune_focus",
	"rune_haste",
	"rune_ember",
	"rune_venom",
	"rune_frost",
	"rune_sunder",
	"rune_duration",
	"rune_purity",
	"rune_vampire",
	"rune_chain",
]


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)
	GameConfiguration.reset_active()
	SkillModifierResolver.clear_cache()
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	SkillModifierResolver.clear_cache()
	DatabaseService.remove_database_files(TEST_DB)
	await get_tree().process_frame


func _make_registry() -> ItemRegistry:
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _make_rune(reg: ItemRegistry, rune_id: String, rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON) -> RuneItem:
	return reg.create_item_from_record(GameConfig.generate_id(), rune_id, rarity_type, {}) as RuneItem


func test_all_14_starter_runes_catalog_stacking_localization_and_scrapping() -> void:
	var reg: ItemRegistry = _make_registry()
	var inv: Inventory = Inventory.new(10, Wallet.new(0), [], "inv_runes_m2")

	for rid: String in STARTER_RUNE_IDS:
		assert_true(reg.has_definition(rid), "Missing rune definition: %s" % rid)
		var rdef: RuneDefinition = reg.get_definition(rid) as RuneDefinition
		assert_not_null(rdef, "%s must load as RuneDefinition" % rid)
		assert_eq(rdef.category, ItemEnums.ItemCategory.RUNE)
		assert_true(rdef.is_stackable())
		assert_not_null(rdef.get_thumbnail(), "Missing icon for %s" % rid)
		assert_eq(rdef.get_thumbnail().get_size(), Vector2(24, 24))
		assert_not_null(rdef.scrap_profile, "Missing scrap profile for %s" % rid)
		TranslationServer.set_locale("en")
		assert_false(rdef.get_localized_name().is_empty())
		assert_false(rdef.get_localized_effect_summary(ItemEnums.RarityType.COMMON).is_empty())
		TranslationServer.set_locale("de")
		assert_false(rdef.get_localized_name().is_empty())
		assert_false(rdef.get_localized_effect_summary(ItemEnums.RarityType.MYTHIC).is_empty())
	TranslationServer.set_locale("en")

	# Same (rune_id, rarity_type) stacks together; different rarity opens separate stack
	var might_c1: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON)
	var might_c2: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON)
	var might_r: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.RARE)
	assert_true(inv.try_add_item(ItemQuantityPair.new(might_c1, 2)).is_success)
	assert_true(inv.try_add_item(ItemQuantityPair.new(might_c2, 1)).is_success)
	assert_true(inv.try_add_item(ItemQuantityPair.new(might_r, 1)).is_success)
	assert_eq(inv.stacks.size(), 2)
	assert_eq(inv.stacks[0].quantity, 3)
	assert_eq(inv.stacks[1].quantity, 1)

	# Scrapping 1 rune from a stack of 3 consumes 1 and yields iron scrap
	assert_true(Inventory.is_stack_scrappable(inv.stacks[0]))
	var one_might_stack: ItemStack = ItemStack.new(might_c1, 1)
	assert_true(inv.try_scrap_stacks([one_might_stack]).is_success)
	assert_eq(inv.stacks[0].quantity, 2)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron_scrap" and s.quantity == 1))

	# Batch scrapping remaining stack of 2 common runes yields 2 iron scrap (total 3)
	assert_true(inv.try_scrap_stacks([inv.stacks[0]]).is_success)
	assert_true(inv.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron_scrap" and s.quantity == 3))


func test_skill_tags_compatibility_duplicate_prevention_and_inventory_safety() -> void:
	var reg: ItemRegistry = _make_registry()
	var fireball: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var frost_nova: SkillDefinition = SkillDefinition.get_by_id("mage_frost_nova")
	var holy_mend: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var radiant_aegis: SkillDefinition = SkillDefinition.get_by_id("cleric_radiant_aegis")
	var wind_stride: SkillDefinition = SkillDefinition.get_by_id("ranger_wind_stride")

	var fb_tags: Array[String] = SkillModifierResolver.get_skill_tags(fireball)
	assert_true(fb_tags.has(SkillModifierResolver.TAG_DAMAGE))
	assert_true(fb_tags.has(SkillModifierResolver.TAG_SINGLE_TARGET))
	assert_true(fb_tags.has(SkillModifierResolver.TAG_DEBUFF))
	assert_true(fb_tags.has(SkillModifierResolver.TAG_COOLDOWN_2_PLUS))
	assert_false(fb_tags.has(SkillModifierResolver.TAG_HEAL))

	var fn_tags: Array[String] = SkillModifierResolver.get_skill_tags(frost_nova)
	assert_true(fn_tags.has(SkillModifierResolver.TAG_AOE))
	assert_false(fn_tags.has(SkillModifierResolver.TAG_SINGLE_TARGET))

	var hm_tags: Array[String] = SkillModifierResolver.get_skill_tags(holy_mend)
	assert_true(hm_tags.has(SkillModifierResolver.TAG_HEAL))
	assert_true(hm_tags.has(SkillModifierResolver.TAG_ALLY))

	var ra_tags: Array[String] = SkillModifierResolver.get_skill_tags(radiant_aegis)
	assert_true(ra_tags.has(SkillModifierResolver.TAG_SHIELD))
	assert_true(ra_tags.has(SkillModifierResolver.TAG_ALLY))
	assert_true(ra_tags.has(SkillModifierResolver.TAG_BUFF))

	var ws_tags: Array[String] = SkillModifierResolver.get_skill_tags(wind_stride)
	assert_true(ws_tags.has(SkillModifierResolver.TAG_BUFF))
	assert_true(ws_tags.has(SkillModifierResolver.TAG_ALLY))

	# Chain requires DAMAGE + SINGLE_TARGET (AND)
	var chain_def: RuneDefinition = reg.get_definition("rune_chain") as RuneDefinition
	assert_true(SkillModifierResolver.can_socket_rune(fireball, chain_def, {}, 0).is_success)
	assert_true(SkillModifierResolver.can_socket_rune(frost_nova, chain_def, {}, 0).is_failure())

	# Purity requires HEAL / ALLY (OR)
	var purity_def: RuneDefinition = reg.get_definition("rune_purity") as RuneDefinition
	assert_true(SkillModifierResolver.can_socket_rune(holy_mend, purity_def, {}, 0).is_success)
	assert_true(SkillModifierResolver.can_socket_rune(wind_stride, purity_def, {}, 0).is_success)
	assert_true(SkillModifierResolver.can_socket_rune(fireball, purity_def, {}, 0).is_failure())

	# Duration requires BUFF / DEBUFF / SHIELD (OR)
	var duration_def: RuneDefinition = reg.get_definition("rune_duration") as RuneDefinition
	assert_true(SkillModifierResolver.can_socket_rune(fireball, duration_def, {}, 0).is_success)
	assert_true(SkillModifierResolver.can_socket_rune(radiant_aegis, duration_def, {}, 0).is_success)
	assert_true(SkillModifierResolver.can_socket_rune(holy_mend, duration_def, {}, 0).is_failure())

	# CharacterRuneController socketing, locked-slot guard, duplicate guard, replace, full-inventory rollback
	var mage: Character = Character.new("rc_mage", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 3000}) # Lv 5 -> 2 slots unlocked
	var inv: Inventory = Inventory.new(2, Wallet.new(0), [], "inv_rc")
	var ctrl: CharacterRuneController = CharacterRuneController.new(inv, reg)

	var might_c: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.COMMON)
	var might_r: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.RARE)
	var blessing_c: RuneItem = _make_rune(reg, "rune_blessing", ItemEnums.RarityType.COMMON)
	var focus_c: RuneItem = _make_rune(reg, "rune_focus", ItemEnums.RarityType.COMMON)
	inv.try_add_item(ItemQuantityPair.new(might_c, 1))
	inv.try_add_item(ItemQuantityPair.new(might_r, 1))

	# Locked slot 2 (requires Lv 8) must fail
	assert_true(ctrl.socket_rune(mage, "mage_fireball", 2, might_c).is_failure())
	# Incompatible rune must fail
	inv.try_remove_item(ItemQuantityPair.new(might_r, 1))
	inv.try_add_item(ItemQuantityPair.new(blessing_c, 1))
	assert_true(ctrl.socket_rune(mage, "mage_fireball", 0, blessing_c).is_failure())
	inv.try_remove_item(ItemQuantityPair.new(blessing_c, 1))
	inv.try_add_item(ItemQuantityPair.new(might_r, 1))

	# Socket Common Might into slot 0 -> succeeds and removes from inventory
	assert_true(ctrl.socket_rune(mage, "mage_fireball", 0, might_c).is_success)
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 1)
	assert_eq(inv.stacks.size(), 1)

	# Duplicate Might in slot 1 must fail
	var dup_res: DomainResult = ctrl.socket_rune(mage, "mage_fireball", 1, might_r)
	assert_true(dup_res.is_failure())
	assert_eq(dup_res.error_code, SkillModifierResolver.ERROR_DUPLICATE_RUNE)

	# Replacing slot 0 with Rare Might succeeds even though same rune type!
	assert_true(ctrl.replace_rune(mage, "mage_fireball", 0, might_r).is_success)
	assert_eq(int(mage.get_socketed_rune("mage_fireball", 0)["rarity_type"]), int(ItemEnums.RarityType.RARE))
	assert_eq(inv.stacks.size(), 1)
	assert_eq(int(inv.stacks[0].item.rarity.rarity_type), int(ItemEnums.RarityType.COMMON))

	# Fill inventory completely with distinct items -> unsocketing must fail WITHOUT losing the rune
	inv.try_add_item(ItemQuantityPair.new(focus_c, 1))
	# Inventory has 2/2 slots: Common Might and Common Focus. Socketed is Rare Might (no existing stack).
	var full_res: DomainResult = ctrl.unsocket_rune(mage, "mage_fireball", 0)
	assert_true(full_res.is_failure())
	assert_eq(full_res.error_code, ItemContainer.ERROR_CONTAINER_FULL)
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 1)


func test_combat_engine_and_description_formatter_rune_effects() -> void:
	var reg: ItemRegistry = _make_registry()
	var fireball: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var holy_mend: SkillDefinition = SkillDefinition.get_by_id("cleric_holy_mend")
	var iron_bastion: SkillDefinition = SkillDefinition.get_by_id("knight_iron_bastion")
	var wind_stride: SkillDefinition = SkillDefinition.get_by_id("ranger_wind_stride")
	var shield_bash: SkillDefinition = SkillDefinition.get_by_id("knight_shield_bash")

	var enc_multi: StageEncounter = StageEncounter.new({
		"map_id": "rune_combat_test",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [
			EnemyDefinition.get_by_id("obsidian_sentinel"),
			EnemyDefinition.get_by_id("obsidian_sentinel"),
		],
		"recommended_level": 1,
	})

	# 1. Damage %, Focus mana reduction, Haste cooldown reduction (+ mana surcharge), Vampire lifesteal, Chain splash
	var mage_base: Character = Character.new("m_base", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 17000})
	var mage_runed: Character = Character.new("m_runed", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 17000})
	mage_base.get_total_stats().get_by_type(StatEnums.Type.CRIT_CHANCE).subtract(999, StatEnums.ModifierCategory.BUFF)
	mage_runed.get_total_stats().get_by_type(StatEnums.Type.CRIT_CHANCE).subtract(999, StatEnums.ModifierCategory.BUFF)
	assert_true(mage_runed.set_socketed_rune("mage_fireball", 0, reg.get_definition("rune_might") as RuneDefinition, ItemEnums.RarityType.MYTHIC).is_success) # +35% dmg
	assert_true(mage_runed.set_socketed_rune("mage_fireball", 1, reg.get_definition("rune_vampire") as RuneDefinition, ItemEnums.RarityType.MYTHIC).is_success) # 20% lifesteal
	assert_true(mage_runed.set_socketed_rune("mage_fireball", 2, reg.get_definition("rune_chain") as RuneDefinition, ItemEnums.RarityType.MYTHIC).is_success) # +1 target 55%

	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 42
	var eng_base: CombatEngine = CombatEngine.new()
	eng_base.setup([Member.new(mage_base, true, 0)], enc_multi, rng_a)
	for e: CombatUnit in eng_base.enemies:
		e.max_hp = 50000
		e.current_hp = 50000
		e.base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)
	var evt_base: CombatActionEvent = eng_base.execute_debug_skill(eng_base.heroes[0], fireball, true)
	var dmg_base: int = int(evt_base.targets[0]["damage"])

	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 42
	var eng_runed: CombatEngine = CombatEngine.new()
	eng_runed.setup([Member.new(mage_runed, true, 0)], enc_multi, rng_b)
	eng_runed.heroes[0].current_hp = 20
	for e: CombatUnit in eng_runed.enemies:
		e.max_hp = 50000
		e.current_hp = 50000
		e.base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)
	var evt_runed: CombatActionEvent = eng_runed.execute_debug_skill(eng_runed.heroes[0], fireball, true)
	var dmg_primary: int = int(evt_runed.targets[0]["damage"])
	var dmg_splash: int = int(evt_runed.targets[1]["damage"])

	assert_gt(dmg_primary, dmg_base, "Might rune must increase damage")
	assert_gt(dmg_splash, 0, "Chain rune must hit a second alive enemy")
	assert_gt(eng_runed.heroes[0].current_hp, 20, "Vampire rune must heal caster")
	assert_gt(eng_runed.heroes[0].healing_done, 0, "Vampire lifesteal must record in healing_done")

	# Description formatter includes rune bonus lines & scaled damage
	var desc_en: String = fireball.get_localized_description(mage_runed)
	assert_true(desc_en.contains("Heals caster for 20%"))
	assert_true(desc_en.contains("Hits +1 random enemy for 55%"))
	var bbcode_en: String = fireball.get_localized_bbcode_description(mage_runed)
	assert_true(bbcode_en.contains("[color="))

	# 2. Focus mana reduction & Haste cooldown reduction (+ mana surcharge) & Duration bonus & Status chance (Venom) & Purity cleanse
	var knight: Character = Character.new("k_rune", "Mona", 0, "", 0, "knight", null, null, {}, [], {}, null, {"knight_iron_bastion": 17000, "knight_shield_bash": 17000})
	knight.set_socketed_rune("knight_iron_bastion", 0, reg.get_definition("rune_bulwark") as RuneDefinition, ItemEnums.RarityType.MYTHIC) # +35% shield
	knight.set_socketed_rune("knight_iron_bastion", 1, reg.get_definition("rune_haste") as RuneDefinition, ItemEnums.RarityType.COMMON) # -1 CD, +25% mana
	knight.set_socketed_rune("knight_iron_bastion", 2, reg.get_definition("rune_duration") as RuneDefinition, ItemEnums.RarityType.MYTHIC) # +2 turns
	var resolved_ib: Dictionary = SkillModifierResolver.resolve_skill(iron_bastion, knight, reg)
	assert_eq(int(resolved_ib["cooldown_turns"]), 2)
	assert_eq(int(resolved_ib["mana_cost"]), roundi(25.0 * 1.25))

	knight.set_socketed_rune("knight_shield_bash", 0, reg.get_definition("rune_focus") as RuneDefinition, ItemEnums.RarityType.MYTHIC) # -30% mana
	knight.set_socketed_rune("knight_shield_bash", 1, reg.get_definition("rune_venom") as RuneDefinition, ItemEnums.RarityType.MYTHIC) # 100% poison
	knight.set_socketed_rune("knight_shield_bash", 2, reg.get_definition("rune_precision") as RuneDefinition, ItemEnums.RarityType.MYTHIC) # +20% crit
	var resolved_sb: Dictionary = SkillModifierResolver.resolve_skill(shield_bash, knight, reg)
	assert_eq(int(resolved_sb["mana_cost"]), roundi(20.0 * 0.70))
	assert_eq(int(resolved_sb["bonus_crit_chance"]), 20)
	assert_true(SkillDescriptionFormatter.extract_status_ids(shield_bash, knight).has("poison"))
	assert_true(shield_bash.get_localized_bbcode_description(knight).contains("[url=status:poison]"))

	var eng_k: CombatEngine = CombatEngine.new()
	eng_k.setup([Member.new(knight, true, 0)], enc_multi, rng_b)
	eng_k.enemies[0].max_hp = 50000
	eng_k.enemies[0].current_hp = 50000
	eng_k.enemies[0].base_stats.get_by_type(StatEnums.Type.EVASION).subtract(999, StatEnums.ModifierCategory.BUFF)
	eng_k.execute_debug_skill(eng_k.heroes[0], shield_bash, true)
	assert_true(eng_k.enemies[0].has_status("poison"), "Venom rune (100% Mythic) must inflict poison")

	eng_k.execute_debug_skill(eng_k.heroes[0], iron_bastion, true)
	var shield_inst: StatusEffectInstance = null
	for st: StatusEffectInstance in eng_k.heroes[0].status_effects:
		if st.definition != null and st.definition.id == "shield":
			shield_inst = st
			break
	assert_not_null(shield_inst)
	assert_eq(shield_inst.remaining_turns, 4, "Mythic Duration rune adds +2 turns (2 + 2 = 4)")

	# 3. Blessing (+35% heal) on Holy Mend & Purity cleanse on ally skill without base cleanse (Wind Stride)
	var ranger: Character = Character.new("r_rune", "Felix", 0, "", 0, "ranger", null, null, {}, [], {}, null, {"ranger_wind_stride": 17000})
	ranger.set_socketed_rune("ranger_wind_stride", 0, reg.get_definition("rune_purity") as RuneDefinition, ItemEnums.RarityType.COMMON)
	var eng_r: CombatEngine = CombatEngine.new()
	eng_r.setup([Member.new(ranger, true, 0)], enc_multi, rng_b)
	eng_r.heroes[0].apply_status(StatusEffectDefinition.get_by_id("poison"), 3, 5, "src", "")
	assert_true(eng_r.heroes[0].has_status("poison"))
	eng_r.execute_debug_skill(eng_r.heroes[0], wind_stride, true)
	assert_false(eng_r.heroes[0].has_status("poison"), "Purity rune must cleanse debuff on ally skill without base cleanse")

	var cleric: Character = Character.new("c_rune", "Clara", 0, "", 0, "cleric", null, null, {}, [], {}, null, {"cleric_holy_mend": 17000})
	var res_hm_base: Dictionary = SkillModifierResolver.resolve_skill(holy_mend, cleric, reg)
	cleric.set_socketed_rune("cleric_holy_mend", 0, reg.get_definition("rune_blessing") as RuneDefinition, ItemEnums.RarityType.MYTHIC)
	var res_hm_buffed: Dictionary = SkillModifierResolver.resolve_skill(holy_mend, cleric, reg)
	var fx_base: SkillEffectData = (res_hm_base["effects"] as Array)[0] as SkillEffectData
	var fx_buffed: SkillEffectData = (res_hm_buffed["effects"] as Array)[0] as SkillEffectData
	assert_gt(fx_buffed.multiplier, fx_base.multiplier)


func test_stage_exclusive_rune_drops_all_6_rarities_and_discovery_battle_and_afk() -> void:
	var reg: ItemRegistry = _make_registry()
	var seen_runes: Dictionary = {}

	for map_def: MapDefinition in MapDefinition.all_maps():
		for stage_num: int in range(1, map_def.get_effective_stage_count() + 1):
			var enc: StageEncounter = map_def.build_encounter(stage_num)
			if enc.drop_table == null:
				continue
			for r_entry: RuneDropEntry in enc.drop_table.get_eligible_rune_drops(stage_num):
				var rid: String = r_entry.rune_definition_id
				assert_false(seen_runes.has(rid), "Rune %s must be assigned to only 1 stage" % rid)
				seen_runes[rid] = "%s:%d" % [map_def.id, stage_num]

	assert_eq(seen_runes.size(), 14, "All 14 starter runes must be uniquely mapped across the 2 active maps")
	assert_eq(str(seen_runes.get("rune_ember", "")), "map_stone_mountains:6", "Glut-Rune relocated to Map 2 Stage 2-6")

	# Stage 1-2 has rune_might with ALL 6 rarities > 0
	var enc_1_2: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(2)
	var previews_1_2: Array[Dictionary] = enc_1_2.drop_table.get_rune_drop_previews(reg, 2, false, {})
	assert_eq(previews_1_2.size(), 1)
	assert_eq(str(previews_1_2[0]["rune_definition_id"]), "rune_might")
	assert_false(bool(previews_1_2[0]["is_discovered"]))
	var rar_list: Array = previews_1_2[0]["rarity_chances"] as Array
	assert_eq(rar_list.size(), 6)
	for rc_var: Variant in rar_list:
		var rc: Dictionary = rc_var as Dictionary
		assert_gt(float(rc["stage_chance_pct"]), 0.0)

	# Guarantee drop via custom table for battle & AFK discovery tracking
	var guaranteed_tbl: StageDropTable = StageDropTable.new(
		[],
		1,
		0,
		[],
		[RuneDropEntry.new({"rune_definition": reg.get_definition("rune_ember") as RuneDefinition, "exact_stage": 1, "drop_chance": 1.0})]
	)
	var guar_enc: StageEncounter = StageEncounter.new({
		"map_id": "map_whispering_woods",
		"map_tier": 1,
		"stage_number": 1,
		"enemies": [EnemyDefinition.get_by_id("goblin_raider")],
		"recommended_level": 1,
		"exp_reward": 50,
		"aurum_reward": 50,
		"drop_table": guaranteed_tbl,
	})
	var progress: WorldMapProgress = WorldMapProgress.new()
	var inv: Inventory = Inventory.new(10, Wallet.new(0), [], "inv_drop")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7

	var battle_res: CombatResult = CombatRewardService.settle_victory(guar_enc, null, inv, reg, progress, rng, 3)
	assert_true(progress.is_rune_discovered("rune_ember"))
	assert_eq(battle_res.newly_discovered_rune_ids.size(), 1)
	assert_eq(battle_res.newly_discovered_rune_ids[0], "rune_ember")

	# Second win grants another rune_ember stack, NOT newly discovered again
	var battle_res_2: CombatResult = CombatRewardService.settle_victory(guar_enc, null, inv, reg, progress, rng, 3)
	assert_eq(battle_res_2.newly_discovered_rune_ids.size(), 0)

	# AFK claim on Stage 1-2 discovers rune_might after enough victories (0.25 chance each)
	var afk_prog: WorldMapProgress = WorldMapProgress.new()
	afk_prog.mark_stage_cleared("map_whispering_woods", 2)
	var afk_inv: Inventory = Inventory.new(20, Wallet.new(0), [], "inv_afk_rune")
	var afk: AfkState = AfkState.new()
	var t0: int = 1_700_000_000
	afk.begin_offline_session("map_whispering_woods", 2, t0)
	afk.cap_hours = 24
	afk.end_offline_session(t0 + 24 * 3600)
	var claim_res: AfkClaimResult = AfkService.claim_rewards(afk, null, afk_inv, reg, t0 + 24 * 3600, rng, afk_prog)
	assert_true(afk_prog.is_rune_discovered("rune_might"))
	assert_true(claim_res.newly_discovered_rune_ids.has("rune_might"))


func test_sqlite_v12_to_v13_migration_roundtrip_and_reset() -> void:
	var reg: ItemRegistry = _make_registry()
	var db: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db.open(12), "Opening DB at v12 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 12)
	var pre_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('character_skill_runes', 'discovered_runes');"
	)
	assert_eq(pre_tables.size(), 0)
	db.close()

	assert_true(db.open(13), "Upgrading DB to v13 failed: %s" % db.last_error)
	assert_eq(db.get_schema_version(), 13)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 13)
	var v13_tables: Array[Dictionary] = db.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('character_skill_runes', 'discovered_runes');"
	)
	assert_eq(v13_tables.size(), 2)
	db.close()

	DatabaseService.remove_database_files(TEST_DB)
	var starter: StarterTeamConfig = ResourceLoader.load("res://data/starter_team.tres") as StarterTeamConfig
	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var gs_a: GameStateService = GameStateService.new(settings_a, reg, "m2_inv", null, "m2_team", starter)
	add_child_autofree(gs_a)

	var hero_a: Character = gs_a.get_team().members[0].character
	var sk_id: String = hero_a.get_skills()[0].id
	hero_a.add_skill_experience(sk_id, 600) # Lv 2 -> slot 0 unlocked
	assert_true(hero_a.set_socketed_rune(sk_id, 0, reg.get_definition("rune_might") as RuneDefinition, ItemEnums.RarityType.EPIC).is_success)
	gs_a.get_world_map_progress().mark_rune_discovered("rune_ember", 123456)
	assert_false(gs_a.is_team_dirty())
	assert_false(gs_a.is_world_dirty())

	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(settings_b, reg, "m2_inv", null, "m2_team", starter)
	add_child_autofree(gs_b)

	var hero_b: Character = gs_b.get_team().members[0].character
	var loaded_rune: Dictionary = hero_b.get_socketed_rune(sk_id, 0)
	assert_eq(str(loaded_rune.get("rune_definition_id", "")), "rune_might")
	assert_eq(int(loaded_rune.get("rarity_type", 0)), int(ItemEnums.RarityType.EPIC))
	assert_true(gs_b.get_world_map_progress().is_rune_discovered("rune_ember"))

	assert_true(gs_b.reset_game_state())
	var hero_reset: Character = gs_b.get_team().members[0].character
	assert_eq(hero_reset.get_socketed_rune_count(sk_id), 0)
	assert_false(gs_b.get_world_map_progress().is_rune_discovered("rune_ember"))


func test_ui_inventory_rune_filter_skill_socketing_map_discovery_and_outcome() -> void:
	var reg: ItemRegistry = _make_registry()
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1040.0, 1800.0)
	host.size = Vector2(1040.0, 1800.0)
	add_child_autofree(host)

	# 1. InventoryView filters to RUNE, opens rune detail with effect + tags + Scrap action
	var inv: Inventory = Inventory.new(12, Wallet.new(0), [], "ui_m2_inv")
	var might_rune: RuneItem = _make_rune(reg, "rune_might", ItemEnums.RarityType.RARE)
	var blessing_rune: RuneItem = _make_rune(reg, "rune_blessing", ItemEnums.RarityType.COMMON)
	inv.try_add_item(ItemQuantityPair.new(might_rune, 2))
	inv.try_add_item(ItemQuantityPair.new(blessing_rune, 1))
	inv.try_add_item(ItemQuantityPair.new(reg.create_item_from_record("ui_app", "mat_apple", ItemEnums.RarityType.COMMON, {}), 3))

	var inv_view: InventoryView = INVENTORY_VIEW_SCENE.instantiate() as InventoryView
	inv_view.set_services(local_dialogs, null, local_toasts)
	inv_view.init(inv)
	host.add_child(inv_view)
	await get_tree().process_frame

	inv_view.get_filter_button().pressed.emit()
	await get_tree().process_frame
	var filter_dlg: InventoryFilterDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as InventoryFilterDialogView
	assert_not_null(filter_dlg)
	filter_dlg.get_filter_button(int(ItemEnums.ItemCategory.RUNE)).pressed.emit()
	await get_tree().process_frame
	assert_eq(inv_view.get_selected_category_filter(), int(ItemEnums.ItemCategory.RUNE))
	var inv_grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	assert_eq(inv_grid.get_slots().size(), 2)
	(inv_grid.get_slots()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var rune_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_true((rune_detail.get_node("%RuneDetails") as Control).visible)
	assert_false((rune_detail.get_node("%RuneEffectLabel") as Label).text.is_empty())
	assert_true((rune_detail.get_node("%RuneTagsLabel") as Label).text.contains("Compatible:"))
	assert_eq((rune_detail.get_node("%ActionsContainer") as Control).get_child_count(), 1)
	local_dialogs.close_all()
	host.remove_child(inv_view)
	inv_view.queue_free()

	# 2. SkillDetailView socketing/unsocketing UI updates slots & live text
	var mage: Character = Character.new("ui_m2_mage", "Aria", 0, "", 0, "mage", null, null, {}, [], {}, null, {"mage_fireball": 600}) # Lv 2 -> slot 0 unlocked
	var fb: SkillDefinition = SkillDefinition.get_by_id("mage_fireball")
	var gate_skill_acct: AccountState = AccountState.new(0, "ui_m2_acct")
	var sk_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	sk_view.set_services(local_dialogs, inv, local_toasts, reg, gate_skill_acct)
	sk_view.init(fb, mage)
	host.add_child(sk_view)
	await get_tree().process_frame

	assert_true((sk_view.get_node("%SkillProgressSection") as Control).visible)
	assert_false((sk_view.get_node("%RuneSlotsSection") as Control).visible)
	assert_true(sk_view.get_rune_slot_button(0).disabled)
	assert_true(sk_view.get_rune_slot_button(1).disabled)
	assert_true(sk_view.get_rune_slot_button(2).disabled)
	await sk_view.tap_rune_slot(0)
	assert_eq(local_dialogs.get_stack_count(), 0)

	gate_skill_acct.unlock_library_node("lib_unlock_runes")
	await get_tree().process_frame

	assert_true((sk_view.get_node("%RuneSlotsSection") as Control).visible)
	assert_true((sk_view.get_node("%RuneSlotsHeaderLabel") as Label).text.contains("Rune Slots (1/3)"))
	assert_false(sk_view.get_rune_slot_button(0).disabled)
	assert_true(sk_view.get_rune_slot_button(1).disabled)
	sk_view.get_rune_slot_button(0).pressed.emit()
	await get_tree().process_frame
	# Compatible picker grid should show only Might (not Blessing!)
	var picker_grid: ItemGridView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemGridView
	assert_not_null(picker_grid)
	assert_eq(picker_grid.get_slots().size(), 1)
	(picker_grid.get_slots()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var pick_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var socket_btn: Button = (pick_detail.get_node("%ActionsContainer") as Control).get_child(0) as Button
	assert_eq(socket_btn.text, "Socket")
	socket_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 1)
	assert_eq((sk_view.get_rune_slot_nodes()[0].get_node("SlotLabel") as Label).text, "+19% DMG")
	assert_true((sk_view.get_rune_slot_nodes()[0].get_node("SlotIcon") as TextureRect).visible)

	# Unsocket via slot tap -> ItemStackDetailView -> Unsocket
	sk_view.get_rune_slot_button(0).pressed.emit()
	await get_tree().process_frame
	var socketed_detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var unsocket_btn: Button = (socketed_detail.get_node("%ActionsContainer") as Control).get_child(0) as Button
	assert_eq(unsocket_btn.text, "Unsocket")
	unsocket_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(mage.get_socketed_rune_count("mage_fireball"), 0)
	assert_eq((sk_view.get_rune_slot_nodes()[0].get_node("SlotLabel") as Label).text, "Empty")
	host.remove_child(sk_view)
	sk_view.queue_free()

	# 3. MapStagesDialogView & DropChancesDialogView: hidden while Runes locked in Library;
	#    once unlocked, undiscovered '?' hides all details vs discovered reveals all 6 rarities
	var prog: WorldMapProgress = WorldMapProgress.new()
	prog.mark_stage_cleared("map_whispering_woods", 1)
	prog.select_stage("map_whispering_woods", 2)
	var gate_acct: AccountState = AccountState.new()
	var stages_view: MapStagesDialogView = MAP_STAGES_SCENE.instantiate() as MapStagesDialogView
	stages_view.set_dialog_service(local_dialogs)
	stages_view.set_account_state(gate_acct)
	stages_view.init("map_whispering_woods", prog, reg, local_dialogs, 2, false)
	host.add_child(stages_view)
	await get_tree().process_frame

	assert_eq(stages_view.get_rune_drop_slots().size(), 0, "Runes must be hidden in Stage Details until unlocked in Library.")

	# Actual combat & AFK rune drops are also gated while Runes feature is locked
	var stage2_enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(2)
	var locked_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	locked_rng.seed = 42
	var locked_inv: Inventory = Inventory.new(30, Wallet.new(0))
	var locked_res: CombatResult = CombatRewardService.settle_victory(stage2_enc, Team.new([], "t_gate"), locked_inv, reg, prog, locked_rng, 5, gate_acct)
	assert_eq(locked_res.newly_discovered_rune_ids.size(), 0)
	var locked_rune_count: int = 0
	for st: ItemStack in locked_inv.stacks:
		if st.item is RuneItem:
			locked_rune_count += 1
	assert_eq(locked_rune_count, 0)

	# Unlock Runes in Library -> Stage Details refreshes live and reveals '?' rune slot
	gate_acct.unlock_library_node("lib_unlock_runes")
	await get_tree().process_frame

	assert_eq(stages_view.get_rune_drop_slots().size(), 1)
	var r_slot_hidden: SlotButtonView = stages_view.get_rune_drop_slots()[0]
	assert_eq(r_slot_hidden.get_neutral_icon().resource_path, "res://assets/icons/icon_rune_unknown.png")
	r_slot_hidden.pressed.emit()
	await get_tree().process_frame
	var unknown_dlg: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_eq((unknown_dlg.get_node("%ItemNameLabel") as Label).text, "Unknown Rune")
	assert_false((unknown_dlg.get_node("%RarityPanel") as Control).visible)
	assert_eq(unknown_dlg.get_rarity_row_count(), 0)
	local_dialogs.close_all()

	prog.mark_rune_discovered("rune_might")
	await get_tree().process_frame
	assert_eq(stages_view.get_rune_drop_slots().size(), 1)
	var r_slot_found: SlotButtonView = stages_view.get_rune_drop_slots()[0]
	assert_not_null(r_slot_found.get_neutral_definition())
	assert_eq(r_slot_found.get_neutral_definition().id, "rune_might")
	r_slot_found.pressed.emit()
	await get_tree().process_frame
	var found_dlg: DropChancesDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as DropChancesDialogView
	assert_eq((found_dlg.get_node("%ItemNameLabel") as Label).text, "Rune of Might")
	assert_true((found_dlg.get_node("%RarityPanel") as Control).visible)
	assert_eq(found_dlg.get_rarity_row_count(), 6)
	local_dialogs.close_all()
	host.remove_child(stages_view)
	stages_view.queue_free()

	# 4. BattleOutcomeDialogView shows "New Rune!" in loot header while staying <= 1550.0 with 6 heroes
	var participants: Array[Dictionary] = []
	for i: int in range(6):
		var h: Character = Character.new("bo2_h_%d" % i, "Hero%d" % i, 120, "", -1, "mage")
		participants.append({"character": h, "level_before": 1, "level_after": 2, "exp_before": 0, "exp_after": 120, "exp_gained": 120, "skill_exp_gained": 100, "skill_deltas": []})
	var stacks: Array[ItemStack] = [ItemStack.new(might_rune, 1)]
	var win_res: CombatResult = CombatResult.new({
		"outcome": CombatResult.Outcome.VICTORY,
		"map_id": "map_whispering_woods",
		"stage_number": 2,
		"exp_awarded": 120,
		"aurum_awarded": 250,
		"granted_stacks": stacks,
		"newly_discovered_rune_ids": ["rune_might"],
	})
	var outcome_view: BattleOutcomeDialogView = BATTLE_OUTCOME_SCENE.instantiate() as BattleOutcomeDialogView
	host.add_child(outcome_view)
	outcome_view.init(win_res, participants, local_dialogs)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true((outcome_view.get_node("%LootHeaderLabel") as Label).text.contains("New Rune!"))
	assert_lte(outcome_view.get_combined_minimum_size().y, 1550.0)
	assert_lte(outcome_view.get_combined_minimum_size().x, 1050.0)
	host.remove_child(outcome_view)
	outcome_view.queue_free()
