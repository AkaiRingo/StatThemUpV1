extends GutTest

## Unit tests for DialogService (/root/Dialogs autoload), DialogView,
## ExampleDialogView, main.tscn dialog button, and default_theme.tres wiring.

const EXAMPLE_DIALOG_PATH: String = "res://scenes/ui/dialogs/example_dialog_view.tscn"
const EXAMPLE_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/example_dialog_view.tscn")


func before_each() -> void:
	Dialogs.close_all()
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	await get_tree().process_frame


func _resolve_next_frame_with_result(result: Variant) -> void:
	await get_tree().process_frame
	Dialogs.close_with_result(result)


func _close_current_next_frame() -> void:
	await get_tree().process_frame
	Dialogs.close_current()


func test_autoload_and_theme_configured() -> void:
	var autoload_node: Node = get_node_or_null("/root/Dialogs")
	assert_not_null(autoload_node, "Dialogs autoload should be registered at /root/Dialogs.")
	assert_true(autoload_node is DialogService, "Dialogs autoload should be a DialogService.")
	assert_eq(DialogService.instance, autoload_node, "DialogService.instance should reference /root/Dialogs.")

	assert_eq(
		str(ProjectSettings.get_setting("gui/theme/custom")),
		"res://default_theme.tres",
		"Custom project theme should be set to res://default_theme.tres."
	)
	assert_eq(
		str(ProjectSettings.get_setting("gui/theme/custom_font")),
		"res://assets/fonts/m5x7.ttf",
		"Custom project font should be set to res://assets/fonts/m5x7.ttf."
	)


func test_open_mounts_content_sets_layer_and_hides_back_at_depth_one() -> void:
	watch_signals(Dialogs)

	var content: PanelContainer = PanelContainer.new()
	var dialog: DialogView = Dialogs.open(content)

	assert_not_null(dialog)
	assert_true(Dialogs.is_open())
	assert_eq(Dialogs.get_stack_count(), 1)
	assert_eq(Dialogs.get_current_dialog(), dialog)
	assert_eq(dialog.layer, UiLayers.MODAL_DIALOG)
	assert_true(dialog.is_overlay_visible())
	assert_false(dialog.is_back_button_visible(), "Back button should be hidden on the first dialog.")
	assert_eq(content.get_parent(), dialog.get_content_container())
	assert_signal_emitted_with_parameters(Dialogs, "dialog_opened", [dialog])
	assert_signal_emitted_with_parameters(Dialogs, "stack_changed", [1])


func test_stacking_hide_previous_and_restore_on_close_current() -> void:
	var content_1: Control = Control.new()
	var content_2: Control = Control.new()
	var content_3: Control = Control.new()

	var dialog_1: DialogView = Dialogs.open(content_1)
	var dialog_2: DialogView = Dialogs.open(content_2, true)

	assert_eq(Dialogs.get_stack_count(), 2)
	assert_eq(dialog_2.layer, UiLayers.MODAL_DIALOG + 1)
	assert_true(dialog_2.is_back_button_visible(), "Back button should be visible when stacked.")
	assert_false(dialog_1.visible, "Previous dialog should be hidden when hide_previous is true.")
	assert_false(dialog_1.is_overlay_visible())

	Dialogs.close_current()
	assert_eq(Dialogs.get_stack_count(), 1)
	assert_eq(Dialogs.get_current_dialog(), dialog_1)
	assert_true(dialog_1.visible, "Previous dialog should become visible again after close_current.")
	assert_true(dialog_1.is_overlay_visible())

	var dialog_3: DialogView = Dialogs.open(content_3, false)
	assert_eq(Dialogs.get_stack_count(), 2)
	assert_eq(dialog_3.layer, UiLayers.MODAL_DIALOG + 1)
	assert_true(dialog_1.visible, "Previous dialog must remain visible when hide_previous is false.")


func test_close_all_clears_stack_and_invokes_callbacks() -> void:
	var closed_order: Array[String] = []
	Dialogs.open(Control.new(), true, func() -> void: closed_order.append("first"))
	Dialogs.open(Control.new(), true, func() -> void: closed_order.append("second"))

	assert_eq(Dialogs.get_stack_count(), 2)
	Dialogs.close_all()
	assert_false(Dialogs.is_open())
	assert_eq(Dialogs.get_stack_count(), 0)
	assert_null(Dialogs.get_current_dialog())
	assert_eq(closed_order, ["second", "first"])


func test_open_scene_with_path_packed_scene_and_data_init() -> void:
	var dialog_a: DialogView = Dialogs.open_scene(
		EXAMPLE_DIALOG_PATH,
		{
			"title": "Custom Header",
			"body": "Custom Message",
			"depth": 4,
		}
	)
	assert_not_null(dialog_a)
	var view_a: ExampleDialogView = dialog_a.get_content_container().get_child(0) as ExampleDialogView
	assert_not_null(view_a)
	assert_eq(view_a.get_depth(), 4)
	assert_eq((view_a.get_node("%TitleLabel") as Label).text, "Custom Header")
	assert_eq((view_a.get_node("%BodyLabel") as Label).text, "Custom Message")

	var dialog_b: DialogView = Dialogs.open_scene(EXAMPLE_DIALOG_SCENE)
	assert_not_null(dialog_b)
	assert_eq(Dialogs.get_stack_count(), 2)


func test_open_and_wait_with_explicit_and_default_results() -> void:
	_resolve_next_frame_with_result("accepted")
	var explicit_result: Variant = await Dialogs.open_and_wait(
		Control.new(),
		true,
		Callable(),
		"fallback"
	)
	assert_eq(explicit_result, "accepted")

	_close_current_next_frame()
	var default_result: Variant = await Dialogs.open_scene_and_wait(
		EXAMPLE_DIALOG_SCENE,
		null,
		true,
		Callable(),
		"cancelled"
	)
	assert_eq(default_result, "cancelled")


func test_dialog_view_back_close_and_overlay_click_dismiss() -> void:
	Dialogs.open(Control.new())
	var dialog_2: DialogView = Dialogs.open(Control.new())
	assert_eq(Dialogs.get_stack_count(), 2)

	var back_btn: Button = dialog_2.get_node("%BackButton") as Button
	back_btn.pressed.emit()
	assert_true(await wait_for_signal(Dialogs.stack_changed, 1.0), "BackButton should pop top dialog.")
	assert_eq(Dialogs.get_stack_count(), 1)

	var dialog_3: DialogView = Dialogs.open(Control.new())
	assert_eq(Dialogs.get_stack_count(), 2)
	var overlay: PanelContainer = dialog_3.get_node("%Overlay") as PanelContainer
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	overlay.gui_input.emit(click)
	assert_true(await wait_for_signal(Dialogs.stack_changed, 1.0), "Left-clicking overlay should pop top dialog.")
	assert_eq(Dialogs.get_stack_count(), 1)

	var dialog_4: DialogView = Dialogs.open(Control.new())
	assert_eq(Dialogs.get_stack_count(), 2)
	var close_btn: Button = dialog_4.get_node("%CloseButton") as Button
	close_btn.pressed.emit()
	assert_true(await wait_for_signal(Dialogs.stack_changed, 1.0), "CloseButton should close all dialogs.")
	assert_eq(Dialogs.get_stack_count(), 0)


func test_main_scene_button_opens_and_nests_example_dialog() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main_inst: Control = main_packed.instantiate() as Control
	add_child_autofree(main_inst)

	var open_btn: Button = main_inst.get_node("%OpenDialogButton") as Button
	assert_not_null(open_btn)
	open_btn.pressed.emit()

	assert_eq(Dialogs.get_stack_count(), 1)
	var first_dialog: DialogView = Dialogs.get_current_dialog()
	assert_false(first_dialog.is_back_button_visible())

	var example_view: ExampleDialogView = first_dialog.get_content_container().get_child(0) as ExampleDialogView
	assert_not_null(example_view)
	var nested_btn: Button = example_view.get_node("%NestedDialogButton") as Button
	nested_btn.pressed.emit()

	assert_eq(Dialogs.get_stack_count(), 2)
	var second_dialog: DialogView = Dialogs.get_current_dialog()
	assert_true(second_dialog.is_back_button_visible())
	var nested_view: ExampleDialogView = second_dialog.get_content_container().get_child(0) as ExampleDialogView
	assert_eq(nested_view.get_depth(), 2)
