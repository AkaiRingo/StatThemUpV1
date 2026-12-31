class_name CharacterSummaryCardView
extends PanelContainer

## Compact reusable summary card displaying a hero portrait, identity header, level, and summary stats.

const BASE_LEVEL_COLOR: Color = Color(0.49, 0.827, 0.988, 1.0)
const CURRENT_LEVEL_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)

@onready var _character_preview: PanelContainer = %CharacterPreview
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _rarity_label: Label = %RarityLabel
@onready var _role_tag_label: Label = %RoleTagLabel
@onready var _name_label: Label = %NameLabel
@onready var _job_crest_icon: TextureRect = %JobCrestIcon
@onready var _level_label: Label = %LevelLabel
@onready var _simple_stat_container: SimpleStatContainerView = %SimpleStatContainer

var _display_character: Character = null
var _stats_character: Character = null
var _compare_baselines: Dictionary = {}
var _base_level_one_mode: bool = false
var _include_stage_buff: bool = true
var _role_tag_key: String = ""
var _dialogs_override: DialogService = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null


func set_services(
	dialogs_svc: DialogService = null,
	world_progress: WorldMapProgress = null,
	account_state: AccountState = null
) -> void:
	_dialogs_override = dialogs_svc
	_world_progress_override = world_progress
	_account_state_override = account_state
	if is_node_ready() and _simple_stat_container != null:
		_simple_stat_container.set_dialog_service(_dialogs_override)
		_simple_stat_container.set_world_progress(_world_progress_override)
		_simple_stat_container.set_account_state(_account_state_override)


func init(
	display_character: Character,
	stats_character: Character = null,
	compare_baselines: Dictionary = {},
	base_level_one_mode: bool = false,
	include_stage_buff: bool = true,
	role_tag_key: String = ""
) -> void:
	_display_character = display_character
	_stats_character = stats_character if stats_character != null else display_character
	_compare_baselines = compare_baselines.duplicate()
	_base_level_one_mode = base_level_one_mode
	_include_stage_buff = include_stage_buff
	_role_tag_key = role_tag_key
	_apply_data()


func get_display_character() -> Character:
	return _display_character


func get_stats_character() -> Character:
	return _stats_character


func get_simple_stat_container() -> SimpleStatContainerView:
	return _simple_stat_container


func get_level_label() -> Label:
	return _level_label


func get_job_crest_icon() -> TextureRect:
	return _job_crest_icon


func get_name_label() -> Label:
	return _name_label


func get_role_tag_label() -> Label:
	return _role_tag_label


func _ready() -> void:
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _display_character != null:
		_refresh_localized_texts()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _display_character == null:
		_rarity_label.text = ""
		_rarity_label.visible = false
		_role_tag_label.text = ""
		_role_tag_label.visible = false
		_name_label.text = ""
		_job_crest_icon.texture = null
		_job_crest_icon.visible = false
		_job_crest_icon.tooltip_text = ""
		_level_label.text = ""
		_simple_stat_container.init([])
		return

	_rarity_label.visible = true
	_rarity_label.add_theme_color_override(&"font_color", RarityColorMapper.map(_display_character.rarity))
	_character_preview.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(_display_character.rarity))
	_name_label.text = _display_character.display_name if not _display_character.display_name.is_empty() else tr("CHARACTER_DETAIL_TITLE")
	_job_crest_icon.texture = _display_character.job.get_crest_icon_texture() if _display_character.job != null else null
	_job_crest_icon.visible = (_job_crest_icon.texture != null)
	_character_visuals.init(_display_character)
	_refresh_localized_texts()

	var stats_source: Character = _stats_character if _stats_character != null else _display_character
	_simple_stat_container.set_dialog_service(_dialogs_override)
	_simple_stat_container.set_owner_character(stats_source)
	_simple_stat_container.set_world_progress(_world_progress_override)
	_simple_stat_container.set_account_state(_account_state_override)
	_simple_stat_container.set_include_stage_buff(_include_stage_buff)
	_simple_stat_container.init(Character.get_summary_stats_for(stats_source), _compare_baselines)


func _refresh_localized_texts() -> void:
	if _display_character == null:
		return
	_rarity_label.text = _display_character.rarity.get_display_name() if _display_character.rarity != null else ""
	if _display_character.display_name.is_empty():
		_name_label.text = tr("CHARACTER_DETAIL_TITLE")
	_job_crest_icon.tooltip_text = _display_character.job.get_display_name() if _display_character.job != null else ""
	_role_tag_label.visible = not _role_tag_key.is_empty()
	_role_tag_label.text = tr(_role_tag_key) if not _role_tag_key.is_empty() else ""

	var actual_level: int = _display_character.progression.level if _display_character.progression != null else 1
	if _base_level_one_mode:
		_level_label.add_theme_color_override(&"font_color", BASE_LEVEL_COLOR)
		if actual_level > 1:
			_level_label.text = tr("CHARACTER_COMPARE_LEVEL_BASE_FMT") % actual_level
		else:
			_level_label.text = tr("CHARACTER_COMPARE_LEVEL_BASE_ONE")
	else:
		_level_label.add_theme_color_override(&"font_color", CURRENT_LEVEL_COLOR)
		_level_label.text = "%s %d" % [tr("TEAM_LEVEL_PREFIX"), actual_level]
