extends GutTest

## Unit tests for core Inventory domain models: Stat, StatGroup, Wallet,
## Rarity/RarityProfile, Equipment, ScrapProfile, ItemContainer, and Inventory.


var _prev_locale: String = "en"


func before_each() -> void:
	_prev_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")


func after_each() -> void:
	TranslationServer.set_locale(_prev_locale)


func _make_rarities() -> Dictionary:
	var common: Rarity = Rarity.new(ItemEnums.RarityType.COMMON, 100.0, [], 1.0, 1.0)
	var rare_mod: RarityStatModifier = RarityStatModifier.new(StatEnums.Type.STRENGTH, 1.5)
	var rare: Rarity = Rarity.new(ItemEnums.RarityType.RARE, 20.0, [rare_mod], 1.25, 2.0)
	var epic: Rarity = Rarity.new(ItemEnums.RarityType.EPIC, 5.0, [], 2.0, 3.0)
	var profile: RarityProfile = RarityProfile.new([common, rare, epic])
	return {
		"common": common,
		"rare": rare,
		"epic": epic,
		"profile": profile,
	}


func test_stat_contributions_clamping_and_binding() -> void:
	var base_stat: Stat = Stat.new(StatEnums.Type.STRENGTH, 10, StatEnums.ModifierCategory.BASE)
	assert_eq(base_stat.get_value(), 10)
	assert_eq(base_stat.get_display_name_long(), "Strength")
	assert_eq(base_stat.get_display_name_short(), "Str")
	assert_eq(base_stat.get_category(), StatEnums.Category.PRIMARY)

	base_stat.add(5, StatEnums.ModifierCategory.EQUIPMENT)
	base_stat.subtract(3, StatEnums.ModifierCategory.BUFF)
	assert_eq(base_stat.get_value(), 12)
	var contribs: Dictionary = base_stat.get_contributions()
	assert_eq(int(contribs[StatEnums.ModifierCategory.BASE]), 10)
	assert_eq(int(contribs[StatEnums.ModifierCategory.EQUIPMENT]), 5)
	assert_eq(int(contribs[StatEnums.ModifierCategory.BUFF]), -3)

	base_stat.subtract(999, StatEnums.ModifierCategory.GENERIC)
	assert_eq(base_stat.get_value(), 0)

	var derived: Stat = Stat.new(StatEnums.Type.P_DAMAGE, 50, StatEnums.ModifierCategory.BASE)
	derived.bind(base_stat, 2.0)
	base_stat.add(10, StatEnums.ModifierCategory.PRIMARY)
	assert_eq(derived.get_value(), 70)

	derived.unbind(base_stat)
	base_stat.add(10, StatEnums.ModifierCategory.PRIMARY)
	assert_eq(derived.get_value(), 70)

	derived.set_value(1234567, StatEnums.ModifierCategory.BASE)
	assert_eq(derived.format_value(), "1,234,567")


func test_stat_group_add_remove_and_clone() -> void:
	var group_a: StatGroup = StatGroup.new(
		StatEnums.ModifierCategory.BASE,
		{StatEnums.Type.STRENGTH: 15, StatEnums.Type.P_DEFENSE: 25}
	)
	var group_b: StatGroup = StatGroup.new(
		StatEnums.ModifierCategory.EQUIPMENT,
		{StatEnums.Type.STRENGTH: 10, StatEnums.Type.MAX_HEALTH: 100}
	)

	assert_eq(group_a.get_all_stats().size(), 25)
	assert_eq(group_a.get_by_category(StatEnums.Category.PRIMARY).size(), 5)

	group_a.add_stat_group(group_b, StatEnums.ModifierCategory.EQUIPMENT)
	assert_eq(group_a.get_by_type(StatEnums.Type.STRENGTH).get_value(), 25)
	assert_eq(group_a.get_by_type(StatEnums.Type.MAX_HEALTH).get_value(), 100)

	# Binding propagates changes from group_b to group_a.
	group_b.get_by_type(StatEnums.Type.STRENGTH).add(5, StatEnums.ModifierCategory.UPGRADE)
	assert_eq(group_a.get_by_type(StatEnums.Type.STRENGTH).get_value(), 30)

	group_a.remove_stat_group(group_b, StatEnums.ModifierCategory.EQUIPMENT)
	assert_eq(group_a.get_by_type(StatEnums.Type.STRENGTH).get_value(), 15)

	var cloned: StatGroup = group_a.clone_group()
	assert_eq(cloned.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 25)
	group_a.reset()
	assert_eq(group_a.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 0)
	assert_eq(cloned.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 25)


func test_wallet_add_remove_and_errors() -> void:
	var wallet: Wallet = Wallet.new(500)
	watch_signals(wallet)

	assert_eq(wallet.format_aurum(), "500")
	assert_true(wallet.try_add_aurum(750).is_success)
	assert_eq(wallet.aurum, 1250)
	assert_eq(wallet.format_aurum(), "1,250")
	assert_signal_emitted_with_parameters(wallet, "aurum_changed", [750])

	var bad_add: DomainResult = wallet.try_add_aurum(-5)
	assert_true(bad_add.is_failure())
	assert_eq(bad_add.error_code, "Wallet.InvalidAurumAmount")

	var too_much: DomainResult = wallet.try_remove_aurum(2000)
	assert_true(too_much.is_failure())
	assert_eq(too_much.error_code, "Wallet.InsufficientAurum")

	assert_true(wallet.try_remove_aurum(250).is_success)
	assert_eq(wallet.aurum, 1000)
	assert_signal_emitted_with_parameters(wallet, "aurum_changed", [-250])


func test_rarity_profile_and_equipment_stats_and_upgrade() -> void:
	var r_data: Dictionary = _make_rarities()
	var rare: Rarity = r_data["rare"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile
	assert_almost_eq(profile.get_total_drop_weight(), 125.0, 0.001)
	assert_true(profile.contains_rarity(rare))

	var base_stats: StatGroup = StatGroup.new(
		StatEnums.ModifierCategory.BASE,
		{StatEnums.Type.P_DEFENSE: 20, StatEnums.Type.STRENGTH: 10}
	)
	var armor_def: ArmorDefinition = ArmorDefinition.new(
		"def_helm", "Iron Helm", "Sturdy helm", 1, 50, 120, "", base_stats, ItemEnums.EquipmentSlot.HEAD, "", profile
	)
	var armor: Armor = Armor.new(armor_def, rare, null, "eq_1")

	assert_eq(armor.get_sell_price(), 100)
	assert_eq(armor.get_buy_price(), 240)

	var total: StatGroup = armor.get_total_stats()
	# P_DEFENSE: 20 * 1.25 = 25
	assert_eq(total.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 25)
	# STRENGTH: 10 * 1.25 = 13 (rounded), then * 1.5 = 20 (rounded)
	assert_eq(total.get_by_type(StatEnums.Type.STRENGTH).get_value(), 20)

	var upg: StatGroup = StatGroup.new(StatEnums.ModifierCategory.UPGRADE, {StatEnums.Type.P_DEFENSE: 10})
	armor.upgrade(upg)
	var updated_total: StatGroup = armor.get_total_stats()
	# (20 + 10) * 1.25 = 38 (rounded)
	assert_eq(updated_total.get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 38)


func test_scrap_profile_yield_scaling_and_cloning() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var mat_profile: RarityProfile = RarityProfile.new([common])
	var iron_def: MaterialDefinition = MaterialDefinition.new("mat_iron", "Iron", "Ore", 99, 5, 10, "", mat_profile)
	var iron: MaterialItem = MaterialItem.new(iron_def)
	var scrap: ScrapProfile = ScrapProfile.new([ItemStack.new(iron, 10)])

	var common_yield: Array[ItemStack] = scrap.get_yield_for_rarity(ItemEnums.RarityType.COMMON)
	var epic_yield: Array[ItemStack] = scrap.get_yield_for_rarity(ItemEnums.RarityType.EPIC)
	assert_eq(common_yield.size(), 1)
	assert_eq(common_yield[0].quantity, 10)
	# Epic is index 3 => 10 * (1.2^3) = 17.28 => 17
	assert_eq(epic_yield[0].quantity, 17)

	# Mutating returned stacks must not affect future scrap queries.
	common_yield[0].quantity = 1
	assert_eq(scrap.get_yield_for_rarity(ItemEnums.RarityType.COMMON)[0].quantity, 10)


func test_item_container_add_stack_remove_transfer_and_sort() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var rare: Rarity = r_data["rare"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile

	var herb_def: MaterialDefinition = MaterialDefinition.new("mat_herb", "Herb", "Green", 5, 2, 5, "", profile)
	var gem_def: MaterialDefinition = MaterialDefinition.new("mat_gem", "Amber", "Shiny", 10, 10, 20, "", profile)
	var armor_def: ArmorDefinition = ArmorDefinition.new(
		"eq_chest", "Chestplate", "Plate", 1, 40, 80, "", null, ItemEnums.EquipmentSlot.CHEST, "", profile
	)

	var container: ItemContainer = Inventory.new(4, null, [], "inv_a")
	var herb_common: MaterialItem = MaterialItem.new(herb_def, common)
	var herb_rare: MaterialItem = MaterialItem.new(herb_def, rare)
	var amber: MaterialItem = MaterialItem.new(gem_def, common)
	var chest: Armor = Armor.new(armor_def, rare, null, "chest_1")

	assert_true(container.try_add_item(ItemQuantityPair.new(herb_common, 7)).is_success)
	assert_eq(container.stacks.size(), 2, "7 herbs with max stack 5 should occupy 2 slots.")
	assert_eq(container.stacks[0].quantity, 5)
	assert_eq(container.stacks[1].quantity, 2)

	# Different rarity should open a new stack rather than merging with common.
	assert_true(container.try_add_item(ItemQuantityPair.new(herb_rare, 3)).is_success)
	assert_eq(container.stacks.size(), 3)

	assert_true(container.try_add_item(ItemQuantityPair.new(chest, 1)).is_success)
	assert_eq(container.stacks.size(), 4)
	assert_true(container.stacks[3] is EquipmentStack)

	# Container is full (4/4); adding new stackable item should fail cleanly.
	var full_res: DomainResult = container.try_add_item(ItemQuantityPair.new(amber, 1))
	assert_true(full_res.is_failure())
	assert_eq(full_res.error_code, ItemContainer.ERROR_CONTAINER_FULL)

	# Removing 3 common herbs consumes smaller stack (2) first, then 1 from stack of 5.
	assert_true(container.try_remove_item(ItemQuantityPair.new(herb_common, 3)).is_success)
	assert_eq(container.stacks.size(), 3)
	assert_eq(container.stacks[0].quantity, 4)

	# Transfer chest to another container.
	var target: ItemContainer = Inventory.new(2, null, [], "inv_b")
	assert_true(container.try_transfer_item(target, ItemQuantityPair.new(chest, 1)).is_success)
	assert_eq(container.stacks.size(), 2)
	assert_eq(target.stacks.size(), 1)

	# Sort by Rarity descending => Rare Herb before Common Herb.
	container.sort_stacks(ItemEnums.SortProperty.RARITY, ItemEnums.SortProperty.NAME, ItemEnums.SortDirection.DESCENDING)
	assert_eq(container.stacks[0].item.rarity.rarity_type, ItemEnums.RarityType.RARE)
	assert_eq(container.stacks[1].item.rarity.rarity_type, ItemEnums.RarityType.COMMON)


func test_inventory_sell_and_buy_flows_and_errors() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile
	var apple_def: MaterialDefinition = MaterialDefinition.new("mat_apple", "Apple", "Red", 20, 5, 12, "", profile)
	var apple: MaterialItem = MaterialItem.new(apple_def, common)

	var buyer: Inventory = Inventory.new(2, Wallet.new(50), [], "buyer")
	var seller: Inventory = Inventory.new(4, Wallet.new(0), [], "seller")
	seller.try_add_item(ItemQuantityPair.new(apple, 10))

	# Too expensive (10 * 12 = 120 > 50)
	var no_gold: DomainResult = buyer.try_buy_items(seller, [ItemQuantityPair.new(apple, 10)])
	assert_true(no_gold.is_failure())
	assert_eq(no_gold.error_code, "Wallet.InsufficientAurum")

	# Buy 3 apples (3 * 12 = 36 Aurum)
	var buy_ok: DomainResult = buyer.try_buy_items(seller, [ItemQuantityPair.new(apple, 3)])
	assert_true(buy_ok.is_success)
	assert_eq(buyer.wallet.aurum, 14)
	assert_eq(buyer.stacks[0].quantity, 3)
	assert_eq(seller.stacks[0].quantity, 7)

	# Sell 2 apples (2 * 5 = 10 Aurum)
	var sell_ok: DomainResult = buyer.try_sell_items([ItemQuantityPair.new(apple, 2)])
	assert_true(sell_ok.is_success)
	assert_eq(buyer.wallet.aurum, 24)
	assert_eq(buyer.stacks[0].quantity, 1)

	# Selling more than owned fails without touching wallet.
	var sell_fail: DomainResult = buyer.try_sell_items([ItemQuantityPair.new(apple, 5)])
	assert_true(sell_fail.is_failure())
	assert_eq(sell_fail.error_code, ItemContainer.ERROR_INSUFFICIENT_QUANTITY)
	assert_eq(buyer.wallet.aurum, 24)


func test_item_container_try_replace_items_atomic_full_capacity() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile

	var iron_def: MaterialDefinition = MaterialDefinition.new("mat_iron", "Iron", "Ore", 10, 4, 8, "", profile)
	var wood_def: MaterialDefinition = MaterialDefinition.new("mat_wood", "Wood", "Timber", 10, 2, 4, "", profile)
	var apple_def: MaterialDefinition = MaterialDefinition.new("mat_apple", "Apple", "Fruit", 10, 2, 4, "", profile)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm", "Helm", "Iron helm", 1, 50, 100, "", null, ItemEnums.EquipmentSlot.HEAD, "", profile
	)

	var eq_1: Armor = Armor.new(helm_def, common, null, "eq_rep_1")
	var eq_2: Armor = Armor.new(helm_def, common, null, "eq_rep_2")
	var eq_3: Armor = Armor.new(helm_def, common, null, "eq_rep_3")
	var apple: MaterialItem = MaterialItem.new(apple_def, common, "mat_rep_apple")
	var iron: MaterialItem = MaterialItem.new(iron_def, common, "mat_rep_iron")
	var wood: MaterialItem = MaterialItem.new(wood_def, common, "mat_rep_wood")

	var container: ItemContainer = ItemContainer.new(3, [], "replace_container")
	container.try_add_item(ItemQuantityPair.new(eq_1, 1))
	container.try_add_item(ItemQuantityPair.new(eq_2, 1))
	container.try_add_item(ItemQuantityPair.new(apple, 1))
	assert_eq(container.stacks.size(), 3)

	var bad_qty: DomainResult = container.try_replace_items(
		[ItemQuantityPair.new(eq_1, 0)],
		[ItemQuantityPair.new(iron, 1)]
	)
	assert_true(bad_qty.is_failure())
	assert_eq(bad_qty.error_code, ItemContainer.ERROR_INVALID_QUANTITY)

	var missing_src: DomainResult = container.try_replace_items(
		[ItemQuantityPair.new(eq_3, 1)],
		[ItemQuantityPair.new(iron, 1)]
	)
	assert_true(missing_src.is_failure())
	assert_eq(missing_src.error_code, ItemContainer.ERROR_INSUFFICIENT_QUANTITY)

	# Removing 1 slot cannot fit 2 brand-new unstackable slots in a 3-slot container.
	var eq_extra_a: Armor = Armor.new(helm_def, common, null, "eq_rep_a")
	var eq_extra_b: Armor = Armor.new(helm_def, common, null, "eq_rep_b")
	var overflow_res: DomainResult = container.try_replace_items(
		[ItemQuantityPair.new(eq_1, 1)],
		[ItemQuantityPair.new(eq_extra_a, 1), ItemQuantityPair.new(eq_extra_b, 1)]
	)
	assert_true(overflow_res.is_failure())
	assert_eq(overflow_res.error_code, ItemContainer.ERROR_CONTAINER_FULL)
	assert_eq(container.stacks.size(), 3)
	assert_true(container.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "eq_rep_1"))

	# Removing 2 equipment slots to add 2 distinct material stacks leaves container valid at 3/3.
	var ok_res: DomainResult = container.try_replace_items(
		[ItemQuantityPair.new(eq_1, 1), ItemQuantityPair.new(eq_2, 1)],
		[ItemQuantityPair.new(iron, 3), ItemQuantityPair.new(wood, 2)]
	)
	assert_true(ok_res.is_success)
	assert_eq(container.stacks.size(), 3)
	assert_false(container.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "eq_rep_1"))
	assert_false(container.stacks.any(func(s: ItemStack) -> bool: return s.item.id == "eq_rep_2"))
	assert_true(container.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_iron" and s.quantity == 3))
	assert_true(container.stacks.any(func(s: ItemStack) -> bool: return s.item.definition.id == "mat_wood" and s.quantity == 2))


func test_inventory_batch_scrap_merged_yield_chunking_and_eligibility() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var epic: Rarity = r_data["epic"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile

	var iron_def: MaterialDefinition = MaterialDefinition.new("mat_iron", "Iron", "Ore", 5, 4, 8, "", profile)
	var iron_base: MaterialItem = MaterialItem.new(iron_def, common, "iron_seed")
	var scrap_profile: ScrapProfile = ScrapProfile.new([ItemStack.new(iron_base, 4)])

	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm", "Helm", "Iron helm", 1, 50, 100, "", null, ItemEnums.EquipmentSlot.HEAD, "", profile, scrap_profile
	)
	var no_scrap_def: ArmorDefinition = ArmorDefinition.new(
		"eq_no_scrap", "Heirloom", "Cannot scrap", 1, 0, 0, "", null, ItemEnums.EquipmentSlot.HEAD, "", profile, null
	)

	var helm_common: Armor = Armor.new(helm_def, common, null, "scrap_helm_c")
	var helm_epic: Armor = Armor.new(helm_def, epic, null, "scrap_helm_e")
	var heirloom: Armor = Armor.new(no_scrap_def, common, null, "scrap_heirloom")
	var mat_item: MaterialItem = MaterialItem.new(iron_def, common, "scrap_mat")

	var common_stack: ItemStack = EquipmentStack.new(helm_common)
	var epic_stack: ItemStack = EquipmentStack.new(helm_epic)
	var heirloom_stack: ItemStack = EquipmentStack.new(heirloom)
	var mat_stack: ItemStack = ItemStack.new(mat_item, 2)

	assert_true(Inventory.is_stack_scrappable(common_stack))
	assert_false(Inventory.is_stack_scrappable(heirloom_stack))
	assert_false(Inventory.is_stack_scrappable(mat_stack))
	assert_false(Inventory.is_stack_scrappable(null))

	assert_true(Inventory.is_stack_sellable(mat_stack))
	assert_false(Inventory.is_stack_sellable(heirloom_stack))
	assert_false(Inventory.is_stack_sellable(null))

	# Common yields 4; Epic yields int(4 * 1.2^3) = 6 clamped to max_stack_size 5 => total 9 split into [5, 4].
	var merged: Array[ItemStack] = Inventory.compute_merged_scrap_yield([common_stack, epic_stack, common_stack])
	assert_eq(merged.size(), 2)
	assert_eq(merged[0].quantity, 5)
	assert_eq(merged[1].quantity, 4)

	# Full 2-slot inventory scrapping both equipment stacks atomically into 2 material chunks.
	var inv: Inventory = Inventory.new(2, Wallet.new(0), [], "inv_scrap_batch")
	inv.try_add_item(ItemQuantityPair.new(helm_common, 1))
	inv.try_add_item(ItemQuantityPair.new(helm_epic, 1))
	assert_eq(inv.stacks.size(), 2)

	var invalid_scrap: DomainResult = inv.try_scrap_stacks([mat_stack])
	assert_true(invalid_scrap.is_failure())
	assert_eq(invalid_scrap.error_code, Inventory.ERROR_NOT_SCRAPPABLE)

	var batch_res: DomainResult = inv.try_scrap_stacks([inv.stacks[0], inv.stacks[1]])
	assert_true(batch_res.is_success)
	assert_eq(inv.stacks.size(), 2)
	var total_iron: int = 0
	for s: ItemStack in inv.stacks:
		assert_eq(s.item.definition.id, "mat_iron")
		total_iron += s.quantity
	assert_eq(total_iron, 9)


func test_item_container_unseen_new_flags_stacking_and_mark_seen() -> void:
	var r_data: Dictionary = _make_rarities()
	var common: Rarity = r_data["common"] as Rarity
	var profile: RarityProfile = r_data["profile"] as RarityProfile

	var herb_def: MaterialDefinition = MaterialDefinition.new("mat_herb_new", "Herb", "Green", 10, 2, 5, "", profile)
	var stone_def: MaterialDefinition = MaterialDefinition.new("mat_stone_new", "Stone", "Grey", 10, 1, 2, "", profile)
	var helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_helm_new", "Helm", "Iron helm", 1, 50, 100, "", null, ItemEnums.EquipmentSlot.HEAD, "", profile
	)

	var container: ItemContainer = Inventory.new(8, null, [], "inv_unseen")
	var unseen_events: Array[int] = [0]
	container.unseen_changed.connect(func() -> void:
		unseen_events[0] += 1
	)

	assert_false(container.has_unseen_items())
	assert_eq(container.get_unseen_stack_count(), 0)

	# Default try_add_item leaves new stacks seen (is_new = false) and does not emit unseen_changed.
	var herb_a: MaterialItem = MaterialItem.new(herb_def, common, "herb_a")
	assert_true(container.try_add_item(ItemQuantityPair.new(herb_a, 2)).is_success)
	assert_eq(container.stacks.size(), 1)
	assert_false(container.stacks[0].is_new)
	assert_eq(container.get_unseen_stack_count(), 0)
	assert_eq(unseen_events[0], 0)

	# Adding with mark_new = true to an existing seen stackable stack flips is_new to true.
	var herb_b: MaterialItem = MaterialItem.new(herb_def, common, "herb_b")
	assert_true(container.try_add_item(ItemQuantityPair.new(herb_b, 3), true).is_success)
	assert_eq(container.stacks.size(), 1)
	assert_eq(container.stacks[0].quantity, 5)
	assert_true(container.stacks[0].is_new)
	assert_true(container.has_unseen_items())
	assert_eq(container.get_unseen_stack_count(), 1)
	assert_eq(unseen_events[0], 1)

	# Default try_add_item on an already unseen stack must NOT clear is_new.
	assert_true(container.try_add_item(ItemQuantityPair.new(MaterialItem.new(herb_def, common, "herb_c"), 1)).is_success)
	assert_true(container.stacks[0].is_new)
	assert_eq(unseen_events[0], 1)

	# Adding equipment and batch items with mark_new = true marks each created stack unseen.
	var helm_1: Armor = Armor.new(helm_def, common, null, "helm_new_1")
	assert_true(container.try_add_item(ItemQuantityPair.new(helm_1, 1), true).is_success)
	assert_true(container.stacks[1] is EquipmentStack)
	assert_true(container.stacks[1].is_new)
	assert_eq(container.get_unseen_stack_count(), 2)
	assert_eq(unseen_events[0], 2)

	var stone: MaterialItem = MaterialItem.new(stone_def, common, "stone_new_1")
	var helm_2: Armor = Armor.new(helm_def, common, null, "helm_new_2")
	assert_true(container.try_add_items([ItemQuantityPair.new(stone, 2), ItemQuantityPair.new(helm_2, 1)], true).is_success)
	assert_eq(container.get_unseen_stack_count(), 4)
	assert_eq(unseen_events[0], 3)

	# mark_stack_seen emits only when clearing an unseen stack belonging to this container.
	var foreign_stack: ItemStack = ItemStack.new(MaterialItem.new(stone_def, common, "foreign"), 1, "foreign_id", true)
	assert_false(container.mark_stack_seen(foreign_stack))
	assert_false(container.mark_stack_seen(null))
	assert_eq(unseen_events[0], 3)

	assert_true(container.mark_stack_seen(container.stacks[1]))
	assert_false(container.stacks[1].is_new)
	assert_eq(container.get_unseen_stack_count(), 3)
	assert_eq(unseen_events[0], 4)
	assert_false(container.mark_stack_seen(container.stacks[1]))
	assert_eq(unseen_events[0], 4)

	# mark_stacks_seen_by_ids clears only matching unseen stacks and emits once.
	var cleared_by_id: int = container.mark_stacks_seen_by_ids([container.stacks[0].id, container.stacks[2].id, "missing_id"])
	assert_eq(cleared_by_id, 2)
	assert_eq(container.get_unseen_stack_count(), 1)
	assert_eq(unseen_events[0], 5)
	assert_eq(container.mark_stacks_seen_by_ids([container.stacks[0].id]), 0)
	assert_eq(unseen_events[0], 5)

	# mark_all_seen clears remaining unseen stacks and emits once.
	assert_eq(container.mark_all_seen(), 1)
	assert_false(container.has_unseen_items())
	assert_eq(container.get_unseen_stack_count(), 0)
	assert_eq(unseen_events[0], 6)
	assert_eq(container.mark_all_seen(), 0)
	assert_eq(unseen_events[0], 6)
