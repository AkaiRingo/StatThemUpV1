class_name ExpProgressView
extends VBoxContainer

## Displays Character level, progress bar toward next level, flat XP within level, and percentage.

@onready var _current_level_label: Label = %CurrentLevelLabel
@onready var _exp_flat_label: Label = %ExpFlatLabel
@onready var _exp_progress_percent_label: Label = %ExpProgressPercentLabel
@onready var _exp_progress_bar: ProgressBar = %ExpProgressBar

var _character: Character = null


func init(character: Character) -> void:
	_disconnect_progression_signals()
	_character = character
	_connect_progression_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_progression_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_values()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_connect_progression_signals()
	_update_values()


func _update_values() -> void:
	if _character == null or _character.progression == null:
		return
	var prog: ProgressionComponent = _character.progression
	var prefix: String = tr("TEAM_LEVEL_PREFIX")
	_current_level_label.text = "%s %d" % [prefix, prog.level]

	_exp_progress_bar.min_value = float(prog.current_level_min_xp)
	_exp_progress_bar.max_value = float(prog.next_level_max_xp)
	_exp_progress_bar.value = float(prog.experience)

	var current_in_level: int = maxi(0, prog.experience - prog.current_level_min_xp)
	var required_for_level: int = maxi(1, prog.next_level_max_xp - prog.current_level_min_xp)
	_exp_flat_label.text = "%s / %s" % [
		GameConfig.format_number(current_in_level),
		GameConfig.format_number(required_for_level),
	]
	_exp_progress_percent_label.text = "%d%%" % int(round(clampf(prog.level_progress_percentage, 0.0, 1.0) * 100.0))


func _connect_progression_signals() -> void:
	if _character != null and _character.progression != null:
		if not _character.progression.exp_changed.is_connected(_on_exp_changed):
			_character.progression.exp_changed.connect(_on_exp_changed)


func _disconnect_progression_signals() -> void:
	if _character != null and _character.progression != null:
		if _character.progression.exp_changed.is_connected(_on_exp_changed):
			_character.progression.exp_changed.disconnect(_on_exp_changed)


func _on_exp_changed() -> void:
	_update_values()
