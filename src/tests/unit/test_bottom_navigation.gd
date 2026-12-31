extends GutTest

## Unit tests for BottomNavigationView scene structure, SafeArea wiring,
## BottomNavButton TextureButton icon+label rendering, localization keys,
## CityView & MenuView dialogs, DialogService override, and cleanup.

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
	assert_eq(child_names, ["TeamButton", "InventoryButton", "CityButton", "MapButton", "MenuButton"])

	var expected_texts: Dictionary = {
		"TeamButton": "NAV_TEAM",
		"InventoryButton": "NAV_INVENTORY",
		"CityButton": "NAV_CITY",
		"MapButton": "NAV_MAP",
		"MenuButton": "NAV_MENU",
	}
	for btn_name: String in expected_texts.keys():
		var btn: BottomNavButton = hbox.get_node_or_null(btn_name) as BottomNavButton
		assert_not_null(btn, "%s should be a BottomNavButton." % btn_name)
		assert_true(btn is TextureButton, "%s should extend TextureButton." % btn_name)
		assert_not_null(btn.texture_normal, "%s should have texture_normal." % btn_name)
		assert_not_null(btn.texture_pressed, "%s should have texture_pressed." % btn_name)
		var icon_rect: TextureRect = btn.get_icon_rect()
		var label: Label = btn.get_label()
		assert_not_null(icon_rect)
		assert_not_null(label)
		assert_not_null(icon_rect.texture, "%s should have an icon texture." % btn_name)
		assert_eq(label.text, str(expected_texts[btn_name]))
		assert_eq(icon_rect.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		var feedback: ButtonFeedback = btn.get_node_or_null("ButtonFeedback") as ButtonFeedback
		assert_not_null(feedback, "ButtonFeedback should be attached to %s." % btn_name)


func test_nav_localization_keys_en_and_de() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("NAV_TEAM"), "Team")
	assert_eq(TranslationServer.translate("NAV_INVENTORY"), "Inventory")
	assert_eq(TranslationServer.translate("NAV_CITY"), "City")
	assert_eq(TranslationServer.translate("NAV_MAP"), "Map")
	assert_eq(TranslationServer.translate("NAV_MENU"), "Menu")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("NAV_TEAM"), "Team")
	assert_eq(TranslationServer.translate("NAV_INVENTORY"), "Inventar")
	assert_eq(TranslationServer.translate("NAV_CITY"), "Stadt")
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
			"node": "%CityButton",
			"signal": "city_requested",
			"class": CityView,
			"title_key": "NAV_CITY",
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
		var btn: BaseButton = nav.get_node(str(check["node"])) as BaseButton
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

	var team_btn: BaseButton = nav.get_node("%TeamButton") as BaseButton
	var inventory_btn: BaseButton = nav.get_node("%InventoryButton") as BaseButton
	var city_btn: BaseButton = nav.get_node("%CityButton") as BaseButton
	var map_btn: BaseButton = nav.get_node("%MapButton") as BaseButton
	var menu_btn: BaseButton = nav.get_node("%MenuButton") as BaseButton

	city_btn.pressed.emit()
	assert_signal_emit_count(nav, "city_requested", 1)
	assert_eq(local_dialogs.get_stack_count(), 1)
	assert_eq(Dialogs.get_stack_count(), 0)
	var city_content: Node = local_dialogs.get_current_dialog().get_content_container().get_child(0)
	assert_true(city_content is CityView)

	local_dialogs.close_all()
	assert_eq(local_dialogs.get_stack_count(), 0)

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
	assert_false(city_btn.pressed.is_connected(Callable(nav, "_on_city_button_pressed")))
	assert_false(map_btn.pressed.is_connected(Callable(nav, "_on_map_button_pressed")))
	assert_false(menu_btn.pressed.is_connected(Callable(nav, "_on_menu_button_pressed")))

	city_btn.pressed.emit()
	menu_btn.pressed.emit()
	assert_signal_emit_count(nav, "city_requested", 1)
	assert_signal_emit_count(nav, "menu_requested", 1)
	assert_eq(local_dialogs.get_stack_count(), 0)


func test_menu_view_layout_localization_and_dialog_buttons() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("MENU_ACCOUNT"), "Account")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("MENU_ACCOUNT"), "Konto")
	TranslationServer.set_locale("en")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)

	(nav.get_node("%MenuButton") as BaseButton).pressed.emit()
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
	assert_null(vbox.get_node_or_null("HSeparator"))
	assert_null(menu_view.get_node_or_null("%GameButtons"))
	assert_null(menu_view.get_node_or_null("%TavernButton"))
	assert_null(menu_view.get_node_or_null("%SmithButton"))

	for btn_path: String in ["%AccountButton", "%SettingsButton"]:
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

	menu_view.get_parent().remove_child(menu_view)
	assert_false(account_btn.pressed.is_connected(Callable(menu_view, "_on_account_button_pressed")))
	assert_false(settings_btn.pressed.is_connected(Callable(menu_view, "_on_settings_button_pressed")))
	menu_view.queue_free()
	local_dialogs.close_all()


func test_city_view_layout_localization_and_dialog_buttons() -> void:
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("MENU_TAVERN"), "Tavern")
	assert_eq(TranslationServer.translate("MENU_SMITH"), "Smith")
	assert_eq(TranslationServer.translate("MENU_LIBRARY"), "Library")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("MENU_TAVERN"), "Taverne")
	assert_eq(TranslationServer.translate("MENU_SMITH"), "Schmied")
	assert_eq(TranslationServer.translate("MENU_LIBRARY"), "Bibliothek")
	TranslationServer.set_locale("en")

	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)

	(nav.get_node("%CityButton") as BaseButton).pressed.emit()
	assert_eq(local_dialogs.get_stack_count(), 1)
	var city_view: CityView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CityView
	assert_not_null(city_view)
	watch_signals(city_view)

	assert_eq((city_view.get_node("%TitleLabel") as Label).text, "NAV_CITY")

	var city_buttons: GridContainer = city_view.get_node("%CityButtons") as GridContainer
	assert_not_null(city_buttons)
	assert_eq(city_buttons.columns, 4)
	var city_names: Array[String] = []
	for child: Node in city_buttons.get_children():
		city_names.append(child.name)
	assert_eq(city_names, ["TavernButton", "SmithButton", "LibraryButton"])

	for btn_path: String in ["%TavernButton", "%SmithButton", "%LibraryButton"]:
		var btn: Button = city_view.get_node(btn_path) as Button
		assert_not_null(btn)
		assert_not_null(btn.get_node_or_null("ButtonFeedback"), "ButtonFeedback should be attached to %s." % btn_path)

	var button_checks: Array[Dictionary] = [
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
		{
			"node": "%LibraryButton",
			"signal": "library_requested",
			"class": LibraryView,
			"title_key": "MENU_LIBRARY",
		},
	]

	for check: Dictionary in button_checks:
		var btn: Button = city_view.get_node(str(check["node"])) as Button
		btn.pressed.emit()
		assert_signal_emitted(city_view, str(check["signal"]))
		assert_eq(local_dialogs.get_stack_count(), 2)
		var top_dlg: DialogView = local_dialogs.get_current_dialog()
		assert_true(top_dlg.is_back_button_visible())
		var sub_content: Control = top_dlg.get_content_container().get_child(0) as Control
		assert_true(is_instance_of(sub_content, check["class"]))
		assert_eq((sub_content.get_node("%TitleLabel") as Label).text, str(check["title_key"]))

		local_dialogs.close_current()
		assert_eq(local_dialogs.get_stack_count(), 1)

	var tavern_btn: Button = city_view.get_node("%TavernButton") as Button
	var smith_btn: Button = city_view.get_node("%SmithButton") as Button
	var library_btn: Button = city_view.get_node("%LibraryButton") as Button

	city_view.get_parent().remove_child(city_view)
	assert_false(tavern_btn.pressed.is_connected(Callable(city_view, "_on_tavern_button_pressed")))
	assert_false(smith_btn.pressed.is_connected(Callable(city_view, "_on_smith_button_pressed")))
	assert_false(library_btn.pressed.is_connected(Callable(city_view, "_on_library_button_pressed")))
	city_view.queue_free()
	local_dialogs.close_all()


func test_team_button_notification_badge_tracks_actionable_members() -> void:
	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	var hero: Character = Character.new("bn_hero", "Mona", 0, "", 0, "knight")
	var benched: Character = Character.new("bn_benched", "Taro", ExpTable.get_xp_for_level(3), "", 2, "ranger")
	var benched_member: Member = Member.new(benched, false, -1)
	var test_team: Team = Team.new([Member.new(hero, true, 0), benched_member], "bn_team")
	var empty_inv: Inventory = Inventory.new(20, Wallet.new(0))
	nav.set_team(test_team)
	nav.set_inventory(empty_inv)
	add_child_autofree(nav)
	await get_tree().process_frame

	var team_btn: BottomNavButton = nav.get_team_button()
	assert_not_null(team_btn)
	assert_false(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 0)

	# Stat points available on active hero -> badge shows "!" (count 1, inactive benched ignored)
	hero.progression.add_experience(100)
	var gained_pts: int = hero.progression.available_stat_points
	assert_gt(gained_pts, 0)
	await get_tree().process_frame
	assert_true(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 1)

	# Spend stat points -> badge hides (inactive benched still ignored)
	assert_true(hero.spend_stat_point(StatEnums.Type.STRENGTH, gained_pts))
	await get_tree().process_frame
	assert_false(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 0)

	# Activating benched hero counts it immediately; deactivating hides the badge again
	assert_gte(test_team.try_activate_member(benched_member), 0)
	await get_tree().process_frame
	assert_true(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 1)

	assert_true(test_team.deactivate_member(benched_member))
	await get_tree().process_frame
	assert_false(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 0)

	# Equippable item added for an empty slot -> badge shows "!" with count 1 (only active hero counted)
	var catalog: ItemCatalog = ItemRegistry.load_default_catalog()
	var reg: ItemRegistry = ItemRegistry.from_catalog(catalog)
	var helm_def: ArmorDefinition = reg.get_definition("eq_iron_helm") as ArmorDefinition
	var rare: Rarity = reg.get_rarity(ItemEnums.RarityType.RARE)
	assert_true(empty_inv.try_add_item(ItemQuantityPair.new(Armor.new(helm_def, rare), 1)).is_success)
	await get_tree().process_frame
	assert_true(team_btn.is_badge_visible())
	assert_eq(team_btn.get_badge_count(), 1)

	# Cleanup disconnects signals cleanly
	nav.get_parent().remove_child(nav)
	assert_false(test_team.changed.is_connected(Callable(nav, "_refresh_team_badge")))
	assert_false(empty_inv.changed.is_connected(Callable(nav, "_refresh_inventory_badge")))
	nav.queue_free()


func test_building_dialogs_display_interior_header_banners() -> void:
	var local_dialogs: DialogService = DialogService.new()
	add_child_autofree(local_dialogs)

	var nav: BottomNavigationView = BOTTOM_NAV_SCENE.instantiate() as BottomNavigationView
	nav.set_dialog_service(local_dialogs)
	add_child_autofree(nav)

	(nav.get_node("%CityButton") as BaseButton).pressed.emit()
	var city_view: CityView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as CityView
	assert_not_null(city_view)

	var checks: Array[Dictionary] = [
		{
			"node": "%TavernButton",
			"bg_path": "res://assets/backgrounds/bg_tavern.png",
			"title_key": "MENU_TAVERN",
		},
		{
			"node": "%SmithButton",
			"bg_path": "res://assets/backgrounds/bg_smith.png",
			"title_key": "MENU_SMITH",
		},
		{
			"node": "%LibraryButton",
			"bg_path": "res://assets/backgrounds/bg_library.png",
			"title_key": "MENU_LIBRARY",
		},
	]

	for check: Dictionary in checks:
		var btn: Button = city_view.get_node(str(check["node"])) as Button
		btn.pressed.emit()
		await get_tree().process_frame
		var top_dlg: DialogView = local_dialogs.get_current_dialog()
		assert_not_null(top_dlg)
		var sub_content: Control = top_dlg.get_content_container().get_child(0) as Control
		assert_not_null(sub_content)

		var header_banner: Control = sub_content.get_node("%HeaderBanner") as Control
		assert_not_null(header_banner)
		assert_true(header_banner.visible)
		assert_gte(header_banner.size.y, 240.0)

		var banner_tex: TextureRect = sub_content.get_node("%BannerTexture") as TextureRect
		assert_not_null(banner_tex)
		assert_true(banner_tex.visible)
		assert_not_null(banner_tex.texture)
		assert_eq(banner_tex.texture.resource_path, str(check["bg_path"]))
		assert_eq(banner_tex.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(banner_tex.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)

		var title_lbl: Label = sub_content.get_node("%TitleLabel") as Label
		assert_not_null(title_lbl)
		assert_eq(title_lbl.text, str(check["title_key"]))
		assert_true(header_banner.is_ancestor_of(title_lbl))

		local_dialogs.close_current()
		await get_tree().process_frame

	local_dialogs.close_all()
