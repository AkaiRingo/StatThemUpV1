extends GutTest

## Unit tests for BottomNavigationView scene structure, SafeArea wiring,
## localization keys, placeholder dialog views, DialogService override, and cleanup.

const BOTTOM_NAV_SCENE: PackedScene = preload("res://scenes/ui/components/bottom_navigation_view.tscn")


func before_each() -> void:
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func test_scene_structure_safe_area_and_button_feedback() -> void:
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	assert_not_null(nav)
	add_child_autofree(nav)

	assert_eq(nav.mouse_filter, Control.MOUSE_FILTER_IGNORE)

	var safe_area: SafeAreaContainer = nav.get_node_or_null("SafeArea") as SafeAreaContainer
	assert_not_null(safe_area, "BottomNavigation should wrap its bar in SafeAreaContainer.")
	assert_eq(safe_area.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(safe_area.apply_top)
	assert_true(safe_area.apply_bottom)

	var hbox: HBoxContainer = safe_area.get_node_or_null("HBoxContainer") as HBoxContainer
	assert_not_null(hbox)
	var child_names: Array[String] = []
	for child: Node in hbox.get_children():
		child_names.append(child.name)
	assert_eq(child_names, ["TeamButton", "InventoryButton", "MapButton", "MenuButton"])

	var expected_texts: Dictionary = {
		"TeamButton": "NAV_TEAM",
		"InventoryButton": "NAV_INVENTORY",
		"MapButton": "NAV_MAP",
		"MenuButton": "NAV_MENU",
	}
	for btn_name: String in expected_texts.keys():
		var btn: Button = hbox.get_node_or_null(btn_name) as Button
		assert_not_null(btn)
		assert_eq(btn.text, str(expected_texts[btn_name]))
		var feedback: ButtonFeedback = btn.get_node_or_null("ButtonFeedback") as ButtonFeedback
		assert_not_null(feedback, "ButtonFeedback should be attached to %s." % btn_name)


func test_nav_localization_keys_en_and_de() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("NAV_TEAM"), "Team")
	assert_eq(TranslationServer.translate("NAV_INVENTORY"), "Inventory")
	assert_eq(TranslationServer.translate("NAV_MAP"), "Map")
	assert_eq(TranslationServer.translate("NAV_MENU"), "Menu")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("NAV_TEAM"), "Team")
	assert_eq(TranslationServer.translate("NAV_INVENTORY"), "Inventar")
	assert_eq(TranslationServer.translate("NAV_MAP"), "Karte")
	assert_eq(TranslationServer.translate("NAV_MENU"), "Menü")


func test_buttons_open_empty_dialogs_and_emit_signals() -> void:
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	add_child_autofree(nav)
	watch_signals(nav)

	var checks: Array[Dictionary] = [
		{
			"node": "%TeamButton",
			"signal": "team_requested",
			"class": TeamView,
			"title_key": "NAV_TEAM",
		},
		{
			"node": "%InventoryButton",
			"signal": "inventory_requested",
			"class": InventoryView,
			"title_key": "NAV_INVENTORY",
		},
		{
			"node": "%MapButton",
			"signal": "map_requested",
			"class": WorldMapView,
			"title_key": "NAV_MAP",
		},
		{
			"node": "%MenuButton",
			"signal": "menu_requested",
			"class": MenuView,
			"title_key": "NAV_MENU",
		},
	]

	for check: Dictionary in checks:
		var btn: Button = nav.get_node(str(check["node"])) as Button
		btn.pressed.emit()

		assert_signal_emitted(nav, str(check["signal"]))
		assert_eq(Dialogs.get_stack_count(), 1)

		var dialog: DialogView = Dialogs.get_current_dialog()
		assert_not_null(dialog)
		var content: Control = dialog.get_content_container().get_child(0) as Control
		assert_not_null(content)
		assert_true(is_instance_of(content, check["class"]))
		assert_eq((content.get_node("%TitleLabel") as Label).text, str(check["title_key"]))

		Dialogs.close_all()
		assert_eq(Dialogs.get_stack_count(), 0)


func test_dialog_service_override_and_clean_exit_tree() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)
	watch_signals(nav)

	var team_btn: Button = nav.get_node("%TeamButton") as Button
	var inventory_btn: Button = nav.get_node("%InventoryButton") as Button
	var map_btn: Button = nav.get_node("%MapButton") as Button
	var menu_btn: Button = nav.get_node("%MenuButton") as Button

	menu_btn.pressed.emit()
	assert_signal_emit_count(nav, "menu_requested", 1)
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(Dialogs.get_stack_count(), 0)
	var content: Node = local_dialogs.get_current_dialog().get_content_container().get_child(0)
	assert_true(content is MenuView)

	local_dialogs.close_all()
	assert_eq(local_dialogs.get_stack_count(), 0)

	remove_child(nav)

	assert_false(team_btn.pressed.is_connected(Callable(nav, "_on_team_button_pressed")))
	assert_false(inventory_btn.pressed.is_connected(Callable(nav, "_on_inventory_button_pressed")))
	assert_false(map_btn.pressed.is_connected(Callable(nav, "_on_map_button_pressed")))
	assert_false(menu_btn.pressed.is_connected(Callable(nav, "_on_menu_button_pressed")))

	menu_btn.pressed.emit()
	assert_signal_emit_count(nav, "menu_requested", 1)
	assert_eq(local_dialogs.get_stack_count(), 0)
