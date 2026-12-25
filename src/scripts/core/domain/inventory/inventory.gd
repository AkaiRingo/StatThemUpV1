class_name Inventory
extends ItemContainer

## Player or shop inventory pairing an ItemContainer with an Aurum Wallet.

const ERROR_BUY_INVALID_QUANTITY: String = "Inventory.InvalidQuantity"
const ERROR_NOT_SCRAPPABLE: String = "Inventory.NotScrappable"
const ERROR_NOT_USABLE: String = "Inventory.NotUsable"
const ERROR_INVALID_TARGET: String = "Inventory.InvalidTarget"

var wallet: Wallet = null


func _init(
	p_size: int = GameConfig.INVENTORY_DEFAULT_SIZE,
	p_wallet: Wallet = null,
	p_stacks: Array[ItemStack] = [],
	p_id: String = ""
) -> void:
	super(p_size, p_stacks, p_id)
	wallet = p_wallet if p_wallet != null else Wallet.new()


func try_sell_items(pairs: Array[ItemQuantityPair]) -> DomainResult:
	for pair: ItemQuantityPair in pairs:
		if pair == null or pair.item == null or pair.quantity <= 0:
			return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_sufficient_quantities(pairs):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")

	var total_gained: int = 0
	for pair: ItemQuantityPair in pairs:
		total_gained += pair.quantity * pair.item.get_sell_price()
		_internal_remove_item(pair)

	var wallet_res: DomainResult = wallet.try_add_aurum(total_gained)
	if wallet_res.is_failure():
		return wallet_res

	changed.emit()
	return DomainResult.ok(true)


func try_buy_items(from_inventory: Inventory, pairs: Array[ItemQuantityPair]) -> DomainResult:
	if from_inventory == null:
		return DomainResult.fail(ERROR_BUY_INVALID_QUANTITY, "Source inventory must not be null.")
	for pair: ItemQuantityPair in pairs:
		if pair == null or pair.item == null or pair.quantity <= 0:
			return DomainResult.fail(ERROR_BUY_INVALID_QUANTITY, "Item quantity must be greater than zero.")

	var total_cost: int = 0
	for pair: ItemQuantityPair in pairs:
		total_cost += pair.quantity * pair.item.get_buy_price()

	if wallet.aurum < total_cost:
		return DomainResult.fail("Wallet.InsufficientAurum", "Not enough Aurum.")
	if not has_space_for(pairs):
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")
	if not from_inventory.has_sufficient_quantities(pairs):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")

	for pair: ItemQuantityPair in pairs:
		from_inventory._internal_remove_item(pair)
		_internal_add_item(pair)

	var pay_res: DomainResult = wallet.try_remove_aurum(total_cost)
	if pay_res.is_failure():
		return pay_res

	changed.emit()
	item_added.emit()
	from_inventory.changed.emit()
	return DomainResult.ok(true)


static func _get_scrap_profile(item: Item) -> ScrapProfile:
	if item == null:
		return null
	if item is Equipment and item.definition is EquipmentDefinition:
		return (item.definition as EquipmentDefinition).scrap_profile
	if item is RuneItem and item.definition is RuneDefinition:
		return (item.definition as RuneDefinition).scrap_profile
	return null


static func is_stack_scrappable(stack: ItemStack) -> bool:
	if stack == null or stack.item == null or stack.quantity <= 0 or stack.item.rarity == null:
		return false
	return _get_scrap_profile(stack.item) != null


static func is_stack_sellable(stack: ItemStack) -> bool:
	if stack == null or stack.item == null or stack.quantity <= 0:
		return false
	return stack.item.get_sell_price() > 0


static func is_stack_usable(stack: ItemStack) -> bool:
	if stack == null or stack.quantity <= 0 or not (stack.item is Consumable):
		return false
	return (stack.item as Consumable).has_effect()


func try_use_consumable(stack: ItemStack, target_team: Team) -> DomainResult:
	if not is_stack_usable(stack):
		return DomainResult.fail(ERROR_NOT_USABLE, "Selected item cannot be used.")
	if target_team == null:
		return DomainResult.fail(ERROR_INVALID_TARGET, "Target team must not be null.")
	var pair: ItemQuantityPair = ItemQuantityPair.new(stack.item, 1)
	if not has_sufficient_quantity(pair):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")
	var con_def: ConsumableDefinition = (stack.item as Consumable).get_consumable_definition()
	var buff: TeamBuff = TeamBuff.from_consumable(con_def)
	if buff == null:
		return DomainResult.fail(ERROR_NOT_USABLE, "Selected item cannot be used.")
	var remove_res: DomainResult = try_remove_item(pair)
	if remove_res.is_failure():
		return remove_res
	var applied: TeamBuff = target_team.apply_buff(buff)
	return DomainResult.ok(applied)


static func compute_merged_scrap_yield(target_stacks: Array[ItemStack]) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	var seen_item_ids: Dictionary = {}
	var ordered_keys: Array[String] = []
	var grouped: Dictionary = {}

	for stack: ItemStack in target_stacks:
		if not is_stack_scrappable(stack):
			continue
		var item_obj: Item = stack.item
		var dedupe_key: String = item_obj.id if not item_obj.id.is_empty() else str(stack.get_instance_id())
		if seen_item_ids.has(dedupe_key):
			continue
		seen_item_ids[dedupe_key] = true

		var scrap_profile: ScrapProfile = _get_scrap_profile(item_obj)
		var stack_mult: int = maxi(1, stack.quantity)
		var single_yield: Array[ItemStack] = scrap_profile.get_yield_for_rarity(item_obj.rarity.rarity_type)
		for y_stack: ItemStack in single_yield:
			if y_stack == null or y_stack.item == null or y_stack.item.definition == null or y_stack.quantity <= 0:
				continue
			var y_rarity: int = int(y_stack.item.rarity.rarity_type) if y_stack.item.rarity != null else 0
			var key: String = "%s:%d" % [y_stack.item.definition.id, y_rarity]
			if not grouped.has(key):
				ordered_keys.append(key)
				grouped[key] = {
					"sample": y_stack.item,
					"quantity": 0,
				}
			var entry: Dictionary = grouped[key] as Dictionary
			entry["quantity"] = int(entry["quantity"]) + y_stack.quantity * stack_mult

	for key: String in ordered_keys:
		var entry: Dictionary = grouped[key] as Dictionary
		var sample_item: Item = entry["sample"] as Item
		var remaining: int = int(entry["quantity"])
		var max_sz: int = maxi(1, sample_item.definition.max_stack_size)
		while remaining > 0:
			var chunk: int = mini(remaining, max_sz)
			out.append(ItemStack.new(sample_item.clone_item(), chunk))
			remaining -= chunk

	return out


func try_scrap_stacks(target_stacks: Array[ItemStack]) -> DomainResult:
	if target_stacks.is_empty():
		return DomainResult.fail(ERROR_NOT_SCRAPPABLE, "Selected item cannot be scrapped.")

	var unique_stacks: Array[ItemStack] = []
	var seen_item_ids: Dictionary = {}
	for stack: ItemStack in target_stacks:
		if not is_stack_scrappable(stack):
			return DomainResult.fail(ERROR_NOT_SCRAPPABLE, "Selected item cannot be scrapped.")
		var item_obj: Item = stack.item
		var dedupe_key: String = item_obj.id if not item_obj.id.is_empty() else str(stack.get_instance_id())
		if seen_item_ids.has(dedupe_key):
			continue
		seen_item_ids[dedupe_key] = true
		unique_stacks.append(stack)

	if unique_stacks.is_empty():
		return DomainResult.fail(ERROR_NOT_SCRAPPABLE, "Selected item cannot be scrapped.")

	var remove_pairs: Array[ItemQuantityPair] = []
	for stack: ItemStack in unique_stacks:
		remove_pairs.append(ItemQuantityPair.new(stack.item, maxi(1, stack.quantity)))

	var merged_yield: Array[ItemStack] = Inventory.compute_merged_scrap_yield(unique_stacks)
	var add_pairs: Array[ItemQuantityPair] = []
	for ys: ItemStack in merged_yield:
		if ys != null and ys.item != null and ys.quantity > 0:
			add_pairs.append(ItemQuantityPair.new(ys.item, ys.quantity))

	var replace_res: DomainResult = try_replace_items(remove_pairs, add_pairs)
	if replace_res.is_failure():
		return replace_res

	return DomainResult.ok(merged_yield)
