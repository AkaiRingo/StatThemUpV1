class_name ItemContainer
extends RefCounted

## Capacity-bounded container managing ItemStack slots, stacking, removal, transfer, and sorting.

signal changed()
signal item_added()
signal unseen_changed()

const ERROR_CONTAINER_FULL: String = "ItemContainer.Full"
const ERROR_INSUFFICIENT_QUANTITY: String = "ItemContainer.InsufficientQuantity"
const ERROR_INVALID_QUANTITY: String = "ItemContainer.InvalidQuantity"

var id: String = ""
var base_size: int = GameConfig.INVENTORY_DEFAULT_SIZE
var bonus_size: int = 0
var size: int:
	get:
		return maxi(0, base_size + bonus_size)
	set(value):
		base_size = maxi(0, value - bonus_size)
var stacks: Array[ItemStack] = []


func _init(
	p_size: int = GameConfig.INVENTORY_DEFAULT_SIZE,
	p_stacks: Array[ItemStack] = [],
	p_id: String = ""
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	base_size = maxi(0, p_size)
	bonus_size = 0
	stacks = p_stacks.duplicate()


func set_bonus_size(p_bonus: int) -> bool:
	var clamped: int = maxi(0, p_bonus)
	if clamped == bonus_size:
		return false
	bonus_size = clamped
	changed.emit()
	return true


func try_add_item(pair: ItemQuantityPair, mark_new: bool = false) -> DomainResult:
	if pair == null or pair.item == null or pair.quantity <= 0:
		return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_space_for([pair]):
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")

	_internal_add_item(pair, mark_new)
	changed.emit()
	item_added.emit()
	if mark_new:
		unseen_changed.emit()
	return DomainResult.ok(true)


func try_add_items(pairs: Array[ItemQuantityPair], mark_new: bool = false) -> DomainResult:
	for pair: ItemQuantityPair in pairs:
		if pair == null or pair.item == null or pair.quantity <= 0:
			return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_space_for(pairs):
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")

	for pair: ItemQuantityPair in pairs:
		_internal_add_item(pair, mark_new)

	changed.emit()
	item_added.emit()
	if mark_new and not pairs.is_empty():
		unseen_changed.emit()
	return DomainResult.ok(true)


func try_remove_item(pair: ItemQuantityPair) -> DomainResult:
	if pair == null or pair.item == null or pair.quantity <= 0:
		return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_sufficient_quantity(pair):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")

	_internal_remove_item(pair)
	changed.emit()
	return DomainResult.ok(true)


func try_transfer_item(to_container: ItemContainer, pair: ItemQuantityPair) -> DomainResult:
	if to_container == null or pair == null or pair.item == null or pair.quantity <= 0:
		return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_sufficient_quantity(pair):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")
	if not to_container.has_space_for([pair]):
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")

	_internal_remove_item(pair)
	to_container._internal_add_item(pair)
	changed.emit()
	to_container.changed.emit()
	to_container.item_added.emit()
	return DomainResult.ok(true)


func simple_space_check(needed_space: int = 1) -> DomainResult:
	if needed_space <= 0:
		return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if stacks.size() + needed_space > size:
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")
	return DomainResult.ok(true)


func try_replace_items(
	remove_pairs: Array[ItemQuantityPair],
	add_pairs: Array[ItemQuantityPair],
	mark_new: bool = false
) -> DomainResult:
	for pair: ItemQuantityPair in remove_pairs:
		if pair == null or pair.item == null or pair.quantity <= 0:
			return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	for pair: ItemQuantityPair in add_pairs:
		if pair == null or pair.item == null or pair.quantity <= 0:
			return DomainResult.fail(ERROR_INVALID_QUANTITY, "Item quantity must be greater than zero.")
	if not has_sufficient_quantities(remove_pairs):
		return DomainResult.fail(ERROR_INSUFFICIENT_QUANTITY, "Not enough items available.")
	if not has_space_after_removing(remove_pairs, add_pairs):
		return DomainResult.fail(ERROR_CONTAINER_FULL, "The container is full.")

	for pair: ItemQuantityPair in remove_pairs:
		_internal_remove_item(pair)
	for pair: ItemQuantityPair in add_pairs:
		_internal_add_item(pair, mark_new)

	changed.emit()
	if not add_pairs.is_empty():
		item_added.emit()
		if mark_new:
			unseen_changed.emit()
	return DomainResult.ok(true)


func clear_stacks() -> Array[ItemStack]:
	var removed: Array[ItemStack] = stacks.duplicate()
	stacks.clear()
	changed.emit()
	return removed


func has_space_for(items: Array[ItemQuantityPair]) -> bool:
	var temp_stacks: Array[Dictionary] = _build_temp_stacks()
	return _simulate_add_into_temp_stacks(temp_stacks, items, stacks.size())


func has_space_after_removing(
	remove_pairs: Array[ItemQuantityPair],
	add_pairs: Array[ItemQuantityPair]
) -> bool:
	var temp_stacks: Array[Dictionary] = _build_temp_stacks()
	var invalid_slots: int = stacks.size() - temp_stacks.size()

	for pair: ItemQuantityPair in remove_pairs:
		if pair == null or pair.item == null or pair.item.definition == null or pair.quantity <= 0:
			return false
		var remaining: int = pair.quantity
		var is_stackable: bool = pair.item.definition.is_stackable()
		var target_rarity: int = int(pair.item.rarity.rarity_type) if pair.item.rarity != null else 0

		var matching_indices: Array[int] = []
		for i: int in range(temp_stacks.size()):
			var entry: Dictionary = temp_stacks[i]
			if is_stackable:
				if str(entry["def_id"]) == pair.item.definition.id and int(entry["rarity_type"]) == target_rarity:
					matching_indices.append(i)
			else:
				if str(entry["item_id"]) == pair.item.id:
					matching_indices.append(i)

		matching_indices.sort_custom(func(idx_a: int, idx_b: int) -> bool:
			return int(temp_stacks[idx_a]["quantity"]) < int(temp_stacks[idx_b]["quantity"])
		)

		var depleted_indices: Array[int] = []
		for idx: int in matching_indices:
			if remaining <= 0:
				break
			var entry: Dictionary = temp_stacks[idx]
			var available_qty: int = int(entry["quantity"])
			var consume: int = mini(available_qty, remaining)
			var new_qty: int = available_qty - consume
			entry["quantity"] = new_qty
			remaining -= consume
			if new_qty <= 0:
				depleted_indices.append(idx)

		if remaining > 0:
			return false

		depleted_indices.sort()
		for j: int in range(depleted_indices.size() - 1, -1, -1):
			temp_stacks.remove_at(depleted_indices[j])

	return _simulate_add_into_temp_stacks(temp_stacks, add_pairs, invalid_slots + temp_stacks.size())


func _build_temp_stacks() -> Array[Dictionary]:
	var temp_stacks: Array[Dictionary] = []
	for s: ItemStack in stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		var r_type: int = int(s.item.rarity.rarity_type) if s.item.rarity != null else 0
		temp_stacks.append({
			"item_id": s.item.id,
			"def_id": s.item.definition.id,
			"rarity_type": r_type,
			"quantity": s.quantity,
			"max_stack_size": maxi(1, s.item.definition.max_stack_size),
			"is_stackable": s.item.definition.is_stackable(),
		})
	return temp_stacks


func _simulate_add_into_temp_stacks(
	temp_stacks: Array[Dictionary],
	add_pairs: Array[ItemQuantityPair],
	initial_used_slots: int = -1
) -> bool:
	var used_slots: int = temp_stacks.size() if initial_used_slots < 0 else initial_used_slots
	for pair: ItemQuantityPair in add_pairs:
		if pair == null or pair.item == null or pair.item.definition == null:
			return false
		var remaining: int = pair.quantity
		var definition: ItemDefinition = pair.item.definition
		var r_type: int = int(pair.item.rarity.rarity_type) if pair.item.rarity != null else 0

		for entry: Dictionary in temp_stacks:
			if str(entry["def_id"]) == definition.id \
			and int(entry["rarity_type"]) == r_type \
			and int(entry["quantity"]) < int(entry["max_stack_size"]):
				var space: int = int(entry["max_stack_size"]) - int(entry["quantity"])
				var take: int = mini(space, remaining)
				entry["quantity"] = int(entry["quantity"]) + take
				remaining -= take
				if remaining <= 0:
					break

		if remaining > 0:
			var max_sz: int = maxi(1, definition.max_stack_size)
			var slots_needed: int = int(ceil(float(remaining) / float(max_sz)))
			used_slots += slots_needed
			var left_to_add: int = remaining
			while left_to_add > 0:
				var chunk: int = mini(left_to_add, max_sz)
				temp_stacks.append({
					"item_id": "",
					"def_id": definition.id,
					"rarity_type": r_type,
					"quantity": chunk,
					"max_stack_size": max_sz,
					"is_stackable": definition.is_stackable(),
				})
				left_to_add -= chunk

		if used_slots > size:
			return false

	return used_slots <= size


func has_sufficient_quantity(pair: ItemQuantityPair) -> bool:
	if pair == null:
		return false
	if pair.quantity <= 0:
		return true
	if pair.item == null or pair.item.definition == null:
		return false

	var available: int = 0
	var is_stackable: bool = pair.item.definition.is_stackable()
	var target_rarity: int = int(pair.item.rarity.rarity_type) if pair.item.rarity != null else 0

	for s: ItemStack in stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		if is_stackable:
			var s_rarity: int = int(s.item.rarity.rarity_type) if s.item.rarity != null else 0
			if s.item.definition.id == pair.item.definition.id and s_rarity == target_rarity:
				available += s.quantity
		else:
			if s.item.id == pair.item.id:
				available += s.quantity

	return available >= pair.quantity


func has_sufficient_quantities(pairs: Array[ItemQuantityPair]) -> bool:
	var grouped_requirements: Dictionary = {}
	for pair: ItemQuantityPair in pairs:
		if pair == null or pair.item == null or pair.item.definition == null:
			return false
		if pair.quantity <= 0:
			continue
		var key: String = _get_requirement_key(pair.item)
		grouped_requirements[key] = int(grouped_requirements.get(key, 0)) + pair.quantity

	var available_by_key: Dictionary = {}
	for s: ItemStack in stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		var key: String = _get_requirement_key(s.item)
		available_by_key[key] = int(available_by_key.get(key, 0)) + s.quantity

	for key: String in grouped_requirements.keys():
		if int(available_by_key.get(key, 0)) < int(grouped_requirements[key]):
			return false

	return true


func sort_stacks(
	primary: ItemEnums.SortProperty,
	secondary: ItemEnums.SortProperty,
	direction: ItemEnums.SortDirection
) -> void:
	var asc: bool = direction == ItemEnums.SortDirection.ASCENDING
	stacks.sort_custom(func(a: ItemStack, b: ItemStack) -> bool:
		var cmp_primary: int = _compare_by_property(a, b, primary)
		if cmp_primary != 0:
			return cmp_primary < 0 if asc else cmp_primary > 0
		if primary != secondary:
			var cmp_secondary: int = _compare_by_property(a, b, secondary)
			if cmp_secondary != 0:
				return cmp_secondary < 0 if asc else cmp_secondary > 0
		return a.quantity > b.quantity
	)
	changed.emit()


func get_unseen_stack_count() -> int:
	var count: int = 0
	for s: ItemStack in stacks:
		if s != null and s.is_new:
			count += 1
	return count


func has_unseen_items() -> bool:
	return get_unseen_stack_count() > 0


func mark_stack_seen(stack: ItemStack) -> bool:
	if stack == null or not stack.is_new or not stacks.has(stack):
		return false
	stack.is_new = false
	unseen_changed.emit()
	return true


func mark_stacks_seen_by_ids(stack_ids: Array[String]) -> int:
	if stack_ids.is_empty():
		return 0
	var id_set: Dictionary = {}
	for raw_id: String in stack_ids:
		if not raw_id.is_empty():
			id_set[raw_id] = true
	if id_set.is_empty():
		return 0
	var cleared: int = 0
	for s: ItemStack in stacks:
		if s != null and s.is_new and id_set.has(s.id):
			s.is_new = false
			cleared += 1
	if cleared > 0:
		unseen_changed.emit()
	return cleared


func mark_all_seen() -> int:
	var cleared: int = 0
	for s: ItemStack in stacks:
		if s != null and s.is_new:
			s.is_new = false
			cleared += 1
	if cleared > 0:
		unseen_changed.emit()
	return cleared


func _internal_add_item(pair: ItemQuantityPair, mark_new: bool = false) -> void:
	var item_obj: Item = pair.item
	var rest_quantity: int = _fill_existing_stacks(pair, mark_new)
	if rest_quantity <= 0:
		return

	var max_sz: int = item_obj.definition.max_stack_size if item_obj.definition != null else GameConfig.ITEM_MAX_STACK_SIZE
	var current_item_to_use: Item = item_obj

	while rest_quantity > 0:
		var amount_to_add: int = mini(rest_quantity, max_sz)
		var slot: ItemStack = EquipmentStack.new(current_item_to_use as Equipment, "", mark_new) if current_item_to_use is Equipment else ItemStack.new(current_item_to_use, amount_to_add, "", mark_new)
		stacks.append(slot)
		rest_quantity -= amount_to_add
		if rest_quantity > 0:
			current_item_to_use = item_obj.clone_item()


func _fill_existing_stacks(pair: ItemQuantityPair, mark_new: bool = false) -> int:
	var item_obj: Item = pair.item
	if item_obj == null or item_obj.definition == null:
		return pair.quantity
	var target_rarity: int = int(item_obj.rarity.rarity_type) if item_obj.rarity != null else 0
	var remaining: int = pair.quantity
	var max_sz: int = item_obj.definition.max_stack_size

	for s: ItemStack in stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		var s_rarity: int = int(s.item.rarity.rarity_type) if s.item.rarity != null else 0
		if s.item.definition.id == item_obj.definition.id \
		and s_rarity == target_rarity \
		and s.quantity < max_sz:
			var space_left: int = max_sz - s.quantity
			var amount_to_stack: int = mini(space_left, remaining)
			s.quantity += amount_to_stack
			if mark_new and amount_to_stack > 0:
				s.is_new = true
			remaining -= amount_to_stack
			if remaining <= 0:
				break

	return remaining


func _internal_remove_item(pair: ItemQuantityPair) -> void:
	var item_obj: Item = pair.item
	if item_obj == null or item_obj.definition == null:
		return
	var remaining: int = pair.quantity
	var is_stackable: bool = item_obj.definition.is_stackable()
	var target_rarity: int = int(item_obj.rarity.rarity_type) if item_obj.rarity != null else 0

	var matching: Array[ItemStack] = []
	for s: ItemStack in stacks:
		if s == null or s.item == null or s.item.definition == null:
			continue
		if is_stackable:
			var s_rarity: int = int(s.item.rarity.rarity_type) if s.item.rarity != null else 0
			if s.item.definition.id == item_obj.definition.id and s_rarity == target_rarity:
				matching.append(s)
		else:
			if s.item.id == item_obj.id:
				matching.append(s)

	matching.sort_custom(func(a: ItemStack, b: ItemStack) -> bool:
		return a.quantity < b.quantity
	)

	for s: ItemStack in matching:
		if remaining <= 0:
			break
		var amount_to_consume: int = mini(s.quantity, remaining)
		s.quantity -= amount_to_consume
		remaining -= amount_to_consume
		if s.quantity <= 0:
			stacks.erase(s)


func _get_requirement_key(item_obj: Item) -> String:
	if item_obj.definition != null and item_obj.definition.is_stackable():
		var r_type: int = int(item_obj.rarity.rarity_type) if item_obj.rarity != null else 0
		return "stack:%s:%d" % [item_obj.definition.id, r_type]
	return "unique:%s" % item_obj.id


func _compare_by_property(a: ItemStack, b: ItemStack, prop: ItemEnums.SortProperty) -> int:
	match prop:
		ItemEnums.SortProperty.CATEGORY:
			var cat_a: int = int(a.item.definition.category) if (a.item != null and a.item.definition != null) else 0
			var cat_b: int = int(b.item.definition.category) if (b.item != null and b.item.definition != null) else 0
			return -1 if cat_a < cat_b else (1 if cat_a > cat_b else 0)
		ItemEnums.SortProperty.RARITY:
			var rar_a: int = int(a.item.rarity.rarity_type) if (a.item != null and a.item.rarity != null) else 0
			var rar_b: int = int(b.item.rarity.rarity_type) if (b.item != null and b.item.rarity != null) else 0
			return -1 if rar_a < rar_b else (1 if rar_a > rar_b else 0)
		_:
			var name_a: String = a.item.definition.get_localized_name() if (a.item != null and a.item.definition != null) else ""
			var name_b: String = b.item.definition.get_localized_name() if (b.item != null and b.item.definition != null) else ""
			var cmp: int = name_a.nocasecmp_to(name_b)
			if cmp != 0:
				return -1 if cmp < 0 else 1
			var case_cmp: int = name_a.casecmp_to(name_b)
			return -1 if case_cmp < 0 else (1 if case_cmp > 0 else 0)
