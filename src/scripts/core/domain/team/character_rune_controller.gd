class_name CharacterRuneController
extends RefCounted

## Coordinates inventory-safe socketing, unsocketing, replacing, and lookup of skill runes.

var _inventory_override: Inventory = null
var _registry_override: ItemRegistry = null


func _init(p_inventory: Inventory = null, p_registry: ItemRegistry = null) -> void:
	_inventory_override = p_inventory
	_registry_override = p_registry


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory


func set_registry(registry: ItemRegistry) -> void:
	_registry_override = registry


func get_inventory() -> Inventory:
	return _get_inventory()


func get_registry() -> ItemRegistry:
	return _get_registry()


func socket_rune(
	character: Character,
	skill_id: String,
	slot_index: int,
	rune_item: RuneItem
) -> DomainResult:
	var inv: Inventory = _get_inventory()
	if character == null or rune_item == null or inv == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))
	var existing: Dictionary = character.get_socketed_rune(skill_id, slot_index)
	if not existing.is_empty():
		return replace_rune(character, skill_id, slot_index, rune_item)

	var rune_def: RuneDefinition = rune_item.get_rune_definition()
	var check: DomainResult = character.can_socket_rune(skill_id, slot_index, rune_def)
	if check.is_failure():
		return check

	var remove_res: DomainResult = inv.try_remove_item(ItemQuantityPair.new(rune_item, 1))
	if remove_res.is_failure():
		return remove_res

	var set_res: DomainResult = character.set_socketed_rune(skill_id, slot_index, rune_def, rune_item.get_rarity_type())
	if set_res.is_failure():
		inv.try_add_item(ItemQuantityPair.new(rune_item, 1))
		return set_res
	return DomainResult.ok(rune_item)


func unsocket_rune(
	character: Character,
	skill_id: String,
	slot_index: int
) -> DomainResult:
	var inv: Inventory = _get_inventory()
	if character == null or inv == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_INVENTORY_FULL")))
	var entry: Dictionary = character.get_socketed_rune(skill_id, slot_index)
	if entry.is_empty():
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("SKILL_RUNE_SLOT_EMPTY")))

	var returned_item: RuneItem = _create_rune_item_from_entry(entry)
	if returned_item == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))

	var add_res: DomainResult = inv.try_add_item(ItemQuantityPair.new(returned_item, 1))
	if add_res.is_failure():
		return add_res

	character.remove_socketed_rune(skill_id, slot_index)
	return DomainResult.ok(returned_item)


func replace_rune(
	character: Character,
	skill_id: String,
	slot_index: int,
	new_rune: RuneItem
) -> DomainResult:
	var inv: Inventory = _get_inventory()
	if character == null or new_rune == null or inv == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))
	var old_entry: Dictionary = character.get_socketed_rune(skill_id, slot_index)
	if old_entry.is_empty():
		return socket_rune(character, skill_id, slot_index, new_rune)

	var new_def: RuneDefinition = new_rune.get_rune_definition()
	var check: DomainResult = character.can_socket_rune(skill_id, slot_index, new_def)
	if check.is_failure():
		return check

	var old_item: RuneItem = _create_rune_item_from_entry(old_entry)
	if old_item == null:
		return DomainResult.fail(SkillModifierResolver.ERROR_INVALID_INPUT, str(TranslationServer.translate("TOAST_RUNE_INCOMPATIBLE")))

	var replace_res: DomainResult = inv.try_replace_items(
		[ItemQuantityPair.new(new_rune, 1)],
		[ItemQuantityPair.new(old_item, 1)]
	)
	if replace_res.is_failure():
		return replace_res

	var set_res: DomainResult = character.set_socketed_rune(skill_id, slot_index, new_def, new_rune.get_rarity_type())
	if set_res.is_failure():
		inv.try_replace_items(
			[ItemQuantityPair.new(old_item, 1)],
			[ItemQuantityPair.new(new_rune, 1)]
		)
		return set_res
	return DomainResult.ok(new_rune)


func get_compatible_runes_for_skill(
	character: Character,
	skill: SkillDefinition,
	target_slot: int
) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	var inv: Inventory = _get_inventory()
	if character == null or skill == null or inv == null:
		return out
	var socketed: Dictionary = character.get_socketed_runes(skill.id)
	for stack: ItemStack in inv.stacks:
		if stack == null or stack.quantity <= 0 or not (stack.item is RuneItem):
			continue
		var rune_def: RuneDefinition = (stack.item as RuneItem).get_rune_definition()
		if rune_def == null:
			continue
		var check: DomainResult = SkillModifierResolver.can_socket_rune(skill, rune_def, socketed, target_slot)
		if check.is_success:
			out.append(stack)

	out.sort_custom(func(a: ItemStack, b: ItemStack) -> bool:
		var ra: int = int(a.item.rarity.rarity_type) if a.item.rarity != null else 0
		var rb: int = int(b.item.rarity.rarity_type) if b.item.rarity != null else 0
		if ra != rb:
			return ra > rb
		var na: String = a.item.definition.get_localized_name() if a.item.definition != null else ""
		var nb: String = b.item.definition.get_localized_name() if b.item.definition != null else ""
		return na.nocasecmp_to(nb) < 0
	)
	return out


func create_rune_stack_from_entry(entry: Dictionary) -> ItemStack:
	var rune_item: RuneItem = _create_rune_item_from_entry(entry)
	if rune_item == null:
		return null
	return ItemStack.new(rune_item, 1)


func _create_rune_item_from_entry(entry: Dictionary) -> RuneItem:
	if entry.is_empty():
		return null
	var r_def_id: String = str(entry.get("rune_definition_id", "")).strip_edges()
	var r_type: ItemEnums.RarityType = int(entry.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
	var rune_def: RuneDefinition = entry.get("definition", null) as RuneDefinition
	if rune_def == null:
		rune_def = SkillModifierResolver.resolve_rune_definition(r_def_id, _get_registry())
	if rune_def == null:
		return null
	var rarity_obj: Rarity = null
	var reg: ItemRegistry = _get_registry()
	if rune_def.rarity_profile != null:
		rarity_obj = rune_def.rarity_profile.get_rarity_by_type(r_type)
	if rarity_obj == null and reg != null:
		rarity_obj = reg.get_rarity(r_type)
	if rarity_obj == null:
		rarity_obj = Rarity.get_default(r_type)
	return RuneItem.new(rune_def, rarity_obj, GameConfig.generate_id())


func _get_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	if GameStateService.instance != null:
		return GameStateService.instance.get_inventory()
	return null


func _get_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	if GameStateService.instance != null:
		return GameStateService.instance.get_registry()
	return null
