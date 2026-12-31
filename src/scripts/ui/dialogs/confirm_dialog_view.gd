class_name ConfirmDialogView
extends PanelContainer

## Reusable Yes/No confirmation dialog returning true/false via DialogService.

@onready var _title_label: Label = %TitleLabel
@onready var _body_label: RichTextLabel = %BodyLabel
@onready var _cancel_button: Button = %CancelButton
@onready var _confirm_button: Button = %ConfirmButton

var _title_text: String = "CONFIRM_DEMO_TITLE"
var _body_text: String = "CONFIRM_DEMO_BODY"
var _confirm_text: String = "BTN_CONFIRM"
var _cancel_text: String = "BTN_CANCEL"
var _destructive: bool = false
var _dialogs_override: DialogService = null


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func init_data(data: Dictionary) -> void:
	if data.has("title"):
		_title_text = str(data["title"])
	if data.has("body"):
		_body_text = str(data["body"])
	if data.has("confirm_text"):
		_confirm_text = str(data["confirm_text"])
	if data.has("cancel_text"):
		_cancel_text = str(data["cancel_text"])
	if data.has("destructive"):
		_destructive = bool(data["destructive"])
	_apply_data()


func _ready() -> void:
	_apply_data()
	ButtonFeedback.attach(_cancel_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(
		_confirm_button,
		"ui_click",
		HapticsService.Preset.WARNING if _destructive else HapticsService.Preset.CONFIRM
	)
	if not _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.connect(_on_cancel_pressed)
	if not _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.connect(_on_confirm_pressed)


func _exit_tree() -> void:
	if _cancel_button != null and _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.disconnect(_on_cancel_pressed)
	if _confirm_button != null and _confirm_button.pressed.is_connected(_on_confirm_pressed):
		_confirm_button.pressed.disconnect(_on_confirm_pressed)


func get_body_label() -> RichTextLabel:
	return _body_label


func is_destructive() -> bool:
	return _destructive


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_title_label.text = _title_text
	AurumTextFormatter.apply_to_rich_text(_body_label, tr(_body_text))
	_confirm_button.text = _confirm_text
	_cancel_button.text = _cancel_text
	if _destructive:
		_apply_destructive_style()
	else:
		_confirm_button.theme_type_variation = &""
		theme_type_variation = &""


func _apply_destructive_style() -> void:
	_confirm_button.theme_type_variation = &"AccentButton"
	theme_type_variation = &"AccentPanel"


func _on_cancel_pressed() -> void:
	var service: DialogService = _get_dialogs()
	if service != null:
		service.close_with_result(false)


func _on_confirm_pressed() -> void:
	var service: DialogService = _get_dialogs()
	if service != null:
		service.close_with_result(true)


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance
