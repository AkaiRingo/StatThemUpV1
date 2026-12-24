class_name MemberView
extends PanelContainer

## Hero card displayed inside TeamView showing level, pixel portrait, name, and active squad state.

signal clicked(member_view: MemberView, member: Member)

const ACTIVE_BG_COLOR: Color = Color(0.24, 0.20, 0.29, 1.0)
const ACTIVE_BORDER_COLOR: Color = Color(0.949, 0.788, 0.298, 1.0)
const ACTIVE_PORTRAIT_COLOR: Color = Color(0.32, 0.25, 0.20, 1.0)
const ACTIVE_BAR_COLOR: Color = Color(0.14, 0.12, 0.19, 1.0)
const ACTIVE_LEVEL_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)
const ACTIVE_CREST_MODULATE: Color = Color(1.0, 1.0, 1.0, 0.55)

const INACTIVE_BG_COLOR: Color = Color(0.15, 0.16, 0.23, 1.0)
const INACTIVE_BORDER_COLOR: Color = Color(0.275, 0.306, 0.412, 1.0)
const INACTIVE_PORTRAIT_COLOR: Color = Color(0.12, 0.13, 0.19, 1.0)
const INACTIVE_BAR_COLOR: Color = Color(0.11, 0.12, 0.17, 1.0)
const INACTIVE_LEVEL_COLOR: Color = Color(0.78, 0.82, 0.90, 1.0)
const INACTIVE_CREST_MODULATE: Color = Color(0.75, 0.78, 0.85, 0.38)

@onready var _card_panel: PanelContainer = %CardPanel
@onready var _level_bar: PanelContainer = %LevelBar
@onready var _level_prefix_label: Label = %LevelPrefix
@onready var _level_label: Label = %Level
@onready var _character_container: PanelContainer = %CharacterContainer
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _name_bar: PanelContainer = %NameBar
@onready var _name_label: Label = %Name
@onready var _texture_button: TextureButton = %TextureButton

var _data: Member = null
var _wobble_tween: Tween = null

var is_active: bool:
	get:
		return _data != null and _data.is_active

var display_name: String:
	get:
		if _data == null or _data.character == null:
			return ""
		return _data.character.display_name

var rarity_type: ItemEnums.RarityType:
	get:
		if _data == null or _data.character == null:
			return ItemEnums.RarityType.COMMON
		return _data.character.get_rarity_type()


func init(data: Member) -> void:
	_disconnect_member_signals()
	_data = data
	_connect_member_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Member if data is Member else null)


func get_member() -> Member:
	return _data


func get_class_crest_icon() -> TextureRect:
	return _class_crest_icon


func play_wobble() -> void:
	if not is_node_ready():
		return
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	_card_panel.rotation_degrees = 0.0
	var ft: FluentTween = FluentTween.new(self).transition(Tween.TRANS_SINE)
	var wobble_steps: Array[Callable] = [
		ft.rotate(_card_panel, 0.0, -6.0, 0.04),
		ft.rotate(_card_panel, -6.0, 5.0, 0.05),
		ft.rotate(_card_panel, 5.0, -3.0, 0.04),
		ft.rotate(_card_panel, -3.0, 0.0, 0.05),
	]
	_wobble_tween = ft.sequence(wobble_steps).on_complete(
		func() -> void:
			if _card_panel != null and is_instance_valid(_card_panel):
				_card_panel.rotation_degrees = 0.0
	).play()


func _ready() -> void:
	ButtonFeedback.attach(_texture_button, "ui_click", HapticsService.Preset.TAP)
	if not _texture_button.pressed.is_connected(_on_pressed):
		_texture_button.pressed.connect(_on_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	_wobble_tween = null
	if _texture_button != null and is_instance_valid(_texture_button) and _texture_button.pressed.is_connected(_on_pressed):
		_texture_button.pressed.disconnect(_on_pressed)
	_disconnect_member_signals()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _data == null or _data.character == null:
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		return
	var character: Character = _data.character
	_update_level_text()
	_name_label.text = character.display_name
	var crest_tex: Texture2D = _resolve_crest_texture(character)
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)
	_character_visuals.init(character)
	_apply_active_state_visuals()


func _resolve_crest_texture(character: Character) -> Texture2D:
	if character == null:
		return null
	if character.job != null:
		var tex: Texture2D = character.job.get_crest_icon_texture()
		if tex != null:
			return tex
	var crest_path: String = JobDefinition.get_crest_icon_path(character.base_class_id)
	if not crest_path.is_empty() and ResourceLoader.exists(crest_path):
		return ResourceLoader.load(crest_path) as Texture2D
	return null


func _update_level_text() -> void:
	if _data == null or _data.character == null or _data.character.progression == null:
		return
	_level_label.text = str(_data.character.progression.level)


func _apply_active_state_visuals() -> void:
	if _data == null:
		return
	var active: bool = _data.is_active

	var card_style: StyleBoxFlat = StyleBoxFlat.new()
	card_style.bg_color = ACTIVE_BG_COLOR if active else INACTIVE_BG_COLOR
	card_style.border_color = ACTIVE_BORDER_COLOR if active else INACTIVE_BORDER_COLOR
	card_style.border_width_left = 4
	card_style.border_width_top = 4
	card_style.border_width_right = 4
	card_style.border_width_bottom = 4
	card_style.corner_radius_top_left = 6
	card_style.corner_radius_top_right = 6
	card_style.corner_radius_bottom_left = 6
	card_style.corner_radius_bottom_right = 6
	_card_panel.add_theme_stylebox_override(&"panel", card_style)

	var rarity_obj: Rarity = _data.character.rarity if _data.character != null else null
	var rarity_color: Color = RarityColorMapper.map(rarity_obj, 1.0 if active else 0.78)
	var base_portrait_color: Color = ACTIVE_PORTRAIT_COLOR if active else INACTIVE_PORTRAIT_COLOR
	var portrait_style: StyleBoxFlat = StyleBoxFlat.new()
	portrait_style.bg_color = base_portrait_color.lerp(RarityColorMapper.map(rarity_obj, 1.0), 0.20 if active else 0.12)
	portrait_style.border_color = rarity_color
	portrait_style.border_width_left = 3
	portrait_style.border_width_top = 3
	portrait_style.border_width_right = 3
	portrait_style.border_width_bottom = 3
	_character_container.add_theme_stylebox_override(&"panel", portrait_style)

	var bar_style: StyleBoxFlat = StyleBoxFlat.new()
	bar_style.bg_color = ACTIVE_BAR_COLOR if active else INACTIVE_BAR_COLOR
	_level_bar.add_theme_stylebox_override(&"panel", bar_style)
	_name_bar.add_theme_stylebox_override(&"panel", bar_style)

	var lvl_color: Color = ACTIVE_LEVEL_COLOR if active else INACTIVE_LEVEL_COLOR
	_level_prefix_label.add_theme_color_override(&"font_color", lvl_color)
	_level_label.add_theme_color_override(&"font_color", lvl_color)
	_name_label.add_theme_color_override(&"font_color", RarityColorMapper.map(rarity_obj, 1.0 if active else 0.85))
	_character_visuals.modulate = Color.WHITE if active else Color(0.75, 0.78, 0.85, 0.85)
	_class_crest_icon.modulate = ACTIVE_CREST_MODULATE if active else INACTIVE_CREST_MODULATE


func _connect_member_signals() -> void:
	if _data == null:
		return
	if not _data.active_state_changed.is_connected(_on_active_state_changed):
		_data.active_state_changed.connect(_on_active_state_changed)
	if _data.character != null and _data.character.progression != null:
		if not _data.character.progression.level_up.is_connected(_on_level_up):
			_data.character.progression.level_up.connect(_on_level_up)


func _disconnect_member_signals() -> void:
	if _data == null:
		return
	if _data.active_state_changed.is_connected(_on_active_state_changed):
		_data.active_state_changed.disconnect(_on_active_state_changed)
	if _data.character != null and _data.character.progression != null:
		if _data.character.progression.level_up.is_connected(_on_level_up):
			_data.character.progression.level_up.disconnect(_on_level_up)


func _on_pressed() -> void:
	if _data == null:
		return
	clicked.emit(self, _data)


func _on_active_state_changed(_active_state: bool) -> void:
	_apply_active_state_visuals()


func _on_level_up() -> void:
	_update_level_text()
