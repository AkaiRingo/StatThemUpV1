class_name DialogService
extends Node

## Manages a stack of modal dialogs via DialogView shells.
## Registered as the /root/Dialogs autoload and accessible via DialogService.instance.

signal dialog_opened(dialog: DialogView)
signal dialog_closed(dialog: DialogView)
signal stack_changed(depth: int)

const DIALOG_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/dialog_view.tscn")
const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")

static var instance: DialogService = null


class _DialogResultWaiter extends RefCounted:
	signal completed(result: Variant)
	var _done: bool = false

	func resolve(value: Variant) -> void:
		if _done:
			return
		_done = true
		completed.emit(value)


class _DialogState extends RefCounted:
	var dialog: DialogView = null
	var hid_previous: bool = true
	var on_close: Callable = Callable()
	var result_waiter: _DialogResultWaiter = null
	var default_result: Variant = null


var _dialog_stack: Array[_DialogState] = []


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/Dialogs"):
		instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func open(
	content: Control,
	hide_previous: bool = true,
	on_close: Callable = Callable()
) -> DialogView:
	if content == null:
		push_error("DialogService.open: content must not be null.")
		return null

	var hid_prev: bool = false
	if not _dialog_stack.is_empty() and hide_previous:
		var prev_state: _DialogState = _dialog_stack[_dialog_stack.size() - 1]
		if prev_state.dialog != null and is_instance_valid(prev_state.dialog):
			prev_state.dialog.set_overlay_visible(false)
			prev_state.dialog.visible = false
			hid_prev = true

	var dialog: DialogView = DIALOG_VIEW_SCENE.instantiate() as DialogView
	dialog.layer = UiLayers.MODAL_DIALOG + _dialog_stack.size()
	dialog.close_pressed.connect(close_all)
	dialog.back_pressed.connect(close_current)
	add_child(dialog)

	dialog.set_content(content)
	dialog.show_back_button(_dialog_stack.size() > 0)

	var state: _DialogState = _DialogState.new()
	state.dialog = dialog
	state.hid_previous = hid_prev
	state.on_close = on_close
	_dialog_stack.push_back(state)

	dialog_opened.emit(dialog)
	stack_changed.emit(_dialog_stack.size())
	return dialog


func open_scene(
	scene_or_path: Variant,
	data: Variant = null,
	hide_previous: bool = true,
	on_close: Callable = Callable()
) -> DialogView:
	var content: Control = _instantiate_content(scene_or_path, data)
	if content == null:
		return null
	return open(content, hide_previous, on_close)


func open_and_wait(
	content: Control,
	hide_previous: bool = true,
	on_close: Callable = Callable(),
	default_result: Variant = null
) -> Variant:
	var waiter: _DialogResultWaiter = _DialogResultWaiter.new()
	var dialog: DialogView = open(content, hide_previous, on_close)
	if dialog == null:
		return default_result
	var top_state: _DialogState = _dialog_stack[_dialog_stack.size() - 1]
	top_state.result_waiter = waiter
	top_state.default_result = default_result
	return await waiter.completed


func open_scene_and_wait(
	scene_or_path: Variant,
	data: Variant = null,
	hide_previous: bool = true,
	on_close: Callable = Callable(),
	default_result: Variant = null
) -> Variant:
	var content: Control = _instantiate_content(scene_or_path, data)
	if content == null:
		return default_result
	return await open_and_wait(content, hide_previous, on_close, default_result)


func confirm(
	title: String,
	body: String,
	confirm_text: String = "BTN_CONFIRM",
	cancel_text: String = "BTN_CANCEL",
	destructive: bool = false
) -> bool:
	var result: Variant = await open_scene_and_wait(
		CONFIRM_DIALOG_SCENE,
		{
			"title": title,
			"body": body,
			"confirm_text": confirm_text,
			"cancel_text": cancel_text,
			"destructive": destructive,
		},
		true,
		Callable(),
		false
	)
	return bool(result)


func close_current() -> void:
	_pop_and_close(false, null)


func close_with_result(result: Variant) -> void:
	_pop_and_close(true, result)


func close_all() -> void:
	if _dialog_stack.is_empty():
		return
	while not _dialog_stack.is_empty():
		var state: _DialogState = _dialog_stack.pop_back() as _DialogState
		_finalize_state(state, false, null)
	stack_changed.emit(0)


func is_open() -> bool:
	return not _dialog_stack.is_empty()


func get_stack_count() -> int:
	return _dialog_stack.size()


func get_current_dialog() -> DialogView:
	if _dialog_stack.is_empty():
		return null
	return _dialog_stack[_dialog_stack.size() - 1].dialog


func _pop_and_close(use_explicit_result: bool, result: Variant) -> void:
	if _dialog_stack.is_empty():
		return
	var last_state: _DialogState = _dialog_stack.pop_back() as _DialogState
	_finalize_state(last_state, use_explicit_result, result)
	stack_changed.emit(_dialog_stack.size())

	if _dialog_stack.is_empty():
		return
	var next_state: _DialogState = _dialog_stack[_dialog_stack.size() - 1]
	if next_state.dialog != null and is_instance_valid(next_state.dialog):
		next_state.dialog.set_overlay_visible(true)
		next_state.dialog.visible = true


func _finalize_state(state: _DialogState, use_explicit_result: bool, result: Variant) -> void:
	var dialog: DialogView = state.dialog
	if dialog != null and is_instance_valid(dialog):
		dialog.queue_free()
	if state.on_close.is_valid():
		state.on_close.call()
	if state.result_waiter != null:
		state.result_waiter.resolve(result if use_explicit_result else state.default_result)
	dialog_closed.emit(dialog)


func _instantiate_content(scene_or_path: Variant, data: Variant) -> Control:
	var packed: PackedScene = null
	if scene_or_path is PackedScene:
		packed = scene_or_path as PackedScene
	elif scene_or_path is String or scene_or_path is StringName:
		var path: String = String(scene_or_path)
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is PackedScene:
			packed = loaded as PackedScene
	if packed == null:
		push_error("DialogService: failed to load PackedScene from '%s'." % str(scene_or_path))
		return null

	var node: Node = packed.instantiate()
	if not (node is Control):
		push_error("DialogService: instantiated root node must extend Control.")
		if node != null:
			node.free()
		return null

	var control: Control = node as Control
	if data != null:
		if control.has_method("init_data"):
			control.call("init_data", data)
		elif control.has_method("init"):
			control.call("init", data)
		elif control.has_method("setup"):
			control.call("setup", data)
	return control
