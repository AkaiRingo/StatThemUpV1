class_name SmithView
extends PanelContainer

## Smith crafting dialog displaying unlocked crafting recipes.

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")

@onready var _aurum_group: HBoxContainer = %AurumGroup
@onready var _aurum_label: Label = %AurumLabel
@onready var _crafting_hint_label: Label = %CraftingHintLabel
@onready var _empty_label: Label = %EmptyLabel
@onready var _recipes_scroll: ScrollContainer = %RecipesScroll
@onready var _recipes_list: VBoxContainer = %RecipesList

var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null
var _account_override: AccountState = null
var _registry_override: ItemRegistry = null
var _progress_override: WorldMapProgress = null
var _toasts_override: ToastService = null

var _connected_inventory: Inventory = null
var _connected_wallet: Wallet = null
var _connected_account: AccountState = null
var _connected_progress: WorldMapProgress = null

var _recipe_card_nodes: Array[PanelContainer] = []
var _button_callbacks: Array[Dictionary] = []
var _refresh_pending: bool = false


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_services(
	dialogs_svc: DialogService,
	inventory: Inventory = null,
	account_state: AccountState = null,
	registry: ItemRegistry = null,
	progress: WorldMapProgress = null,
	toasts_svc: ToastService = null
) -> void:
	_disconnect_domain_signals()
	_dialogs_override = dialogs_svc
	_inventory_override = inventory
	_account_override = account_state
	_registry_override = registry
	_progress_override = progress
	_toasts_override = toasts_svc
	_connect_domain_signals()
	if is_node_ready():
		_refresh_all()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		set_services(
			dict.get("dialogs", null) as DialogService,
			dict.get("inventory", null) as Inventory,
			dict.get("account_state", null) as AccountState,
			dict.get("registry", null) as ItemRegistry,
			dict.get("progress", null) as WorldMapProgress,
			dict.get("toasts", null) as ToastService
		)


func get_recipe_card_nodes() -> Array[PanelContainer]:
	return _recipe_card_nodes.duplicate()


func _ready() -> void:
	_connect_domain_signals()
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_domain_signals()
	_clear_dynamic_callbacks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_all()


func _schedule_refresh() -> void:
	if _refresh_pending or not is_inside_tree():
		return
	_refresh_pending = true
	call_deferred("_refresh_all")


func _refresh_all() -> void:
	_refresh_pending = false
	if not is_node_ready() or not is_instance_valid(self):
		return

	_crafting_hint_label.text = tr("SMITH_CRAFTING_HINT")
	_empty_label.text = tr("SMITH_EMPTY_RECIPES")

	var inv: Inventory = _resolve_inventory()
	var aurum_str: String = inv.wallet.format_aurum() if (inv != null and inv.wallet != null) else "0"
	_aurum_label.text = aurum_str
	if _aurum_group != null:
		_aurum_group.tooltip_text = "%s: %s" % [tr("INVENTORY_AURUM"), aurum_str]

	_clear_dynamic_callbacks()
	_clear_container(_recipes_list)
	_recipe_card_nodes.clear()

	var acct: AccountState = _resolve_account_state()
	var recipes: Array[CraftingRecipeDefinition] = CraftingService.get_unlocked_recipes(acct)
	_empty_label.visible = recipes.is_empty()
	_recipes_scroll.visible = not recipes.is_empty()
	if recipes.is_empty():
		return

	var reg: ItemRegistry = _resolve_registry()
	var prog: WorldMapProgress = _resolve_progress()

	for recipe: CraftingRecipeDefinition in recipes:
		if recipe == null:
			continue
		var status: Dictionary = CraftingService.get_recipe_status(recipe, acct, inv, reg, prog)
		var card: PanelContainer = _build_recipe_card(recipe, status)
		_recipes_list.add_child(card)
		_recipe_card_nodes.append(card)


func _build_recipe_card(recipe: CraftingRecipeDefinition, status: Dictionary) -> PanelContainer:
	var can_craft: bool = bool(status.get("can_craft", false))
	var has_enough_aurum: bool = bool(status.get("has_enough_aurum", false))
	var aurum_cost: int = int(status.get("aurum_cost", 0))
	var out_def: ItemDefinition = status.get("output_definition", null) as ItemDefinition
	var out_rarity: ItemEnums.RarityType = int(status.get("output_rarity", recipe.output_rarity)) as ItemEnums.RarityType
	var err_msg: String = str(status.get("error_message", ""))

	var card: PanelContainer = PanelContainer.new()
	card.name = "RecipeCard_%s" % recipe.id
	card.theme_type_variation = &"InsetPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 14)
	margin.add_theme_constant_override(&"margin_top", 12)
	margin.add_theme_constant_override(&"margin_right", 14)
	margin.add_theme_constant_override(&"margin_bottom", 12)
	card.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(root_vbox)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override(&"separation", 12)
	root_vbox.add_child(header_row)

	var out_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
	out_slot.custom_minimum_size = Vector2(84.0, 84.0)
	out_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if out_def != null:
		var preview_item: Item = null
		var reg: ItemRegistry = _resolve_registry()
		if reg != null:
			preview_item = reg.create_item_from_record("", out_def.id, out_rarity, {})
		if preview_item != null:
			out_slot.init(ItemStack.new(preview_item, maxi(1, recipe.output_quantity)))
		else:
			out_slot.init_neutral_definition(out_def)
	header_row.add_child(out_slot)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override(&"separation", 4)
	header_row.add_child(title_vbox)

	var name_lbl: Label = Label.new()
	name_lbl.name = "RecipeNameLabel"
	name_lbl.text = out_def.get_localized_name() if out_def != null else recipe.output_item_id
	name_lbl.add_theme_color_override(&"font_color", RarityColorMapper.map_type(out_rarity, 1.0))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vbox.add_child(name_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.name = "RecipeDescLabel"
	desc_lbl.text = (out_def.get_localized_description() if out_def != null else "")
	desc_lbl.add_theme_color_override(&"font_color", Color(0.82, 0.86, 0.94, 1.0))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vbox.add_child(desc_lbl)

	var ing_header: Label = Label.new()
	ing_header.text = tr("SMITH_INGREDIENTS_HEADER")
	ing_header.add_theme_color_override(&"font_color", Color(0.88, 0.92, 0.98, 1.0))
	root_vbox.add_child(ing_header)

	var raw_ings: Variant = status.get("ingredient_statuses", [])
	if raw_ings is Array:
		for raw_ing: Variant in raw_ings as Array:
			if not (raw_ing is Dictionary):
				continue
			var ing: Dictionary = raw_ing as Dictionary
			var i_def: ItemDefinition = ing.get("definition", null) as ItemDefinition
			var i_id: String = str(ing.get("item_id", ""))
			var i_rarity: ItemEnums.RarityType = int(ing.get("rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
			var i_req: int = int(ing.get("required", 0))
			var i_owned: int = int(ing.get("owned", 0))
			var i_ok: bool = bool(ing.get("satisfied", i_owned >= i_req))

			var i_row: HBoxContainer = HBoxContainer.new()
			i_row.add_theme_constant_override(&"separation", 10)

			var i_icon: TextureRect = TextureRect.new()
			i_icon.texture = i_def.get_thumbnail() if i_def != null else null
			i_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			i_icon.custom_minimum_size = Vector2(32.0, 32.0)
			i_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			i_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			i_row.add_child(i_icon)

			var i_name: Label = Label.new()
			i_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			i_name.text = i_def.get_localized_name() if i_def != null else i_id
			i_name.add_theme_color_override(&"font_color", RarityColorMapper.map_type(i_rarity, 1.0))
			i_row.add_child(i_name)

			var i_count: Label = Label.new()
			i_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			i_count.text = "%d / %d" % [i_owned, i_req]
			i_count.add_theme_color_override(
				&"font_color",
				Color(0.46, 0.92, 0.58, 1.0) if i_ok else Color(0.95, 0.48, 0.44, 1.0)
			)
			i_row.add_child(i_count)
			root_vbox.add_child(i_row)

	if not can_craft and not err_msg.is_empty():
		var warn_lbl: RichTextLabel = AurumTextFormatter.create_rich_text_label("RecipeStatusLabel", Color(0.95, 0.56, 0.42, 1.0))
		AurumTextFormatter.apply_to_rich_text(warn_lbl, err_msg)
		root_vbox.add_child(warn_lbl)

	var craft_btn: AurumButton = AurumButton.new()
	craft_btn.name = "CraftButton"
	craft_btn.focus_mode = Control.FOCUS_NONE
	craft_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft_btn.theme_type_variation = &"AccentButton"
	craft_btn.configure(tr("SMITH_CRAFT_BTN"), aurum_cost, not has_enough_aurum)
	craft_btn.disabled = not can_craft
	ButtonFeedback.attach(craft_btn, "ui_click", HapticsService.Preset.CONFIRM)
	var cb: Callable = _on_craft_pressed.bind(recipe.id)
	craft_btn.pressed.connect(cb)
	_button_callbacks.append({"button": craft_btn, "callback": cb})
	root_vbox.add_child(craft_btn)

	return card


func _on_craft_pressed(recipe_id: String) -> void:
	var inv: Inventory = _resolve_inventory()
	var acct: AccountState = _resolve_account_state()
	var reg: ItemRegistry = _resolve_registry()
	var prog: WorldMapProgress = _resolve_progress()
	var res: DomainResult = CraftingService.try_craft(recipe_id, acct, inv, reg, prog)
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	var out_id: String = str(payload.get("output_item_id", ""))
	var out_qty: int = int(payload.get("output_quantity", 1))
	var out_def: ItemDefinition = reg.get_definition(out_id) if reg != null else null
	var out_name: String = out_def.get_localized_name() if out_def != null else out_id
	_show_success_toast(tr("TOAST_SMITH_CRAFTED_FMT") % [out_qty, out_name])
	_schedule_refresh()


func _connect_domain_signals() -> void:
	var inv: Inventory = _resolve_inventory()
	if inv != null and inv != _connected_inventory:
		_connected_inventory = inv
		if not _connected_inventory.changed.is_connected(_on_domain_changed):
			_connected_inventory.changed.connect(_on_domain_changed)
	if inv != null and inv.wallet != null and inv.wallet != _connected_wallet:
		_connected_wallet = inv.wallet
		if not _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
			_connected_wallet.aurum_changed.connect(_on_wallet_changed)
	var acct: AccountState = _resolve_account_state()
	if acct != null and acct != _connected_account:
		_connected_account = acct
		if not _connected_account.changed.is_connected(_on_domain_changed):
			_connected_account.changed.connect(_on_domain_changed)
	var prog: WorldMapProgress = _resolve_progress()
	if prog != null and prog != _connected_progress:
		_connected_progress = prog
		if not _connected_progress.changed.is_connected(_on_domain_changed):
			_connected_progress.changed.connect(_on_domain_changed)


func _disconnect_domain_signals() -> void:
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and _connected_inventory.changed.is_connected(_on_domain_changed):
		_connected_inventory.changed.disconnect(_on_domain_changed)
	if _connected_wallet != null and is_instance_valid(_connected_wallet) and _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
		_connected_wallet.aurum_changed.disconnect(_on_wallet_changed)
	if _connected_account != null and is_instance_valid(_connected_account) and _connected_account.changed.is_connected(_on_domain_changed):
		_connected_account.changed.disconnect(_on_domain_changed)
	if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_domain_changed):
		_connected_progress.changed.disconnect(_on_domain_changed)
	_connected_inventory = null
	_connected_wallet = null
	_connected_account = null
	_connected_progress = null


func _on_domain_changed() -> void:
	if is_node_ready():
		_schedule_refresh()


func _on_wallet_changed(_delta: int) -> void:
	if is_node_ready():
		_schedule_refresh()


func _clear_dynamic_callbacks() -> void:
	for entry: Dictionary in _button_callbacks:
		var raw_btn: Variant = entry.get("button", null)
		if raw_btn == null or not is_instance_valid(raw_btn):
			continue
		var btn: Button = raw_btn as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _show_success_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_success(msg)


func _show_warning_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_warning(msg)


func _resolve_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	return GameStateService.instance.get_inventory() if GameStateService.instance != null else null


func _resolve_account_state() -> AccountState:
	if _account_override != null:
		return _account_override
	return GameStateService.instance.get_account_state() if GameStateService.instance != null else null


func _resolve_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	return GameStateService.instance.get_registry() if GameStateService.instance != null else null


func _resolve_progress() -> WorldMapProgress:
	if _progress_override != null:
		return _progress_override
	return GameStateService.instance.get_world_map_progress() if GameStateService.instance != null else null


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
