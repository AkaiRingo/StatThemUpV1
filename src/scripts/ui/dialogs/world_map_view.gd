class_name WorldMapView
extends PanelContainer

## Stage 1 World Map dialog displaying current location info at top and a height-limited
## vertically scrollable list of maps. Tapping an unlocked map opens MapStagesDialogView.

signal map_opened(map_id: String)
signal stage_selected(map_id: String, stage_number: int)
signal stage_go_to_requested(map_id: String, stage_number: int)

const MAP_STAGES_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")

@onready var _progress_summary_label: Label = %ProgressSummaryLabel
@onready var _current_stage_label: Label = %CurrentStageLabel
@onready var _current_map_desc_label: Label = %CurrentMapDescLabel
@onready var _select_map_hint_label: Label = %SelectMapHintLabel
@onready var _maps_list: VBoxContainer = %MapsList

var _progress: WorldMapProgress = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _map_buttons: Array[Button] = []
var _map_button_callbacks: Array[Dictionary] = []
var _active_stages_view: MapStagesDialogView = null


func init(
	progress: WorldMapProgress = null,
	registry: ItemRegistry = null,
	dialogs_svc: DialogService = null
) -> void:
	_disconnect_progress_signals()
	_progress = progress if progress != null else _resolve_default_progress()
	if registry != null:
		_registry = registry
	elif _registry == null:
		_registry = _resolve_default_registry()
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc
	_connect_progress_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is WorldMapProgress:
		init(data as WorldMapProgress, null, null)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var p_val: Variant = dict.get("progress", null)
		var r_val: Variant = dict.get("registry", null)
		var d_val: Variant = dict.get("dialogs", null)
		init(
			p_val as WorldMapProgress if p_val is WorldMapProgress else null,
			r_val as ItemRegistry if r_val is ItemRegistry else null,
			d_val as DialogService if d_val is DialogService else null
		)
	else:
		init(null, null, null)


func set_item_registry(registry: ItemRegistry) -> void:
	_registry = registry
	_apply_data()


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if _active_stages_view != null and is_instance_valid(_active_stages_view):
		_active_stages_view.set_dialog_service(service)


func get_progress() -> WorldMapProgress:
	return _progress


func get_map_buttons() -> Array[Button]:
	return _map_buttons.duplicate()


func get_active_stages_view() -> MapStagesDialogView:
	return _active_stages_view if (_active_stages_view != null and is_instance_valid(_active_stages_view)) else null


func open_map_stages(map_id: String) -> MapStagesDialogView:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return null
	if _progress != null and not _progress.is_map_unlocked(map_id):
		return null

	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null

	_disconnect_active_stages_view()
	var stages_view: MapStagesDialogView = MAP_STAGES_DIALOG_SCENE.instantiate() as MapStagesDialogView
	stages_view.init(map_id, _progress, _registry, dialogs_svc)
	stages_view.stage_selected.connect(_on_stages_view_stage_selected)
	stages_view.go_to_requested.connect(_on_stages_view_go_to_requested)
	_active_stages_view = stages_view
	dialogs_svc.open(stages_view, true)
	map_opened.emit(map_id)
	return stages_view


func _ready() -> void:
	if _progress == null:
		init(null, _registry, _dialogs_override)
	else:
		_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signals()
	_disconnect_active_stages_view()
	_clear_map_buttons()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _progress == null:
		_progress = _resolve_default_progress()
		_connect_progress_signals()
	if _registry == null:
		_registry = _resolve_default_registry()

	var all_maps: Array[MapDefinition] = MapDefinition.all_maps()
	var unlocked_count: int = 0
	for map_def: MapDefinition in all_maps:
		if _progress == null or _progress.is_map_unlocked(map_def.id):
			unlocked_count += 1
	_progress_summary_label.text = "%d/%d" % [unlocked_count, all_maps.size()]

	var active_map_id: String = _progress.selected_map_id if (_progress != null and not _progress.selected_map_id.is_empty()) else ""
	var active_map: MapDefinition = MapDefinition.get_by_id(active_map_id)
	if active_map == null:
		active_map = MapDefinition.get_first_map()
	var active_stage: int = maxi(1, _progress.selected_stage) if _progress != null else 1
	if active_map != null:
		var stage_str: String = tr("WORLD_MAP_STAGE_FMT") % [str(active_map.tier), active_stage]
		_current_stage_label.text = tr("WORLD_MAP_CURRENT_STAGE_FMT") % [active_map.get_localized_name(), stage_str]
		_current_map_desc_label.text = active_map.get_localized_description()
	else:
		_current_stage_label.text = ""
		_current_map_desc_label.text = ""
	_select_map_hint_label.text = tr("WORLD_MAP_SELECT_MAP_HINT")

	_rebuild_maps_list(all_maps)


func _rebuild_maps_list(all_maps: Array[MapDefinition]) -> void:
	_clear_map_buttons()
	var selected_id: String = _progress.selected_map_id if _progress != null else ""

	for map_def: MapDefinition in all_maps:
		var unlocked: bool = _progress == null or _progress.is_map_unlocked(map_def.id)
		var cleared: int = _progress.get_highest_cleared_stage(map_def.id) if _progress != null else 0
		var total_stages: int = map_def.get_effective_stage_count()
		var is_current: bool = (map_def.id == selected_id)

		var btn: Button = Button.new()
		btn.name = "MapCard_%s" % map_def.id
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 152.0)
		btn.disabled = not unlocked
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		_apply_map_button_style(btn, is_current, unlocked, map_def.accent_color)

		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 12)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 12)
		btn.add_child(margin)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 6)
		margin.add_child(vbox)

		var top_row: HBoxContainer = HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 10)
		vbox.add_child(top_row)

		var title_lbl: Label = Label.new()
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.clip_text = true
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.text = "%s · %s" % [tr("WORLD_MAP_TIER_FMT") % map_def.tier, map_def.get_localized_name()]
		title_lbl.add_theme_color_override(
			"font_color",
			Color(0.98, 0.84, 0.38, 1) if is_current else (Color(0.95, 0.96, 1.0, 1.0) if unlocked else Color(0.56, 0.60, 0.68, 0.9))
		)
		top_row.add_child(title_lbl)

		var status_lbl: Label = Label.new()
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if unlocked:
			status_lbl.text = "%d/%d %s" % [cleared, total_stages, tr("WORLD_MAP_CLEARED")]
			status_lbl.add_theme_color_override("font_color", Color(0.42, 0.90, 0.54, 1.0) if cleared >= total_stages else Color(0.78, 0.84, 0.94, 1.0))
		else:
			status_lbl.text = tr("WORLD_MAP_LOCKED")
			status_lbl.add_theme_color_override("font_color", Color(0.70, 0.44, 0.44, 0.9))
		top_row.add_child(status_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.text = map_def.get_localized_description()
		desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88, 1.0) if unlocked else Color(0.48, 0.52, 0.60, 0.8))
		vbox.add_child(desc_lbl)

		var cb: Callable = _on_map_button_pressed.bind(map_def.id)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_maps_list.add_child(btn)
		_map_buttons.append(btn)
		_map_button_callbacks.append({"button": btn, "callback": cb})


func _apply_map_button_style(btn: Button, is_current: bool, unlocked: bool, accent: Color) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.border_width_left = 3 if is_current else 2
	style.border_width_top = 3 if is_current else 2
	style.border_width_right = 3 if is_current else 2
	style.border_width_bottom = 3 if is_current else 2
	if not unlocked:
		style.bg_color = Color(0.09, 0.10, 0.14, 0.72)
		style.border_color = Color(0.22, 0.24, 0.30, 0.65)
	elif is_current:
		style.bg_color = Color(0.18, 0.20, 0.29, 0.98)
		style.border_color = accent
	else:
		style.bg_color = Color(0.12, 0.14, 0.20, 0.96)
		style.border_color = Color(0.28, 0.32, 0.44, 0.92)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("disabled", style)


func _on_map_button_pressed(map_id: String) -> void:
	open_map_stages(map_id)


func _on_stages_view_stage_selected(map_id: String, stage_number: int) -> void:
	stage_selected.emit(map_id, stage_number)


func _on_stages_view_go_to_requested(map_id: String, stage_number: int) -> void:
	stage_go_to_requested.emit(map_id, stage_number)


func _connect_progress_signals() -> void:
	if _progress != null and not _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.connect(_on_progress_changed)


func _disconnect_progress_signals() -> void:
	if _progress != null and _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.disconnect(_on_progress_changed)


func _disconnect_active_stages_view() -> void:
	if _active_stages_view != null and is_instance_valid(_active_stages_view):
		if _active_stages_view.stage_selected.is_connected(_on_stages_view_stage_selected):
			_active_stages_view.stage_selected.disconnect(_on_stages_view_stage_selected)
		if _active_stages_view.go_to_requested.is_connected(_on_stages_view_go_to_requested):
			_active_stages_view.go_to_requested.disconnect(_on_stages_view_go_to_requested)
	_active_stages_view = null


func _on_progress_changed() -> void:
	_apply_data()


func _clear_map_buttons() -> void:
	for entry: Dictionary in _map_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_map_button_callbacks.clear()
	_map_buttons.clear()
	if _maps_list != null:
		for child: Node in _maps_list.get_children():
			_maps_list.remove_child(child)
			child.queue_free()


func _resolve_game_state() -> GameStateService:
	if is_inside_tree():
		var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
		if node != null:
			return node
	return GameStateService.instance


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	if is_inside_tree():
		var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
		if node != null:
			return node
	return DialogService.instance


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
