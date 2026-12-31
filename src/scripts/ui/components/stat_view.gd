class_name StatView
extends PanelContainer

## Displays a single Stat label/value row and opens StatContributionsView on tap.

const CONTRIBUTIONS_SCENE: PackedScene = preload("res://scenes/ui/dialogs/stat_contributions_view.tscn")
const PREVIEW_POSITIVE_COLOR: Color = Color(0.42, 0.90, 0.54, 1.0)
const PREVIEW_NEGATIVE_COLOR: Color = Color(0.95, 0.42, 0.42, 1.0)

@onready var _display_name: Label = %DisplayName
@onready var _value: Label = %Value
@onready var _preview_delta_label: Label = %PreviewDelta
@onready var _button: TextureButton = %Button

var _stat: Stat = null
var _use_long_name: bool = false
var _is_hidden_on_zero_value: bool = false
var _preview_delta: int = 0
var _has_compare_baseline: bool = false
var _compare_baseline_value: int = 0
var _owner_character: Character = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _connected_progress: WorldMapProgress = null
var _connected_account_state: AccountState = null
var _dialogs_override: DialogService = null
var _include_stage_buff: bool = true


func init(
	stat: Stat,
	use_long_name: bool = false,
	is_hidden_on_zero_value: bool = false
) -> void:
	if _stat != null and _stat != stat and _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.disconnect(_on_stat_value_changed)
	_stat = stat
	_use_long_name = use_long_name
	_is_hidden_on_zero_value = is_hidden_on_zero_value
	_preview_delta = 0
	_has_compare_baseline = false
	_compare_baseline_value = 0
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Stat:
		init(data as Stat)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var stat_obj: Stat = dict.get("stat", null) as Stat
		init(
			stat_obj,
			bool(dict.get("use_long_name", false)),
			bool(dict.get("is_hidden_on_zero_value", false))
		)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_owner_character(character: Character) -> void:
	_owner_character = character
	_sync_progress_signal()
	if is_node_ready() and _stat != null:
		_update_visibility_and_value()


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	_sync_progress_signal()
	if is_node_ready() and _stat != null:
		_update_visibility_and_value()


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	_sync_progress_signal()
	if is_node_ready() and _stat != null:
		_update_visibility_and_value()


func set_include_stage_buff(enabled: bool) -> void:
	if _include_stage_buff == enabled:
		return
	_include_stage_buff = enabled
	_sync_progress_signal()
	if is_node_ready() and _stat != null:
		_update_visibility_and_value()


func is_stage_buff_included() -> bool:
	return _include_stage_buff


func get_display_value() -> int:
	if _stat == null:
		return 0
	var base_val: int = _stat.get_value()
	if _owner_character == null:
		return base_val
	var mods: GlobalModifiers = GlobalModifierResolver.resolve(_resolve_account_state(), _resolve_world_progress())
	return base_val + mods.compute_hero_stat_bonus_delta(_stat.type, base_val, _include_stage_buff)


func get_owner_character() -> Character:
	return _owner_character


func get_stat() -> Stat:
	return _stat


func set_preview_delta(delta: int) -> void:
	_preview_delta = delta
	_update_visibility_and_value()


func get_preview_delta() -> int:
	return _preview_delta


func set_compare_baseline(baseline_value: int) -> void:
	_has_compare_baseline = true
	_compare_baseline_value = maxi(0, baseline_value)
	_update_visibility_and_value()


func clear_compare_baseline() -> void:
	_has_compare_baseline = false
	_compare_baseline_value = 0
	_update_visibility_and_value()


func has_compare_baseline() -> bool:
	return _has_compare_baseline


func get_compare_delta() -> int:
	if not _has_compare_baseline or _stat == null:
		return 0
	return get_display_value() - _compare_baseline_value


func is_compare_new_stat() -> bool:
	return _has_compare_baseline and _stat != null and _compare_baseline_value <= 0 and get_display_value() > 0


func is_compare_lost_stat() -> bool:
	return _has_compare_baseline and _stat != null and _compare_baseline_value > 0 and get_display_value() <= 0


func _ready() -> void:
	if not _button.pressed.is_connected(_on_button_pressed):
		_button.pressed.connect(_on_button_pressed)
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _stat != null:
		_display_name.text = _stat.get_display_name_long() if _use_long_name else _stat.get_display_name_short()
		_button.tooltip_text = _stat.get_description()


func _exit_tree() -> void:
	_disconnect_progress_signal()
	if _button != null and is_instance_valid(_button) and _button.pressed.is_connected(_on_button_pressed):
		_button.pressed.disconnect(_on_button_pressed)
	if _stat != null and _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.disconnect(_on_stat_value_changed)


func _apply_data() -> void:
	if not is_node_ready() or _stat == null:
		return
	if not _stat.value_changed.is_connected(_on_stat_value_changed):
		_stat.value_changed.connect(_on_stat_value_changed)
	_sync_progress_signal()
	_display_name.text = _stat.get_display_name_long() if _use_long_name else _stat.get_display_name_short()
	_button.tooltip_text = _stat.get_description()
	_update_visibility_and_value()


func _reset_compare_row_colors() -> void:
	if _display_name != null and _display_name.has_theme_color_override(&"font_color"):
		_display_name.remove_theme_color_override(&"font_color")
	if _value != null and _value.has_theme_color_override(&"font_color"):
		_value.remove_theme_color_override(&"font_color")


func _update_visibility_and_value() -> void:
	if _stat == null:
		return
	if _has_compare_baseline:
		var cur_val: int = get_display_value()
		var base_val: int = _compare_baseline_value
		var diff: int = cur_val - base_val
		visible = not (_is_hidden_on_zero_value and cur_val <= 0 and base_val <= 0)
		_value.text = GameConfig.format_number(cur_val)
		if base_val <= 0 and cur_val > 0:
			_display_name.add_theme_color_override(&"font_color", PREVIEW_POSITIVE_COLOR)
			_value.add_theme_color_override(&"font_color", PREVIEW_POSITIVE_COLOR)
			if _preview_delta_label != null:
				_preview_delta_label.text = ""
				_preview_delta_label.visible = false
		elif base_val > 0 and cur_val <= 0:
			_display_name.add_theme_color_override(&"font_color", PREVIEW_NEGATIVE_COLOR)
			_value.add_theme_color_override(&"font_color", PREVIEW_NEGATIVE_COLOR)
			if _preview_delta_label != null:
				_preview_delta_label.text = "(-%s)" % GameConfig.format_number(base_val)
				_preview_delta_label.add_theme_color_override(&"font_color", PREVIEW_NEGATIVE_COLOR)
				_preview_delta_label.visible = true
		elif base_val > 0 and cur_val > 0:
			_reset_compare_row_colors()
			if _preview_delta_label != null:
				if diff > 0:
					_preview_delta_label.text = "(+%s)" % GameConfig.format_number(diff)
					_preview_delta_label.add_theme_color_override(&"font_color", PREVIEW_POSITIVE_COLOR)
					_preview_delta_label.visible = true
				elif diff < 0:
					_preview_delta_label.text = "(-%s)" % GameConfig.format_number(absi(diff))
					_preview_delta_label.add_theme_color_override(&"font_color", PREVIEW_NEGATIVE_COLOR)
					_preview_delta_label.visible = true
				else:
					_preview_delta_label.text = ""
					_preview_delta_label.visible = false
		else:
			_reset_compare_row_colors()
			if _preview_delta_label != null:
				_preview_delta_label.text = ""
				_preview_delta_label.visible = false
		return

	_reset_compare_row_colors()
	var display_val: int = get_display_value()
	visible = not (_is_hidden_on_zero_value and display_val <= 0 and _preview_delta == 0)
	_value.text = GameConfig.format_number(display_val)
	if _preview_delta_label != null:
		if _preview_delta > 0:
			_preview_delta_label.text = "+%s" % GameConfig.format_number(_preview_delta)
			_preview_delta_label.add_theme_color_override("font_color", PREVIEW_POSITIVE_COLOR)
			_preview_delta_label.visible = true
		elif _preview_delta < 0:
			_preview_delta_label.text = "-%s" % GameConfig.format_number(absi(_preview_delta))
			_preview_delta_label.add_theme_color_override("font_color", PREVIEW_NEGATIVE_COLOR)
			_preview_delta_label.visible = true
		else:
			_preview_delta_label.text = ""
			_preview_delta_label.visible = false


func _on_stat_value_changed(_s: Stat, _delta: int, _cat: StatEnums.ModifierCategory) -> void:
	_update_visibility_and_value()


func _on_button_pressed() -> void:
	if _stat == null:
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc != null:
		if _owner_character != null:
			dialogs_svc.open_scene(
				CONTRIBUTIONS_SCENE,
				{
					"stat": _stat,
					"character": _owner_character,
					"world_progress": _world_progress_override,
					"include_stage_buff": _include_stage_buff,
					"account_state": _account_state_override,
				},
				false
			)
		else:
			dialogs_svc.open_scene(CONTRIBUTIONS_SCENE, _stat, false)


func _resolve_world_progress() -> WorldMapProgress:
	if _world_progress_override != null:
		return _world_progress_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_world_map_progress() if gs != null else null


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_account_state() if gs != null else null


func _sync_progress_signal() -> void:
	var target_prog: WorldMapProgress = null
	var target_acct: AccountState = null
	if _owner_character != null and _stat != null:
		target_acct = _resolve_account_state()
		if _include_stage_buff and StatusEffectDefinition.is_stage_buff_stat(_stat.type):
			target_prog = _resolve_world_progress()
	if target_prog != _connected_progress:
		if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.disconnect(_on_world_progress_changed)
		_connected_progress = target_prog
		if _connected_progress != null and not _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.connect(_on_world_progress_changed)
	if target_acct != _connected_account_state:
		if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
		_connected_account_state = target_acct
		if _connected_account_state != null and not _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.connect(_on_world_progress_changed)


func _disconnect_progress_signal() -> void:
	if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
		_connected_progress.changed.disconnect(_on_world_progress_changed)
	_connected_progress = null
	if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
		_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
	_connected_account_state = null


func _on_world_progress_changed() -> void:
	if is_node_ready() and _stat != null:
		_update_visibility_and_value()


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance
