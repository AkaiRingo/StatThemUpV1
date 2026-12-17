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


func test_menu_view_layout_localization_and_dialog_buttons() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("MENU_ACCOUNT"), "Account")
	assert_eq(TranslationServer.translate("MENU_TAVERN"), "Tavern")
	assert_eq(TranslationServer.translate("MENU_SMITH"), "Smith")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("MENU_ACCOUNT"), "Konto")
	assert_eq(TranslationServer.translate("MENU_TAVERN"), "Taverne")
	assert_eq(TranslationServer.translate("MENU_SMITH"), "Schmied")
	TranslationServer.set_locale("en")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)

	(nav.get_node("%MenuButton") as Button).pressed.emit()
	assert_eq(local_dialogs.get_stack_count(), 1)
	var menu_view: MenuView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as MenuView
	assert_not_null(menu_view)
	watch_signals(menu_view)

	var top_buttons: HBoxContainer = menu_view.get_node("MarginContainer/VBoxContainer/TopButtons") as HBoxContainer
	assert_not_null(top_buttons)
	var top_names: Array[String] = []
	for child: Node in top_buttons.get_children():
		top_names.append(child.name)
	assert_eq(top_names, ["AccountButton", "SettingsButton"])

	var vbox: VBoxContainer = menu_view.get_node("MarginContainer/VBoxContainer") as VBoxContainer
	var idx_top: int = vbox.get_children().find(top_buttons)
	assert_true(vbox.get_child(idx_top + 1) is HSeparator)

	var game_buttons: GridContainer = menu_view.get_node("%GameButtons") as GridContainer
	assert_not_null(game_buttons)
	assert_eq(game_buttons.columns, 4)
	var game_names: Array[String] = []
	for child: Node in game_buttons.get_children():
		game_names.append(child.name)
	assert_eq(game_names, ["TavernButton", "SmithButton"])

	for btn_path: String in ["%AccountButton", "%SettingsButton", "%TavernButton", "%SmithButton"]:
		var btn: Button = menu_view.get_node(btn_path) as Button
		assert_not_null(btn)
		assert_not_null(btn.get_node_or_null("ButtonFeedback"), "ButtonFeedback should be attached to %s." % btn_path)

	var button_checks: Array[Dictionary] = [
		{
			"node": "%AccountButton",
			"signal": "account_requested",
			"class": AccountView,
			"title_key": "MENU_ACCOUNT",
		},
		{
			"node": "%SettingsButton",
			"signal": "settings_requested",
			"class": SettingsDialogView,
			"title_key": "SETTINGS_TITLE",
		},
		{
			"node": "%TavernButton",
			"signal": "tavern_requested",
			"class": TavernView,
			"title_key": "MENU_TAVERN",
		},
		{
			"node": "%SmithButton",
			"signal": "smith_requested",
			"class": SmithView,
			"title_key": "MENU_SMITH",
		},
	]

	for check: Dictionary in button_checks:
		var btn: Button = menu_view.get_node(str(check["node"])) as Button
		btn.pressed.emit()
		assert_signal_emitted(menu_view, str(check["signal"]))
		assert_eq(local_dialogs.get_stack_count(), 2)
		var top_dlg: DialogView = local_dialogs.get_current_dialog()
		assert_true(top_dlg.is_back_button_visible())
		var sub_content: Control = top_dlg.get_content_container().get_child(0) as Control
		assert_true(is_instance_of(sub_content, check["class"]))
		assert_eq((sub_content.get_node("%TitleLabel") as Label).text, str(check["title_key"]))

		local_dialogs.close_current()
		assert_eq(local_dialogs.get_stack_count(), 1)

	var account_btn: Button = menu_view.get_node("%AccountButton") as Button
	var settings_btn: Button = menu_view.get_node("%SettingsButton") as Button
	var tavern_btn: Button = menu_view.get_node("%TavernButton") as Button
	var smith_btn: Button = menu_view.get_node("%SmithButton") as Button

	menu_view.get_parent().remove_child(menu_view)
	assert_false(account_btn.pressed.is_connected(Callable(menu_view, "_on_account_button_pressed")))
	assert_false(settings_btn.pressed.is_connected(Callable(menu_view, "_on_settings_button_pressed")))
	assert_false(tavern_btn.pressed.is_connected(Callable(menu_view, "_on_tavern_button_pressed")))
	assert_false(smith_btn.pressed.is_connected(Callable(menu_view, "_on_smith_button_pressed")))
	menu_view.queue_free()
	local_dialogs.close_all()
