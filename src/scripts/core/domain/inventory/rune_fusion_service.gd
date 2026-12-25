class_name RuneFusionService
extends RefCounted

## Handles deterministic 3-to-1 rune fusion (100% success, unequipped inventory runes only).

const ERROR_INVALID_INPUT: String = "RuneFusion.InvalidInput"
const ERROR_MAX_RARITY: String = "RuneFusion.MaxRarity"
const ERROR_INSUFFICIENT_RUNES: String = "RuneFusion.InsufficientRunes"
const ERROR_INSUFFICIENT_AURUM: String = "RuneFusion.InsufficientAurum"
const ERROR_INVENTORY_FULL: String = "RuneFusion.InventoryFull"


static func can_upgrade_rarity(rarity_type: ItemEnums.RarityType) -> bool:
	var r_val: int = int(rarity_type)
	return r_val >= int(ItemEnums.RarityType.COMMON) and r_val < int(ItemEnums.RarityType.MYTHIC)


static func get_next_rarity(rarity_type: ItemEnums.RarityType) -> ItemEnums.RarityType:
	if not can_upgrade_rarity(rarity_type):
		return rarity_type
	return (int(rarity_type) + 1) as ItemEnums.RarityType


static func get_required_count() -> int:
	return GameConfiguration.get_rune_fusion_required_count()


static func get_aurum_cost_per_fusion(source_rarity: ItemEnums.RarityType) -> int:
	return GameConfiguration.get_rune_fusion_aurum_cost(source_rarity)


static func get_inventory_rune_count(
	inventory: Inventory,
	rune_def_id: String,
	rarity_type: ItemEnums.RarityType
) -> int:
	if inventory == null or rune_def_id.strip_edges().is_empty():
		return 0
	var clean_id: String = rune_def_id.strip_edges()
	var total: int = 0
	for stack: ItemStack in inventory.stacks:
		if stack == null or stack.quantity <= 0 or not (stack.item is RuneItem):
			continue
		var r_item: RuneItem = stack.item as RuneItem
		if r_item.definition != null and r_item.definition.id == clean_id and r_item.get_rarity_type() == rarity_type:
			total += stack.quantity
	return total


static func get_fusable_rune_groups(
	inventory: Inventory,
	registry: ItemRegistry = null
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if inventory == null:
		return out

	var required: int = get_required_count()
	var wallet_aurum: int = inventory.wallet.aurum if inventory.wallet != null else 0
	var grouped: Dictionary = {}

	for stack: ItemStack in inventory.stacks:
		if stack == null or stack.quantity <= 0 or not (stack.item is RuneItem):
			continue
		var r_item: RuneItem = stack.item as RuneItem
		var r_def: RuneDefinition = r_item.get_rune_definition()
		if r_def == null or r_def.id.is_empty():
			continue
		var src_rarity: ItemEnums.RarityType = r_item.get_rarity_type()
		if not can_upgrade_rarity(src_rarity):
			continue
		var key: String = "%s:%d" % [r_def.id, int(src_rarity)]
		if not grouped.has(key):
			grouped[key] = {
				"key": key,
				"rune_definition_id": r_def.id,
				"definition": r_def,
				"source_rarity": src_rarity,
				"target_rarity": get_next_rarity(src_rarity),
				"available_count": 0,
				"sample_item": r_item,
			}
		var entry: Dictionary = grouped[key] as Dictionary
		entry["available_count"] = int(entry["available_count"]) + stack.quantity

	for raw_entry: Variant in grouped.values():
		var entry: Dictionary = raw_entry as Dictionary
		var r_def: RuneDefinition = entry["definition"] as RuneDefinition
		var src_rarity: ItemEnums.RarityType = int(entry["source_rarity"]) as ItemEnums.RarityType
		var tgt_rarity: ItemEnums.RarityType = int(entry["target_rarity"]) as ItemEnums.RarityType
		var available: int = int(entry["available_count"])
		var max_fusions: int = int(available / required)
		var cost_per: int = get_aurum_cost_per_fusion(src_rarity)
		var max_affordable: int = max_fusions if cost_per <= 0 else mini(max_fusions, int(wallet_aurum / cost_per))
		var sample_item: RuneItem = entry["sample_item"] as RuneItem
		var tgt_sample: RuneItem = _create_target_rune_item(r_def, tgt_rarity, registry)
		var can_space_once: bool = (
			max_fusions > 0
			and tgt_sample != null
			and inventory.has_space_after_removing(
				[ItemQuantityPair.new(sample_item, required)],
				[ItemQuantityPair.new(tgt_sample, 1)]
			)
		)
		entry["required_count"] = required
		entry["max_fusions"] = max_fusions
		entry["aurum_cost_per_fusion"] = cost_per
		entry["max_affordable_fusions"] = max_affordable
		entry["source_effect_summary"] = r_def.get_localized_effect_summary(src_rarity)
		entry["target_effect_summary"] = r_def.get_localized_effect_summary(tgt_rarity)
		entry["can_fuse_once"] = (max_fusions > 0 and max_affordable > 0 and can_space_once)
		entry["has_space_once"] = can_space_once
		out.append(entry)

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_ready: bool = int(a["max_fusions"]) > 0
		var b_ready: bool = int(b["max_fusions"]) > 0
		if a_ready != b_ready:
			return a_ready
		var ra: int = int(a["source_rarity"])
		var rb: int = int(b["source_rarity"])
		if ra != rb:
			return ra > rb
		var na: String = (a["definition"] as RuneDefinition).get_localized_name()
		var nb: String = (b["definition"] as RuneDefinition).get_localized_name()
		return na.nocasecmp_to(nb) < 0
	)
	return out


static func preview_fusion(
	inventory: Inventory,
	rune_def_id: String,
	source_rarity: ItemEnums.RarityType,
	fusion_count: int,
	registry: ItemRegistry = null
) -> Dictionary:
	var clean_id: String = rune_def_id.strip_edges()
	var required: int = get_required_count()
	var cost_per: int = get_aurum_cost_per_fusion(source_rarity)
	if inventory == null or clean_id.is_empty() or fusion_count < 1:
		return {
			"can_fuse": false,
			"error_code": ERROR_INVALID_INPUT,
			"error_message": "Invalid fusion request.",
			"available_count": 0,
			"required_count": required,
			"runes_consumed": 0,
			"runes_created": 0,
			"aurum_cost_per_fusion": maxi(0, cost_per),
			"total_aurum_cost": 0,
			"has_enough_runes": false,
			"has_enough_aurum": false,
			"has_inventory_space": false,
		}
	if not can_upgrade_rarity(source_rarity) or cost_per < 0:
		return {
			"can_fuse": false,
			"error_code": ERROR_MAX_RARITY,
			"error_message": "Rune is already at maximum rarity.",
			"available_count": get_inventory_rune_count(inventory, clean_id, source_rarity),
			"required_count": required,
			"runes_consumed": 0,
			"runes_created": 0,
			"aurum_cost_per_fusion": 0,
			"total_aurum_cost": 0,
			"has_enough_runes": false,
			"has_enough_aurum": false,
			"has_inventory_space": false,
		}

	var sample_source: RuneItem = _find_sample_rune(inventory, clean_id, source_rarity)
	var rune_def: RuneDefinition = sample_source.get_rune_definition() if sample_source != null else SkillModifierResolver.resolve_rune_definition(clean_id, registry)
	var available: int = get_inventory_rune_count(inventory, clean_id, source_rarity)
	var consumed: int = fusion_count * required
	var total_cost: int = fusion_count * cost_per
	var tgt_rarity: ItemEnums.RarityType = get_next_rarity(source_rarity)
	var has_runes: bool = (sample_source != null and available >= consumed)
	var has_aurum: bool = (inventory.wallet != null and inventory.wallet.aurum >= total_cost)
	var has_space: bool = false
	if has_runes and rune_def != null:
		var sample_target: RuneItem = _create_target_rune_item(rune_def, tgt_rarity, registry)
		if sample_target != null:
			has_space = inventory.has_space_after_removing(
				[ItemQuantityPair.new(sample_source, consumed)],
				[ItemQuantityPair.new(sample_target, fusion_count)]
			)

	var can_fuse: bool = true
	var error_code: String = ""
	var error_message: String = ""
	if not has_runes:
		can_fuse = false
		error_code = ERROR_INSUFFICIENT_RUNES
		error_message = str(TranslationServer.translate("LIBRARY_FUSION_NEED_MORE_FMT")) % required
	elif not has_space:
		can_fuse = false
		error_code = ERROR_INVENTORY_FULL
		error_message = str(TranslationServer.translate("LIBRARY_FUSION_INVENTORY_FULL_HINT"))
	elif not has_aurum:
		can_fuse = false
		error_code = ERROR_INSUFFICIENT_AURUM
		error_message = str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM"))

	return {
		"can_fuse": can_fuse,
		"error_code": error_code,
		"error_message": error_message,
		"rune_definition_id": clean_id,
		"source_rarity": source_rarity,
		"target_rarity": tgt_rarity,
		"available_count": available,
		"required_count": required,
		"runes_consumed": consumed,
		"runes_created": fusion_count,
		"aurum_cost_per_fusion": cost_per,
		"total_aurum_cost": total_cost,
		"has_enough_runes": has_runes,
		"has_enough_aurum": has_aurum,
		"has_inventory_space": has_space,
	}


static func try_fuse_runes(
	inventory: Inventory,
	rune_def_id: String,
	source_rarity: ItemEnums.RarityType,
	fusion_count: int,
	registry: ItemRegistry = null,
	progress: WorldMapProgress = null
) -> DomainResult:
	var preview: Dictionary = preview_fusion(inventory, rune_def_id, source_rarity, fusion_count, registry)
	if not bool(preview["can_fuse"]):
		return DomainResult.fail(str(preview["error_code"]), str(preview["error_message"]))

	var clean_id: String = rune_def_id.strip_edges()
	var sample_source: RuneItem = _find_sample_rune(inventory, clean_id, source_rarity)
	if sample_source == null:
		return DomainResult.fail(ERROR_INSUFFICIENT_RUNES, str(TranslationServer.translate("LIBRARY_FUSION_NEED_MORE_FMT")) % get_required_count())

	var rune_def: RuneDefinition = sample_source.get_rune_definition()
	var tgt_rarity: ItemEnums.RarityType = get_next_rarity(source_rarity)
	var target_rune: RuneItem = _create_target_rune_item(rune_def, tgt_rarity, registry)
	if target_rune == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Could not create fused rune.")

	var consumed: int = int(preview["runes_consumed"])
	var total_cost: int = int(preview["total_aurum_cost"])
	var remove_pairs: Array[ItemQuantityPair] = [ItemQuantityPair.new(sample_source, consumed)]
	var add_pairs: Array[ItemQuantityPair] = [ItemQuantityPair.new(target_rune, fusion_count)]

	var replace_res: DomainResult = inventory.try_replace_items(remove_pairs, add_pairs)
	if replace_res.is_failure():
		return DomainResult.fail(ERROR_INVENTORY_FULL, str(TranslationServer.translate("LIBRARY_FUSION_INVENTORY_FULL_HINT")))

	if total_cost > 0:
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(total_cost)
		if pay_res.is_failure():
			inventory.try_replace_items(add_pairs, remove_pairs)
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	if progress != null:
		progress.mark_rune_discovered(clean_id)

	return DomainResult.ok({
		"rune_definition_id": clean_id,
		"source_rarity": source_rarity,
		"target_rarity": tgt_rarity,
		"fusion_count": fusion_count,
		"runes_consumed": consumed,
		"runes_created": fusion_count,
		"aurum_spent": total_cost,
		"target_item": target_rune,
	})


static func _find_sample_rune(
	inventory: Inventory,
	rune_def_id: String,
	rarity_type: ItemEnums.RarityType
) -> RuneItem:
	for stack: ItemStack in inventory.stacks:
		if stack == null or stack.quantity <= 0 or not (stack.item is RuneItem):
			continue
		var r_item: RuneItem = stack.item as RuneItem
		if r_item.definition != null and r_item.definition.id == rune_def_id and r_item.get_rarity_type() == rarity_type:
			return r_item
	return null


static func _create_target_rune_item(
	rune_def: RuneDefinition,
	target_rarity: ItemEnums.RarityType,
	registry: ItemRegistry = null
) -> RuneItem:
	if rune_def == null:
		return null
	var resolved_reg: ItemRegistry = registry if registry != null else (GameStateService.instance.get_registry() if GameStateService.instance != null else null)
	if resolved_reg != null and resolved_reg.has_definition(rune_def.id):
		var created: Item = resolved_reg.create_item_from_record(
			GameConfig.generate_id(),
			rune_def.id,
			target_rarity,
			{}
		)
		if created is RuneItem:
			return created as RuneItem
	var rarity_obj: Rarity = (
		rune_def.rarity_profile.get_rarity_by_type(target_rarity)
		if rune_def.rarity_profile != null
		else null
	)
	if rarity_obj == null and resolved_reg != null:
		rarity_obj = resolved_reg.get_rarity(target_rarity)
	if rarity_obj == null:
		rarity_obj = Rarity.get_default(target_rarity)
	return RuneItem.new(rune_def, rarity_obj, GameConfig.generate_id())
