class_name Inventory
extends ItemContainer

## Player or shop inventory pairing an ItemContainer with an Aurum Wallet.

const ERROR_BUY_INVALID_QUANTITY: String = "Inventory.InvalidQuantity"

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
