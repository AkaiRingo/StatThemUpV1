class_name InventoryView
extends PanelContainer

## Inventory dialog view displaying slot capacity, Aurum balance, sortable ItemStackGridView,
## and item detail/equip/use/scrap flows via DialogService and AppSettingsService.

signal equip_requested(stack: ItemStack)
signal use_requested(stack: ItemStack)

const ITEM_STACK_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const SCRAP_CONFIRM_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/scrap_confirm_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")

@onready var _space_label: Label = %SpaceLabel
@onready var _aurum: Label = %Aurum
@onready var _category_filter_bar: CategoryFilterBarView = %CategoryFilterBarView
@onready var _item_stack_grid_view: ItemStackGridView = %ItemStackGridView
@onready var _empty_filter_label: Label = %EmptyFilterLabel
@onready var _sort_options_view: SortOptionsView = %SortOptionsView

var _data: Inventory = null
var _selected_category_filter: int = ItemEnums.FILTER_ALL
var _dialogs_override: DialogService = null
var _settings_override: AppSettingsService = null
var _toasts_override: ToastService = null


func init(data: Inventory) -> void:
	_disconnect_inventory_signals()
	_data = data
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Inventory:
		init(data as Inventory)
	elif data is Dictionary:
		var raw_inv: Variant = (data as Dictionary).get("inventory", null)
		if raw_inv is Inventory:
			init(raw_inv as Inventory)


func set_services(
	dialogs_svc: DialogService,
	settings_svc: AppSettingsService = null,
	toasts_svc: ToastService = null
) -> void:
	_dialogs_override = dialogs_svc
	_settings_override = settings_svc
	_toasts_override = toasts_svc
	if is_node_ready():
		_apply_data()


func get_data() -> Inventory:
	return _data


func get_selected_category_filter() -> int:
	return _selected_category_filter


func set_category_filter(category_filter: int) -> void:
	if is_node_ready():
		_category_filter_bar.select_filter(category_filter, false)
		_selected_category_filter = _category_filter_bar.get_selected_filter()
		_refresh_grid()
	else:
		_selected_category_filter = category_filter


func _ready() -> void:
	if not _category_filter_bar.category_selected.is_connected(_on_category_filter_selected):
		_category_filter_bar.category_selected.connect(_on_category_filter_selected)
	if not _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.connect(_on_item_stack_clicked)
	if not _sort_options_view.sort_options_changed.is_connected(_on_sort_options_changed):
		_sort_options_view.sort_options_changed.connect(_on_sort_options_changed)
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _exit_tree() -> void:
	if _category_filter_bar != null and is_instance_valid(_category_filter_bar) \
	and _category_filter_bar.category_selected.is_connected(_on_category_filter_selected):
		_category_filter_bar.category_selected.disconnect(_on_category_filter_selected)
	if _item_stack_grid_view != null and is_instance_valid(_item_stack_grid_view) \
	and _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.disconnect(_on_item_stack_clicked)
	if _sort_options_view != null and is_instance_valid(_sort_options_view) \
	and _sort_options_view.sort_options_changed.is_connected(_on_sort_options_changed):
		_sort_options_view.sort_options_changed.disconnect(_on_sort_options_changed)
	_disconnect_inventory_signals()


func _apply_data() -> void:
	if not is_node_ready():
		return

	var settings_svc: AppSettingsService = _get_settings()
	var sort_cfg: Dictionary = settings_svc.load_inventory_sorting() if settings_svc != null else {
		"primary": ItemEnums.SortProperty.NAME,
		"secondary": ItemEnums.SortProperty.NAME,
		"direction": ItemEnums.SortDirection.ASCENDING,
	}
	var primary: ItemEnums.SortProperty = int(sort_cfg.get("primary", ItemEnums.SortProperty.NAME)) as ItemEnums.SortProperty
	var secondary: ItemEnums.SortProperty = int(sort_cfg.get("secondary", ItemEnums.SortProperty.NAME)) as ItemEnums.SortProperty
	var direction: ItemEnums.SortDirection = int(sort_cfg.get("direction", ItemEnums.SortDirection.ASCENDING)) as ItemEnums.SortDirection
	_sort_options_view.init(primary, secondary, direction)
	_category_filter_bar.init(_selected_category_filter)

	if _data == null:
		_space_label.text = "0/%d" % GameConfig.INVENTORY_DEFAULT_SIZE
		_aurum.text = "0"
		_refresh_grid()
		return

	_data.sort_stacks(primary, secondary, direction)
	_connect_inventory_signals()
	_refresh_inventory_ui()


func _refresh_inventory_ui() -> void:
	if _data == null:
		return
	_space_label.text = "%d/%d" % [_data.stacks.size(), _data.size]
	if _data.wallet != null:
		_aurum.text = _data.wallet.format_aurum()
	_refresh_grid()


func _get_filtered_stacks() -> Array[ItemStack]:
	var filtered: Array[ItemStack] = []
	if _data == null:
		return filtered
	for stack: ItemStack in _data.stacks:
		if stack == null or stack.item == null or stack.item.definition == null:
			continue
		if int(stack.item.definition.category) == _selected_category_filter:
			filtered.append(stack)
	return filtered


func _refresh_grid() -> void:
	if not is_node_ready():
		return
	if _data == null:
		var empty_stacks: Array[ItemStack] = []
		if _selected_category_filter == ItemEnums.FILTER_ALL:
			_empty_filter_label.visible = false
			_item_stack_grid_view.visible = true
			_item_stack_grid_view.init(empty_stacks, GameConfig.INVENTORY_DEFAULT_SIZE)
		else:
			_empty_filter_label.visible = true
			_item_stack_grid_view.visible = false
			_item_stack_grid_view.init(empty_stacks, 0)
		return

	if _selected_category_filter == ItemEnums.FILTER_ALL:
		_empty_filter_label.visible = false
		_item_stack_grid_view.visible = true
		_item_stack_grid_view.init(_data.stacks, _data.size)
		return

	var filtered: Array[ItemStack] = _get_filtered_stacks()
	if filtered.is_empty():
		_empty_filter_label.visible = true
		_item_stack_grid_view.visible = false
		_item_stack_grid_view.init(filtered, 0)
	else:
		_empty_filter_label.visible = false
		_item_stack_grid_view.visible = true
		_item_stack_grid_view.init(filtered, 0)


func _connect_inventory_signals() -> void:
	if _data == null:
		return
	if not _data.changed.is_connected(_on_inventory_changed):
		_data.changed.connect(_on_inventory_changed)
	if _data.wallet != null and not _data.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_data.wallet.aurum_changed.connect(_on_aurum_changed)


func _disconnect_inventory_signals() -> void:
	if _data == null:
		return
	if _data.changed.is_connected(_on_inventory_changed):
		_data.changed.disconnect(_on_inventory_changed)
	if _data.wallet != null and _data.wallet.aurum_changed.is_connected(_on_aurum_changed):
		_data.wallet.aurum_changed.disconnect(_on_aurum_changed)


func _on_sort_options_changed(
	primary: ItemEnums.SortProperty,
	secondary: ItemEnums.SortProperty,
	direction: ItemEnums.SortDirection
) -> void:
	var settings_svc: AppSettingsService = _get_settings()
	if settings_svc != null:
		settings_svc.save_inventory_sorting(primary, secondary, direction)
	if _data != null:
		_data.sort_stacks(primary, secondary, direction)


func _on_category_filter_selected(category_filter: int) -> void:
	_selected_category_filter = category_filter
	_refresh_grid()


func _on_inventory_changed() -> void:
	if _data == null or not is_node_ready():
		return
	_space_label.text = "%d/%d" % [_data.stacks.size(), _data.size]
	_refresh_grid()


func _on_aurum_changed(_delta: int) -> void:
	if _data == null or _data.wallet == null or not is_node_ready():
		return
	_aurum.text = _data.wallet.format_aurum()


func _on_item_stack_clicked(stack: ItemStack) -> void:
	if stack == null or stack.item == null:
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var actions: Array[ItemStackActionButtonView] = []
	if stack.item is Equipment:
		var eq: Equipment = stack.item as Equipment
		var equip_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
		equip_action.text = tr("BTN_EQUIP")
		equip_action.pressed.connect(_on_equip_action_pressed.bind(stack))
		actions.append(equip_action)

		var eq_def: EquipmentDefinition = eq.definition as EquipmentDefinition
		if eq_def != null and eq_def.scrap_profile != null:
			var scrap_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
			scrap_action.text = tr("BTN_SCRAP")
			scrap_action.pressed.connect(_on_scrap_action_pressed.bind(eq))
			actions.append(scrap_action)
	elif stack.item is Consumable:
		var use_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
		use_action.text = tr("BTN_USE")
		use_action.pressed.connect(_on_use_action_pressed.bind(stack))
		actions.append(use_action)

	var detail_view: ItemStackDetailView = ITEM_STACK_DETAIL_SCENE.instantiate() as ItemStackDetailView
	detail_view.set_dialog_service(dialogs_svc)
	detail_view.init(stack, actions)
	dialogs_svc.open(detail_view, false)


func _on_equip_action_pressed(stack: ItemStack) -> void:
	equip_requested.emit(stack)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.close_current()


func _on_use_action_pressed(stack: ItemStack) -> void:
	use_requested.emit(stack)


func _on_scrap_action_pressed(eq: Equipment) -> void:
	if eq == null or _data == null:
		return
	var eq_def: EquipmentDefinition = eq.definition as EquipmentDefinition
	if eq_def == null or eq_def.scrap_profile == null or eq.rarity == null:
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var reward_yield: Array[ItemStack] = eq_def.scrap_profile.get_yield_for_rarity(eq.rarity.rarity_type)
	var confirm_view: ScrapConfirmView = SCRAP_CONFIRM_VIEW_SCENE.instantiate() as ScrapConfirmView
	confirm_view.set_dialog_service(dialogs_svc)
	confirm_view.init(eq, reward_yield)
	var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, true, Callable(), false))

	if not confirmed or not is_instance_valid(self) or _data == null:
		return

	var pairs: Array[ItemQuantityPair] = []
	for yield_stack: ItemStack in reward_yield:
		if yield_stack != null and yield_stack.item != null:
			pairs.append(ItemQuantityPair.new(yield_stack.item, yield_stack.quantity))

	var add_res: DomainResult = _data.try_add_items(pairs)
	if add_res.is_failure():
		var toasts_svc: ToastService = _get_toasts()
		if toasts_svc != null:
			toasts_svc.show_warning(add_res.error_message)
		return

	_data.try_remove_item(ItemQuantityPair.new(eq, 1))
	dialogs_svc.close_current()


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _get_settings() -> AppSettingsService:
	if _settings_override != null:
		return _settings_override
	var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
	return node if node != null else AppSettingsService.instance


func _get_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
	return node if node != null else ToastService.instance
