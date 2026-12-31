class_name CraftingService
extends RefCounted

## Domain service managing Smith crafting recipes, research gates, one-time map-key guards,
## and atomic Inventory crafting transactions.

const ERROR_INVALID_INPUT: String = "Crafting.InvalidInput"
const ERROR_RECIPE_LOCKED: String = "Crafting.RecipeLocked"
const ERROR_ALREADY_OWNED_OR_UNLOCKED: String = "Crafting.AlreadyOwnedOrUnlocked"
const ERROR_INSUFFICIENT_MATERIALS: String = "Crafting.InsufficientMaterials"
const ERROR_INSUFFICIENT_AURUM: String = "Crafting.InsufficientAurum"
const ERROR_INVENTORY_FULL: String = "Crafting.InventoryFull"

static var _catalog: Array[CraftingRecipeDefinition] = []
static var _by_id: Dictionary = {}


static func load_default_catalog() -> CraftingRecipeCatalog:
	if ResourceLoader.exists(CraftingRecipeCatalog.DEFAULT_CATALOG_PATH):
		return ResourceLoader.load(CraftingRecipeCatalog.DEFAULT_CATALOG_PATH) as CraftingRecipeCatalog
	return null


static func set_catalog(recipes: Array[CraftingRecipeDefinition]) -> void:
	_catalog.clear()
	_by_id.clear()
	for recipe: CraftingRecipeDefinition in recipes:
		if recipe == null or recipe.id.strip_edges().is_empty():
			continue
		var clean_id: String = recipe.id.strip_edges()
		recipe.id = clean_id
		_catalog.append(recipe)
		_by_id[clean_id] = recipe


static func clear_catalog_cache() -> void:
	_catalog.clear()
	_by_id.clear()


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return
	var active_cfg: GameConfiguration = GameConfiguration.get_active()
	if active_cfg != null and active_cfg.crafting_recipe_catalog != null:
		set_catalog(active_cfg.crafting_recipe_catalog.recipes)
		return
	var cat: CraftingRecipeCatalog = load_default_catalog()
	if cat != null:
		set_catalog(cat.recipes)


static func all_recipes() -> Array[CraftingRecipeDefinition]:
	_ensure_catalog()
	var out: Array[CraftingRecipeDefinition] = []
	for recipe: CraftingRecipeDefinition in _catalog:
		out.append(recipe)
	return out


static func get_unlocked_recipes(research_or_account: Variant) -> Array[CraftingRecipeDefinition]:
	var out: Array[CraftingRecipeDefinition] = []
	for recipe: CraftingRecipeDefinition in all_recipes():
		if recipe != null and is_recipe_unlocked(recipe, research_or_account):
			out.append(recipe)
	return out


static func get_by_id(recipe_id: String) -> CraftingRecipeDefinition:
	_ensure_catalog()
	return _by_id.get(recipe_id.strip_edges(), null) as CraftingRecipeDefinition


static func is_recipe_unlocked(recipe: CraftingRecipeDefinition, research_or_account: Variant) -> bool:
	if recipe == null:
		return false
	var req_node_id: String = recipe.required_research_node_id.strip_edges()
	if req_node_id.is_empty():
		return true
	return LibraryResearchService.is_node_completed(research_or_account, req_node_id)


static func get_owned_item_count(inventory: Inventory, item_id: String) -> int:
	if inventory == null or item_id.strip_edges().is_empty():
		return 0
	var count: int = 0
	for s: ItemStack in inventory.stacks:
		if s != null and s.item != null and s.item.definition != null and s.item.definition.id == item_id:
			count += s.quantity
	return count


static func get_recipe_status(
	recipe: CraftingRecipeDefinition,
	research_or_account: Variant,
	inventory: Inventory,
	registry: ItemRegistry,
	progress: WorldMapProgress = null
) -> Dictionary:
	if recipe == null:
		return {
			"is_unlocked": false,
			"already_unlocked_map": false,
			"already_owned_key": false,
			"has_enough_materials": false,
			"has_enough_aurum": false,
			"has_inventory_space": false,
			"can_craft": false,
			"aurum_cost": 0,
			"ingredient_statuses": [] as Array[Dictionary],
			"error_code": ERROR_INVALID_INPUT,
			"error_message": "",
		}

	var is_unlocked: bool = is_recipe_unlocked(recipe, research_or_account)
	var gate_map_id: String = recipe.one_time_if_map_unlocked_id.strip_edges()
	var already_unlocked_map: bool = (not gate_map_id.is_empty() and progress != null and progress.is_map_unlocked(gate_map_id))
	var already_owned_key: bool = (not gate_map_id.is_empty() and get_owned_item_count(inventory, recipe.output_item_id) > 0)

	var aurum_cost: int = maxi(0, recipe.aurum_cost)
	var has_enough_aurum: bool = (aurum_cost <= 0) or (inventory != null and inventory.wallet != null and inventory.wallet.aurum >= aurum_cost)

	var normalized_ings: Array[Dictionary] = recipe.get_normalized_ingredients()
	var ing_statuses: Array[Dictionary] = []
	var remove_pairs: Array[ItemQuantityPair] = []
	var has_enough_materials: bool = true

	for ing: Dictionary in normalized_ings:
		var item_id: String = str(ing["item_id"])
		var req_qty: int = int(ing["quantity"])
		var rarity_val: ItemEnums.RarityType = int(ing["rarity"]) as ItemEnums.RarityType
		var def: ItemDefinition = registry.get_definition(item_id) if registry != null else null
		if def != null:
			var fixed_rt: int = def.get_fixed_rarity_type()
			if fixed_rt > 0:
				rarity_val = fixed_rt as ItemEnums.RarityType
		var owned_qty: int = LibraryResearchService.get_owned_material_quantity(inventory, item_id, rarity_val)
		var satisfied: bool = owned_qty >= req_qty
		if not satisfied:
			has_enough_materials = false
		ing_statuses.append({
			"item_id": item_id,
			"definition": def,
			"rarity": rarity_val,
			"required": req_qty,
			"owned": owned_qty,
			"satisfied": satisfied,
		})
		if registry != null:
			var rem_item: Item = registry.create_item_from_record(GameConfig.generate_id(), item_id, rarity_val, {})
			if rem_item != null:
				remove_pairs.append(ItemQuantityPair.new(rem_item, req_qty))

	var output_def: ItemDefinition = registry.get_definition(recipe.output_item_id) if registry != null else null
	var output_rarity: ItemEnums.RarityType = recipe.output_rarity
	if output_def != null:
		var out_fixed: int = output_def.get_fixed_rarity_type()
		if out_fixed > 0:
			output_rarity = out_fixed as ItemEnums.RarityType

	var add_pairs: Array[ItemQuantityPair] = []
	if registry != null and output_def != null:
		if output_def.is_stackable():
			var out_item: Item = registry.create_item_from_record(GameConfig.generate_id(), recipe.output_item_id, output_rarity, {})
			if out_item != null:
				add_pairs.append(ItemQuantityPair.new(out_item, maxi(1, recipe.output_quantity)))
		else:
			for _i: int in range(maxi(1, recipe.output_quantity)):
				var out_single: Item = registry.create_item_from_record(GameConfig.generate_id(), recipe.output_item_id, output_rarity, {})
				if out_single != null:
					add_pairs.append(ItemQuantityPair.new(out_single, 1))

	var has_space: bool = true
	if inventory != null and not add_pairs.is_empty():
		if has_enough_materials and remove_pairs.size() == normalized_ings.size():
			has_space = inventory.has_space_after_removing(remove_pairs, add_pairs)
		else:
			has_space = inventory.has_space_for(add_pairs)

	var error_code: String = ""
	var error_msg: String = ""
	if not is_unlocked:
		error_code = ERROR_RECIPE_LOCKED
		var req_node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(recipe.required_research_node_id)
		var req_name: String = req_node.get_localized_name() if req_node != null else recipe.required_research_node_id
		error_msg = str(TranslationServer.translate("SMITH_LOCKED_RECIPE_FMT")) % req_name
	elif already_unlocked_map:
		error_code = ERROR_ALREADY_OWNED_OR_UNLOCKED
		error_msg = str(TranslationServer.translate("SMITH_MAP_ALREADY_UNLOCKED_HINT"))
	elif already_owned_key:
		error_code = ERROR_ALREADY_OWNED_OR_UNLOCKED
		error_msg = str(TranslationServer.translate("SMITH_ALREADY_OWNED_HINT"))
	elif not has_enough_materials:
		error_code = ERROR_INSUFFICIENT_MATERIALS
		error_msg = str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT"))
	elif not has_enough_aurum:
		error_code = ERROR_INSUFFICIENT_AURUM
		error_msg = str(TranslationServer.translate("LIBRARY_RESET_LOW_AURUM_HINT"))
	elif not has_space:
		error_code = ERROR_INVENTORY_FULL
		error_msg = str(TranslationServer.translate("SMITH_INVENTORY_FULL_HINT"))

	var can_craft: bool = (
		is_unlocked
		and not already_unlocked_map
		and not already_owned_key
		and has_enough_materials
		and has_enough_aurum
		and has_space
		and inventory != null
		and registry != null
		and not add_pairs.is_empty()
	)

	return {
		"is_unlocked": is_unlocked,
		"already_unlocked_map": already_unlocked_map,
		"already_owned_key": already_owned_key,
		"has_enough_materials": has_enough_materials,
		"has_enough_aurum": has_enough_aurum,
		"has_inventory_space": has_space,
		"can_craft": can_craft,
		"aurum_cost": aurum_cost,
		"output_definition": output_def,
		"output_rarity": output_rarity,
		"ingredient_statuses": ing_statuses,
		"error_code": error_code,
		"error_message": error_msg,
	}


static func try_craft(
	recipe_id: String,
	research_or_account: Variant,
	inventory: Inventory,
	registry: ItemRegistry,
	progress: WorldMapProgress = null
) -> DomainResult:
	var recipe: CraftingRecipeDefinition = get_by_id(recipe_id)
	if recipe == null or inventory == null or registry == null:
		return DomainResult.fail(ERROR_INVALID_INPUT, "Invalid crafting recipe, inventory, or registry.")

	var status: Dictionary = get_recipe_status(recipe, research_or_account, inventory, registry, progress)
	if not bool(status["can_craft"]):
		return DomainResult.fail(str(status["error_code"]), str(status["error_message"]))

	var remove_pairs: Array[ItemQuantityPair] = []
	var normalized_ings: Array[Dictionary] = recipe.get_normalized_ingredients()
	for ing: Dictionary in normalized_ings:
		var item_id: String = str(ing["item_id"])
		var req_qty: int = int(ing["quantity"])
		var rarity_val: ItemEnums.RarityType = int(ing["rarity"]) as ItemEnums.RarityType
		var def: ItemDefinition = registry.get_definition(item_id)
		if def != null:
			var fixed_rt: int = def.get_fixed_rarity_type()
			if fixed_rt > 0:
				rarity_val = fixed_rt as ItemEnums.RarityType
		var rem_item: Item = registry.create_item_from_record(GameConfig.generate_id(), item_id, rarity_val, {})
		if rem_item == null:
			return DomainResult.fail(ERROR_INSUFFICIENT_MATERIALS, str(TranslationServer.translate("LIBRARY_RESEARCH_MISSING_MATS_HINT")))
		remove_pairs.append(ItemQuantityPair.new(rem_item, req_qty))

	var output_def: ItemDefinition = status["output_definition"] as ItemDefinition
	var output_rarity: ItemEnums.RarityType = int(status["output_rarity"]) as ItemEnums.RarityType
	var add_pairs: Array[ItemQuantityPair] = []
	var out_qty: int = maxi(1, recipe.output_quantity)
	if output_def.is_stackable():
		var out_item: Item = registry.create_item_from_record(GameConfig.generate_id(), recipe.output_item_id, output_rarity, {})
		if out_item == null:
			return DomainResult.fail(ERROR_INVALID_INPUT, "Failed creating output item.")
		add_pairs.append(ItemQuantityPair.new(out_item, out_qty))
	else:
		for _i: int in range(out_qty):
			var single_item: Item = registry.create_item_from_record(GameConfig.generate_id(), recipe.output_item_id, output_rarity, {})
			if single_item == null:
				return DomainResult.fail(ERROR_INVALID_INPUT, "Failed creating output item.")
			add_pairs.append(ItemQuantityPair.new(single_item, 1))

	var aurum_cost: int = maxi(0, recipe.aurum_cost)
	if aurum_cost > 0 and (inventory.wallet == null or inventory.wallet.aurum < aurum_cost):
		return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	var replace_res: DomainResult = inventory.try_replace_items(remove_pairs, add_pairs, true)
	if replace_res.is_failure():
		var err_code: String = (
			ERROR_INVENTORY_FULL
			if replace_res.error_code == ItemContainer.ERROR_CONTAINER_FULL
			else ERROR_INSUFFICIENT_MATERIALS
		)
		return DomainResult.fail(err_code, replace_res.error_message)

	if aurum_cost > 0:
		var pay_res: DomainResult = inventory.wallet.try_remove_aurum(aurum_cost)
		if pay_res.is_failure():
			return DomainResult.fail(ERROR_INSUFFICIENT_AURUM, str(TranslationServer.translate("TOAST_INSUFFICIENT_AURUM")))

	return DomainResult.ok({
		"recipe_id": recipe.id,
		"output_item_id": recipe.output_item_id,
		"output_quantity": out_qty,
		"output_rarity": output_rarity,
		"aurum_spent": aurum_cost,
	})
