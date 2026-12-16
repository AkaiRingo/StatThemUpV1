class_name DialogView
extends CanvasLayer

## Modal dialog shell matching StatThemUpMobile's DialogView layout and FluentTween
## scale transitions. Emits back_pressed on Back/overlay click and close_pressed on Close.

signal back_pressed()
signal close_pressed()

var _overlay: PanelContainer = null
var _content: MarginContainer = null
var _back_button: Button = null
var _close_button: Button = null
var _tween: Tween = null
var _is_dismissing: bool = false


func _ready() -> void:
	_ensure_nodes()
	var vp: Viewport = get_viewport()
	if vp != null:
		var focus_owner: Control = vp.gui_get_focus_owner()
		if focus_owner != null:
			focus_owner.release_focus()

	if not _overlay.gui_input.is_connected(_on_overlay_gui_input):
		_overlay.gui_input.connect(_on_overlay_gui_input)
	if not _back_button.pressed.is_connected(_on_back_button_pressed):
		_back_button.pressed.connect(_on_back_button_pressed)
	if not _close_button.pressed.is_connected(_on_close_button_pressed):
		_close_button.pressed.connect(_on_close_button_pressed)

	var ft: FluentTween = FluentTween.new(self)
	_tween = ft.parallel([
		ft.scale(_content, true, Vector2(0.95, 0.95), null, 0.125),
	]).play()
	if Audio != null:
		Audio.play_ui("ui_dialog_open")


func _exit_tree() -> void:
	if _overlay != null and _overlay.gui_input.is_connected(_on_overlay_gui_input):
		_overlay.gui_input.disconnect(_on_overlay_gui_input)
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null


func set_content(content: Control) -> void:
	if content == null:
		return
	_ensure_nodes()
	_content.add_child(content)


func set_overlay_visible(value: bool) -> void:
	_ensure_nodes()
	_overlay.visible = value


func show_back_button(value: bool) -> void:
	_ensure_nodes()
	_back_button.visible = value


func get_content_container() -> MarginContainer:
	_ensure_nodes()
	return _content


func is_overlay_visible() -> bool:
	_ensure_nodes()
	return _overlay.visible


func is_back_button_visible() -> bool:
	_ensure_nodes()
	return _back_button.visible


func _ensure_nodes() -> void:
	if _overlay == null:
		_overlay = get_node("%Overlay") as PanelContainer
	if _content == null:
		_content = get_node("%Content") as MarginContainer
	if _back_button == null:
		_back_button = get_node("%BackButton") as Button
	if _close_button == null:
		_close_button = get_node("%CloseButton") as Button


func _on_overlay_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	_overlay.accept_event()
	_dismiss(func() -> void: back_pressed.emit())


func _on_back_button_pressed() -> void:
	_dismiss(func() -> void: back_pressed.emit())


func _on_close_button_pressed() -> void:
	_dismiss(func() -> void: close_pressed.emit())


func _dismiss(on_dismissed: Callable) -> void:
	if _is_dismissing:
		return
	_is_dismissing = true
	if Audio != null:
		Audio.play_ui("ui_dialog_close")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var ft: FluentTween = FluentTween.new(self)
	_tween = ft.sequence([
		ft.scale(_content, false, null, Vector2(0.95, 0.95)),
	]).on_complete(on_dismissed).play()
