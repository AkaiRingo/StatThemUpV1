extends GutTest

## Unit tests for SafeAreaContainer math, margin application, desktop simulation,
## and integration in main.tscn and dialog_view.tscn.


func before_each() -> void:
	SafeAreaContainer.set_desktop_simulation(false, SafeAreaContainer.DEFAULT_SIMULATED_INSETS, get_tree())


func after_each() -> void:
	SafeAreaContainer.set_desktop_simulation(false, SafeAreaContainer.DEFAULT_SIMULATED_INSETS, get_tree())


func test_compute_viewport_insets_iphone_portrait_and_landscape() -> void:
	var portrait_insets: Vector4i = SafeAreaContainer.compute_viewport_insets(
		Rect2i(0, 177, 1179, 2277),
		Vector2i(1179, 2556),
		Vector2(1080.0, 1920.0)
	)
	assert_eq(portrait_insets.x, 0)
	assert_eq(portrait_insets.y, 133)
	assert_eq(portrait_insets.z, 0)
	assert_eq(portrait_insets.w, 77)

	var landscape_insets: Vector4i = SafeAreaContainer.compute_viewport_insets(
		Rect2i(177, 0, 2202, 1179),
		Vector2i(2556, 1179),
		Vector2(1920.0, 1080.0)
	)
	assert_eq(landscape_insets.x, 133)
	assert_eq(landscape_insets.y, 0)
	assert_eq(landscape_insets.z, 133)
	assert_eq(landscape_insets.w, 0)

	assert_eq(
		SafeAreaContainer.compute_viewport_insets(Rect2i(0, 0, 0, 0), Vector2i(0, 0), Vector2(1080.0, 1920.0)),
		Vector4i.ZERO
	)
	assert_eq(
		SafeAreaContainer.compute_viewport_insets(Rect2i(0, 50, 1000, 1900), Vector2i(1000, 2000), Vector2.ZERO),
		Vector4i.ZERO
	)


func test_apply_insets_selective_edges_and_base_margins() -> void:
	var container: SafeAreaContainer = SafeAreaContainer.new()
	container.base_margin_left = 10
	container.base_margin_top = 20
	container.base_margin_right = 12
	container.base_margin_bottom = 24
	container.apply_bottom = false
	add_child_autofree(container)
	watch_signals(container)

	container.apply_insets(Vector4i(5, 100, 8, 60))

	assert_eq(container.get_current_insets(), Vector4i(5, 100, 8, 60))
	assert_eq(container.get_theme_constant(&"margin_left"), 15)
	assert_eq(container.get_theme_constant(&"margin_top"), 120)
	assert_eq(container.get_theme_constant(&"margin_right"), 20)
	assert_eq(container.get_theme_constant(&"margin_bottom"), 24)
	assert_signal_emitted_with_parameters(container, "safe_area_updated", [Vector4i(5, 100, 8, 60)])


func test_desktop_simulation_group_broadcast() -> void:
	var container: SafeAreaContainer = SafeAreaContainer.new()
	container.base_margin_top = 8
	add_child_autofree(container)

	assert_eq(container.get_current_insets(), Vector4i.ZERO)
	assert_eq(container.get_theme_constant(&"margin_top"), 8)

	var simulated: Vector4i = Vector4i(4, 120, 4, 80)
	SafeAreaContainer.set_desktop_simulation(true, simulated, get_tree())

	assert_true(SafeAreaContainer.is_desktop_simulation_enabled())
	assert_eq(container.get_current_insets(), simulated)
	assert_eq(container.get_theme_constant(&"margin_top"), 128)
	assert_eq(container.get_theme_constant(&"margin_bottom"), 80)

	SafeAreaContainer.set_desktop_simulation(false, simulated, get_tree())
	assert_false(SafeAreaContainer.is_desktop_simulation_enabled())
	assert_eq(container.get_current_insets(), Vector4i.ZERO)
	assert_eq(container.get_theme_constant(&"margin_top"), 8)


func test_main_and_dialog_view_use_safe_area_container() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main_inst: Control = main_packed.instantiate() as Control
	add_child_autofree(main_inst)
	var main_safe: Node = main_inst.get_node_or_null("SafeArea")
	assert_true(main_safe is SafeAreaContainer, "main.tscn should wrap UI in SafeAreaContainer.")

	var dlg_packed: PackedScene = load("res://scenes/ui/dialogs/dialog_view.tscn") as PackedScene
	var dlg_inst: DialogView = dlg_packed.instantiate() as DialogView
	add_child_autofree(dlg_inst)
	var dlg_safe: SafeAreaContainer = dlg_inst.get_node_or_null("SafeArea") as SafeAreaContainer
	assert_not_null(dlg_safe, "dialog_view.tscn should wrap dialog content in SafeAreaContainer.")
	assert_eq(dlg_safe.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Dialog SafeArea must ignore mouse so Overlay receives outside taps.")


func test_main_scene_bottom_navigation_avoids_double_safe_area_and_party_bar_overlap() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(1080.0, 1920.0)
	host.size = Vector2(1080.0, 1920.0)
	add_child_autofree(host)

	var main_inst: Control = main_packed.instantiate() as Control
	host.add_child(main_inst)
	SafeAreaContainer.set_desktop_simulation(true, Vector4i(0, 140, 0, 84), get_tree())
	await get_tree().process_frame
	await get_tree().process_frame

	var main_safe: SafeAreaContainer = main_inst.get_node("SafeArea") as SafeAreaContainer
	var battle_stage: BattleStageView = main_inst.get_node("%BattleStage") as BattleStageView
	var party_bar: PartyBarView = main_inst.get_node("%PartyBar") as PartyBarView
	var hud_row: Control = battle_stage.get_node("%HudRow") as Control
	var bottom_nav: BottomNavigationView = main_inst.get_node("SafeArea/LayoutVBox/BottomNavigation") as BottomNavigationView
	var nav_safe: SafeAreaContainer = bottom_nav.get_node("SafeArea") as SafeAreaContainer
	var nav_hbox: HBoxContainer = nav_safe.get_node("HBoxContainer") as HBoxContainer

	assert_eq(main_safe.get_theme_constant(&"margin_bottom"), main_safe.base_margin_bottom + 84)
	assert_eq(nav_safe.get_theme_constant(&"margin_bottom"), 0)
	assert_eq(nav_safe.get_theme_constant(&"margin_left"), 0)
	assert_eq(nav_safe.get_theme_constant(&"margin_right"), 0)

	var stage_rect: Rect2 = battle_stage.get_global_rect()
	var party_rect: Rect2 = party_bar.get_global_rect()
	var hud_rect: Rect2 = hud_row.get_global_rect()
	var nav_rect: Rect2 = nav_hbox.get_global_rect()
	assert_true(nav_rect.position.y >= party_rect.end.y, "BottomNavigation must sit cleanly below PartyBar without overlapping.")
	assert_true(nav_rect.position.y >= hud_rect.end.y, "BottomNavigation must sit cleanly below HudRow without overlapping.")
	assert_true((1920.0 - nav_rect.end.y) <= 84.0 + 24.0, "BottomNavigation must sit directly above the bottom safe area inset.")
	assert_almost_eq(nav_rect.position.x, stage_rect.position.x, 2.0)
	assert_almost_eq(nav_rect.end.x, stage_rect.end.x, 2.0)
	assert_almost_eq(party_rect.position.x - nav_rect.position.x, 16.0, 2.0)
	assert_almost_eq(nav_rect.end.x - party_rect.end.x, 16.0, 2.0)
