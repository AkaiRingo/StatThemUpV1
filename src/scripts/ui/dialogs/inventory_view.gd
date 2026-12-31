class_name InventoryView
extends PanelContainer

## Inventory dialog view displaying slot capacity, Aurum balance, sortable ItemStackGridView,
## and item detail/equip/use/scrap flows via DialogService and AppSettingsService.

signal use_requested(stack: ItemStack)

const ITEM_STACK_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/item_stack_detail_view.tscn")
const SCRAP_CONFIRM_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/scrap_confirm_view.tscn")
const FILTER_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/inventory_filter_dialog_view.tscn")
const ACTION_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/item_stack_action_button_view.tscn")

@onready var _space_label: Label = %SpaceLabel
@onready var _aurum_row: HBoxContainer = %AurumRow
@onready var _aurum: Label = %Aurum
@onready var _filter_button: Button = %FilterButton
@onready var _batch_scrap_button: Button = %BatchScrapButton
@onready var _item_stack_grid_view: ItemStackGridView = %ItemStackGridView
@onready var _empty_filter_label: Label = %EmptyFilterLabel
@onready var _batch_selection_bar: BatchSelectionBarView = %BatchSelectionBarView
@onready var _sort_options_view: SortOptionsView = %SortOptionsView

var _data: Inventory = null
var _selected_category_filter: int = ItemEnums.FILTER_ALL
var _batch_scrap_mode: bool = false
var _dialogs_override: DialogService = null
var _settings_override: AppSettingsService = null
var _toasts_override: ToastService = null
var _team_override: Team = null
var _progress_override: WorldMapProgress = null
var _viewed_new_stack_ids: Dictionary = {}
var _connected_dialogs: DialogService = null


func init(data: Inventory) -> void:
	_disconnect_inventory_signals()
	_viewed_new_stack_ids.clear()
	_data = data
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Inventory:
		init(data as Inventory)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_team: Variant = dict.get("team", null)
		if raw_team is Team:
			_team_override = raw_team as Team
		var raw_progress: Variant = dict.get("progress", null)
		if raw_progress is WorldMapProgress:
			_progress_override = raw_progress as WorldMapProgress
		var raw_inv: Variant = dict.get("inventory", null)
		if raw_inv is Inventory:
			init(raw_inv as Inventory)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready():
		_connect_dialogs_signal()
		_record_currently_displayed_if_top()


func set_team(team: Team) -> void:
	_team_override = team


func set_world_progress(progress: WorldMapProgress) -> void:
	_progress_override = progress


func set_services(
	dialogs_svc: DialogService,
	settings_svc: AppSettingsService = null,
	toasts_svc: ToastService = null,
	team_svc: Team = null,
	progress_svc: WorldMapProgress = null
) -> void:
	_dialogs_override = dialogs_svc
	_settings_override = settings_svc
	_toasts_override = toasts_svc
	if team_svc != null:
		_team_override = team_svc
	if progress_svc != null:
		_progress_override = progress_svc
	if is_node_ready():
		_connect_dialogs_signal()
		_apply_data()
		_record_currently_displayed_if_top()


func get_data() -> Inventory:
	return _data


func get_selected_category_filter() -> int:
	return _selected_category_filter


func get_filter_button() -> Button:
	return _filter_button


func set_category_filter(category_filter: int) -> void:
	var valid: bool = (category_filter == ItemEnums.FILTER_ALL)
	if not valid:
		for cat: ItemEnums.ItemCategory in ItemEnums.all_categories():
			if int(cat) == category_filter:
				valid = true
				break
	_selected_category_filter = category_filter if valid else ItemEnums.FILTER_ALL
	if is_node_ready():
		_sync_filter_button()
		_refresh_grid()
		_sync_batch_ui()


func open_filter_dialog() -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return
	var filter_view: InventoryFilterDialogView = FILTER_DIALOG_SCENE.instantiate() as InventoryFilterDialogView
	filter_view.set_dialog_service(dialogs_svc)
	filter_view.init(_selected_category_filter)
	var chosen: Variant = await dialogs_svc.open_and_wait(filter_view, false, Callable(), null)
	if not is_instance_valid(self) or chosen == null:
		return
	set_category_filter(int(chosen))


func is_batch_scrap_mode() -> bool:
	return _batch_scrap_mode


func set_batch_scrap_mode(enabled: bool) -> void:
	if enabled == _batch_scrap_mode:
		return
	if enabled:
		if _data == null or not _has_any_scrappable_items():
			return
		_batch_scrap_mode = true
		var is_gear_filter: bool = (
			_selected_category_filter == ItemEnums.FILTER_ALL
			or _selected_category_filter == int(ItemEnums.ItemCategory.WEAPON)
			or _selected_category_filter == int(ItemEnums.ItemCategory.ARMOR)
			or _selected_category_filter == int(ItemEnums.ItemCategory.RUNE)
		)
		if not is_gear_filter:
			_selected_category_filter = ItemEnums.FILTER_ALL
			if is_node_ready():
				_sync_filter_button()
				_refresh_grid()
		if is_node_ready():
			_item_stack_grid_view.set_selection_mode(true, Inventory.is_stack_scrappable)
	else:
		_batch_scrap_mode = false
		if is_node_ready():
			_item_stack_grid_view.set_selection_mode(false)
	_sync_batch_ui()


func get_selected_batch_stacks() -> Array[ItemStack]:
	if not _batch_scrap_mode or not is_node_ready() or _item_stack_grid_view == null:
		var empty: Array[ItemStack] = []
		return empty
	return _item_stack_grid_view.get_selected_stacks()


func _ready() -> void:
	ButtonFeedback.attach(_filter_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_batch_scrap_button, "ui_click", HapticsService.Preset.TAP)
	_batch_selection_bar.configure("BTN_SCRAP", "BATCH_SCRAP_HINT", "BATCH_SCRAP_NO_ELIGIBLE", true)
	if not _filter_button.pressed.is_connected(_on_filter_button_pressed):
		_filter_button.pressed.connect(_on_filter_button_pressed)
	if not _batch_scrap_button.pressed.is_connected(_on_batch_scrap_button_pressed):
		_batch_scrap_button.pressed.connect(_on_batch_scrap_button_pressed)
	if not _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
		_item_stack_grid_view.item_stack_clicked.connect(_on_item_stack_clicked)
	if not _item_stack_grid_view.selection_changed.is_connected(_on_grid_selection_changed):
		_item_stack_grid_view.selection_changed.connect(_on_grid_selection_changed)
	if not _batch_selection_bar.rarity_preset_pressed.is_connected(_on_batch_rarity_preset_pressed):
		_batch_selection_bar.rarity_preset_pressed.connect(_on_batch_rarity_preset_pressed)
	if not _batch_selection_bar.select_all_pressed.is_connected(_on_batch_select_all_pressed):
		_batch_selection_bar.select_all_pressed.connect(_on_batch_select_all_pressed)
	if not _batch_selection_bar.clear_pressed.is_connected(_on_batch_clear_pressed):
		_batch_selection_bar.clear_pressed.connect(_on_batch_clear_pressed)
	if not _batch_selection_bar.cancel_pressed.is_connected(_on_batch_cancel_pressed):
		_batch_selection_bar.cancel_pressed.connect(_on_batch_cancel_pressed)
	if not _batch_selection_bar.confirm_pressed.is_connected(_on_batch_confirm_pressed):
		_batch_selection_bar.confirm_pressed.connect(_on_batch_confirm_pressed)
	if not _sort_options_view.sort_options_changed.is_connected(_on_sort_options_changed):
		_sort_options_view.sort_options_changed.connect(_on_sort_options_changed)
	_connect_dialogs_signal()
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()
		_sync_batch_ui()


func _exit_tree() -> void:
	if _filter_button != null and is_instance_valid(_filter_button) \
	and _filter_button.pressed.is_connected(_on_filter_button_pressed):
		_filter_button.pressed.disconnect(_on_filter_button_pressed)
	if _batch_scrap_button != null and is_instance_valid(_batch_scrap_button) \
	and _batch_scrap_button.pressed.is_connected(_on_batch_scrap_button_pressed):
		_batch_scrap_button.pressed.disconnect(_on_batch_scrap_button_pressed)
	if _item_stack_grid_view != null and is_instance_valid(_item_stack_grid_view):
		if _item_stack_grid_view.item_stack_clicked.is_connected(_on_item_stack_clicked):
			_item_stack_grid_view.item_stack_clicked.disconnect(_on_item_stack_clicked)
		if _item_stack_grid_view.selection_changed.is_connected(_on_grid_selection_changed):
			_item_stack_grid_view.selection_changed.disconnect(_on_grid_selection_changed)
	if _batch_selection_bar != null and is_instance_valid(_batch_selection_bar):
		if _batch_selection_bar.rarity_preset_pressed.is_connected(_on_batch_rarity_preset_pressed):
			_batch_selection_bar.rarity_preset_pressed.disconnect(_on_batch_rarity_preset_pressed)
		if _batch_selection_bar.select_all_pressed.is_connected(_on_batch_select_all_pressed):
			_batch_selection_bar.select_all_pressed.disconnect(_on_batch_select_all_pressed)
		if _batch_selection_bar.clear_pressed.is_connected(_on_batch_clear_pressed):
			_batch_selection_bar.clear_pressed.disconnect(_on_batch_clear_pressed)
		if _batch_selection_bar.cancel_pressed.is_connected(_on_batch_cancel_pressed):
			_batch_selection_bar.cancel_pressed.disconnect(_on_batch_cancel_pressed)
		if _batch_selection_bar.confirm_pressed.is_connected(_on_batch_confirm_pressed):
			_batch_selection_bar.confirm_pressed.disconnect(_on_batch_confirm_pressed)
	if _sort_options_view != null and is_instance_valid(_sort_options_view) \
	and _sort_options_view.sort_options_changed.is_connected(_on_sort_options_changed):
		_sort_options_view.sort_options_changed.disconnect(_on_sort_options_changed)
	_disconnect_dialogs_signal()
	_disconnect_inventory_signals()
	_mark_viewed_stacks_seen()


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
	_sync_filter_button()

	if _data == null:
		if _batch_scrap_mode:
			set_batch_scrap_mode(false)
		_space_label.text = "0/%d" % GameConfig.INVENTORY_DEFAULT_SIZE
		_set_aurum_display("0")
		_refresh_grid()
		_sync_batch_ui()
		return

	if _batch_scrap_mode and not _has_any_scrappable_items():
		set_batch_scrap_mode(false)
	_data.sort_stacks(primary, secondary, direction)
	_connect_inventory_signals()
	_refresh_inventory_ui()


func _refresh_inventory_ui() -> void:
	if _data == null:
		return
	_space_label.text = "%d/%d" % [_data.stacks.size(), _data.size]
	if _data.wallet != null:
		_set_aurum_display(_data.wallet.format_aurum())
	_refresh_grid()
	_sync_batch_ui()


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
		_record_currently_displayed_if_top()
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
		_record_currently_displayed_if_top()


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


func _sync_filter_button() -> void:
	if not is_node_ready() or _filter_button == null:
		return
	var icon_path: String = ItemEnums.get_category_icon_path(_selected_category_filter)
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		_filter_button.icon = ResourceLoader.load(icon_path) as Texture2D
	else:
		_filter_button.icon = null
	var label_text: String = ItemEnums.get_filter_label(_selected_category_filter)
	_filter_button.text = label_text
	_filter_button.tooltip_text = label_text
	_filter_button.theme_type_variation = &"AccentButton" if _selected_category_filter != ItemEnums.FILTER_ALL else &""


func _on_filter_button_pressed() -> void:
	open_filter_dialog()


func _on_inventory_changed() -> void:
	if _data == null or not is_node_ready():
		return
	_space_label.text = "%d/%d" % [_data.stacks.size(), _data.size]
	_refresh_grid()
	_sync_batch_ui()


func _on_aurum_changed(_delta: int) -> void:
	if _data == null or _data.wallet == null or not is_node_ready():
		return
	_set_aurum_display(_data.wallet.format_aurum())


func _set_aurum_display(formatted: String) -> void:
	_aurum.text = formatted
	if _aurum_row != null:
		_aurum_row.tooltip_text = "%s: %s" % [tr("INVENTORY_AURUM"), formatted]


func _on_item_stack_clicked(stack: ItemStack) -> void:
	if stack == null or stack.item == null:
		return
	if _data != null and stack.is_new:
		_data.mark_stack_seen(stack)
		_viewed_new_stack_ids.erase(stack.id)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var actions: Array[ItemStackActionButtonView] = []
	if stack.item is Equipment or stack.item is RuneItem:
		if Inventory.is_stack_scrappable(stack):
			var scrap_action: ItemStackActionButtonView = ACTION_BUTTON_SCENE.instantiate() as ItemStackActionButtonView
			scrap_action.text = tr("BTN_SCRAP")
			scrap_action.pressed.connect(_on_scrap_action_pressed.bind(stack))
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


func _on_use_action_pressed(stack: ItemStack) -> void:
	use_requested.emit(stack)
	if stack == null or not (stack.item is Consumable) or _data == null:
		return
	var con_def: ConsumableDefinition = (stack.item as Consumable).get_consumable_definition()
	if con_def == null or not con_def.has_effect():
		return
	var toasts_svc: ToastService = _get_toasts()
	var dialogs_svc: DialogService = _get_dialogs()
	if con_def.is_map_unlock_key():
		var progress_obj: WorldMapProgress = _get_progress()
		var key_res: DomainResult = _data.try_use_map_key_consumable(stack, progress_obj)
		if key_res.is_failure():
			if toasts_svc != null:
				toasts_svc.show_warning(key_res.error_message)
			return
		if dialogs_svc != null:
			dialogs_svc.close_current()
		if toasts_svc != null:
			var key_payload: Dictionary = key_res.value as Dictionary
			var map_name: String = str(key_payload.get("map_name", con_def.unlock_map_id))
			toasts_svc.show_success(tr("TOAST_MAP_UNLOCKED_FMT") % map_name)
		return
	var target_team: Team = _get_team()
	if target_team == null:
		return
	var use_res: DomainResult = _data.try_use_consumable(stack, target_team)
	if use_res.is_failure():
		if toasts_svc != null:
			toasts_svc.show_warning(use_res.error_message)
		return
	if dialogs_svc != null:
		dialogs_svc.close_current()
	if toasts_svc != null:
		var applied_buff: TeamBuff = use_res.value as TeamBuff
		var turns: int = applied_buff.remaining_turns if applied_buff != null else con_def.duration_turns
		var msg: String = (
			tr("TOAST_CONSUMABLE_USED_TEAM_ONE_FMT") % con_def.get_localized_name()
			if turns == 1
			else tr("TOAST_CONSUMABLE_USED_TEAM_FMT") % [con_def.get_localized_name(), turns]
		)
		toasts_svc.show_success(msg)


func _on_scrap_action_pressed(stack: ItemStack) -> void:
	if stack == null or _data == null or not Inventory.is_stack_scrappable(stack):
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var single_stack: ItemStack = ItemStack.new(stack.item, 1) if stack.item is RuneItem else stack
	var reward_yield: Array[ItemStack] = Inventory.compute_merged_scrap_yield([single_stack])
	var confirm_view: ScrapConfirmView = SCRAP_CONFIRM_VIEW_SCENE.instantiate() as ScrapConfirmView
	confirm_view.set_dialog_service(dialogs_svc)
	confirm_view.init(stack.item, reward_yield)
	var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, false, Callable(), false))

	if not confirmed or not is_instance_valid(self) or _data == null:
		return

	var target_stacks: Array[ItemStack] = [single_stack]
	var scrap_res: DomainResult = _data.try_scrap_stacks(target_stacks)
	if scrap_res.is_failure():
		var toasts_svc: ToastService = _get_toasts()
		if toasts_svc != null:
			toasts_svc.show_warning(scrap_res.error_message)
		return

	dialogs_svc.close_current()


func _on_batch_scrap_button_pressed() -> void:
	set_batch_scrap_mode(not _batch_scrap_mode)


func _on_grid_selection_changed(_selected_stacks: Array[ItemStack]) -> void:
	_sync_batch_ui()


func _on_batch_rarity_preset_pressed(max_rarity: ItemEnums.RarityType) -> void:
	if not _batch_scrap_mode:
		return
	var max_val: int = int(max_rarity)
	_item_stack_grid_view.select_matching(
		func(stack: ItemStack) -> bool:
			if stack == null or stack.item == null or stack.item.rarity == null:
				return false
			return int(stack.item.rarity.rarity_type) <= max_val,
		true,
		true
	)


func _on_batch_select_all_pressed() -> void:
	if not _batch_scrap_mode:
		return
	_item_stack_grid_view.select_matching(Callable(), true, true)


func _on_batch_clear_pressed() -> void:
	if not _batch_scrap_mode:
		return
	_item_stack_grid_view.clear_selection(true)


func _on_batch_cancel_pressed() -> void:
	set_batch_scrap_mode(false)


func _on_batch_confirm_pressed() -> void:
	if not _batch_scrap_mode or _data == null:
		return
	var selected: Array[ItemStack] = _item_stack_grid_view.get_selected_stacks()
	if selected.is_empty():
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		return

	var scrap_items: Array[Item] = []
	for stack: ItemStack in selected:
		if stack != null and stack.item != null and Inventory.is_stack_scrappable(stack):
			scrap_items.append(stack.item)
	if scrap_items.is_empty():
		return

	var merged_yield: Array[ItemStack] = Inventory.compute_merged_scrap_yield(selected)
	var confirm_view: ScrapConfirmView = SCRAP_CONFIRM_VIEW_SCENE.instantiate() as ScrapConfirmView
	confirm_view.set_dialog_service(dialogs_svc)
	if scrap_items.size() == 1:
		confirm_view.init(scrap_items[0], merged_yield)
	else:
		confirm_view.init_items_batch(scrap_items, merged_yield)

	var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, false, Callable(), false))
	if not confirmed or not is_instance_valid(self) or _data == null:
		return

	var scrap_res: DomainResult = _data.try_scrap_stacks(selected)
	if scrap_res.is_failure():
		var toasts_svc: ToastService = _get_toasts()
		if toasts_svc != null:
			toasts_svc.show_warning(scrap_res.error_message)
		return

	set_batch_scrap_mode(false)
	var toasts_done: ToastService = _get_toasts()
	if toasts_done != null:
		var toast_msg: String = tr("TOAST_SCRAP_DONE_ONE") if scrap_items.size() == 1 else (tr("TOAST_SCRAP_DONE_MANY") % scrap_items.size())
		toasts_done.show_success(toast_msg)


func _has_any_scrappable_items() -> bool:
	if _data == null:
		return false
	for stack: ItemStack in _data.stacks:
		if Inventory.is_stack_scrappable(stack):
			return true
	return false


func _compute_cumulative_rarity_counts(eligible: Array[ItemStack]) -> Dictionary:
	var common_count: int = 0
	var uncommon_or_lower: int = 0
	var rare_or_lower: int = 0
	for stack: ItemStack in eligible:
		if stack == null or stack.item == null or stack.item.rarity == null:
			continue
		var r_val: int = int(stack.item.rarity.rarity_type)
		if r_val <= int(ItemEnums.RarityType.COMMON):
			common_count += 1
		if r_val <= int(ItemEnums.RarityType.UNCOMMON):
			uncommon_or_lower += 1
		if r_val <= int(ItemEnums.RarityType.RARE):
			rare_or_lower += 1
	return {
		int(ItemEnums.RarityType.COMMON): common_count,
		int(ItemEnums.RarityType.UNCOMMON): uncommon_or_lower,
		int(ItemEnums.RarityType.RARE): rare_or_lower,
	}


func _format_scrap_yield_preview(selected: Array[ItemStack]) -> String:
	if selected.is_empty():
		return ""
	var merged: Array[ItemStack] = Inventory.compute_merged_scrap_yield(selected)
	if merged.is_empty():
		return ""

	var ordered_keys: Array[String] = []
	var totals_by_key: Dictionary = {}
	for stack: ItemStack in merged:
		if stack == null or stack.item == null or stack.item.definition == null:
			continue
		var r_type: int = int(stack.item.rarity.rarity_type) if stack.item.rarity != null else 0
		var key: String = "%s:%d" % [stack.item.definition.id, r_type]
		if not totals_by_key.has(key):
			ordered_keys.append(key)
			totals_by_key[key] = {
				"name": stack.item.definition.get_localized_name(),
				"qty": 0,
			}
		var entry: Dictionary = totals_by_key[key] as Dictionary
		entry["qty"] = int(entry["qty"]) + stack.quantity

	var parts: Array[String] = []
	var limit: int = mini(ordered_keys.size(), 3)
	for i: int in range(limit):
		var entry: Dictionary = totals_by_key[ordered_keys[i]] as Dictionary
		parts.append("%s x%d" % [str(entry["name"]), int(entry["qty"])])

	var summary: String = ", ".join(parts)
	if ordered_keys.size() > 3:
		summary += " +%d" % (ordered_keys.size() - 3)
	return "-> " + summary


func _sync_batch_ui() -> void:
	if not is_node_ready():
		return
	var has_scrappable: bool = _has_any_scrappable_items()
	if _batch_scrap_mode:
		_batch_scrap_button.text = tr("BTN_DONE")
		_batch_scrap_button.theme_type_variation = &"AccentButton"
		_batch_scrap_button.disabled = false
	else:
		_batch_scrap_button.text = tr("BTN_SCRAP")
		_batch_scrap_button.theme_type_variation = &""
		_batch_scrap_button.disabled = (_data == null or not has_scrappable)

	_batch_selection_bar.visible = _batch_scrap_mode
	if _batch_scrap_mode:
		var selected: Array[ItemStack] = _item_stack_grid_view.get_selected_stacks()
		var eligible: Array[ItemStack] = _item_stack_grid_view.get_eligible_stacks()
		var cumulative_counts: Dictionary = _compute_cumulative_rarity_counts(eligible)
		var preview_text: String = _format_scrap_yield_preview(selected)
		_batch_selection_bar.update_selection(
			selected.size(),
			eligible.size(),
			preview_text,
			cumulative_counts
		)


func _connect_dialogs_signal() -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == _connected_dialogs:
		if _connected_dialogs != null and is_instance_valid(_connected_dialogs) and not _connected_dialogs.stack_changed.is_connected(_on_dialogs_stack_changed):
			_connected_dialogs.stack_changed.connect(_on_dialogs_stack_changed)
		return
	_disconnect_dialogs_signal()
	_connected_dialogs = dialogs_svc
	if _connected_dialogs != null and is_instance_valid(_connected_dialogs) and not _connected_dialogs.stack_changed.is_connected(_on_dialogs_stack_changed):
		_connected_dialogs.stack_changed.connect(_on_dialogs_stack_changed)


func _disconnect_dialogs_signal() -> void:
	if _connected_dialogs != null and is_instance_valid(_connected_dialogs) and _connected_dialogs.stack_changed.is_connected(_on_dialogs_stack_changed):
		_connected_dialogs.stack_changed.disconnect(_on_dialogs_stack_changed)
	_connected_dialogs = null


func _find_host_dialog() -> DialogView:
	var node: Node = get_parent()
	while node != null:
		if node is DialogView:
			return node as DialogView
		node = node.get_parent()
	return null


func _is_inventory_top_dialog() -> bool:
	var host: DialogView = _find_host_dialog()
	if host == null:
		return true
	var dialogs_svc: DialogService = _get_dialogs()
	return dialogs_svc != null and dialogs_svc.is_open() and dialogs_svc.get_current_dialog() == host


func _get_currently_displayed_stacks() -> Array[ItemStack]:
	if _data == null:
		var empty: Array[ItemStack] = []
		return empty
	if _selected_category_filter == ItemEnums.FILTER_ALL:
		return _data.stacks
	return _get_filtered_stacks()


func _record_viewed_new_stacks(stacks: Array[ItemStack]) -> void:
	for s: ItemStack in stacks:
		if s != null and s.is_new and not s.id.is_empty():
			_viewed_new_stack_ids[s.id] = true


func _record_currently_displayed_if_top() -> void:
	if is_node_ready() and _data != null and _item_stack_grid_view.visible and _is_inventory_top_dialog():
		_record_viewed_new_stacks(_get_currently_displayed_stacks())


func _on_dialogs_stack_changed(depth: int) -> void:
	if depth <= 0:
		return
	_record_currently_displayed_if_top()


func _mark_viewed_stacks_seen() -> void:
	if _data == null or _viewed_new_stack_ids.is_empty():
		return
	var ids: Array[String] = []
	for raw_key: Variant in _viewed_new_stack_ids.keys():
		ids.append(str(raw_key))
	_viewed_new_stack_ids.clear()
	_data.mark_stacks_seen_by_ids(ids)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance


func _get_settings() -> AppSettingsService:
	if _settings_override != null:
		return _settings_override
	if is_inside_tree():
		var node: AppSettingsService = get_node_or_null("/root/AppSettings") as AppSettingsService
		if node != null:
			return node
	return AppSettingsService.instance


func _get_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	if is_inside_tree():
		var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
		if node != null:
			return node
	return ToastService.instance


func _get_team() -> Team:
	if _team_override != null:
		return _team_override
	if is_inside_tree():
		var gs: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if gs != null:
			return gs.get_team()
	return GameStateService.instance.get_team() if GameStateService.instance != null else null


func _get_progress() -> WorldMapProgress:
	if _progress_override != null:
		return _progress_override
	if is_inside_tree():
		var gs: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if gs != null:
			return gs.get_world_map_progress()
	return GameStateService.instance.get_world_map_progress() if GameStateService.instance != null else null
