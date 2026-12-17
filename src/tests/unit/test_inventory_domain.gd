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
