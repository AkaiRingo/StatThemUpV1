extends GutTest

## Unit & integration tests for TreeUnlockFx across SkillTreeDialogView and LibraryView.

const SKILL_TREE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_tree_dialog_view.tscn")
const LIBRARY_VIEW_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_view.tscn")


func before_each() -> void:
	GameConfiguration.reset_active()
	SkillTreeDefinition.clear_catalog_cache()
	Dialogs.close_all()
	Toasts.clear()
	Toasts.set_animation_duration(0.0)
	Audio.reset_defaults()
	Audio.clear_play_counts()
	Audio.stop_all_one_shots()
	Haptics.reset_defaults()
	TranslationServer.set_locale("en")
	await get_tree().process_frame


func after_each() -> void:
	Dialogs.close_all()
	Toasts.clear()
	Audio.stop_all_one_shots()
	Audio.clear_play_counts()
	Audio.reset_defaults()
	Haptics.set_vibration_handler(Callable())
	Haptics.reset_defaults()
	TranslationServer.set_locale("en")
	GameConfiguration.reset_active()
	SkillTreeDefinition.clear_catalog_cache()
	await get_tree().process_frame


func _make_reg() -> ItemRegistry:
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _add_mat(
	inv: Inventory,
	reg: ItemRegistry,
	item_id: String,
	qty: int,
	rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
) -> void:
	var item_obj: Item = reg.create_item_from_record(GameConfig.generate_id(), item_id, rarity_type, {})
	assert_not_null(item_obj)
	assert_true(inv.try_add_item(ItemQuantityPair.new(item_obj, qty)).is_success)


func test_ensure_on_canvas_is_idempotent_non_blocking_and_has_no_labels() -> void:
	var canvas: Control = Control.new()
	canvas.size = Vector2(920.0, 600.0)
	var sibling: Control = Control.new()
	canvas.add_child(sibling)
	add_child_autofree(canvas)

	var fx_a: TreeUnlockFx = TreeUnlockFx.ensure_on_canvas(canvas)
	var fx_b: TreeUnlockFx = TreeUnlockFx.ensure_on_canvas(canvas)
	assert_not_null(fx_a)
	assert_same(fx_a, fx_b, "ensure_on_canvas must reuse existing overlay.")
	assert_eq(fx_a.name, TreeUnlockFx.OVERLAY_NODE_NAME)
	assert_eq(fx_a.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(fx_a.z_index, 2)
	assert_eq(fx_a.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(fx_a.get_index(), canvas.get_child_count() - 1)
	assert_true(fx_a.find_children("*", "Label", true, false).is_empty())
	assert_false(fx_a.is_playing())
	assert_eq(fx_a.get_play_count(), 0)
	assert_eq(fx_a.get_active_burst_count(), 0)


func test_play_unlock_audio_haptics_stop_restore_and_detached_completion() -> void:
	# 1. Detached procedural lifecycle ticks cleanly to completion
	var detached_fx: TreeUnlockFx = TreeUnlockFx.new()
	var rect_a: Rect2 = Rect2(Vector2(100.0, 100.0), Vector2(128.0, 128.0))
	var rect_b: Rect2 = Rect2(Vector2(100.0, 272.0), Vector2(128.0, 128.0))
	var incoming: Array[Vector2] = [Vector2(164.0, 20.0)]
	var outgoing: Array[Dictionary] = [{"button": null, "rect": rect_b}]

	detached_fx.play_unlock(null, rect_a, incoming, outgoing, true, TreeUnlockFx.GOLD_PRIMARY, [])
	assert_eq(detached_fx.get_play_count(), 1)
	assert_eq(detached_fx.get_last_unlocked_center(), rect_a.get_center())
	assert_true(detached_fx.was_last_milestone())
	assert_gt(detached_fx.get_active_burst_count(), 0)
	assert_true(detached_fx.is_playing())

	for _step: int in range(30):
		detached_fx._process(0.05)
	assert_false(detached_fx.is_playing(), "Detached FX must finish cleanly when ticked past max lifetime.")
	assert_eq(detached_fx.get_active_burst_count(), 0)
	detached_fx.free()

	# 2. In-tree playback triggers Audio & Haptics, stops/restores controls, and clears cleanly
	var canvas: Control = Control.new()
	canvas.size = Vector2(920.0, 600.0)
	var btn: Button = Button.new()
	btn.position = rect_a.position
	btn.size = rect_a.size
	canvas.add_child(btn)
	var child_btn: Button = Button.new()
	child_btn.position = rect_b.position
	child_btn.size = rect_b.size
	canvas.add_child(child_btn)
	var hl_lbl: Label = Label.new()
	hl_lbl.size = Vector2(120.0, 32.0)
	canvas.add_child(hl_lbl)
	add_child_autofree(canvas)

	var fx: TreeUnlockFx = TreeUnlockFx.ensure_on_canvas(canvas)
	var outgoing_in_tree: Array[Dictionary] = [{"button": child_btn, "rect": rect_b}]
	var highlights: Array[Control] = [hl_lbl]
	var prev_haptics: int = Haptics.get_trigger_count()
	fx.play_unlock(btn, rect_a, incoming, outgoing_in_tree, false, TreeUnlockFx.GOLD_PRIMARY, highlights)
	assert_eq(fx.get_play_count(), 1)
	assert_false(fx.was_last_milestone())
	assert_gt(fx.get_active_burst_count(), 0)
	assert_true(fx.is_playing())

	# Advance past impact delay (0.06s) so bell chime + Haptics + VfxPlayer fire
	await get_tree().create_timer(0.14).timeout
	assert_eq(Audio.get_play_count("vfx_spark_burst"), 0, "Unlock FX must not play the punchy vfx_spark_burst SFX.")
	var last_player: AudioStreamPlayer = Audio.get_last_used_player()
	assert_not_null(last_player, "Impact burst must play the bell chime stream.")
	assert_eq(last_player.bus, AudioManager.BUS_UI)
	assert_true(last_player.stream is AudioStreamWAV)
	assert_gt(Haptics.get_trigger_count(), prev_haptics, "Impact burst must trigger haptic feedback.")
	assert_eq(Haptics.get_last_preset(), HapticsService.Preset.MEDIUM)

	fx.stop_control_tweens(true)
	assert_eq(btn.scale, Vector2.ONE)
	assert_eq(btn.rotation_degrees, 0.0)
	assert_eq(btn.modulate, Color.WHITE)
	assert_eq(child_btn.scale, Vector2.ONE)
	assert_eq(child_btn.modulate, Color.WHITE)
	assert_eq(hl_lbl.scale, Vector2.ONE)
	assert_eq(hl_lbl.modulate, Color.WHITE)

	fx.clear()
	assert_false(fx.is_playing())
	assert_eq(fx.get_active_burst_count(), 0)


func test_skill_tree_dialog_triggers_standard_and_milestone_unlock_fx() -> void:
	var reg: ItemRegistry = _make_reg()
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)

	var mage: Character = Character.new("fx_m4_mage", "Aria", ExpTable.get_xp_for_level(30), "", 0, "mage")
	var tree_acct: AccountState = AccountState.new(0, "fx_m4_acct")
	var tree_view: SkillTreeDialogView = SKILL_TREE_SCENE.instantiate() as SkillTreeDialogView
	tree_view.set_services(local_dialogs, local_toasts, null, reg, tree_acct)
	tree_view.init(mage)
	local_dialogs.open(tree_view, false)
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: TreeUnlockFx = tree_view.get_unlock_fx()
	assert_not_null(fx)
	assert_eq(fx.get_play_count(), 0)

	# Unlock root active node -> standard (non-milestone) unlock FX
	tree_view.get_node_button("mage_base_active_1").pressed.emit()
	await get_tree().process_frame
	var active1_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	assert_not_null(active1_detail)
	active1_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(fx.get_play_count(), 1)
	assert_false(fx.was_last_milestone())
	assert_gt(fx.get_active_burst_count(), 0)
	assert_true(fx.is_playing())

	# Confirm icon-only node & NodesLayer invariants remain intact
	var nodes_layer: Control = tree_view.get_node("%NodesLayer") as Control
	for child: Node in nodes_layer.get_children():
		if child is Button:
			assert_true(child.find_children("*", "Label", true, false).is_empty())
	assert_true(fx.find_children("*", "Label", true, false).is_empty())

	# Unlock prerequisite chain up to specialization entry
	tree_view.get_node_button("mage_base_stat_1").pressed.emit()
	await get_tree().process_frame
	var stat1_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	stat1_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fx.get_play_count(), 2)
	assert_false(fx.was_last_milestone())

	tree_view.get_node_button("mage_base_active_2").pressed.emit()
	await get_tree().process_frame
	var active2_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	active2_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	tree_view.get_node_button("mage_base_stat_2").pressed.emit()
	await get_tree().process_frame
	var stat2_detail: PassiveDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as PassiveDetailDialogView
	stat2_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(fx.get_play_count(), 4)

	# Unlock Lv. 25 specialization entry -> milestone unlock FX
	var prev_haptics: int = Haptics.get_trigger_count()
	tree_view.get_node_button("mage_fire_active_1").pressed.emit()
	await get_tree().process_frame
	var fire_detail: SkillDetailView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as SkillDetailView
	fire_detail.get_skill_tree_unlock_button().pressed.emit()
	await get_tree().process_frame
	var confirm_dlg: ConfirmDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as ConfirmDialogView
	assert_not_null(confirm_dlg)
	(confirm_dlg.get_node("%ConfirmButton") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(fx.get_play_count(), 5)
	assert_true(fx.was_last_milestone(), "Specialization entry unlock must trigger milestone FX.")
	await get_tree().create_timer(0.12).timeout
	assert_gt(Haptics.get_trigger_count(), prev_haptics)
	assert_eq(Haptics.get_last_preset(), HapticsService.Preset.HEAVY)

	local_dialogs.close_all()
	await get_tree().process_frame


func test_library_view_unlock_fx_on_instant_and_claim_only_not_start() -> void:
	var reg: ItemRegistry = _make_reg()
	var local_dialogs: DialogService = DialogService.new()
	var local_toasts: ToastService = ToastService.new()
	local_toasts.set_animation_duration(0.0)
	add_child_autofree(local_dialogs)
	add_child_autofree(local_toasts)

	var clock_state: Dictionary = {"now": 20000}
	var clock_fn: Callable = func() -> int: return int(clock_state["now"])

	var acct: AccountState = AccountState.new(0, "fx_lib_acct")
	var inv: Inventory = Inventory.new(12, Wallet.new(5000), [], "fx_lib_inv")
	_add_mat(inv, reg, "mat_green_slime", 40, ItemEnums.RarityType.COMMON)
	_add_mat(inv, reg, "mat_slime_core", 10, ItemEnums.RarityType.RARE)
	var team: Team = Team.new([], "fx_lib_team")
	var prog: WorldMapProgress = WorldMapProgress.new()

	var lib_view: LibraryView = LIBRARY_VIEW_SCENE.instantiate() as LibraryView
	lib_view.set_services(local_dialogs, team, inv, acct, reg, prog, local_toasts)
	lib_view.set_clock_provider(clock_fn)
	local_dialogs.open(lib_view, false)
	await get_tree().process_frame
	await get_tree().process_frame

	var fx: TreeUnlockFx = lib_view.get_research_unlock_fx()
	assert_not_null(fx)
	assert_eq(fx.get_play_count(), 0)

	# 1. Instant unlock (lib_unlock_runes) triggers milestone FX and reveals Rune Fusion tab
	lib_view.get_research_node_button("lib_unlock_runes").pressed.emit()
	await get_tree().process_frame
	var runes_detail: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(runes_detail)
	runes_detail.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(fx.get_play_count(), 1)
	assert_true(fx.was_last_milestone())
	assert_true(lib_view.get_rune_fusion_tab_button().visible)
	assert_true(fx.is_playing())

	# 2. Starting timed research (lib_prestige_unlock) must NOT trigger unlock FX
	lib_view.get_research_node_button("lib_prestige_unlock").pressed.emit()
	await get_tree().process_frame
	var prestige_detail: LibraryNodeDetailDialogView = local_dialogs.get_current_dialog().get_content_container().get_child(0) as LibraryNodeDetailDialogView
	assert_not_null(prestige_detail)
	prestige_detail.get_unlock_button().pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(fx.get_play_count(), 1, "Starting timed research must not play the unlock burst.")

	# 3. Advancing clock and claiming completed timed research DOES trigger milestone FX
	clock_state["now"] = 20600
	lib_view.set_clock_provider(clock_fn)
	await get_tree().process_frame
	var claim_btn: Button = lib_view.get_research_slot_cards()[0].find_child("ClaimButton", true, false) as Button
	assert_not_null(claim_btn)
	claim_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_eq(fx.get_play_count(), 2)
	assert_true(fx.was_last_milestone())
	assert_true(fx.is_playing())

	# 4. Switching tabs clears active FX cleanly
	lib_view.select_tab(LibraryView.TAB_RUNE_FUSION)
	await get_tree().process_frame
	assert_false(fx.is_playing())

	local_dialogs.close_all()
	await get_tree().process_frame
