class_name WorldMapView
extends PanelContainer

## Stage 1 World Map dialog displaying a vertically scrollable list of map cards
## with background art, localized map name, and cleared-stage progress.
## Tapping an unlocked map opens MapStagesDialogView.

signal map_opened(map_id: String)
signal stage_selected(map_id: String, stage_number: int)
signal stage_go_to_requested(map_id: String, stage_number: int)

const MAP_STAGES_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/map_stages_dialog_view.tscn")
const FALLBACK_MAP_BACKGROUND: Texture2D = preload("res://assets/backgrounds/bg_whispering_woods.png")
const MAP_CARD_MIN_HEIGHT: float = 180.0
const MAX_VISIBLE_MAPS_WITHOUT_SCROLL: int = 4
const MAPS_LIST_SEPARATION: float = 14.0

@onready var _maps_scroll: ScrollContainer = %MapsScroll
@onready var _maps_list: VBoxContainer = %MapsList

var _progress: WorldMapProgress = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _account_state_override: AccountState = null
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


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	if _active_stages_view != null and is_instance_valid(_active_stages_view):
		_active_stages_view.set_account_state(account_state)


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
	if _account_state_override != null:
		stages_view.set_account_state(_account_state_override)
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
	_rebuild_maps_list(all_maps)


func _rebuild_maps_list(all_maps: Array[MapDefinition]) -> void:
	_clear_map_buttons()
	var selected_id: String = _progress.selected_map_id if _progress != null else ""

	var visible_count: int = clampi(all_maps.size(), 1, MAX_VISIBLE_MAPS_WITHOUT_SCROLL)
	var scroll_h: float = float(visible_count) * MAP_CARD_MIN_HEIGHT + float(maxi(0, visible_count - 1)) * MAPS_LIST_SEPARATION
	if _maps_scroll != null:
		_maps_scroll.custom_minimum_size = Vector2(0.0, scroll_h)

	for idx: int in range(all_maps.size() - 1, -1, -1):
		var map_def: MapDefinition = all_maps[idx]
		var unlocked: bool = _progress == null or _progress.is_map_unlocked(map_def.id)
		var cleared: int = _progress.get_highest_cleared_stage(map_def.id) if _progress != null else 0
		var total_stages: int = map_def.get_effective_stage_count()
		var is_current: bool = (map_def.id == selected_id)
		var bg_tex: Texture2D = map_def.battle_background if map_def.battle_background != null else FALLBACK_MAP_BACKGROUND

		var btn: Button = Button.new()
		btn.name = "MapCard_%s" % map_def.id
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, MAP_CARD_MIN_HEIGHT)
		btn.clip_contents = true
		btn.disabled = not unlocked
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		_apply_map_button_style(btn)

		var bg_clip: Panel = Panel.new()
		bg_clip.name = "BackgroundClip"
		bg_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		var clip_style: StyleBoxFlat = StyleBoxFlat.new()
		clip_style.set_corner_radius_all(8)
		clip_style.bg_color = Color(0.09, 0.11, 0.16, 1.0)
		bg_clip.add_theme_stylebox_override(&"panel", clip_style)
		btn.add_child(bg_clip)

		var bg_rect: TextureRect = TextureRect.new()
		bg_rect.name = "BackgroundRect"
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_rect.texture = bg_tex
		bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_clip.add_child(bg_rect)

		var scrim: ColorRect = ColorRect.new()
		scrim.name = "ReadabilityScrim"
		scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scrim.color = Color(0.05, 0.07, 0.11, 0.40) if unlocked else Color(0.05, 0.06, 0.09, 0.74)
		bg_clip.add_child(scrim)

		var border_overlay: Panel = Panel.new()
		border_overlay.name = "BorderOverlay"
		border_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		border_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var border_style: StyleBoxFlat = StyleBoxFlat.new()
		border_style.draw_center = false
		border_style.set_corner_radius_all(8)
		border_style.set_border_width_all(3 if is_current else 2)
		border_style.border_color = map_def.accent_color if is_current else (Color(0.32, 0.36, 0.48, 0.95) if unlocked else Color(0.22, 0.24, 0.30, 0.70))
		border_overlay.add_theme_stylebox_override(&"panel", border_style)
		btn.add_child(border_overlay)

		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override(&"margin_left", 20)
		margin.add_theme_constant_override(&"margin_top", 16)
		margin.add_theme_constant_override(&"margin_right", 20)
		margin.add_theme_constant_override(&"margin_bottom", 16)
		btn.add_child(margin)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.alignment = BoxContainer.ALIGNMENT_END
		margin.add_child(vbox)

		var info_row: HBoxContainer = HBoxContainer.new()
		info_row.name = "InfoRow"
		info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_row.add_theme_constant_override(&"separation", 12)
		vbox.add_child(info_row)

		var title_lbl: Label = Label.new()
		title_lbl.name = "MapNameLabel"
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.clip_text = true
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.text = map_def.get_localized_name()
		title_lbl.add_theme_color_override(
			&"font_color",
			Color(0.98, 0.84, 0.38, 1.0) if is_current else (Color(0.97, 0.98, 1.0, 1.0) if unlocked else Color(0.62, 0.66, 0.74, 0.92))
		)
		title_lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.09, 1.0))
		title_lbl.add_theme_constant_override(&"outline_size", 6)
		info_row.add_child(title_lbl)

		var status_lbl: Label = Label.new()
		status_lbl.name = "ProgressLabel"
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if unlocked:
			status_lbl.text = "%d/%d %s" % [cleared, total_stages, tr("WORLD_MAP_CLEARED")]
			status_lbl.add_theme_color_override(&"font_color", Color(0.42, 0.90, 0.54, 1.0) if cleared >= total_stages else Color(0.92, 0.95, 1.0, 1.0))
		else:
			status_lbl.text = tr("WORLD_MAP_LOCKED")
			status_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.50, 0.50, 0.95))
		status_lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.09, 1.0))
		status_lbl.add_theme_constant_override(&"outline_size", 6)
		info_row.add_child(status_lbl)

		if not unlocked and map_def.unlock_mode == MapDefinition.UnlockMode.KEY_ITEM and not map_def.unlock_key_item_id.is_empty():
			var key_def: ItemDefinition = _registry.get_definition(map_def.unlock_key_item_id) if _registry != null else null
			var key_name: String = key_def.get_localized_name() if key_def != null else map_def.unlock_key_item_id
			var lock_hint: Label = Label.new()
			lock_hint.name = "LockHintLabel"
			lock_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lock_hint.text = tr("WORLD_MAP_KEY_LOCK_HINT_FMT") % key_name
			lock_hint.add_theme_font_size_override(&"font_size", 32)
			lock_hint.add_theme_color_override(&"font_color", Color(0.92, 0.80, 0.56, 0.96))
			lock_hint.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.09, 1.0))
			lock_hint.add_theme_constant_override(&"outline_size", 4)
			vbox.add_child(lock_hint)

		var cb: Callable = _on_map_button_pressed.bind(map_def.id)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_maps_list.add_child(btn)
		_map_buttons.append(btn)
		_map_button_callbacks.append({"button": btn, "callback": cb})

	if all_maps.size() > MAX_VISIBLE_MAPS_WITHOUT_SCROLL and _maps_scroll != null:
		call_deferred("_scroll_maps_to_bottom")


func _scroll_maps_to_bottom() -> void:
	if not is_node_ready() or _maps_scroll == null or not is_instance_valid(_maps_scroll):
		return
	var vbar: VScrollBar = _maps_scroll.get_v_scroll_bar()
	if vbar != null:
		_maps_scroll.scroll_vertical = int(vbar.max_value)


func _apply_map_button_style(btn: Button) -> void:
	var empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override(&"normal", empty_style)
	btn.add_theme_stylebox_override(&"hover", empty_style)
	btn.add_theme_stylebox_override(&"pressed", empty_style)
	btn.add_theme_stylebox_override(&"disabled", empty_style)
	btn.add_theme_stylebox_override(&"focus", empty_style)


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
