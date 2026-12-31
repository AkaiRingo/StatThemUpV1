class_name AllStatsView
extends PanelContainer

## Full categorized stat overview and primary stat-point allocation dialog for a Character.

@onready var _rarity_label: Label = %RarityLabel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _unit_stats_container: UnitStatsContainerView = %UnitStatsContainer
@onready var _available_stat_points_value_label: Label = %AvailableStatPointsValueLabel
@onready var _reset_button: Button = %ResetButton
@onready var _save_button: Button = %SaveButton

var _character: Character = null
var _dialogs_override: DialogService = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null


func init(character: Character) -> void:
	_disconnect_character_signals()
	_character = character
	_connect_character_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _unit_stats_container != null:
		_unit_stats_container.set_dialog_service(service)


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	if is_node_ready() and _unit_stats_container != null:
		_unit_stats_container.set_world_progress(progress)


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	if is_node_ready() and _unit_stats_container != null:
		_unit_stats_container.set_account_state(account_state)


func get_character() -> Character:
	return _character


func get_unit_stats_container() -> UnitStatsContainerView:
	return _unit_stats_container


func get_class_crest_icon() -> TextureRect:
	return _class_crest_icon


func _ready() -> void:
	ButtonFeedback.attach(_reset_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_save_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _unit_stats_container.stat_value_changed.is_connected(_on_stat_value_changed):
		_unit_stats_container.stat_value_changed.connect(_on_stat_value_changed)
	if not _reset_button.pressed.is_connected(_on_reset_button_pressed):
		_reset_button.pressed.connect(_on_reset_button_pressed)
	if not _save_button.pressed.is_connected(_on_save_button_pressed):
		_save_button.pressed.connect(_on_save_button_pressed)
	_apply_data()


func _exit_tree() -> void:
	_disconnect_character_signals()
	if _unit_stats_container != null and is_instance_valid(_unit_stats_container):
		if _unit_stats_container.stat_value_changed.is_connected(_on_stat_value_changed):
			_unit_stats_container.stat_value_changed.disconnect(_on_stat_value_changed)
	if _reset_button != null and is_instance_valid(_reset_button) and _reset_button.pressed.is_connected(_on_reset_button_pressed):
		_reset_button.pressed.disconnect(_on_reset_button_pressed)
	if _save_button != null and is_instance_valid(_save_button) and _save_button.pressed.is_connected(_on_save_button_pressed):
		_save_button.pressed.disconnect(_on_save_button_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _character != null:
		_rarity_label.text = _character.rarity.get_display_name() if _character.rarity != null else ""
		_class_crest_icon.tooltip_text = _character.job.get_display_name() if _character.job != null else ""


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _character == null:
		_rarity_label.text = ""
		_rarity_label.visible = false
		_character_name_label.text = ""
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_class_crest_icon.tooltip_text = ""
		return
	_rarity_label.visible = true
	_rarity_label.text = _character.rarity.get_display_name() if _character.rarity != null else ""
	_rarity_label.add_theme_color_override(&"font_color", RarityColorMapper.map(_character.rarity))
	_character_name_label.text = _character.display_name
	var crest_tex: Texture2D = null
	if _character.job != null:
		crest_tex = _character.job.get_crest_icon_texture()
	if crest_tex == null:
		var crest_path: String = JobDefinition.get_crest_icon_path(_character.base_class_id)
		if not crest_path.is_empty() and ResourceLoader.exists(crest_path):
			crest_tex = ResourceLoader.load(crest_path) as Texture2D
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)
	_class_crest_icon.tooltip_text = _character.job.get_display_name() if _character.job != null else ""
	_unit_stats_container.set_dialog_service(_dialogs_override)
	_unit_stats_container.set_world_progress(_world_progress_override)
	_unit_stats_container.set_account_state(_account_state_override)
	_unit_stats_container.init(_character)
	_update_available_points()


func _update_available_points() -> void:
	if _character == null or _character.progression == null or _unit_stats_container == null:
		return
	var total_spent: int = _unit_stats_container.get_total_spent_points()
	var remaining: int = maxi(0, _character.progression.available_stat_points - total_spent)
	_available_stat_points_value_label.text = str(remaining)
	_unit_stats_container.set_remaining_available_points(remaining)
	_reset_button.disabled = (total_spent <= 0)
	_save_button.disabled = (total_spent <= 0)


func _apply_stat_changes() -> void:
	if _character == null or _unit_stats_container == null:
		return
	var spent_points: Dictionary = _unit_stats_container.get_spent_stat_points()
	for stat_var: Variant in spent_points.keys():
		var stat_obj: Stat = stat_var as Stat
		var amount: int = int(spent_points[stat_var])
		if stat_obj != null and amount > 0:
			_character.spend_stat_point(stat_obj.type, amount)
	_unit_stats_container.reset_spent_points()
	_update_available_points()


func _connect_character_signals() -> void:
	if _character != null and _character.progression != null:
		if not _character.progression.stat_points_changed.is_connected(_on_character_points_changed):
			_character.progression.stat_points_changed.connect(_on_character_points_changed)


func _disconnect_character_signals() -> void:
	if _character != null and _character.progression != null:
		if _character.progression.stat_points_changed.is_connected(_on_character_points_changed):
			_character.progression.stat_points_changed.disconnect(_on_character_points_changed)


func _on_stat_value_changed(_stat: Stat, _spent: int) -> void:
	_update_available_points()


func _on_character_points_changed() -> void:
	_update_available_points()


func _on_reset_button_pressed() -> void:
	if _unit_stats_container != null:
		_unit_stats_container.reset_spent_points()
	_update_available_points()


func _on_save_button_pressed() -> void:
	_apply_stat_changes()
