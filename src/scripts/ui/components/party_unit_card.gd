class_name PartyUnitCard
extends PanelContainer

## Compact party card displaying one active hero's visuals, class crest, name, level, HP/MP bars, skill slots, and status rows.

signal character_pressed(character: Character)
signal skill_slot_pressed(character: Character, slot_index: int)
signal status_effects_pressed(character: Character)

const MAX_SKILL_SLOTS: int = 3

const _CLASS_PORTRAIT_BG_COLORS: Dictionary = {
	"knight": Color(0.24, 0.11, 0.14, 1.0),
	"mage": Color(0.11, 0.16, 0.28, 1.0),
	"ranger": Color(0.10, 0.20, 0.14, 1.0),
	"cleric": Color(0.24, 0.21, 0.15, 1.0),
}

@onready var _portrait_bg: ColorRect = %PortraitBg
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _name_label: Label = %NameLabel
@onready var _level_label: Label = %LevelLabel
@onready var _portrait_button: Button = %PortraitButton
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _hp_label: Label = %HpLabel
@onready var _mp_bar: ProgressBar = %MpBar
@onready var _mp_label: Label = %MpLabel
@onready var _skills_col: VBoxContainer = %SkillsCol
@onready var _buff_overflow_label: Label = %BuffOverflowLabel
@onready var _debuff_overflow_label: Label = %DebuffOverflowLabel
@onready var _status_click_button: Button = %StatusClickButton

var _character: Character = null
var _skill_button_callbacks: Array[Dictionary] = []


func init(character: Character) -> void:
	bind_character(character)


func init_data(data: Variant) -> void:
	bind_character(data as Character if data is Character else null)


func bind_character(character: Character) -> void:
	_disconnect_character_signals()
	_character = character
	_connect_character_signals()
	if not is_node_ready():
		return
	refresh_from_character()


func get_character() -> Character:
	return _character


func refresh_from_character() -> void:
	if not is_node_ready():
		return
	if _character == null:
		visible = false
		_name_label.text = ""
		_level_label.text = ""
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_character_visuals.init(null)
		_portrait_button.disabled = true
		_portrait_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_status_click_button.disabled = true
		_buff_overflow_label.visible = false
		_debuff_overflow_label.visible = false
		update_vitals(0, 0, 0, 0)
		return

	visible = true
	var class_id: String = ClassVisualProfile.normalize_class_id(_character.base_class_id)
	_portrait_bg.color = _CLASS_PORTRAIT_BG_COLORS.get(class_id, Color(0.12, 0.14, 0.2, 1.0)) as Color
	_character_visuals.init(_character)

	var crest_tex: Texture2D = _character.job.get_crest_icon_texture() if _character.job != null else null
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)

	_name_label.text = _character.display_name
	_refresh_localized_level()

	_portrait_button.disabled = false
	_portrait_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var total_stats: StatGroup = _character.get_total_stats()
	var max_hp: int = maxi(1, total_stats.get_by_type(StatEnums.Type.MAX_HEALTH).get_value())
	var max_mp: int = maxi(0, total_stats.get_by_type(StatEnums.Type.MAX_MANA).get_value())
	update_vitals(max_hp, max_hp, max_mp, max_mp)


func update_vitals(current_hp: int, max_hp: int, current_mp: int, max_mp: int) -> void:
	if not is_node_ready():
		return
	var clamped_max_hp: int = maxi(0, max_hp)
	var clamped_hp: int = clampi(current_hp, 0, clamped_max_hp)
	var hp_ratio: float = float(clamped_hp) / float(clamped_max_hp) if clamped_max_hp > 0 else 0.0
	_hp_bar.value = clampf(hp_ratio, 0.0, 1.0) * 100.0
	_hp_label.text = "%d/%d" % [clamped_hp, clamped_max_hp]

	var clamped_max_mp: int = maxi(0, max_mp)
	var clamped_mp: int = clampi(current_mp, 0, clamped_max_mp)
	var mp_ratio: float = float(clamped_mp) / float(clamped_max_mp) if clamped_max_mp > 0 else 0.0
	_mp_bar.value = clampf(mp_ratio, 0.0, 1.0) * 100.0
	_mp_label.text = "%d/%d" % [clamped_mp, clamped_max_mp]


func get_portrait_button() -> Button:
	return _portrait_button


func get_hp_text() -> String:
	return _hp_label.text if _hp_label != null else ""


func get_mp_text() -> String:
	return _mp_label.text if _mp_label != null else ""


func get_skill_slot_count() -> int:
	return _skills_col.get_child_count() if _skills_col != null else 0


func get_class_crest_icon() -> TextureRect:
	return _class_crest_icon


func _ready() -> void:
	ButtonFeedback.attach(_portrait_button, "ui_click", HapticsService.Preset.TAP)
	if not _portrait_button.pressed.is_connected(_on_portrait_button_pressed):
		_portrait_button.pressed.connect(_on_portrait_button_pressed)
	if not _status_click_button.pressed.is_connected(_on_status_click_button_pressed):
		_status_click_button.pressed.connect(_on_status_click_button_pressed)
	for slot_idx: int in range(mini(MAX_SKILL_SLOTS, _skills_col.get_child_count())):
		var slot: Node = _skills_col.get_child(slot_idx)
		var click_btn: Button = slot.get_node_or_null("ClickButton") as Button
		if click_btn != null:
			var cb: Callable = _on_skill_slot_pressed.bind(slot_idx)
			if not click_btn.pressed.is_connected(cb):
				click_btn.pressed.connect(cb)
			_skill_button_callbacks.append({"button": click_btn, "cb": cb})
	refresh_from_character()


func _exit_tree() -> void:
	_disconnect_character_signals()
	if _portrait_button != null and is_instance_valid(_portrait_button) \
	and _portrait_button.pressed.is_connected(_on_portrait_button_pressed):
		_portrait_button.pressed.disconnect(_on_portrait_button_pressed)
	if _status_click_button != null and is_instance_valid(_status_click_button) \
	and _status_click_button.pressed.is_connected(_on_status_click_button_pressed):
		_status_click_button.pressed.disconnect(_on_status_click_button_pressed)
	for entry: Dictionary in _skill_button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_skill_button_callbacks.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _character != null:
		_refresh_localized_level()


func _refresh_localized_level() -> void:
	if _character == null or _level_label == null:
		return
	var lvl: int = _character.progression.level if _character.progression != null else 1
	_level_label.text = "%s%d" % [tr("TEAM_LEVEL_PREFIX"), lvl]


func _connect_character_signals() -> void:
	if _character != null and not _character.changed.is_connected(_on_character_changed):
		_character.changed.connect(_on_character_changed)


func _disconnect_character_signals() -> void:
	if _character != null and _character.changed.is_connected(_on_character_changed):
		_character.changed.disconnect(_on_character_changed)


func _on_character_changed() -> void:
	refresh_from_character()


func _on_portrait_button_pressed() -> void:
	if _character != null:
		character_pressed.emit(_character)


func _on_status_click_button_pressed() -> void:
	if _character != null:
		status_effects_pressed.emit(_character)


func _on_skill_slot_pressed(slot_index: int) -> void:
	if _character != null:
		skill_slot_pressed.emit(_character, slot_index)
