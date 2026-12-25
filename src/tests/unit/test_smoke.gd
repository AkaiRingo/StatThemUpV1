extends GutTest

## Smoke tests for pixel-art defaults, strict GDScript typing settings, and main scene boot.


func test_project_pixel_art_and_strict_typing_settings() -> void:
	assert_eq(
		int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")),
		0,
		"Default canvas texture filter should be Nearest (0)."
	)
	assert_true(
		bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel")),
		"2D transform pixel snapping should be enabled."
	)
	assert_true(
		bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel")),
		"2D vertex pixel snapping should be enabled."
	)
	assert_eq(
		str(ProjectSettings.get_setting("display/window/stretch/mode")),
		"canvas_items",
		"Stretch mode should be canvas_items."
	)
	assert_eq(
		str(ProjectSettings.get_setting("display/window/stretch/aspect")),
		"expand",
		"Stretch aspect should be expand."
	)
	assert_eq(
		int(ProjectSettings.get_setting("debug/gdscript/warnings/untyped_declaration")),
		2,
		"Untyped declaration warning should be treated as error (2)."
	)
	assert_eq(
		int(ProjectSettings.get_setting("debug/gdscript/warnings/unsafe_void_return")),
		2,
		"Unsafe void return warning should be treated as error (2)."
	)
	assert_true(
		bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")),
		"Desktop touch emulation from mouse should be enabled for mobile testing."
	)
	assert_true(
		bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")),
		"Mouse emulation from touch should be enabled."
	)
	assert_gte(
		int(ProjectSettings.get_setting("gui/common/drag_threshold")),
		20,
		"GUI drag threshold should be tuned for high-DPI mobile touch."
	)
	assert_gte(
		int(ProjectSettings.get_setting("gui/common/default_scroll_deadzone")),
		20,
		"Scroll deadzone should be tuned for mobile touch."
	)
	assert_eq(
		str(ProjectSettings.get_setting("application/config/version")),
		"1.0.0",
		"Application version should be configured."
	)
	assert_eq(
		int(ProjectSettings.get_setting("application/run/max_fps")),
		60,
		"Max FPS should be capped at 60 for mobile battery efficiency."
	)
	assert_false(
		bool(ProjectSettings.get_setting("display/window/ios/allow_high_refresh_rate")),
		"iOS ProMotion high refresh rate should be disabled by default to save battery."
	)
	assert_false(
		bool(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on")),
		"keep_screen_on should default to false for battery efficiency."
	)
	assert_false(
		bool(ProjectSettings.get_setting("rendering/lights_and_shadows/multi_bounce_occlusion/enabled")),
		"3D multi-bounce occlusion should be disabled in 2D pixel template."
	)
	assert_eq(
		str(ProjectSettings.get_setting("physics/3d/physics_engine")),
		"Dummy",
		"3D physics engine should be Dummy in 2D template to save ~32 MB Jolt buffer."
	)
	assert_false(
		bool(ProjectSettings.get_setting("application/boot_splash/use_filter")),
		"Boot splash texture filter should be disabled for crisp pixel art."
	)
	assert_eq(
		str(ProjectSettings.get_setting("application/config/icon")),
		"res://assets/branding/app_icon_1024.png",
		"Project icon should point to generated 1024x1024 app icon."
	)
	assert_eq(
		str(ProjectSettings.get_setting("application/boot_splash/image")),
		"res://assets/branding/splash_logo@3x.png",
		"Boot splash image should point to generated splash_logo@3x.png."
	)
	assert_true(ResourceLoader.exists("res://assets/branding/app_icon_1024.png"))
	assert_true(ResourceLoader.exists("res://assets/branding/splash_logo@3x.png"))


func test_ios_export_preset_iphone_only_and_branding() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load("res://export_presets.cfg")
	assert_eq(err, OK, "export_presets.cfg should load cleanly as ConfigFile.")
	assert_eq(
		int(cfg.get_value("preset.0.options", "application/targeted_device_family", -1)),
		0,
		"iOS export preset must target iPhone only (0)."
	)
	assert_eq(
		str(cfg.get_value("preset.0.options", "icons/icon_1024x1024", "")),
		"res://assets/branding/app_icon_1024.png"
	)
	assert_eq(
		str(cfg.get_value("preset.0.options", "icons/app_store_1024x1024", "")),
		"res://assets/branding/app_icon_1024.png"
	)
	assert_eq(
		str(cfg.get_value("preset.0.options", "storyboard/custom_image@2x", "")),
		"res://assets/branding/splash_logo@2x.png"
	)
	assert_eq(
		str(cfg.get_value("preset.0.options", "storyboard/custom_image@3x", "")),
		"res://assets/branding/splash_logo@3x.png"
	)
	assert_true(
		bool(cfg.get_value("preset.0.options", "storyboard/use_custom_bg_color", false)),
		"Storyboard should use custom dark background matching boot splash."
	)


func test_localization_en_and_de_loaded() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(TranslationServer.translate("BTN_SETTINGS"), "Settings")
	assert_eq(TranslationServer.translate("ITEM_MAT_APPLE_NAME"), "Apple")
	assert_eq(TranslationServer.translate("RARITY_RARE"), "Rare")
	assert_eq(TranslationServer.translate("STAT_MAX_HEALTH_LONG"), "Max Health")
	assert_eq(TranslationServer.translate("SLOT_HEAD"), "Head")
	assert_eq(TranslationServer.translate("MOD_RARITY"), "Rarity")
	assert_eq(TranslationServer.translate("ITEM_CATEGORY_ALL"), "All")
	assert_eq(TranslationServer.translate("INVENTORY_FILTER_EMPTY"), "No items in this category.")

	TranslationServer.set_locale("de")
	assert_eq(TranslationServer.translate("BTN_SETTINGS"), "Einstellungen")
	assert_eq(TranslationServer.translate("ITEM_MAT_APPLE_NAME"), "Apfel")
	assert_eq(TranslationServer.translate("RARITY_RARE"), "Selten")
	assert_eq(TranslationServer.translate("STAT_MAX_HEALTH_LONG"), "Max. Leben")
	assert_eq(TranslationServer.translate("SLOT_HEAD"), "Kopf")
	assert_eq(TranslationServer.translate("MOD_RARITY"), "Seltenheit")
	assert_eq(TranslationServer.translate("ITEM_CATEGORY_ALL"), "Alle")
	assert_eq(TranslationServer.translate("INVENTORY_FILTER_EMPTY"), "Keine Items in dieser Kategorie.")
	TranslationServer.set_locale(prev_locale)

	var filter_ids: Array[int] = [ItemEnums.FILTER_ALL]
	for cat: ItemEnums.ItemCategory in ItemEnums.all_categories():
		filter_ids.append(int(cat))
	assert_eq(filter_ids.size(), 8)
	for filter_id: int in filter_ids:
		var icon_path: String = ItemEnums.get_category_icon_path(filter_id)
		assert_false(icon_path.is_empty(), "Missing icon path for filter %d" % filter_id)
		assert_true(ResourceLoader.exists(icon_path), "Missing icon asset: %s" % icon_path)
		var tex: Texture2D = ResourceLoader.load(icon_path) as Texture2D
		assert_not_null(tex)
		assert_eq(tex.get_size(), Vector2(24, 24))


func test_main_scene_loads_cleanly() -> void:
	var packed: Resource = load("res://scenes/main.tscn")
	assert_true(packed is PackedScene, "main.tscn should load as a PackedScene.")
	var packed_scene: PackedScene = packed as PackedScene
	var instance: Node = packed_scene.instantiate()
	assert_not_null(instance, "main.tscn should instantiate cleanly.")
	add_child_autofree(instance)

	var expected_bg: Color = Color(0.1, 0.11, 0.16, 1.0)
	var bg: ColorRect = instance.get_node_or_null("Background") as ColorRect
	assert_not_null(bg, "main.tscn should have a Background ColorRect.")
	assert_eq(bg.get_index(), 0, "Background ColorRect should render behind all other nodes.")
	assert_eq(bg.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(bg.anchor_left, 0.0)
	assert_eq(bg.anchor_top, 0.0)
	assert_eq(bg.anchor_right, 1.0)
	assert_eq(bg.anchor_bottom, 1.0)
	assert_true(bg.color.is_equal_approx(expected_bg))

	var clear_col: Color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color") as Color
	assert_true(clear_col.is_equal_approx(expected_bg))
