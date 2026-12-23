class_name MapStagesDialogView
extends PanelContainer

## Stage 2 map dialog: selected stage info and neutral icon-only drops at top,
## height-limited 2x5 scrollable stage grid below, and "Go to" preview button at bottom.

signal stage_selected(map_id: String, stage_number: int)
signal go_to_requested(map_id: String, stage_number: int)

const SLOT_BUTTON_SCENE: PackedScene = preload("res://scenes/ui/components/slot_button_view.tscn")
const DROP_CHANCES_SCENE: PackedScene = preload("res://scenes/ui/dialogs/drop_chances_dialog_view.tscn")

@onready var _map_title_label: Label = %MapTitleLabel
@onready var _map_progress_label: Label = %MapProgressLabel
@onready var _stage_header_label: Label = %StageHeaderLabel
@onready var _recommended_level_label: Label = %RecommendedLevelLabel
@onready var _enemies_header_label: Label = %EnemiesHeaderLabel
@onready var _enemies_list: GridContainer = %EnemiesList
@onready var _rewards_label: Label = %RewardsLabel
@onready var _drops_header_label: Label = %DropsHeaderLabel
@onready var _drops_tap_hint_label: Label = %DropsTapHintLabel
@onready var _drops_row: HFlowContainer = %DropsRow
@onready var _stage_grid: GridContainer = %StageGrid
@onready var _go_to_button: Button = %GoToButton

var _map_id: String = ""
var _progress: WorldMapProgress = null
var _registry: ItemRegistry = null
var _dialogs_override: DialogService = null
var _selected_stage: int = 1
var _current_encounter: StageEncounter = null

var _stage_buttons: Array[Button] = []
var _stage_button_callbacks: Array[Dictionary] = []
var _drop_slots: Array[SlotButtonView] = []
var _character_drop_slots: Array[SlotButtonView] = []
var _drop_slot_callbacks: Array[Dictionary] = []


func init(
	map_id: String,
	progress: WorldMapProgress = null,
	registry: ItemRegistry = null,
	dialogs_svc: DialogService = null
) -> void:
	_disconnect_progress_signals()
	_map_id = map_id
	_progress = progress if progress != null else _resolve_default_progress()
	_registry = registry if registry != null else _resolve_default_registry()
	if dialogs_svc != null:
		_dialogs_override = dialogs_svc

	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def != null:
		var total_stages: int = map_def.get_effective_stage_count()
		if _progress != null and _progress.selected_map_id == _map_id and _progress.is_stage_unlocked(_map_id, _progress.selected_stage):
			_selected_stage = clampi(_progress.selected_stage, 1, total_stages)
		elif _progress != null:
			_selected_stage = clampi(_progress.get_highest_cleared_stage(_map_id) + 1, 1, total_stages)
		else:
			_selected_stage = 1
	else:
		_selected_stage = 1

	_connect_progress_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var p_val: Variant = dict.get("progress", null)
		var r_val: Variant = dict.get("registry", null)
		var d_val: Variant = dict.get("dialogs", null)
		init(
			str(dict.get("map_id", "")),
			p_val as WorldMapProgress if p_val is WorldMapProgress else null,
			r_val as ItemRegistry if r_val is ItemRegistry else null,
			d_val as DialogService if d_val is DialogService else null
		)
	else:
		init("")


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func get_map() -> MapDefinition:
	return MapDefinition.get_by_id(_map_id)


func get_selected_stage() -> int:
	return _selected_stage


func get_current_encounter() -> StageEncounter:
	return _current_encounter


func get_stage_buttons() -> Array[Button]:
	return _stage_buttons.duplicate()


func get_drop_slots() -> Array[SlotButtonView]:
	return _drop_slots.duplicate()


func get_character_drop_slots() -> Array[SlotButtonView]:
	return _character_drop_slots.duplicate()


func get_go_to_button() -> Button:
	return _go_to_button


func select_stage(stage_number: int) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def == null:
		return false
	if _progress != null and not _progress.is_stage_unlocked(_map_id, stage_number):
		return false
	_selected_stage = clampi(stage_number, 1, map_def.get_effective_stage_count())
	if _progress != null:
		if _progress.selected_map_id != _map_id or _progress.selected_stage != _selected_stage:
			_progress.select_stage(_map_id, _selected_stage)
		else:
			_apply_data()
	else:
		_apply_data()
	stage_selected.emit(_map_id, _selected_stage)
	return true


func _ready() -> void:
	ButtonFeedback.attach(_go_to_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _go_to_button.pressed.is_connected(_on_go_to_button_pressed):
		_go_to_button.pressed.connect(_on_go_to_button_pressed)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signals()
	_clear_stage_buttons()
	_clear_drop_slots()
	if _go_to_button != null and is_instance_valid(_go_to_button) and _go_to_button.pressed.is_connected(_on_go_to_button_pressed):
		_go_to_button.pressed.disconnect(_on_go_to_button_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	if map_def == null:
		map_def = MapDefinition.get_first_map()
		_map_id = map_def.id if map_def != null else ""
	if map_def == null:
		return
	if _registry == null:
		_registry = _resolve_default_registry()

	var total_stages: int = map_def.get_effective_stage_count()
	_selected_stage = clampi(_selected_stage, 1, total_stages)
	var cleared_in_map: int = _progress.get_highest_cleared_stage(map_def.id) if _progress != null else 0

	_map_title_label.text = "%s (%s)" % [map_def.get_localized_name(), tr("WORLD_MAP_TIER_FMT") % map_def.tier]
	_map_progress_label.text = "%d/%d %s" % [cleared_in_map, total_stages, tr("WORLD_MAP_CLEARED")]

	_rebuild_stage_details(map_def)
	_rebuild_stage_grid(map_def, total_stages)


func _rebuild_stage_details(map_def: MapDefinition) -> void:
	_current_encounter = map_def.build_encounter(_selected_stage)
	_enemies_header_label.text = tr("WORLD_MAP_ENEMIES")
	_drops_header_label.text = tr("WORLD_MAP_DROPS")
	_drops_tap_hint_label.text = tr("WORLD_MAP_DROP_TAP_HINT")
	_go_to_button.text = tr("WORLD_MAP_GO_TO")

	var stage_title: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), _selected_stage]
	if _current_encounter.is_boss_stage:
		stage_title = "%s · [%s]" % [stage_title, tr("WORLD_MAP_BOSS_BADGE")]
	_stage_header_label.text = stage_title
	_recommended_level_label.text = tr("WORLD_MAP_RECOMMENDED_LV") % _current_encounter.recommended_level

	_clear_container(_enemies_list)
	for enemy: EnemyDefinition in _current_encounter.enemies:
		var cell: VBoxContainer = VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)

		var name_lbl: Label = Label.new()
		var boss_prefix: String = "[%s] " % tr("WORLD_MAP_BOSS_BADGE") if enemy.is_boss else ""
		name_lbl.text = "%s%s" % [boss_prefix, enemy.get_localized_name()]
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_color_override(
			"font_color",
			Color(0.98, 0.56, 0.42, 1) if enemy.is_boss else Color(0.92, 0.94, 0.98, 1)
		)
		cell.add_child(name_lbl)

		var pref_lbl: Label = Label.new()
		pref_lbl.text = CombatEnums.get_target_preference_name(enemy.target_preference)
		pref_lbl.clip_text = true
		pref_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pref_lbl.add_theme_color_override("font_color", Color(0.70, 0.76, 0.88, 1))
		pref_lbl.add_theme_font_size_override("font_size", 32)
		cell.add_child(pref_lbl)

		_enemies_list.add_child(cell)

	var exp_txt: String = tr("WORLD_MAP_EXP_FMT") % _current_encounter.exp_reward
	var aurum_txt: String = tr("WORLD_MAP_AURUM_FMT") % _current_encounter.aurum_reward
	_rewards_label.text = "%s: %s   |   %s" % [tr("WORLD_MAP_REWARDS"), exp_txt, aurum_txt]

	_clear_drop_slots()
	if _current_encounter.drop_table != null:
		var unique_drops: Array[Dictionary] = _current_encounter.drop_table.get_unique_drop_previews(
			_registry,
			_current_encounter.map_tier,
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage
		)
		for chance_info: Dictionary in unique_drops:
			var def: ItemDefinition = chance_info.get("definition", null) as ItemDefinition
			if def == null:
				continue
			var slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			slot.custom_minimum_size = Vector2(96.0, 96.0)
			slot.init_neutral_definition(def)
			var cb: Callable = _on_drop_slot_pressed.bind(chance_info)
			slot.pressed.connect(cb)
			_drops_row.add_child(slot)
			_drop_slots.append(slot)
			_drop_slot_callbacks.append({"slot": slot, "callback": cb})
		var char_drops: Array[Dictionary] = _current_encounter.drop_table.get_character_drop_previews(
			_current_encounter.stage_number,
			_current_encounter.is_boss_stage,
			_current_encounter.map_tier
		)
		for char_info: Dictionary in char_drops:
			var c_slot: SlotButtonView = SLOT_BUTTON_SCENE.instantiate() as SlotButtonView
			c_slot.custom_minimum_size = Vector2(96.0, 96.0)
			var c_icon: Texture2D = char_info.get("icon", null) as Texture2D
			c_slot.init_neutral_icon(c_icon, Color(0.95, 0.78, 0.34, 0.96))
			var c_cb: Callable = _on_drop_slot_pressed.bind(char_info)
			c_slot.pressed.connect(c_cb)
			_drops_row.add_child(c_slot)
			_character_drop_slots.append(c_slot)
			_drop_slot_callbacks.append({"slot": c_slot, "callback": c_cb})

	var stage_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, _selected_stage)
	_go_to_button.disabled = not stage_unlocked


func _rebuild_stage_grid(map_def: MapDefinition, total_stages: int) -> void:
	_clear_stage_buttons()
	for stage_num: int in range(1, total_stages + 1):
		var is_boss: bool = map_def.is_boss_stage(stage_num)
		var is_unlocked: bool = _progress == null or _progress.is_stage_unlocked(map_def.id, stage_num)
		var is_cleared: bool = _progress != null and _progress.is_stage_cleared(map_def.id, stage_num)
		var is_selected: bool = (stage_num == _selected_stage)

		var btn: Button = Button.new()
		btn.name = "StageBtn_%d" % stage_num
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 80.0)
		var base_label: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), stage_num]
		btn.text = ("%s [%s]" % [base_label, tr("WORLD_MAP_BOSS_BADGE")]) if is_boss else base_label
		btn.clip_text = true
		btn.disabled = not is_unlocked
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		_apply_stage_button_style(btn, is_selected, is_boss, is_cleared, is_unlocked)

		var cb: Callable = _on_stage_button_pressed.bind(stage_num)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(cb)
		_stage_grid.add_child(btn)
		_stage_buttons.append(btn)
		_stage_button_callbacks.append({"button": btn, "callback": cb})


func _on_stage_button_pressed(stage_number: int) -> void:
	select_stage(stage_number)


func _on_drop_slot_pressed(chance_info: Dictionary) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var map_def: MapDefinition = MapDefinition.get_by_id(_map_id)
	var subtitle: String = ""
	if map_def != null:
		var stage_str: String = tr("WORLD_MAP_STAGE_FMT") % [str(map_def.tier), _selected_stage]
		if _current_encounter != null and _current_encounter.is_boss_stage:
			stage_str = "%s · [%s]" % [stage_str, tr("WORLD_MAP_BOSS_BADGE")]
		subtitle = "%s · %s" % [map_def.get_localized_name(), stage_str]
	var view: DropChancesDialogView = DROP_CHANCES_SCENE.instantiate() as DropChancesDialogView
	view.init(chance_info, subtitle)
	dialogs_svc.open(view, false)


func _on_go_to_button_pressed() -> void:
	if _map_id.is_empty():
		return
	if _progress != null and not _progress.is_stage_unlocked(_map_id, _selected_stage):
		return
	stage_selected.emit(_map_id, _selected_stage)
	go_to_requested.emit(_map_id, _selected_stage)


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


func _connect_progress_signals() -> void:
	if _progress != null and not _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.connect(_on_progress_changed)


func _disconnect_progress_signals() -> void:
	if _progress != null and _progress.changed.is_connected(_on_progress_changed):
		_progress.changed.disconnect(_on_progress_changed)


func _on_progress_changed() -> void:
	if _progress != null and _progress.selected_map_id == _map_id:
		_selected_stage = maxi(1, _progress.selected_stage)
	_apply_data()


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


func _clear_drop_slots() -> void:
	for entry: Dictionary in _drop_slot_callbacks:
		var slot: SlotButtonView = entry.get("slot", null) as SlotButtonView
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if slot != null and is_instance_valid(slot) and slot.pressed.is_connected(cb):
			slot.pressed.disconnect(cb)
	_drop_slot_callbacks.clear()
	_drop_slots.clear()
	_character_drop_slots.clear()
	if _drops_row != null:
		_clear_container(_drops_row)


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
