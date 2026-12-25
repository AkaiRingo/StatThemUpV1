class_name MasteryInvestDialogView
extends PanelContainer

## Dialog allowing targeted investment of Mastery Essence into a single active hero skill.

signal invested(result: Dictionary)

const STEP_AMOUNT: int = 100

@onready var _title_label: Label = %TitleLabel
@onready var _skill_icon: TextureRect = %SkillIcon
@onready var _skill_name_label: Label = %SkillNameLabel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _pool_label: Label = %PoolLabel
@onready var _preview_label: Label = %PreviewLabel
@onready var _slot_unlock_label: Label = %SlotUnlockLabel
@onready var _projected_exp_bar: ProgressBar = %ProjectedExpBar
@onready var _amount_slider: HSlider = %AmountSlider
@onready var _minus_button: Button = %MinusButton
@onready var _plus_button: Button = %PlusButton
@onready var _next_level_button: Button = %NextLevelButton
@onready var _max_button: Button = %MaxButton
@onready var _cancel_button: Button = %CancelButton
@onready var _confirm_button: Button = %ConfirmButton

var _character: Character = null
var _skill: SkillDefinition = null
var _account_state: AccountState = null
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _selected_amount: int = 0
var _syncing_ui: bool = false


func init(
	character: Character,
	skill: SkillDefinition,
	account_state: AccountState = null
) -> void:
	_character = character
	_skill = skill
	_account_state = account_state if account_state != null else _resolve_default_account_state()
	var max_inv: int = _get_max_investable()
	if max_inv > 0 and _character != null and _skill != null:
		var next_lv_need: int = SkillMasteryService.get_exp_needed_for_next_level(_character, _skill.id)
		_selected_amount = mini(max_inv, next_lv_need if next_lv_need > 0 else max_inv)
	else:
		_selected_amount = 0
	_refresh_ui()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			dict.get("character", null) as Character,
			dict.get("skill", null) as SkillDefinition,
			dict.get("account_state", null) as AccountState
		)
	else:
		init(null, null, null)


func set_services(dialogs_svc: DialogService, toasts_svc: ToastService = null) -> void:
	_dialogs_override = dialogs_svc
	_toasts_override = toasts_svc


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func get_amount() -> int:
	return _selected_amount


func set_amount(val: int) -> void:
	_selected_amount = clampi(val, 0, _get_max_investable())
	_refresh_ui()


func get_next_level_button() -> Button:
	return _next_level_button


func get_max_button() -> Button:
	return _max_button


func get_plus_button() -> Button:
	return _plus_button


func get_minus_button() -> Button:
	return _minus_button


func get_confirm_button() -> Button:
	return _confirm_button


func get_cancel_button() -> Button:
	return _cancel_button


func get_preview_label() -> Label:
	return _preview_label


func get_slot_unlock_label() -> Label:
	return _slot_unlock_label


func _ready() -> void:
	ButtonFeedback.attach(_minus_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_plus_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_next_level_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_max_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_cancel_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_confirm_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _amount_slider.value_changed.is_connected(_on_slider_value_changed):
		_amount_slider.value_changed.connect(_on_slider_value_changed)
	if not _minus_button.pressed.is_connected(_on_minus_pressed):
		_minus_button.pressed.connect(_on_minus_pressed)
	if not _plus_button.pressed.is_connected(_on_plus_pressed):
		_plus_button.pressed.connect(_on_plus_pressed)
	if not _next_level_button.pressed.is_connected(_on_next_level_pressed):
		_next_level_button.pressed.connect(_on_next_level_pressed)
	if not _max_button.pressed.is_connected(_on_max_pressed):
		_max_button.pressed.connect(_on_max_pressed)
	if not _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.connect(_on_cancel_pressed)
	if not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)
	_refresh_ui()


func _exit_tree() -> void:
	if _amount_slider != null and is_instance_valid(_amount_slider) and _amount_slider.value_changed.is_connected(_on_slider_value_changed):
		_amount_slider.value_changed.disconnect(_on_slider_value_changed)
	if _minus_button != null and is_instance_valid(_minus_button) and _minus_button.pressed.is_connected(_on_minus_pressed):
		_minus_button.pressed.disconnect(_on_minus_pressed)
	if _plus_button != null and is_instance_valid(_plus_button) and _plus_button.pressed.is_connected(_on_plus_pressed):
		_plus_button.pressed.disconnect(_on_plus_pressed)
	if _next_level_button != null and is_instance_valid(_next_level_button) and _next_level_button.pressed.is_connected(_on_next_level_pressed):
		_next_level_button.pressed.disconnect(_on_next_level_pressed)
	if _max_button != null and is_instance_valid(_max_button) and _max_button.pressed.is_connected(_on_max_pressed):
		_max_button.pressed.disconnect(_on_max_pressed)
	if _cancel_button != null and is_instance_valid(_cancel_button) and _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.disconnect(_on_cancel_pressed)
	if _confirm_button != null and is_instance_valid(_confirm_button) and _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.disconnect(_on_confirm_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_ui()


func _get_max_investable() -> int:
	if _character == null or _skill == null or _account_state == null:
		return 0
	var remaining: int = SkillMasteryService.get_remaining_exp_to_max(_character, _skill.id)
	return mini(remaining, maxi(0, _account_state.mastery_exp_pool))


func _refresh_ui() -> void:
	if not is_node_ready():
		return
	_title_label.text = tr("MASTERY_INVEST_TITLE")
	_next_level_button.text = tr("MASTERY_INVEST_NEXT_LV")
	_max_button.text = tr("MASTERY_INVEST_MAX")
	_cancel_button.text = tr("BTN_CANCEL")

	if _account_state == null:
		_account_state = _resolve_default_account_state()
	var pool_val: int = _account_state.mastery_exp_pool if _account_state != null else 0
	_pool_label.text = tr("MASTERY_INVEST_POOL_FMT") % GameConfig.format_number(pool_val)

	if _character == null or _skill == null:
		_skill_icon.texture = null
		_skill_name_label.text = ""
		_character_name_label.text = ""
		_preview_label.text = ""
		_slot_unlock_label.visible = false
		_confirm_button.disabled = true
		return

	_skill_icon.texture = _skill.get_icon_texture()
	_skill_name_label.text = _skill.get_localized_name()
	_character_name_label.text = _character.display_name

	var max_inv: int = _get_max_investable()
	_selected_amount = clampi(_selected_amount, 0, max_inv)
	var preview: Dictionary = SkillMasteryService.preview_invest_mastery(
		_character,
		_skill.id,
		_selected_amount,
		_account_state if _account_state != null else AccountState.new()
	)
	var lvl_before: int = int(preview["level_before"])
	var lvl_after: int = int(preview["level_after"])
	var exp_after: int = int(preview["exp_after"])
	var new_slots: int = int(preview["newly_unlocked_slots"])

	var after_info: Dictionary = SkillProgression.get_progress_info(exp_after)
	if lvl_after > lvl_before:
		_preview_label.text = tr("MASTERY_INVEST_PREVIEW_LEVELUP_FMT") % [lvl_before, lvl_after]
	else:
		_preview_label.text = tr("MASTERY_INVEST_PREVIEW_SAME_FMT") % [
			lvl_after,
			GameConfig.format_number(int(after_info["current_in_level"])),
			GameConfig.format_number(int(after_info["required_for_level"])),
		]

	if new_slots == 1:
		_slot_unlock_label.text = tr("MASTERY_INVEST_SLOT_UNLOCK_ONE")
		_slot_unlock_label.visible = true
	elif new_slots > 1:
		_slot_unlock_label.text = tr("MASTERY_INVEST_SLOT_UNLOCK_MANY_FMT") % new_slots
		_slot_unlock_label.visible = true
	else:
		_slot_unlock_label.visible = false

	if bool(after_info["is_max_level"]):
		_projected_exp_bar.max_value = 1.0
		_projected_exp_bar.value = 1.0
	else:
		_projected_exp_bar.max_value = float(maxi(1, int(after_info["required_for_level"])))
		_projected_exp_bar.value = float(int(after_info["current_in_level"]))

	_syncing_ui = true
	_amount_slider.min_value = 0.0
	_amount_slider.max_value = float(maxi(1, max_inv))
	_amount_slider.step = 1.0
	_amount_slider.value = float(_selected_amount)
	_amount_slider.editable = (max_inv > 0)
	_syncing_ui = false

	var next_lv_need: int = SkillMasteryService.get_exp_needed_for_next_level(_character, _skill.id)
	_minus_button.disabled = (_selected_amount <= 0)
	_plus_button.disabled = (_selected_amount >= max_inv)
	_next_level_button.disabled = (max_inv <= 0 or next_lv_need <= 0)
	_max_button.disabled = (max_inv <= 0 or _selected_amount >= max_inv)
	_confirm_button.disabled = not bool(preview["can_invest"])
	_confirm_button.text = tr("MASTERY_INVEST_CONFIRM_FMT") % GameConfig.format_number(int(preview["effective_amount"]))


func _on_slider_value_changed(new_val: float) -> void:
	if _syncing_ui:
		return
	_selected_amount = clampi(roundi(new_val), 0, _get_max_investable())
	_refresh_ui()


func _on_minus_pressed() -> void:
	set_amount(_selected_amount - STEP_AMOUNT)


func _on_plus_pressed() -> void:
	set_amount(_selected_amount + STEP_AMOUNT)


func _on_next_level_pressed() -> void:
	if _character == null or _skill == null:
		return
	var need: int = SkillMasteryService.get_exp_needed_for_next_level(_character, _skill.id)
	set_amount(mini(_get_max_investable(), need))


func _on_max_pressed() -> void:
	set_amount(_get_max_investable())


func _on_cancel_pressed() -> void:
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.close_with_result(null)


func _on_confirm_pressed() -> void:
	if _character == null or _skill == null or _account_state == null:
		return
	var res: DomainResult = SkillMasteryService.try_invest_mastery(
		_character,
		_skill.id,
		_selected_amount,
		_account_state
	)
	var toasts_svc: ToastService = _get_toasts()
	if res.is_failure():
		if toasts_svc != null:
			toasts_svc.show_warning(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	if toasts_svc != null:
		toasts_svc.show_success(tr("TOAST_MASTERY_INVESTED_FMT") % [
			GameConfig.format_number(int(payload["invested_exp"])),
			_skill.get_localized_name(),
			int(payload["level_after"]),
		])
	invested.emit(payload)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		dialogs_svc.close_with_result(payload)


func _resolve_default_account_state() -> AccountState:
	if GameStateService.instance != null:
		return GameStateService.instance.get_account_state()
	return null


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _get_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
