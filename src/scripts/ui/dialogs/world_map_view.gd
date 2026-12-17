class_name WorldMapView
extends PanelContainer

## World Map dialog displaying 3 map chapters, 30 stages per chapter with boss highlights
## every 10 stages, enemy waves with TargetPreference info, scaled drops, and battle launch.

signal stage_selected(map_id: String, stage_number: int)
signal battle_requested(map_id: String, stage_number: int)
signal afk_target_selected(map_id: String, stage_number: int)

@onready var _progress_summary_label: Label = %ProgressSummaryLabel
@onready var _map_tabs_container: HBoxContainer = %MapTabsContainer
@onready var _map_name_label: Label = %MapNameLabel
@onready var _map_description_label: Label = %MapDescriptionLabel
@onready var _stage_grid: GridContainer = %StageGrid
@onready var _stage_header_label: Label = %StageHeaderLabel
@onready var _recommended_level_label: Label = %RecommendedLevelLabel
@onready var _enemies_header_label: Label = %EnemiesHeaderLabel
@onready var _enemies_list: VBoxContainer = %EnemiesList
@onready var _rewards_label: Label = %RewardsLabel
@onready var _drops_header_label: Label = %DropsHeaderLabel
@onready var _drops_row: HBoxContainer = %DropsRow
@onready var _set_afk_button: Button = %SetAfkButton
@onready var _battle_button: Button = %BattleButton

var _progress: WorldMapProgress = null
var _registry: ItemRegistry = null
var _afk_state: AfkState = null
var _selected_map_id: String = ""
var _selected_stage: int = 1
var _current_encounter: StageEncounter = null

var _map_tab_buttons: Array[Button] = []
var _map_tab_callbacks: Array[Dictionary] = []
var _stage_buttons: Array[Button] = []
var _stage_button_callbacks: Array[Dictionary] = []


func init(progress: WorldMapProgress = null, registry: ItemRegistry = null) -> void:
	_disconnect_progress_signals()
	_progress = progress if progress != null else _resolve_default_progress()
	if registry != null:
		_registry = registry
	elif _registry == null:
		_registry = _resolve_default_registry()

	if _progress != null and not _progress.selected_map_id.is_empty():
		_selected_map_id = _progress.selected_map_id
		_selected_stage = maxi(1, _progress.selected_stage)
	else:
		var first_map: MapDefinition = MapDefinition.get_first_map()
		_selected_map_id = first_map.id if first_map != null else ""
		_selected_stage = 1

	_connect_progress_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is WorldMapProgress:
		init(data as WorldMapProgress, null)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var p_val: Variant = dict.get("progress", null)
		var r_val: Variant = dict.get("registry", null)
		var prog: WorldMapProgress = p_val as WorldMapProgress if p_val is WorldMapProgress else null
		var reg: ItemRegistry = r_val as ItemRegistry if r_val is ItemRegistry else null
		init(prog, reg)
	else:
		init(null, null)


func set_item_registry(registry: ItemRegistry) -> void:
	_registry = registry
	_apply_data()


func set_afk_state(afk_state: AfkState) -> void:
	_disconnect_afk_signals()
	_afk_state = afk_state
	_connect_afk_signals()
	_apply_data()


func get_afk_state() -> AfkState:
	return _afk_state


func get_progress() -> WorldMapProgress:
	return _progress


func get_selected_map() -> MapDefinition:
	return MapDefinition.get_by_id(_selected_map_id)


func get_selected_stage() -> int:
	return _selected_stage


func get_current_encounter() -> StageEncounter:
	return _current_encounter


func get_map_tab_buttons() -> Array[Button]:
	return _map_tab_buttons.duplicate()


func get_stage_buttons() -> Array[Button]:
	return _stage_buttons.duplicate()


func select_map(map_id: String) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return false
	if _progress != null and not _progress.is_map_unlocked(map_id):
		return false

	_selected_map_id = map_id
	var highest_unlocked: int = 1
	if _progress != null:
		highest_unlocked = clampi(_progress.get_highest_cleared_stage(map_id) + 1, 1, map_def.stage_count)
	_selected_stage = highest_unlocked
	if _progress != null:
		if _progress.selected_map_id != _selected_map_id or _progress.selected_stage != _selected_stage:
			_progress.select_stage(_selected_map_id, _selected_stage)
		else:
			_apply_data()
	else:
		_apply_data()
	stage_selected.emit(_selected_map_id, _selected_stage)
	return true


func select_stage(stage_number: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(_selected_map_id)
	if map_def == null:
		return false
	if _progress != null and not _progress.is_stage_unlocked(_selected_map_id, stage_number):
		return false

	_selected_stage = clampi(stage_number, 1, map_def.stage_count)
	if _progress != null:
		if _progress.selected_map_id != _selected_map_id or _progress.selected_stage != _selected_stage:
			_progress.select_stage(_selected_map_id, _selected_stage)
		else:
			_apply_data()
	else:
		_apply_data()
	stage_selected.emit(_selected_map_id, _selected_stage)
	return true


func _ready() -> void:
	ButtonFeedback.attach(_set_afk_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_battle_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _set_afk_button.pressed.is_connected(_on_set_afk_button_pressed):
		_set_afk_button.pressed.connect(_on_set_afk_button_pressed)
	if not _battle_button.pressed.is_connected(_on_battle_button_pressed):
		_battle_button.pressed.connect(_on_battle_button_pressed)

	if _progress == null:
		init(null, _registry)
	else:
		_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signals()
	_disconnect_afk_signals()
	for entry: Dictionary in _map_tab_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_map_tab_callbacks.clear()
	_map_tab_buttons.clear()
	for entry: Dictionary in _stage_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_stage_button_callbacks.clear()
	_stage_buttons.clear()
	if _set_afk_button != null and is_instance_valid(_set_afk_button) and _set_afk_button.pressed.is_connected(_on_set_afk_button_pressed):
		_set_afk_button.pressed.disconnect(_on_set_afk_button_pressed)
	if _battle_button != null and is_instance_valid(_battle_button) and _battle_button.pressed.is_connected(_on_battle_button_pressed):
		_battle_button.pressed.disconnect(_on_battle_button_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _connect_progress_signals() -> void:
	if _progress != null and not _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.connect(_on_progress_changed)


func _disconnect_progress_signals() -> void:
	if _progress != null and _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.disconnect(_on_progress_changed)


func _on_progress_changed() -> void:
	if _progress != null and not _progress.selected_map_id.is_empty():
		_selected_map_id = _progress.selected_map_id
		_selected_stage = maxi(1, _progress.selected_stage)
	_apply_data()


func _on_battle_button_pressed() -> void:
	if _selected_map_id.is_empty():
		return
	if _progress != null and not _progress.is_stage_unlocked(_selected_map_id, _selected_stage):
		return
	stage_selected.emit(_selected_map_id, _selected_stage)
	battle_requested.emit(_selected_map_id, _selected_stage)


func _on_set_afk_button_pressed() -> void:
	if _selected_map_id.is_empty() or _progress == null:
		return
	if not _progress.is_stage_cleared(_selected_map_id, _selected_stage):
		return
	if _afk_state == null:
		_afk_state = _resolve_default_afk_state()
		_connect_afk_signals()
	var gs: GameStateService = _resolve_game_state()
	var switch_res: Dictionary = AfkService.switch_target_with_auto_claim(
		_afk_state,
		_selected_map_id,
		_selected_stage,
		_progress,
		gs.get_team() if gs != null else null,
		gs.get_inventory() if gs != null else null,
		_registry
	)
	if bool(switch_res.get("ok", false)):
		afk_target_selected.emit(_selected_map_id, _selected_stage)
		var toasts_svc: ToastService = _resolve_toasts()
		if toasts_svc != null:
			var m_def: MapDefinition = MapDefinition.get_by_id(_selected_map_id)
			var st_txt: String = tr("WORLD_MAP_STAGE_FMT") % [str(m_def.tier if m_def != null else 1), _selected_stage]
			toasts_svc.show_message(tr("AFK_TARGET_SET_TOAST_FMT") % st_txt)
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	if _progress == null:
		_progress = _resolve_default_progress()
		_connect_progress_signals()
	if _registry == null:
		_registry = _resolve_default_registry()

	var map_def: MapDefinition = MapDefinition.get_by_id(_selected_map_id)
	if map_def == null:
		map_def = MapDefinition.get_first_map()
		_selected_map_id = map_def.id if map_def != null else ""

	if map_def == null:
		return

	_selected_stage = clampi(_selected_stage, 1, map_def.stage_count)
	var cleared_in_map: int = _progress.get_highest_cleared_stage(map_def.id) if _progress != null else 0
	_progress_summary_label.text = "%d/%d %s" % [cleared_in_map, map_def.stage_count, tr("WORLD_MAP_CLEARED")]

	_rebuild_map_tabs()
	_map_name_label.text = "%s (%s)" % [map_def.get_localized_name(), tr("WORLD_MAP_TIER_FMT") % map_def.tier]
	_map_description_label.text = map_def.get_localized_description()

	_rebuild_stage_grid(map_def)
	_rebuild_stage_details(map_def)


func _rebuild_map_tabs() -> void:
	_clear_map_tabs()
	for map_def: MapDefinition in MapDefinition.all_maps():
		var unlocked: bool = _progress == null or _progress.is_map_unlocked(map_def.id)
		var is_selected: bool = (map_def.id == _selected_map_id)

		var btn: Button = Button.new()
		btn.name = "MapTab_%s" % map_def.id
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 62)
		btn.clip_text = true
		var tier_tag: String = "T%d" % map_def.tier
		if unlocked:
			btn.text = "%s · %s" % [tier_tag, map_def.get_localized_name()]
		else:
			btn.text = "%s · %s (%s)" % [tier_tag, map_def.get_localized_name(), tr("WORLD_MAP_LOCKED")]
		btn.disabled = not unlocked
		btn.add_theme_font_size_override("font_size", 24)
		_apply_tab_button_style(btn, is_selected, unlocked, map_def.accent_color)

		var cb: Callable = _on_map_tab_pressed.bind(map_def.id)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_map_tabs_container.add_child(btn)
		_map_tab_buttons.append(btn)
		_map_tab_callbacks.append({"button": btn, "callback": cb})


func _rebuild_stage_grid(map_def: MapDefinition) -> void:
	_clear_stage_buttons()
	for stage_num: int in range(1, map_def.stage_count + 1):
		var is_boss: bool = map_def.is_boss_stage(stage_num)
		var is_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, stage_num)
		var is_cleared: bool = _progress != null and _progress.is_stage_cleared(map_def.id, stage_num)
		var is_selected: bool = (stage_num == _selected_stage)

		var btn: Button = Button.new()
		btn.name = "StageBtn_%d" % stage_num
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 64)
		btn.text = "%s\n%s" % [tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), stage_num], tr("WORLD_MAP_BOSS_BADGE")] if is_boss else (tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), stage_num])
		btn.disabled = not is_unlocked
		btn.add_theme_font_size_override("font_size", 20 if is_boss else 24)
		_apply_stage_button_style(btn, is_selected, is_boss, is_cleared, is_unlocked)

		var cb: Callable = _on_stage_button_pressed.bind(stage_num)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_stage_grid.add_child(btn)
		_stage_buttons.append(btn)
		_stage_button_callbacks.append({"button": btn, "callback": cb})


func _rebuild_stage_details(map_def: MapDefinition) -> void:
	_current_encounter = map_def.build_encounter(_selected_stage)
	_enemies_header_label.text = tr("WORLD_MAP_ENEMIES")
	_drops_header_label.text = tr("WORLD_MAP_DROPS")
	_battle_button.text = tr("WORLD_MAP_START_BATTLE")

	var stage_title: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), _selected_stage]
	if _current_encounter.is_boss_stage:
		stage_title = "%s · [%s]" % [stage_title, tr("WORLD_MAP_BOSS_BADGE")]
	_stage_header_label.text = stage_title
	_recommended_level_label.text = tr("WORLD_MAP_RECOMMENDED_LV") % _current_encounter.recommended_level

	_clear_container(_enemies_list)
	for enemy: EnemyDefinition in _current_encounter.enemies:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var name_lbl: Label = Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 24)
		var boss_prefix: String = "[%s] " % tr("WORLD_MAP_BOSS_BADGE") if enemy.is_boss else ""
		name_lbl.text = "%s%s" % [boss_prefix, enemy.get_localized_name()]
		name_lbl.add_theme_color_override(
			"font_color",
			Color(0.98, 0.56, 0.42, 1) if enemy.is_boss else Color(0.92, 0.94, 0.98, 1)
		)
		row.add_child(name_lbl)

		var pref_lbl: Label = Label.new()
		pref_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pref_lbl.add_theme_font_size_override("font_size", 22)
		pref_lbl.text = CombatEnums.get_target_preference_name(enemy.target_preference)
		pref_lbl.add_theme_color_override("font_color", Color(0.74, 0.80, 0.92, 1))
		row.add_child(pref_lbl)

		_enemies_list.add_child(row)

	var exp_txt: String = tr("WORLD_MAP_EXP_FMT") % _current_encounter.exp_reward
	var aurum_txt: String = tr("WORLD_MAP_AURUM_FMT") % _current_encounter.aurum_reward
	_rewards_label.text = "%s: %s   |   %s" % [tr("WORLD_MAP_REWARDS"), exp_txt, aurum_txt]

	_clear_container(_drops_row)
	if _current_encounter.drop_table != null:
		var previews: Array[Dictionary] = _current_encounter.drop_table.get_preview_entries(
			_registry,
			_current_encounter.map_tier,
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage
		)
		for entry: Dictionary in previews:
			_drops_row.add_child(_build_drop_preview_pill(entry))

	var stage_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, _selected_stage)
	_battle_button.disabled = not stage_unlocked

	if _afk_state == null:
		_afk_state = _resolve_default_afk_state()
		_connect_afk_signals()
	var is_cleared: bool = _progress != null and _progress.is_stage_cleared(map_def.id, _selected_stage)
	var is_afk_here: bool = _afk_state != null and _afk_state.is_active and _afk_state.target_map_id == map_def.id and _afk_state.target_stage == _selected_stage
	_set_afk_button.disabled = (not is_cleared) or is_afk_here
	_set_afk_button.text = tr("WORLD_MAP_AFK_ACTIVE") if is_afk_here else tr("WORLD_MAP_SET_AFK")


func _build_drop_preview_pill(entry: Dictionary) -> PanelContainer:
	var def: ItemDefinition = entry.get("definition", null) as ItemDefinition
	var min_q: int = int(entry.get("min_quantity", 1))
	var max_q: int = int(entry.get("max_quantity", 1))
	var max_rarity: ItemEnums.RarityType = int(entry.get("max_rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType

	var pill: PanelContainer = PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.12, 0.17, 0.92)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = RarityColorMapper.map_type(max_rarity, 0.9)
	style.set_corner_radius_all(6)
	pill.add_theme_stylebox_override("panel", style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	pill.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(36, 36)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.texture = def.get_thumbnail() if def != null else null
	hbox.add_child(icon_rect)

	var text_vbox: VBoxContainer = VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(text_vbox)

	var name_lbl: Label = Label.new()
	name_lbl.add_theme_font_size_override("font_size", 20)
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var qty_suffix: String = " x%d" % min_q if min_q == max_q else " x%d-%d" % [min_q, max_q]
	name_lbl.text = "%s%s" % [def.get_localized_name() if def != null else "", qty_suffix]
	text_vbox.add_child(name_lbl)

	var rarity_lbl: Label = Label.new()
	rarity_lbl.add_theme_font_size_override("font_size", 18)
	rarity_lbl.add_theme_color_override("font_color", RarityColorMapper.map_type(max_rarity, 1.0))
	rarity_lbl.text = ItemEnums.get_rarity_name(max_rarity)
	text_vbox.add_child(rarity_lbl)

	return pill


func _apply_tab_button_style(btn: Button, is_selected: bool, unlocked: bool, accent: Color) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.set_corner_radius_all(6)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	if not unlocked:
		normal.bg_color = Color(0.09, 0.10, 0.14, 0.7)
		normal.border_color = Color(0.22, 0.24, 0.30, 0.6)
	elif is_selected:
		normal.bg_color = Color(0.18, 0.20, 0.29, 1)
		normal.border_color = accent
	else:
		normal.bg_color = Color(0.12, 0.13, 0.19, 0.92)
		normal.border_color = Color(0.28, 0.31, 0.42, 0.9)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_stylebox_override("disabled", normal)


func _apply_stage_button_style(
	btn: Button,
	is_selected: bool,
	is_boss: bool,
	is_cleared: bool,
	is_unlocked: bool
) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	var border_w: int = 3 if (is_selected or is_boss) else 2
	style.border_width_left = border_w
	style.border_width_top = border_w
	style.border_width_right = border_w
	style.border_width_bottom = border_w

	if not is_unlocked:
		style.bg_color = Color(0.09, 0.10, 0.14, 0.65)
		style.border_color = Color(0.20, 0.22, 0.28, 0.6)
	elif is_selected:
		style.bg_color = Color(0.26, 0.21, 0.11, 0.98) if is_boss else Color(0.22, 0.24, 0.34, 1.0)
		style.border_color = Color(0.98, 0.84, 0.38, 1.0)
	elif is_boss:
		style.bg_color = Color(0.26, 0.12, 0.14, 0.95)
		style.border_color = Color(0.95, 0.42, 0.34, 1.0)
	elif is_cleared:
		style.bg_color = Color(0.11, 0.22, 0.15, 0.94)
		style.border_color = Color(0.28, 0.78, 0.44, 0.95)
	else:
		style.bg_color = Color(0.13, 0.15, 0.22, 0.95)
		style.border_color = Color(0.32, 0.36, 0.48, 1.0)

	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("disabled", style)


func _on_map_tab_pressed(map_id: String) -> void:
	select_map(map_id)


func _on_stage_button_pressed(stage_number: int) -> void:
	select_stage(stage_number)


func _clear_map_tabs() -> void:
	for entry: Dictionary in _map_tab_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_map_tab_callbacks.clear()
	_map_tab_buttons.clear()
	if _map_tabs_container != null:
		_clear_container(_map_tabs_container)


func _clear_stage_buttons() -> void:
	for entry: Dictionary in _stage_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_stage_button_callbacks.clear()
	_stage_buttons.clear()
	if _stage_grid != null:
		_clear_container(_stage_grid)


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _resolve_game_state() -> GameStateService:
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _resolve_default_progress() -> WorldMapProgress:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_world_map_progress() != null:
		return gs.get_world_map_progress()
	return WorldMapProgress.new()


func _resolve_default_registry() -> ItemRegistry:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_registry() != null:
		return gs.get_registry()
	return ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())


func _resolve_default_afk_state() -> AfkState:
	var gs: GameStateService = _resolve_game_state()
	if gs != null and gs.get_afk_state() != null:
		return gs.get_afk_state()
	return AfkState.new()


func _resolve_toasts() -> ToastService:
	if is_inside_tree():
		var node: ToastService = get_node_or_null("/root/Toasts") as ToastService
		if node != null:
			return node
	return ToastService.instance


func _connect_afk_signals() -> void:
	if _afk_state != null and not _afk_state.changed.is_connected(_on_afk_state_changed):
		_afk_state.changed.connect(_on_afk_state_changed)


func _disconnect_afk_signals() -> void:
	if _afk_state != null and _afk_state.changed.is_connected(_on_afk_state_changed):
		_afk_state.changed.disconnect(_on_afk_state_changed)


func _on_afk_state_changed() -> void:
	_apply_data()
