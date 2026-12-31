extends GutTest

## Unit and integration tests for Cake consumable resource, TeamBuff stat propagation,
## CombatEngine turn ticking & expiration, SQLite v10 team_buffs persistence, and Inventory UI flow.

const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")
const BATTLE_STAGE_SCENE: PackedScene = preload("res://scenes/ui/components/battle_stage_view.tscn")
const PARTY_BAR_SCENE: PackedScene = preload("res://scenes/ui/components/party_bar_view.tscn")
const CAKE_DEF_PATH: String = "res://data/items/con_cake.tres"
const TEST_DB: String = "user://test_consumables_and_team_buffs.db"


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


func _load_cake_def() -> ConsumableDefinition:
	return ResourceLoader.load(CAKE_DEF_PATH) as ConsumableDefinition


func _make_team_and_inventory(cake_qty: int = 3) -> Dictionary:
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var cake_def: ConsumableDefinition = _load_cake_def()
	var common: Rarity = registry.get_rarity(ItemEnums.RarityType.COMMON)
	var cake_item: Consumable = Consumable.new(cake_def, common, "cake_test_1")

	var inv: Inventory = Inventory.new(12, Wallet.new(500), [], "test_inv_cake")
	inv.try_add_item(ItemQuantityPair.new(cake_item, cake_qty))

	var m_active_0: Member = Member.new(Character.new("h_k", "Mona", 100, "", 0, "knight"), true, 0)
	var m_active_1: Member = Member.new(Character.new("h_m", "Aria", 100, "", 0, "mage"), true, 1)
	var m_inactive: Member = Member.new(Character.new("h_c", "Lina", 100, "", 0, "cleric"), false, -1)
	var team: Team = Team.new([m_active_0, m_active_1, m_inactive], "test_team_cake")

	return {
		"registry": registry,
		"cake_def": cake_def,
		"common": common,
		"inventory": inv,
		"team": team,
	}


func test_cake_resource_properties_and_localization() -> void:
	var cake_def: ConsumableDefinition = _load_cake_def()
	assert_not_null(cake_def)
	assert_eq(cake_def.id, "con_cake")
	assert_eq(cake_def.category, ItemEnums.ItemCategory.CONSUMABLE)
	assert_eq(cake_def.target_scope, ConsumableDefinition.TargetScope.TEAM)
	assert_eq(cake_def.duration_turns, 25)
	assert_eq(cake_def.max_stack_size, 999)
	assert_eq(cake_def.sell_price_raw, 75)
	assert_eq(cake_def.buy_price_raw, 150)
	assert_true(cake_def.has_effect())
	assert_eq(int(cake_def.stat_bonuses[StatEnums.Type.ENDURANCE]), 5)
	assert_eq(int(cake_def.stat_bonuses[StatEnums.Type.INTELLIGENCE]), 5)
	var tex: Texture2D = cake_def.get_thumbnail()
	assert_not_null(tex)
	assert_eq(tex.resource_path, "res://assets/icons/icon_cake.png")
	assert_eq(tex.get_size(), Vector2(24, 24))

	TranslationServer.set_locale("en")
	assert_eq(cake_def.get_localized_name(), "Cake")
	assert_false(cake_def.get_localized_description().is_empty())
	TranslationServer.set_locale("de")
	assert_eq(cake_def.get_localized_name(), "Kuchen")
	assert_false(cake_def.get_localized_description().is_empty())


func test_use_consumable_validation_stat_propagation_refresh_and_expiration() -> void:
	var fx: Dictionary = _make_team_and_inventory(2)
	var inv: Inventory = fx["inventory"] as Inventory
	var team: Team = fx["team"] as Team
	var common: Rarity = fx["common"] as Rarity

	var inactive_def: ConsumableDefinition = ConsumableDefinition.new(
		"con_noop", "Empty", "No effect", 10, 1, 2, "", null, {}, 0
	)
	var noop_stack: ItemStack = ItemStack.new(Consumable.new(inactive_def, common, "noop_1"), 1)
	var cake_stack: ItemStack = inv.stacks[0]

	# Reject non-usable consumables and null team
	assert_false(Inventory.is_stack_usable(noop_stack))
	assert_true(inv.try_use_consumable(noop_stack, team).is_failure())
	assert_true(inv.try_use_consumable(cake_stack, null).is_failure())
	assert_eq(cake_stack.quantity, 2)

	var mona: Character = team.members[0].character
	var aria: Character = team.members[1].character
	var lina: Character = team.members[2].character
	var baseline_stats: Dictionary = {}
	for ch: Character in [mona, aria, lina]:
		var tg: StatGroup = ch.get_total_stats()
		baseline_stats[ch.id] = {
			"int": tg.get_by_type(StatEnums.Type.INTELLIGENCE).get_value(),
			"end": tg.get_by_type(StatEnums.Type.ENDURANCE).get_value(),
			"hp": tg.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(),
			"pdef": tg.get_by_type(StatEnums.Type.P_DEFENSE).get_value(),
			"hpreg": tg.get_by_type(StatEnums.Type.HEALTH_REGENERATION).get_value(),
			"mdmg": tg.get_by_type(StatEnums.Type.M_DAMAGE).get_value(),
			"mp": tg.get_by_type(StatEnums.Type.MAX_MANA).get_value(),
			"crit": tg.get_by_type(StatEnums.Type.CRIT_CHANCE).get_value(),
		}

	# Consume 1st Cake -> applies +5 INT, +5 END for 25 turns to ALL team members (active & inactive)
	var res1: DomainResult = inv.try_use_consumable(cake_stack, team)
	assert_true(res1.is_success)
	assert_eq(cake_stack.quantity, 1)
	assert_true(team.has_buff("con_cake"))
	assert_eq(team.get_buff("con_cake").remaining_turns, 25)

	for ch: Character in [mona, aria, lina]:
		var base: Dictionary = baseline_stats[ch.id] as Dictionary
		var tg: StatGroup = ch.get_total_stats()
		assert_eq(tg.get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), int(base["int"]) + 5)
		assert_eq(tg.get_by_type(StatEnums.Type.ENDURANCE).get_value(), int(base["end"]) + 5)
		assert_eq(tg.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), int(base["hp"]) + 25)
		assert_eq(tg.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), int(base["pdef"]) + 6)
		assert_eq(tg.get_by_type(StatEnums.Type.HEALTH_REGENERATION).get_value(), int(base["hpreg"]) + 1)
		assert_eq(tg.get_by_type(StatEnums.Type.M_DAMAGE).get_value(), int(base["mdmg"]) + 10)
		assert_eq(tg.get_by_type(StatEnums.Type.MAX_MANA).get_value(), int(base["mp"]) + 5)
		assert_eq(tg.get_by_type(StatEnums.Type.CRIT_CHANCE).get_value(), int(base["crit"]) + 1)
		assert_eq(int(tg.get_by_type(StatEnums.Type.INTELLIGENCE).get_contributions().get(StatEnums.ModifierCategory.BUFF, 0)), 5)
		assert_eq(int(tg.get_by_type(StatEnums.Type.ENDURANCE).get_contributions().get(StatEnums.ModifierCategory.BUFF, 0)), 5)

	# Newly recruited character receives the active team buff immediately
	var recruit: Character = Character.new("h_rec", "Felix", 0, "", 0, "ranger")
	var rec_base_int: int = recruit.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value()
	var rec_base_end: int = recruit.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value()
	assert_not_null(team.add_character(recruit))
	assert_eq(recruit.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), rec_base_int + 5)
	assert_eq(recruit.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), rec_base_end + 5)

	# Removing character detaches buff stats cleanly
	assert_true(team.remove_character(recruit))
	assert_eq(recruit.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), rec_base_int)
	assert_eq(recruit.get_total_stats().get_by_type(StatEnums.Type.ENDURANCE).get_value(), rec_base_end)

	# Tick 10 turns, then consume 2nd Cake -> removes last stack and refreshes duration to 25 WITHOUT stacking stats
	team.tick_buffs(10)
	assert_eq(team.get_buff("con_cake").remaining_turns, 15)
	var res2: DomainResult = inv.try_use_consumable(cake_stack, team)
	assert_true(res2.is_success)
	assert_true(inv.stacks.is_empty())
	assert_eq(team.get_buff("con_cake").remaining_turns, 25)
	assert_eq(mona.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), int((baseline_stats[mona.id] as Dictionary)["int"]) + 5)

	# Equipping gear replacement preserves active team buff
	mona.set_equipment_group(EquipmentGroup.new())
	assert_eq(mona.get_total_stats().get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), int((baseline_stats[mona.id] as Dictionary)["int"]) + 5)

	# Tick remaining 25 turns -> buff expires and all stats return exactly to baseline
	var expired: Array[TeamBuff] = team.tick_buffs(25)
	assert_eq(expired.size(), 1)
	assert_eq(expired[0].id, "con_cake")
	assert_false(team.has_buff("con_cake"))
	for ch: Character in [mona, aria, lina]:
		var base: Dictionary = baseline_stats[ch.id] as Dictionary
		var tg: StatGroup = ch.get_total_stats()
		assert_eq(tg.get_by_type(StatEnums.Type.INTELLIGENCE).get_value(), int(base["int"]))
		assert_eq(tg.get_by_type(StatEnums.Type.ENDURANCE).get_value(), int(base["end"]))
		assert_eq(tg.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), int(base["hp"]))
		assert_eq(tg.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), int(base["pdef"]))
		assert_eq(tg.get_by_type(StatEnums.Type.M_DAMAGE).get_value(), int(base["mdmg"]))
		assert_eq(tg.get_by_type(StatEnums.Type.MAX_MANA).get_value(), int(base["mp"]))
		assert_false(tg.get_by_type(StatEnums.Type.INTELLIGENCE).get_contributions().has(StatEnums.ModifierCategory.BUFF))


func test_combat_engine_ticks_team_buff_across_battles_and_clamps_on_expiration() -> void:
	var fx: Dictionary = _make_team_and_inventory(1)
	var inv: Inventory = fx["inventory"] as Inventory
	var team: Team = fx["team"] as Team
	var mona: Character = team.members[0].character
	var unbuffed_hp: int = mona.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var unbuffed_mp: int = mona.get_total_stats().get_by_type(StatEnums.Type.MAX_MANA).get_value()

	assert_true(inv.try_use_consumable(inv.stacks[0], team).is_success)
	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(4)

	var rng1: RandomNumberGenerator = RandomNumberGenerator.new()
	rng1.seed = 42
	var engine1: CombatEngine = CombatEngine.new()
	engine1.auto_battle = false
	engine1.setup(team.active_members, enc, rng1, 0.0, 60.0, team)
	var hero1: CombatUnit = engine1.heroes[0]
	assert_eq(hero1.max_hp, unbuffed_hp + 25)
	assert_eq(hero1.max_mana, unbuffed_mp + 5)

	var status_dicts: Array[Dictionary] = hero1.get_status_ui_dicts()
	assert_eq(status_dicts.size(), 1)
	assert_eq(str(status_dicts[0]["id"]), "con_cake")
	assert_eq(int(status_dicts[0]["remaining_turns"]), 25)

	for _i: int in range(3):
		assert_not_null(engine1.step_turn())
	assert_eq(team.get_buff("con_cake").remaining_turns, 22)

	# Second battle inherits the remaining 22 turns
	var rng2: RandomNumberGenerator = RandomNumberGenerator.new()
	rng2.seed = 99
	var engine2: CombatEngine = CombatEngine.new()
	engine2.auto_battle = false
	engine2.setup(team.active_members, enc, rng2, 0.0, 60.0, team)
	assert_eq(engine2.heroes[0].max_hp, unbuffed_hp + 25)
	assert_eq(team.get_buff("con_cake").remaining_turns, 22)

	# Fast-forward to 1 turn left and ensure mid-battle expiration clamps HP/MP cleanly
	team.tick_buffs(21)
	assert_eq(team.get_buff("con_cake").remaining_turns, 1)
	engine2.heroes[0].current_hp = engine2.heroes[0].max_hp
	engine2.heroes[0].current_mana = engine2.heroes[0].max_mana
	assert_not_null(engine2.step_turn())
	assert_false(team.has_buff("con_cake"))
	assert_eq(engine2.heroes[0].max_hp, unbuffed_hp)
	assert_eq(engine2.heroes[0].current_hp, unbuffed_hp)
	assert_eq(engine2.heroes[0].max_mana, unbuffed_mp)
	assert_eq(engine2.heroes[0].current_mana, unbuffed_mp)


func test_sqlite_v9_to_v10_migration_and_gamestate_team_buff_persistence() -> void:
	# Migrate from v9 -> v10 and verify team_buffs table creation
	var db_v9: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v9.open(9))
	assert_eq(db_v9.get_schema_version(), 9)
	db_v9.close()

	var db_v10: DatabaseService = DatabaseService.new(TEST_DB)
	assert_true(db_v10.open(10))
	assert_eq(db_v10.get_schema_version(), 10)
	assert_gte(DatabaseMigrations.LATEST_SCHEMA_VERSION, 10)
	var tables: Array[Dictionary] = db_v10.fetch_all(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'team_buffs';"
	)
	assert_eq(tables.size(), 1)
	db_v10.close()
	DatabaseService.remove_database_files(TEST_DB)

	# Full GameStateService round-trip with auto-save and reset
	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var starter_inv: StarterInventoryConfig = ResourceLoader.load("res://data/starter_inventory.tres") as StarterInventoryConfig
	var starter_team: StarterTeamConfig = ResourceLoader.load("res://data/starter_team.tres") as StarterTeamConfig

	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		registry,
		"cake_inv_p",
		starter_inv,
		"cake_team_p",
		starter_team
	)
	add_child_autofree(settings_a)
	add_child_autofree(gs_a)

	var cake_stack_a: ItemStack = null
	for s: ItemStack in gs_a.get_inventory().stacks:
		if s.item.definition.id == "con_cake":
			cake_stack_a = s
			break
	assert_not_null(cake_stack_a)
	assert_eq(cake_stack_a.quantity, 5)
	assert_true(gs_a.get_inventory().try_use_consumable(cake_stack_a, gs_a.get_team()).is_success)
	assert_eq(gs_a.get_team().get_buff("con_cake").remaining_turns, 25)
	gs_a.get_team().tick_buffs(4)
	assert_eq(gs_a.get_team().get_buff("con_cake").remaining_turns, 21)
	assert_false(gs_a.is_team_dirty(), "Buff tick should auto-save team_buffs cleanly.")

	remove_child(gs_a)
	remove_child(settings_a)

	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		registry,
		"cake_inv_p",
		starter_inv,
		"cake_team_p",
		starter_team
	)
	add_child_autofree(settings_b)
	add_child_autofree(gs_b)

	assert_true(gs_b.get_team().has_buff("con_cake"))
	assert_eq(gs_b.get_team().get_buff("con_cake").remaining_turns, 21)
	var cake_stack_b: ItemStack = null
	for s: ItemStack in gs_b.get_inventory().stacks:
		if s.item.definition.id == "con_cake":
			cake_stack_b = s
			break
	assert_not_null(cake_stack_b)
	assert_eq(cake_stack_b.quantity, 4)

	assert_true(gs_b.reset_game_state())
	assert_false(gs_b.get_team().has_buff("con_cake"))


func test_end_to_end_inventory_use_cake_updates_battle_party_and_status_dialog() -> void:
	var fx: Dictionary = _make_team_and_inventory(3)
	var inv: Inventory = fx["inventory"] as Inventory
	var team: Team = fx["team"] as Team
	var reg: ItemRegistry = fx["registry"] as ItemRegistry
	var prog: WorldMapProgress = WorldMapProgress.new()

	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)

	var host: VBoxContainer = VBoxContainer.new()
	host.custom_minimum_size = Vector2(1000.0, 1200.0)
	host.size = Vector2(1000.0, 1200.0)
	add_child_autofree(host)

	var battle_stage: BattleStageView = BATTLE_STAGE_SCENE.instantiate() as BattleStageView
	var party_bar: PartyBarView = PARTY_BAR_SCENE.instantiate() as PartyBarView
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	party_bar.set_dialog_service(local_dialogs)
	party_bar.set_team(team)
	nav.set_dialog_service(local_dialogs)
	nav.set_inventory(inv)
	nav.set_team(team)
	host.add_child(battle_stage)
	host.add_child(party_bar)
	host.add_child(nav)
	await get_tree().process_frame

	battle_stage.bind_services(party_bar, null, local_dialogs, team, inv, reg, prog)
	battle_stage.load_stage_preview("map_whispering_woods", 1)
	await get_tree().process_frame

	var mona: Character = team.members[0].character
	var unbuffed_hp: int = mona.get_total_stats().get_by_type(StatEnums.Type.MAX_HEALTH).get_value()
	var card0: PartyUnitCard = party_bar.get_card_at(0)
	assert_eq(card0.get_visible_status_slot_count(), 0)
	assert_eq(card0.get_hp_bar().max_value, float(unbuffed_hp))

	# Open Inventory via BottomNavigationView and filter to Consumables
	(nav.get_node("%InventoryButton") as BaseButton).pressed.emit()
	await get_tree().process_frame
	var inv_view: InventoryView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as InventoryView
	assert_not_null(inv_view)
	inv_view.set_services(local_dialogs, null, local_toasts, team)
	watch_signals(inv_view)

	inv_view.get_filter_button().pressed.emit()
	await get_tree().process_frame
	var filter_dlg: InventoryFilterDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as InventoryFilterDialogView
	assert_not_null(filter_dlg)
	filter_dlg.get_filter_button(int(ItemEnums.ItemCategory.CONSUMABLE)).pressed.emit()
	await get_tree().process_frame
	var grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	assert_eq(grid.get_slots().size(), 1)

	# Click Cake slot -> inspect ItemStackDetailView in EN & DE
	var cake_slot: SlotButtonView = grid.get_slots()[0]
	var cake_stack: ItemStack = cake_slot.get_data()
	(cake_slot.get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(detail)
	assert_true((detail.get_node("%ConsumableDetails") as Control).visible)
	assert_false((detail.get_node("%EquipmentDetails") as Control).visible)
	assert_eq((detail.get_node("%ConsumableEffectSummary") as Label).text, "Team Buff · 25 turns")

	var con_stats: StatGroupView = detail.get_node("%ConsumableStatGroupView") as StatGroupView
	assert_eq((con_stats.get_stat_view(StatEnums.Type.ENDURANCE).get_node("%Value") as Label).text, "5")
	assert_eq((con_stats.get_stat_view(StatEnums.Type.INTELLIGENCE).get_node("%Value") as Label).text, "5")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((detail.get_node("%ConsumableEffectSummary") as Label).text, "Team-Buff · 25 Runden")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	# Press Use -> emits use_requested, consumes 1 Cake, closes detail dialog, updates BattleStage + PartyBar
	var use_btn: Button = (detail.get_node("%ActionsContainer") as Control).get_child(0) as Button
	use_btn.pressed.emit()
	await get_tree().process_frame

	assert_signal_emitted_with_parameters(inv_view, "use_requested", [cake_stack])
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(inv.stacks[0].quantity, 2)
	assert_eq(local_toasts.get_active_message(), "Used Cake! Team buff active for 25 turns.")
	assert_true(team.has_buff("con_cake"))
	assert_eq(card0.get_visible_status_slot_count(), 1)
	assert_eq(card0.get_hp_bar().max_value, float(unbuffed_hp + 25))
	assert_eq(battle_stage.get_engine().heroes[0].max_hp, unbuffed_hp + 25)

	local_dialogs.close_all()
	await get_tree().process_frame

	# Open StatusEffectsDetailView from PartyBar and confirm EN/DE live stat text
	card0.get_status_button().pressed.emit()
	await get_tree().process_frame
	var status_view: StatusEffectsDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatusEffectsDetailView
	assert_not_null(status_view)
	assert_eq(status_view.get_effect_row_count(), 1)
	var row0: PanelContainer = status_view.get_row_panels()[0]
	assert_eq((row0.find_child("EffectNameLabel", true, false) as Label).text, "Cake")
	assert_eq((row0.find_child("EffectDurationLabel", true, false) as Label).text, "25 turns")
	var desc_en: String = (row0.find_child("EffectDescLabel", true, false) as Label).text
	assert_true("+5 Endurance" in desc_en and "+5 Intelligence" in desc_en)

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var row0_de: PanelContainer = status_view.get_row_panels()[0]
	assert_eq((row0_de.find_child("EffectNameLabel", true, false) as Label).text, "Kuchen")
	assert_eq((row0_de.find_child("EffectDurationLabel", true, false) as Label).text, "25 Runden")
	var desc_de: String = (row0_de.find_child("EffectDescLabel", true, false) as Label).text
	assert_true("+5 Ausdauer" in desc_de and "+5 Intelligenz" in desc_de)
	local_dialogs.close_all()


func test_stage_cleared_buff_shows_in_stat_view_and_stat_contributions_view() -> void:
	const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
	var fx: Dictionary = _make_team_and_inventory(1)
	var inv: Inventory = fx["inventory"] as Inventory
	var team: Team = fx["team"] as Team
	var mona: Character = team.members[0].character
	var prog: WorldMapProgress = WorldMapProgress.new()
	var acct: AccountState = AccountState.new(0, "sb_acct")
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	assert_false(prog.is_selected_stage_cleared())
	assert_almost_eq(prog.get_active_stage_buff_bonus(acct), 0.0, 0.0001)
	assert_eq(StatusEffectDefinition.compute_stage_buff_delta(StatEnums.Type.P_DAMAGE, 20, 0.10), 2)
	assert_eq(StatusEffectDefinition.compute_stage_buff_delta(StatEnums.Type.STRENGTH, 20, 0.10), 0)

	var detail: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail.set_services(local_dialogs, inv)
	detail.set_world_progress(prog)
	detail.set_account_state(acct)
	detail.init(mona)
	add_child_autofree(detail)
	await get_tree().process_frame

	var simple_stats: SimpleStatContainerView = detail.get_node("%SimpleStatContainer") as SimpleStatContainerView
	var find_stat_view: Callable = func(stat_type: StatEnums.Type) -> StatView:
		for child: Node in simple_stats.get_children():
			if child is StatView and (child as StatView).get_stat() != null and (child as StatView).get_stat().type == stat_type:
				return child as StatView
		return null

	var pdmg_view: StatView = find_stat_view.call(StatEnums.Type.P_DAMAGE) as StatView
	var mdmg_view: StatView = find_stat_view.call(StatEnums.Type.M_DAMAGE) as StatView
	var pdef_view: StatView = find_stat_view.call(StatEnums.Type.P_DEFENSE) as StatView
	var mdef_view: StatView = find_stat_view.call(StatEnums.Type.M_DEFENSE) as StatView
	var str_view: StatView = find_stat_view.call(StatEnums.Type.STRENGTH) as StatView
	assert_not_null(pdmg_view)
	assert_not_null(mdmg_view)
	assert_not_null(pdef_view)
	assert_not_null(mdef_view)
	assert_not_null(str_view)

	var base_pdmg: int = mona.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE).get_value()
	var base_str: int = mona.get_total_stats().get_by_type(StatEnums.Type.STRENGTH).get_value()

	# Uncleared stage: base value, no StageBuffContributionRow
	assert_eq((pdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(base_pdmg))
	(pdmg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var contrib_uncleared: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_not_null(contrib_uncleared)
	assert_null(contrib_uncleared.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))
	assert_eq(((contrib_uncleared.get_node("%Total") as KeyValuePairView).get_node("%ValueLabel") as Label).text, GameConfig.format_number(base_pdmg))
	local_dialogs.close_all()
	await get_tree().process_frame

	# Cleared stage WITHOUT lib_stage_cleared_buff: still NO stage buff
	prog.mark_stage_cleared("map_whispering_woods", 1)
	await get_tree().process_frame
	assert_true(prog.is_selected_stage_cleared())
	assert_almost_eq(prog.get_active_stage_buff_bonus(acct), 0.0, 0.0001)
	assert_eq((pdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(base_pdmg))

	# Unlock lib_stage_cleared_buff -> StatView & StatContributionsView live-update with +10% matching CombatUnit
	acct.unlock_library_node("lib_stage_cleared_buff")
	await get_tree().process_frame
	assert_almost_eq(prog.get_active_stage_buff_bonus(acct), 0.10, 0.0001)

	var enc: StageEncounter = MapDefinition.get_by_id("map_whispering_woods").build_encounter(1)
	var eng_cleared: CombatEngine = CombatEngine.new()
	eng_cleared.setup(team.active_members, enc, null, prog.get_active_stage_buff_bonus(acct), 60.0, team)
	var h0_cleared: CombatUnit = eng_cleared.heroes[0]

	var expected_pdmg: int = h0_cleared.get_effective_stat(StatEnums.Type.P_DAMAGE)
	var expected_pdmg_delta: int = expected_pdmg - base_pdmg
	assert_eq((pdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(expected_pdmg))
	assert_eq((mdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(h0_cleared.get_effective_stat(StatEnums.Type.M_DAMAGE)))
	assert_eq((pdef_view.get_node("%Value") as Label).text, GameConfig.format_number(h0_cleared.get_effective_stat(StatEnums.Type.P_DEFENSE)))
	assert_eq((mdef_view.get_node("%Value") as Label).text, GameConfig.format_number(h0_cleared.get_effective_stat(StatEnums.Type.M_DEFENSE)))
	assert_eq((str_view.get_node("%Value") as Label).text, GameConfig.format_number(base_str))

	# Click P.Dmg -> EN & DE StageBonus row + matching total
	TranslationServer.set_locale("en")
	(pdmg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var contrib_cleared: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	var stage_row: KeyValuePairView = contrib_cleared.get_node("%Contributions").get_node_or_null("StageBuffContributionRow") as KeyValuePairView
	assert_not_null(stage_row)
	assert_eq((stage_row.get_node("%KeyLabel") as Label).text, "+ Stage Bonus (+10%)")
	assert_eq((stage_row.get_node("%ValueLabel") as Label).text, GameConfig.format_number(expected_pdmg_delta))
	assert_eq(((contrib_cleared.get_node("%Total") as KeyValuePairView).get_node("%ValueLabel") as Label).text, GameConfig.format_number(expected_pdmg))

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	var stage_row_de: KeyValuePairView = contrib_cleared.get_node("%Contributions").get_node_or_null("StageBuffContributionRow") as KeyValuePairView
	assert_not_null(stage_row_de)
	assert_eq((stage_row_de.get_node("%KeyLabel") as Label).text, "+ Stage-Bonus (+10%)")
	TranslationServer.set_locale("en")
	local_dialogs.close_all()
	await get_tree().process_frame

	# Non-stage-buff stat (STR) and equipment stat (no owner character) omit StageBuffContributionRow
	(str_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var contrib_str: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_null(contrib_str.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))
	local_dialogs.close_all()
	await get_tree().process_frame

	const CONTRIB_SCENE: PackedScene = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn")
	var item_contrib: StatContributionsView = CONTRIB_SCENE.instantiate() as StatContributionsView
	item_contrib.init(mona.get_total_stats().get_by_type(StatEnums.Type.P_DAMAGE), null, null, prog, true, acct)
	add_child_autofree(item_contrib)
	await get_tree().process_frame
	assert_null(item_contrib.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))

	# Combined with Cake team buff (+5 INT, +5 END): M.Dmg and P.Def show BOTH Buff and Stage Bonus
	assert_true(inv.try_use_consumable(inv.stacks[0], team).is_success)
	await get_tree().process_frame
	var eng_combo: CombatEngine = CombatEngine.new()
	eng_combo.setup(team.active_members, enc, null, prog.get_active_stage_buff_bonus(acct), 60.0, team)
	var h0_combo: CombatUnit = eng_combo.heroes[0]
	var expected_mdmg_combo: int = h0_combo.get_effective_stat(StatEnums.Type.M_DAMAGE)
	var expected_pdef_combo: int = h0_combo.get_effective_stat(StatEnums.Type.P_DEFENSE)
	assert_eq((mdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(expected_mdmg_combo))
	assert_eq((pdef_view.get_node("%Value") as Label).text, GameConfig.format_number(expected_pdef_combo))

	(mdmg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var contrib_mdmg: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	var mdmg_keys: Array[String] = []
	for child: Node in contrib_mdmg.get_node("%Contributions").get_children():
		if child is KeyValuePairView:
			mdmg_keys.append(((child as KeyValuePairView).get_node("%KeyLabel") as Label).text)
	assert_true(mdmg_keys.has("+ Buff"))
	assert_true(mdmg_keys.has("+ Stage Bonus (+10%)"))
	assert_eq(((contrib_mdmg.get_node("%Total") as KeyValuePairView).get_node("%ValueLabel") as Label).text, GameConfig.format_number(expected_mdmg_combo))
	local_dialogs.close_all()
	await get_tree().process_frame

	# Selecting uncleared stage 1-2 live-updates StatView and removes StageBuffContributionRow
	assert_true(prog.select_stage("map_whispering_woods", 2))
	await get_tree().process_frame
	assert_eq((pdmg_view.get_node("%Value") as Label).text, GameConfig.format_number(base_pdmg))
	(pdmg_view.get_node("%Button") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var contrib_s2: StatContributionsView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as StatContributionsView
	assert_null(contrib_s2.get_node("%Contributions").get_node_or_null("StageBuffContributionRow"))
	local_dialogs.close_all()


func test_map_key_consumable_unlock_blocks_when_open_and_ui_flow() -> void:
	var reg: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var key_def: ConsumableDefinition = reg.get_definition("key_stone_mountains") as ConsumableDefinition
	assert_not_null(key_def)
	assert_true(key_def.is_map_unlock_key())
	assert_true(key_def.has_effect())
	assert_eq(key_def.unlock_map_id, "map_stone_mountains")

	var key_item: Consumable = reg.create_item_from_record("mk_1", "key_stone_mountains", ItemEnums.RarityType.EPIC, {}) as Consumable
	var inv: Inventory = Inventory.new(10, Wallet.new(0), [], "inv_map_key")
	inv.try_add_item(ItemQuantityPair.new(key_item, 2))
	var key_stack: ItemStack = inv.stacks[0]
	var prog: WorldMapProgress = WorldMapProgress.new()
	assert_false(prog.is_map_unlocked("map_stone_mountains"))
	assert_true(Inventory.is_stack_usable(key_stack))

	# Domain: consuming 1st key unlocks map permanently and decrements stack to 1
	var res_ok: DomainResult = inv.try_use_map_key_consumable(key_stack, prog)
	assert_true(res_ok.is_success)
	assert_true(prog.is_map_unlocked("map_stone_mountains"))
	assert_eq(key_stack.quantity, 1)

	# Domain: using 2nd key on an already unlocked map fails and preserves key
	var res_dup: DomainResult = inv.try_use_map_key_consumable(key_stack, prog)
	assert_true(res_dup.is_failure())
	assert_eq(res_dup.error_code, Inventory.ERROR_MAP_ALREADY_UNLOCKED)
	assert_eq(key_stack.quantity, 1)

	# UI flow via InventoryView: unlock works & already-unlocked shows warning toast preserving key
	var prog_ui: WorldMapProgress = WorldMapProgress.new()
	var inv_ui: Inventory = Inventory.new(10, Wallet.new(0), [], "inv_map_key_ui")
	inv_ui.try_add_item(ItemQuantityPair.new(reg.create_item_from_record("mk_2", "key_stone_mountains", ItemEnums.RarityType.EPIC, {}), 2))

	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)

	var inv_scene: PackedScene = preload("res://scenes/ui/dialogs/inventory_view.tscn")
	var inv_view: InventoryView = inv_scene.instantiate() as InventoryView
	inv_view.set_services(local_dialogs, null, local_toasts, null, prog_ui)
	inv_view.init(inv_ui)
	add_child_autofree(inv_view)
	await get_tree().process_frame

	var grid: ItemStackGridView = inv_view.get_node("%ItemStackGridView") as ItemStackGridView
	(grid.get_slots()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var detail: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	assert_not_null(detail)
	assert_true((detail.get_node("%ConsumableDetails") as Control).visible)
	assert_false((detail.get_node("%ConsumableStatGroupView") as Control).visible)
	assert_eq((detail.get_node("%ConsumableEffectSummary") as Label).text, "Unlocks Map: Stone Mountains")

	TranslationServer.set_locale("de")
	await get_tree().process_frame
	assert_eq((detail.get_node("%ConsumableEffectSummary") as Label).text, "Schaltet Karte frei: Steingebirge")
	TranslationServer.set_locale("en")
	await get_tree().process_frame

	var use_btn: Button = (detail.get_node("%ActionsContainer") as Control).get_child(0) as Button
	use_btn.pressed.emit()
	await get_tree().process_frame
	assert_true(prog_ui.is_map_unlocked("map_stone_mountains"))
	assert_eq(inv_ui.stacks[0].quantity, 1)
	assert_true(local_toasts.get_active_message().contains("Stone Mountains"))

	# Try using 2nd key -> warning toast, stack still 1
	local_toasts.clear()
	(grid.get_slots()[0].get_node("%TextureButton") as TextureButton).pressed.emit()
	await get_tree().process_frame
	var detail2: ItemStackDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ItemStackDetailView
	var use_btn2: Button = (detail2.get_node("%ActionsContainer") as Control).get_child(0) as Button
	use_btn2.pressed.emit()
	await get_tree().process_frame
	assert_eq(inv_ui.stacks[0].quantity, 1)
	assert_true(local_toasts.get_active_message().contains("already unlocked"))
	local_dialogs.close_all()
