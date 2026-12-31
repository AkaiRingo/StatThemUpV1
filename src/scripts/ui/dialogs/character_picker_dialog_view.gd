class_name CharacterPickerDialogView
extends PanelContainer

## Dialog reusing CharacterRosterListView and ClassFilterBarView to pick a hero to compare against.

signal character_selected(character: Character)

const CHARACTER_COMPARE_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_compare_view.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _roster_list_view: CharacterRosterListView = %RosterListView
@onready var _class_filter_bar: ClassFilterBarView = %ClassFilterBarView

var _source_character: Character = null
var _team: Team = null
var _selected_class_filter: String = JobDefinition.FILTER_ALL
var _dialogs_override: DialogService = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null


func init(source_character: Character, team: Team = null) -> void:
	_source_character = source_character
	_team = team
	_selected_class_filter = JobDefinition.FILTER_ALL
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		init(
			dict.get("source_character", null) as Character,
			dict.get("team", null) as Team
		)


func set_services(
	dialogs_svc: DialogService = null,
	world_progress: WorldMapProgress = null,
	account_state: AccountState = null
) -> void:
	_dialogs_override = dialogs_svc
	_world_progress_override = world_progress
	_account_state_override = account_state


func get_roster_list_view() -> CharacterRosterListView:
	return _roster_list_view


func get_class_filter_bar() -> ClassFilterBarView:
	return _class_filter_bar


func get_source_character() -> Character:
	return _source_character


func _ready() -> void:
	if not _roster_list_view.member_clicked.is_connected(_on_member_clicked):
		_roster_list_view.member_clicked.connect(_on_member_clicked)
	if not _class_filter_bar.class_selected.is_connected(_on_class_filter_selected):
		_class_filter_bar.class_selected.connect(_on_class_filter_selected)
	_roster_list_view.set_hints_enabled(false)
	_roster_list_view.set_show_empty_on_all(true)
	_roster_list_view.set_empty_text_key("CHARACTER_COMPARE_EMPTY_PICKER")
	_roster_list_view.set_list_min_height(860.0)
	_class_filter_bar.init(_selected_class_filter)
	_refresh_localized_texts()
	_apply_data()


func _exit_tree() -> void:
	if _roster_list_view != null and is_instance_valid(_roster_list_view) and _roster_list_view.member_clicked.is_connected(_on_member_clicked):
		_roster_list_view.member_clicked.disconnect(_on_member_clicked)
	if _class_filter_bar != null and is_instance_valid(_class_filter_bar) and _class_filter_bar.class_selected.is_connected(_on_class_filter_selected):
		_class_filter_bar.class_selected.disconnect(_on_class_filter_selected)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	_title_label.text = tr("CHARACTER_COMPARE_PICKER_TITLE")


func _apply_data() -> void:
	if not is_node_ready():
		return
	_refresh_localized_texts()
	_class_filter_bar.select_filter(_selected_class_filter, false)
	var team_ref: Team = _resolve_team()
	var members: Array[Member] = team_ref.members if team_ref != null else []
	var excluded_id: String = _source_character.id if _source_character != null else ""
	_roster_list_view.set_hints_enabled(false)
	_roster_list_view.set_show_empty_on_all(true)
	var empty_key: String = (
		"CHARACTER_COMPARE_EMPTY_PICKER"
		if _selected_class_filter == JobDefinition.FILTER_ALL
		else "TEAM_FILTER_EMPTY"
	)
	_roster_list_view.set_empty_text_key(empty_key)
	_roster_list_view.init(members, _selected_class_filter, excluded_id)


func _on_class_filter_selected(class_filter: String) -> void:
	_selected_class_filter = class_filter
	_apply_data()


func _on_member_clicked(_member_view: MemberView, member: Member) -> void:
	if member == null or member.character == null:
		return
	var target_char: Character = member.character
	character_selected.emit(target_char)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null or _source_character == null:
		return
	var compare_view: CharacterCompareView = CHARACTER_COMPARE_SCENE.instantiate() as CharacterCompareView
	compare_view.set_services(dialogs_svc, _world_progress_override, _account_state_override)
	compare_view.init(_source_character, target_char)
	# Keep picker on the stack beneath compare so Back returns to the picker.
	dialogs_svc.open(compare_view, true)


func _resolve_team() -> Team:
	if _team != null:
		return _team
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_team() if gs != null else null


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance
