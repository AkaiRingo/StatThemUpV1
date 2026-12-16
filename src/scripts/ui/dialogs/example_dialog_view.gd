class_name ExampleDialogView
extends PanelContainer

## Generic starter dialog view demonstrating DialogService data initialization,
## FluentTween button entrance, and stacked/nested dialogs.

const SELF_SCENE_PATH: String = "res://scenes/ui/dialogs/example_dialog_view.tscn"

@onready var _title_label: Label = %TitleLabel
@onready var _body_label: Label = %BodyLabel
@onready var _nested_dialog_button: Button = %NestedDialogButton

var _title_text: String = "DIALOG_EXAMPLE_TITLE"
var _body_text: String = "DIALOG_EXAMPLE_BODY"
var _depth: int = 1
var _tween: Tween = null


func init_data(data: Dictionary) -> void:
	if data.has("title"):
		_title_text = str(data["title"])
	if data.has("body"):
		_body_text = str(data["body"])
	if data.has("depth"):
		_depth = maxi(1, int(data["depth"]))
	_apply_data()


func _ready() -> void:
	_apply_data()
	if not _nested_dialog_button.pressed.is_connected(_on_nested_dialog_button_pressed):
		_nested_dialog_button.pressed.connect(_on_nested_dialog_button_pressed)

	var ft: FluentTween = FluentTween.new(self)
	_tween = ft.parallel([
		ft.scale(_nested_dialog_button, true, Vector2(0.95, 0.95), null, 0.125),
	]).play()


func _exit_tree() -> void:
	if _nested_dialog_button != null and _nested_dialog_button.pressed.is_connected(_on_nested_dialog_button_pressed):
		_nested_dialog_button.pressed.disconnect(_on_nested_dialog_button_pressed)
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null


func get_depth() -> int:
	return _depth


func _apply_data() -> void:
	if not is_node_ready():
		return
	_title_label.text = _title_text
	_body_label.text = _body_text


func _on_nested_dialog_button_pressed() -> void:
	var next_depth: int = _depth + 1
	var service: DialogService = DialogService.instance
	if service == null:
		return
	service.open_scene(
		SELF_SCENE_PATH,
		{
			"title": "Nested Dialog #%d" % next_depth,
			"body": "Stacked at depth %d. Use Back or tap outside to return, or Close to dismiss all." % next_depth,
			"depth": next_depth,
		}
	)
