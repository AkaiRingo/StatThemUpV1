class_name BatchSelectionBarView
extends PanelContainer

## Reusable bottom batch-selection bar with rarity quick-select chips, live preview,
## and confirm/cancel controls for InventoryView, Shops, or other ItemStackGridView batch modes.

signal rarity_preset_pressed(max_rarity: ItemEnums.RarityType)
signal select_all_pressed()
signal clear_pressed()
signal cancel_pressed()
signal confirm_pressed()

@onready var _quick_select_row: HBoxContainer = %QuickSelectRow
@onready var _common_button: Button = %CommonButton
@onready var _uncommon_button: Button = %UncommonButton
@onready var _rare_button: Button = %RareButton
@onready var _select_all_button: Button = %SelectAllButton
@onready var _clear_button: Button = %ClearButton
@onready var _selected_count_label: Label = %SelectedCountLabel
@onready var _preview_label: Label = %PreviewLabel
@onready var _cancel_button: Button = %CancelButton
@onready var _confirm_button: Button = %ConfirmButton

var _action_label_key: String = "BTN_CONFIRM"
var _empty_hint_key: String = ""
var _no_eligible_hint_key: String = ""
var _show_rarity_presets: bool = true

var _selected_count: int = 0
var _eligible_count: int = 0
var _preview_text: String = ""
var _cumulative_rarity_counts: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []


func configure(
	action_label_key: String,
	empty_hint_key: String,
	no_eligible_hint_key: String,
	show_rarity_presets: bool = true
) -> void:
	_action_label_key = action_label_key if not action_label_key.is_empty() else "BTN_CONFIRM"
	_empty_hint_key = empty_hint_key
	_no_eligible_hint_key = no_eligible_hint_key
	_show_rarity_presets = show_rarity_presets
	_refresh_texts()


func update_selection(
	selected_count: int,
	eligible_count: int,
	preview_text: String = "",
	cumulative_rarity_counts: Dictionary = {}
) -> void:
	_selected_count = maxi(0, selected_count)
	_eligible_count = maxi(0, eligible_count)
	_preview_text = preview_text
	_cumulative_rarity_counts = cumulative_rarity_counts.duplicate()
	_refresh_texts()


func get_confirm_button() -> Button:
	return _confirm_button


func get_cancel_button() -> Button:
	return _cancel_button


func get_clear_button() -> Button:
	return _clear_button


func get_select_all_button() -> Button:
	return _select_all_button


func get_rarity_button(max_rarity: ItemEnums.RarityType) -> Button:
	if not is_node_ready():
		return null
	match max_rarity:
		ItemEnums.RarityType.COMMON:
			return _common_button
		ItemEnums.RarityType.UNCOMMON:
			return _uncommon_button
		ItemEnums.RarityType.RARE:
			return _rare_button
		_:
			return null


func _ready() -> void:
	_apply_rarity_button_colors()
	_attach_button(_common_button, _on_rarity_button_pressed.bind(ItemEnums.RarityType.COMMON), HapticsService.Preset.TAP)
	_attach_button(_uncommon_button, _on_rarity_button_pressed.bind(ItemEnums.RarityType.UNCOMMON), HapticsService.Preset.TAP)
	_attach_button(_rare_button, _on_rarity_button_pressed.bind(ItemEnums.RarityType.RARE), HapticsService.Preset.TAP)
	_attach_button(_select_all_button, _on_select_all_button_pressed, HapticsService.Preset.TAP)
	_attach_button(_clear_button, _on_clear_button_pressed, HapticsService.Preset.TAP)
	_attach_button(_cancel_button, _on_cancel_button_pressed, HapticsService.Preset.TAP)
	_attach_button(_confirm_button, _on_confirm_button_pressed, HapticsService.Preset.WARNING)
	_refresh_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


func _exit_tree() -> void:
	for entry: Dictionary in _button_callbacks:
		var btn: Button = entry["button"] as Button
		var cb: Callable = entry["cb"] as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _attach_button(btn: Button, cb: Callable, haptic: HapticsService.Preset) -> void:
	if btn == null:
		return
	ButtonFeedback.attach(btn, "ui_click", haptic)
	if not btn.pressed.is_connected(cb):
		btn.pressed.connect(cb)
		_button_callbacks.append({"button": btn, "cb": cb})


func _apply_rarity_button_colors() -> void:
	_tint_button_text(_common_button, RarityColorMapper.map_type(ItemEnums.RarityType.COMMON))
	_tint_button_text(_uncommon_button, RarityColorMapper.map_type(ItemEnums.RarityType.UNCOMMON))
	_tint_button_text(_rare_button, RarityColorMapper.map_type(ItemEnums.RarityType.RARE).lightened(0.35))


func _tint_button_text(btn: Button, color: Color) -> void:
	if btn == null:
		return
	btn.add_theme_color_override(&"font_color", color)
	btn.add_theme_color_override(&"font_hover_color", color.lightened(0.15))
	btn.add_theme_color_override(&"font_focus_color", color.lightened(0.15))


func _refresh_texts() -> void:
	if not is_node_ready():
		return

	_common_button.visible = _show_rarity_presets
	_uncommon_button.visible = _show_rarity_presets
	_rare_button.visible = _show_rarity_presets
	_quick_select_row.visible = true

	_common_button.text = tr("RARITY_COMMON")
	_uncommon_button.text = tr("BATCH_SELECT_UP_TO_FMT") % tr("RARITY_UNCOMMON")
	_rare_button.text = tr("BATCH_SELECT_UP_TO_FMT") % tr("RARITY_RARE")
	_select_all_button.text = tr("BATCH_SELECT_ALL")
	_clear_button.text = tr("BTN_CLEAR")
	_cancel_button.text = tr("BTN_CANCEL")

	var action_name: String = tr(_action_label_key)
	_confirm_button.text = (tr("BATCH_ACTION_COUNT_FMT") % [action_name, _selected_count]) if _selected_count > 0 else action_name
	_selected_count_label.text = tr("BATCH_SELECT_COUNT_FMT") % _selected_count

	if _eligible_count <= 0:
		_preview_label.text = tr(_no_eligible_hint_key) if not _no_eligible_hint_key.is_empty() else ""
	elif not _preview_text.is_empty():
		_preview_label.text = _preview_text
	else:
		_preview_label.text = tr(_empty_hint_key) if not _empty_hint_key.is_empty() else ""

	_confirm_button.disabled = (_selected_count <= 0)
	_clear_button.disabled = (_selected_count <= 0)
	_select_all_button.disabled = (_eligible_count <= 0)
	_common_button.disabled = _is_rarity_button_disabled(ItemEnums.RarityType.COMMON)
	_uncommon_button.disabled = _is_rarity_button_disabled(ItemEnums.RarityType.UNCOMMON)
	_rare_button.disabled = _is_rarity_button_disabled(ItemEnums.RarityType.RARE)


func _is_rarity_button_disabled(rarity_type: ItemEnums.RarityType) -> bool:
	if _eligible_count <= 0:
		return true
	var key: int = int(rarity_type)
	if _cumulative_rarity_counts.has(key):
		return int(_cumulative_rarity_counts[key]) <= 0
	return false


func _on_rarity_button_pressed(max_rarity: ItemEnums.RarityType) -> void:
	rarity_preset_pressed.emit(max_rarity)


func _on_select_all_button_pressed() -> void:
	select_all_pressed.emit()


func _on_clear_button_pressed() -> void:
	clear_pressed.emit()


func _on_cancel_button_pressed() -> void:
	cancel_pressed.emit()


func _on_confirm_button_pressed() -> void:
	confirm_pressed.emit()
