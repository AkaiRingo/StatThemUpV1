class_name CharacterEquipmentController
extends RefCounted

## Coordinates equip, dequip, replace, and inventory lookup between Character.equipment_group and Inventory.

var _inventory_override: Inventory = null


func _init(p_inventory: Inventory = null) -> void:
	_inventory_override = p_inventory


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory


func get_inventory() -> Inventory:
	return _get_inventory()


func equip(character: Character, new_equipment: Equipment) -> bool:
	var inv: Inventory = _get_inventory()
	if character == null or character.equipment_group == null or new_equipment == null or inv == null:
		return false
	var remove_res: DomainResult = inv.try_remove_item(ItemQuantityPair.new(new_equipment, 1))
	if remove_res.is_failure():
		return false
	var prev: Equipment = character.equipment_group.swap_or_add_equipment(new_equipment)
	if prev != null:
		var return_res: DomainResult = inv.try_add_item(ItemQuantityPair.new(prev, 1))
		if return_res.is_failure():
			character.equipment_group.swap_or_add_equipment(prev)
			inv.try_add_item(ItemQuantityPair.new(new_equipment, 1))
			return false
	return true


func dequip(character: Character, equipment_stack: EquipmentStack) -> bool:
	var inv: Inventory = _get_inventory()
	if character == null or character.equipment_group == null or equipment_stack == null or inv == null:
		return false
	if not (equipment_stack.item is Equipment):
		return false
	var add_res: DomainResult = inv.try_add_item(ItemQuantityPair.new(equipment_stack.item, 1))
	if add_res.is_failure():
		return false
	character.equipment_group.dequip_by_slot(get_equipment_slot_from(equipment_stack))
	return true


func replace(character: Character, old_stack: EquipmentStack, new_equipment: Equipment) -> bool:
	var inv: Inventory = _get_inventory()
	if character == null or character.equipment_group == null or old_stack == null or new_equipment == null or inv == null:
		return false
	if not (old_stack.item is Equipment):
		return false
	if not (new_equipment.definition is EquipmentDefinition):
		return false
	if get_equipment_slot_from(old_stack) != (new_equipment.definition as EquipmentDefinition).slot:
		return false

	var remove_res: DomainResult = inv.try_remove_item(ItemQuantityPair.new(new_equipment, 1))
	if remove_res.is_failure():
		return false

	var add_res: DomainResult = inv.try_add_item(ItemQuantityPair.new(old_stack.item, 1))
	if add_res.is_failure():
		inv.try_add_item(ItemQuantityPair.new(new_equipment, 1))
		return false

	character.equipment_group.swap_or_add_equipment(new_equipment)
	return true


func get_available_equipment_for_slot(slot: ItemEnums.EquipmentSlot) -> Array[ItemStack]:
	var result: Array[ItemStack] = []
	var inv: Inventory = _get_inventory()
	if inv == null:
		return result
	for stack: ItemStack in inv.stacks:
		if stack == null or stack.quantity <= 0 or stack.item == null or not (stack.item is Equipment):
			continue
		if not (stack.item.definition is EquipmentDefinition):
			continue
		var eq_def: EquipmentDefinition = stack.item.definition as EquipmentDefinition
		if eq_def.slot == slot:
			result.append(stack)

	result.sort_custom(
		func(a: ItemStack, b: ItemStack) -> bool:
			var ra: int = int(a.item.rarity.rarity_type) if a.item.rarity != null else 0
			var rb: int = int(b.item.rarity.rarity_type) if b.item.rarity != null else 0
			if ra != rb:
				return ra > rb
			var na: String = a.item.definition.get_localized_name()
			var nb: String = b.item.definition.get_localized_name()
			return na.nocasecmp_to(nb) < 0
	)
	return result


static func get_inventory_equipment_counts_by_slot(inv: Inventory) -> Dictionary:
	var counts: Dictionary = {}
	if inv == null:
		return counts
	for stack: ItemStack in inv.stacks:
		if stack == null or stack.quantity <= 0 or stack.item == null or not (stack.item is Equipment):
			continue
		if not (stack.item.definition is EquipmentDefinition):
			continue
		var slot: ItemEnums.EquipmentSlot = (stack.item.definition as EquipmentDefinition).slot
		counts[slot] = int(counts.get(slot, 0)) + 1
	return counts


static func get_equippable_empty_slot_counts(character: Character, inv: Inventory) -> Dictionary:
	var out: Dictionary = {}
	if character == null or character.equipment_group == null or inv == null:
		return out
	var inv_counts: Dictionary = get_inventory_equipment_counts_by_slot(inv)
	if inv_counts.is_empty():
		return out
	for slot: ItemEnums.EquipmentSlot in ItemEnums.all_equipment_slots():
		if character.equipment_group.get_by_slot(slot) != null:
			continue
		var avail_count: int = int(inv_counts.get(slot, 0))
		if avail_count > 0:
			out[slot] = avail_count
	return out


static func get_equippable_empty_slots(character: Character, inv: Inventory) -> Array[ItemEnums.EquipmentSlot]:
	var out: Array[ItemEnums.EquipmentSlot] = []
	var counts: Dictionary = get_equippable_empty_slot_counts(character, inv)
	for slot: ItemEnums.EquipmentSlot in ItemEnums.all_equipment_slots():
		if counts.has(slot):
			out.append(slot)
	return out


func get_equippable_empty_slot_counts_for(character: Character) -> Dictionary:
	return CharacterEquipmentController.get_equippable_empty_slot_counts(character, _get_inventory())


static func get_equipment_slot_from(equipment_stack: EquipmentStack) -> ItemEnums.EquipmentSlot:
	if equipment_stack == null or equipment_stack.item == null or not (equipment_stack.item.definition is EquipmentDefinition):
		return ItemEnums.EquipmentSlot.HEAD
	return (equipment_stack.item.definition as EquipmentDefinition).slot


func _get_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	if GameStateService.instance != null:
		return GameStateService.instance.get_inventory()
	return null
