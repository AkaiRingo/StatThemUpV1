class_name StatusEffectsDetailView
extends PanelContainer

## Dialog content listing active buffs and debuffs for a party hero with localized remaining turns.

const BUFF_BG_COLOR: Color = Color(0.11, 0.21, 0.15, 0.95)
const BUFF_BORDER_COLOR: Color = Color(0.28, 0.78, 0.44, 0.95)
const BUFF_TEXT_COLOR: Color = Color(0.75, 0.96, 0.80, 1.0)
const DEBUFF_BG_COLOR: Color = Color(0.23, 0.11, 0.13, 0.95)
const DEBUFF_BORDER_COLOR: Color = Color(0.86, 0.30, 0.34, 0.95)
const DEBUFF_TEXT_COLOR: Color = Color(0.98, 0.74, 0.74, 1.0)
const DESC_TEXT_COLOR: Color = Color(0.78, 0.82, 0.90, 1.0)
const DURATION_TEXT_COLOR: Color = Color(0.94, 0.88, 0.66, 1.0)
const OUTLINE_COLOR: Color = Color(0.07, 0.065, 0.10, 1.0)

@onready var _title_label: Label = %TitleLabel
@onready var _character_name_label: Label = %CharacterNameLabel
@onready var _empty_label: Label = %EmptyLabel
@onready var _sections_vbox: VBoxContainer = %SectionsVBox
@onready var _buffs_section: VBoxContainer = %BuffsSection
@onready var _buffs_header_label: Label = %BuffsHeaderLabel
@onready var _buffs_list: VBoxContainer = %BuffsList
@onready var _debuffs_section: VBoxContainer = %DebuffsSection
@onready var _debuffs_header_label: Label = %DebuffsHeaderLabel
@onready var _debuffs_list: VBoxContainer = %DebuffsList

var _character: Character = null
var _effects: Array[Dictionary] = []
var _row_panels: Array[PanelContainer] = []


func init(character: Character, effects: Array[Dictionary] = []) -> void:
	_disconnect_character_signals()
	_character = character
	_effects = _copy_effects(effects)
	_connect_character_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Character:
		init(data as Character, [])
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_char: Variant = dict.get("character", null)
		var char_obj: Character = raw_char as Character if raw_char is Character else null
		var typed_effects: Array[Dictionary] = []
		var raw_effects: Variant = dict.get("effects", [])
		if raw_effects is Array:
			for entry: Variant in raw_effects as Array:
				if entry is Dictionary:
					typed_effects.append((entry as Dictionary).duplicate())
		init(char_obj, typed_effects)
	else:
		init(null, [])


func get_character() -> Character:
	return _character


func get_effects() -> Array[Dictionary]:
	return _copy_effects(_effects)


func get_effect_row_count() -> int:
	return _row_panels.size()


func get_row_panels() -> Array[PanelContainer]:
	return _row_panels.duplicate()


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_character_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _connect_character_signals() -> void:
	if _character != null and not _character.changed.is_connected(_on_character_changed):
		_character.changed.connect(_on_character_changed)


func _disconnect_character_signals() -> void:
	if _character != null and _character.changed.is_connected(_on_character_changed):
		_character.changed.disconnect(_on_character_changed)


func _on_character_changed() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	_title_label.text = tr("PARTY_STATUS_EFFECTS_TITLE")
	_buffs_header_label.text = tr("PARTY_STATUS_BUFFS")
	_debuffs_header_label.text = tr("PARTY_STATUS_DEBUFFS")
	_empty_label.text = tr("PARTY_STATUS_NONE")

	if _character != null:
		_character_name_label.text = "%s (Lv.%d)" % [_character.display_name, _character.progression.level]
		_character_name_label.visible = true
	else:
		_character_name_label.text = ""
		_character_name_label.visible = false

	_clear_list(_buffs_list)
	_clear_list(_debuffs_list)
	_row_panels.clear()

	if _effects.is_empty():
		_empty_label.visible = true
		_sections_vbox.visible = false
		_buffs_section.visible = false
		_debuffs_section.visible = false
		return

	_empty_label.visible = false
	_sections_vbox.visible = true

	var buff_count: int = 0
	var debuff_count: int = 0
	for effect: Dictionary in _effects:
		var is_debuff: bool = _is_effect_debuff(effect)
		var row: PanelContainer = _build_effect_row(effect, is_debuff)
		_row_panels.append(row)
		if is_debuff:
			_debuffs_list.add_child(row)
			debuff_count += 1
		else:
			_buffs_list.add_child(row)
			buff_count += 1

	_buffs_section.visible = (buff_count > 0)
	_debuffs_section.visible = (debuff_count > 0)


func _build_effect_row(effect: Dictionary, is_debuff: bool) -> PanelContainer:
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = DEBUFF_BG_COLOR if is_debuff else BUFF_BG_COLOR
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = DEBUFF_BORDER_COLOR if is_debuff else BUFF_BORDER_COLOR
	style.set_corner_radius_all(6)
	row_panel.add_theme_stylebox_override("panel", style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	row_panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var icon_tex: Texture2D = _resolve_icon_texture(effect)
	var src_skill_id: String = str(effect.get("source_skill_id", "")).strip_edges()
	var is_shield: bool = (str(effect.get("id", "")) == "shield")
	if icon_tex != null:
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(44, 44)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.texture = icon_tex
		if is_shield and not src_skill_id.is_empty():
			var sh_vis: Dictionary = CombatVisualProfile.get_shield_source_visual(src_skill_id)
			icon_rect.modulate = sh_vis.get("tint", Color.WHITE) as Color
		hbox.add_child(icon_rect)
	else:
		var badge: ColorRect = ColorRect.new()
		badge.custom_minimum_size = Vector2(10, 32)
		badge.color = DEBUFF_BORDER_COLOR if is_debuff else BUFF_BORDER_COLOR
		hbox.add_child(badge)

	var text_vbox: VBoxContainer = VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(text_vbox)

	var title_text: String = _resolve_localized_text(effect, "name_key", "name")
	if not src_skill_id.is_empty():
		var src_name: String = _resolve_source_ability_name(src_skill_id)
		if not src_name.is_empty():
			title_text = "%s · %s" % [title_text, src_name]
	var stacks: int = int(effect.get("stacks", 1))
	if stacks > 1:
		title_text = "%s x%d" % [title_text, stacks]

	var name_label: Label = Label.new()
	name_label.name = "EffectNameLabel"
	name_label.text = title_text
	name_label.add_theme_color_override("font_color", DEBUFF_TEXT_COLOR if is_debuff else BUFF_TEXT_COLOR)
	name_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	name_label.add_theme_constant_override("outline_size", 3)
	text_vbox.add_child(name_label)

	var desc_text: String = _resolve_description_text(effect)
	if not desc_text.is_empty():
		var desc_label: Label = Label.new()
		desc_label.name = "EffectDescLabel"
		desc_label.text = desc_text
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.add_theme_color_override("font_color", DESC_TEXT_COLOR)
		text_vbox.add_child(desc_label)

	var duration_text: String = _format_turns(effect)
	if not duration_text.is_empty():
		var dur_label: Label = Label.new()
		dur_label.name = "EffectDurationLabel"
		dur_label.text = duration_text
		dur_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dur_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dur_label.add_theme_color_override("font_color", DURATION_TEXT_COLOR)
		dur_label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
		dur_label.add_theme_constant_override("outline_size", 3)
		hbox.add_child(dur_label)

	return row_panel


func _resolve_source_ability_name(source_skill_id: String) -> String:
	var sk: SkillDefinition = SkillDefinition.get_by_id(source_skill_id)
	if sk != null:
		return sk.get_localized_name()
	var p: PassiveDefinition = PassiveDefinition.get_by_id(source_skill_id)
	if p != null:
		return p.get_localized_name()
	return ""


func _is_effect_debuff(effect: Dictionary) -> bool:
	if effect.has("is_debuff"):
		return bool(effect.get("is_debuff", false))
	return str(effect.get("type", "buff")).to_lower() == "debuff"


func _resolve_description_text(effect: Dictionary) -> String:
	if effect.has("stat_bonuses") and effect["stat_bonuses"] is Dictionary:
		var bonuses: Dictionary = effect["stat_bonuses"] as Dictionary
		if not bonuses.is_empty():
			return TeamBuff.format_stat_bonuses_text(bonuses)
	if str(effect.get("id", "")) == "stage_buff" and int(effect.get("potency", 0)) > 0:
		return tr("STATUS_STAGE_BUFF_DESC_FMT") % int(effect.get("potency", 10))
	return _resolve_localized_text(effect, "description_key", "description")


func _resolve_localized_text(effect: Dictionary, key_field: String, raw_field: String) -> String:
	var key_str: String = str(effect.get(key_field, ""))
	if not key_str.is_empty():
		return tr(key_str)
	return str(effect.get(raw_field, ""))


func _resolve_icon_texture(effect: Dictionary) -> Texture2D:
	var raw_icon: Variant = effect.get("icon", null)
	if raw_icon is Texture2D:
		return raw_icon as Texture2D
	var icon_path: String = str(effect.get("icon_path", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		return ResourceLoader.load(icon_path) as Texture2D
	return null


func _format_turns(effect: Dictionary) -> String:
	if bool(effect.get("is_permanent", false)):
		return tr("PARTY_STATUS_PERMANENT")
	var turns: int = int(effect.get("remaining_turns", effect.get("turns", 0)))
	if turns <= 0:
		return ""
	if turns == 1:
		return tr("PARTY_STATUS_TURN")
	return tr("PARTY_STATUS_TURNS") % turns


func _clear_list(container: VBoxContainer) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _copy_effects(effects: Array[Dictionary]) -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in effects:
		copy.append(entry.duplicate())
	return copy
