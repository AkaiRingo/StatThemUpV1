extends GutTest

## Unit tests for QuantityButton component scene, QuantityButtonData,
## button/slider interactions, total calculation, edge cases, and cleanup.

const QUANTITY_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/quantity_button.tscn")


func test_scene_structure_and_defaults_without_init() -> void:
	var qb: QuantityButton = QUANTITY_BUTTON_SCENE.instantiate() as QuantityButton
	assert_not_null(qb)
	add_child_autofree(qb)

	var slider: HSlider = qb.get_node("PanelContainer/MarginContainer/VBoxContainer/QuantityHSlider") as HSlider
	var hbox: HBoxContainer = qb.get_node("PanelContainer/MarginContainer/VBoxContainer/HBoxContainer") as HBoxContainer
	var qty_label: Label = hbox.get_node("CurrentQuantityLabel") as Label
	var sub_btn: Button = hbox.get_node("SubtractButton") as Button
	var add_btn: Button = hbox.get_node("AddButton") as Button
	var min_btn: Button = hbox.get_node("MinButton") as Button
	var max_btn: Button = hbox.get_node("MaxButton") as Button
	var total_label: Label = qb.get_node("VBoxContainer/TotalLabel") as Label
	var action_btn: Button = qb.get_node("VBoxContainer/ActionButton") as Button

	assert_eq(slider, qb.get_node("%QuantityHSlider"))
	assert_eq(qty_label, qb.get_node("%CurrentQuantityLabel"))
	assert_eq(sub_btn, qb.get_node("%SubtractButton"))
	assert_eq(add_btn, qb.get_node("%AddButton"))
	assert_eq(min_btn, qb.get_node("%MinButton"))
	assert_eq(max_btn, qb.get_node("%MaxButton"))
	assert_eq(total_label, qb.get_node("%TotalLabel"))
	assert_eq(action_btn, qb.get_node("%ActionButton"))

	for btn: Button in [min_btn, sub_btn, add_btn, max_btn, action_btn]:
		var feedback: ButtonFeedback = btn.get_node_or_null("ButtonFeedback") as ButtonFeedback
		assert_not_null(feedback, "ButtonFeedback should be attached to %s." % btn.name)

	assert_false(total_label.visible)
	assert_eq(qty_label.text, "1")
	assert_eq(qb.get_quantity(), 1)


func test_init_before_and_after_ready_without_total_func() -> void:
	var qb: QuantityButton = QUANTITY_BUTTON_SCENE.instantiate() as QuantityButton
	qb.init(QuantityButtonData.new(5, "Sell"))
	add_child_autofree(qb)

	var slider: HSlider = qb.get_node("%QuantityHSlider") as HSlider
	var qty_label: Label = qb.get_node("%CurrentQuantityLabel") as Label
	var total_label: Label = qb.get_node("%TotalLabel") as Label
	var action_btn: Button = qb.get_node("%ActionButton") as Button

	assert_almost_eq(slider.min_value, 1.0, 0.001)
	assert_almost_eq(slider.max_value, 5.0, 0.001)
	assert_almost_eq(slider.value, 1.0, 0.001)
	assert_eq(qb.get_quantity(), 1)
	assert_eq(qty_label.text, "1")
	assert_eq(action_btn.text, "Sell")
	assert_false(total_label.visible)

	# Re-init with a higher min/max range after _ready().
	qb.init(QuantityButtonData.new(25, "Buy Bulk", Callable(), 10))
	assert_almost_eq(slider.min_value, 10.0, 0.001)
	assert_almost_eq(slider.max_value, 25.0, 0.001)
	assert_almost_eq(slider.value, 10.0, 0.001)
	assert_eq(qb.get_quantity(), 10)
	assert_eq(qty_label.text, "10")
	assert_eq(action_btn.text, "Buy Bulk")

	# Re-init with a lower min/max range after _ready().
	qb.init(QuantityButtonData.new(3, "Drop", Callable(), 1))
	assert_almost_eq(slider.min_value, 1.0, 0.001)
	assert_almost_eq(slider.max_value, 3.0, 0.001)
	assert_almost_eq(slider.value, 1.0, 0.001)
	assert_eq(qb.get_quantity(), 1)
	assert_eq(qty_label.text, "1")
	assert_eq(action_btn.text, "Drop")


func test_buttons_slider_total_func_and_signals() -> void:
	var qb: QuantityButton = QUANTITY_BUTTON_SCENE.instantiate() as QuantityButton
	qb.init(QuantityButtonData.new(5, "Buy", func(q: int) -> int: return q * 25))
	add_child_autofree(qb)
	watch_signals(qb)

	var slider: HSlider = qb.get_node("%QuantityHSlider") as HSlider
	var qty_label: Label = qb.get_node("%CurrentQuantityLabel") as Label
	var sub_btn: Button = qb.get_node("%SubtractButton") as Button
	var add_btn: Button = qb.get_node("%AddButton") as Button
	var min_btn: Button = qb.get_node("%MinButton") as Button
	var max_btn: Button = qb.get_node("%MaxButton") as Button
	var total_label: Label = qb.get_node("%TotalLabel") as Label
	var action_btn: Button = qb.get_node("%ActionButton") as Button

	assert_eq(qb.get_quantity(), 1)
	assert_true(total_label.visible)
	assert_eq(total_label.text, "25")
	assert_true(min_btn.disabled)
	assert_true(sub_btn.disabled)
	assert_false(add_btn.disabled)
	assert_false(max_btn.disabled)

	add_btn.pressed.emit()
	assert_eq(qb.get_quantity(), 2)
	assert_eq(qty_label.text, "2")
	assert_eq(total_label.text, "50")
	assert_false(min_btn.disabled)
	assert_false(sub_btn.disabled)
	assert_signal_emitted_with_parameters(qb, "quantity_changed", [2])

	sub_btn.pressed.emit()
	assert_eq(qb.get_quantity(), 1)
	assert_eq(total_label.text, "25")
	assert_true(min_btn.disabled)
	assert_true(sub_btn.disabled)

	max_btn.pressed.emit()
	assert_eq(qb.get_quantity(), 5)
	assert_eq(total_label.text, "125")
	assert_true(add_btn.disabled)
	assert_true(max_btn.disabled)

	min_btn.pressed.emit()
	assert_eq(qb.get_quantity(), 1)
	assert_eq(total_label.text, "25")
	assert_true(min_btn.disabled)
	assert_true(sub_btn.disabled)

	slider.value = 3.0
	assert_eq(qb.get_quantity(), 3)
	assert_eq(qty_label.text, "3")
	assert_eq(total_label.text, "75")

	qb.set_quantity(99)
	assert_eq(qb.get_quantity(), 5)
	assert_eq(total_label.text, "125")

	qb.set_quantity(-5)
	assert_eq(qb.get_quantity(), 1)
	assert_eq(total_label.text, "25")

	qb.set_quantity(4)
	assert_eq(qb.get_quantity(), 4)
	action_btn.pressed.emit()
	assert_signal_emitted_with_parameters(qb, "pressed", [4])


func test_single_quantity_edge_case_and_clamping() -> void:
	var qb: QuantityButton = QUANTITY_BUTTON_SCENE.instantiate() as QuantityButton
	qb.init(QuantityButtonData.new(1, "Use"))
	add_child_autofree(qb)
	watch_signals(qb)

	var slider: HSlider = qb.get_node("%QuantityHSlider") as HSlider
	var sub_btn: Button = qb.get_node("%SubtractButton") as Button
	var add_btn: Button = qb.get_node("%AddButton") as Button
	var min_btn: Button = qb.get_node("%MinButton") as Button
	var max_btn: Button = qb.get_node("%MaxButton") as Button
	var action_btn: Button = qb.get_node("%ActionButton") as Button

	assert_true(min_btn.disabled)
	assert_true(sub_btn.disabled)
	assert_true(add_btn.disabled)
	assert_true(max_btn.disabled)
	assert_false(slider.editable)

	action_btn.pressed.emit()
	assert_signal_emitted_with_parameters(qb, "pressed", [1])

	qb.init(QuantityButtonData.new(0, "Clamped"))
	assert_almost_eq(slider.min_value, 1.0, 0.001)
	assert_almost_eq(slider.max_value, 1.0, 0.001)
	assert_eq(qb.get_quantity(), 1)


func test_init_data_dictionary_and_clean_exit_tree() -> void:
	var qb: QuantityButton = QUANTITY_BUTTON_SCENE.instantiate() as QuantityButton
	qb.init_data({
		"max_quantity": 8,
		"text": "Craft",
		"total_func": func(q: int) -> int: return q * 10,
		"initial_quantity": 3,
	})
	add_child_autofree(qb)
	watch_signals(qb)

	var slider: HSlider = qb.get_node("%QuantityHSlider") as HSlider
	var sub_btn: Button = qb.get_node("%SubtractButton") as Button
	var add_btn: Button = qb.get_node("%AddButton") as Button
	var min_btn: Button = qb.get_node("%MinButton") as Button
	var max_btn: Button = qb.get_node("%MaxButton") as Button
	var total_label: Label = qb.get_node("%TotalLabel") as Label
	var action_btn: Button = qb.get_node("%ActionButton") as Button

	assert_eq(qb.get_quantity(), 3)
	assert_eq(action_btn.text, "Craft")
	assert_eq(total_label.text, "30")

	remove_child(qb)

	assert_false(action_btn.pressed.is_connected(Callable(qb, "_on_action_button_pressed")))
	assert_false(sub_btn.pressed.is_connected(Callable(qb, "_on_subtract_button_pressed")))
	assert_false(add_btn.pressed.is_connected(Callable(qb, "_on_add_button_pressed")))
	assert_false(min_btn.pressed.is_connected(Callable(qb, "_on_min_button_pressed")))
	assert_false(max_btn.pressed.is_connected(Callable(qb, "_on_max_button_pressed")))
	assert_false(slider.value_changed.is_connected(Callable(qb, "_on_quantity_slider_value_changed")))

	action_btn.pressed.emit()
	assert_signal_not_emitted(qb, "pressed")
