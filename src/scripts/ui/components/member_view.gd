class_name MemberView
extends PanelContainer

## Hero card displayed inside TeamView and other hero grids showing an ornate rarity-themed
## metallic frame, glowing magic circle backdrop, pixel portrait, class crest, level plaque,
## uppercase name ribbon, and active squad state.

signal clicked(member_view: MemberView, member: Member)

const BACKDROP_SHADER: Shader = preload("res://assets/shaders/member_card_backdrop.gdshader")
const ACTIVE_CREST_MODULATE: Color = Color(1.0, 1.0, 1.0, 1.0)
const INACTIVE_CREST_MODULATE: Color = Color(0.75, 0.78, 0.85, 1.0)
const SIGIL_WOBBLE_START_SCALE: float = 0.85
const SIGIL_WOBBLE_FADE_DURATION: float = 0.22
const SIGIL_FADEOUT_END_SCALE: float = 0.85
const SIGIL_FADEOUT_DURATION: float = 0.18

@onready var _card_panel: PanelContainer = %CardPanel
@onready var _card_frame: MemberCardFrame = %CardFrame
@onready var _inner_trim: MemberCardFrame = %InnerTrim
@onready var _magic_circle_backdrop: ColorRect = %MagicCircleBackdrop
@onready var _level_bar: MemberCardPlaque = %LevelBar
@onready var _level_prefix_label: Label = %LevelPrefix
@onready var _level_label: Label = %Level
@onready var _character_container: PanelContainer = %CharacterContainer
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _hint_icon: TextureRect = %HintIcon
@onready var _name_bar: MemberCardPlaque = %NameBar
@onready var _name_label: Label = %Name
@onready var _texture_button: TextureButton = %TextureButton

var _data: Member = null
var _inventory_override: Inventory = null
var _connected_inventory: Inventory = null
var _has_stat_points_hint: bool = false
var _has_skill_points_hint: bool = false
var _equippable_empty_slot_count: int = 0
var _wobble_tween: Tween = null
var _sigil_tween: Tween = null
var _hints_enabled: bool = true
var _card_palette: MemberCardPalette = MemberCardPalette.for_rarity_type(ItemEnums.RarityType.COMMON, true)
var _backdrop_material: ShaderMaterial = null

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


func get_card_palette() -> MemberCardPalette:
	return _card_palette


func get_card_frame() -> MemberCardFrame:
	return _card_frame


func get_inner_trim() -> MemberCardFrame:
	return _inner_trim


func get_level_plaque() -> MemberCardPlaque:
	return _level_bar


func get_name_plaque() -> MemberCardPlaque:
	return _name_bar


func get_magic_circle_backdrop() -> ColorRect:
	return _magic_circle_backdrop


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory
	if is_node_ready():
		_connect_inventory_signal()
	_update_hint_badges()


func set_hints_enabled(enabled: bool) -> void:
	_hints_enabled = enabled
	if not _hints_enabled:
		_disconnect_inventory_signal()
		_update_hint_badges()
		return
	if is_node_ready():
		_connect_inventory_signal()
	_update_hint_badges()


func are_hints_enabled() -> bool:
	return _hints_enabled


func refresh_hints() -> void:
	_update_hint_badges()


func has_stat_points_hint() -> bool:
	return _has_stat_points_hint


func has_skill_points_hint() -> bool:
	return _has_skill_points_hint


func has_equipment_hint() -> bool:
	return _equippable_empty_slot_count > 0


func has_any_hint() -> bool:
	return _hint_icon != null and _hint_icon.visible


func get_hint_icon() -> TextureRect:
	return _hint_icon


func get_equippable_empty_slot_count() -> int:
	return _equippable_empty_slot_count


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

	if _backdrop_material != null and _card_palette != null and _card_palette.sigil_intensity > 0.001:
		var target_intensity: float = _card_palette.sigil_intensity
		_kill_sigil_tween()
		_set_sigil_intensity(0.0)
		_set_sigil_scale(SIGIL_WOBBLE_START_SCALE)
		_sigil_tween = create_tween().set_parallel(true)
		_sigil_tween.tween_method(_set_sigil_intensity, 0.0, target_intensity, SIGIL_WOBBLE_FADE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_sigil_tween.tween_method(_set_sigil_scale, SIGIL_WOBBLE_START_SCALE, 1.0, SIGIL_WOBBLE_FADE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func play_sigil_fade_out() -> void:
	if not is_node_ready() or _backdrop_material == null:
		return
	_kill_sigil_tween()
	var rarity_obj: Rarity = _data.character.rarity if (_data != null and _data.character != null) else null
	var active_pal: MemberCardPalette = MemberCardPalette.for_rarity(rarity_obj, true)
	_backdrop_material.set_shader_parameter(&"sigil_color", active_pal.sigil_color)
	_backdrop_material.set_shader_parameter(&"sigil_core_color", active_pal.sigil_core)
	_backdrop_material.set_shader_parameter(&"glow_color", active_pal.glow_color)
	_backdrop_material.set_shader_parameter(&"sigil_points", active_pal.sigil_points)
	_set_sigil_intensity(1.0)
	_set_sigil_scale(1.0)
	_sigil_tween = create_tween().set_parallel(true)
	_sigil_tween.tween_method(_set_sigil_intensity, 1.0, 0.0, SIGIL_FADEOUT_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sigil_tween.tween_method(_set_sigil_scale, 1.0, SIGIL_FADEOUT_END_SCALE, SIGIL_FADEOUT_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_sigil_tween.finished.connect(
		func() -> void:
			if is_instance_valid(self):
				_set_sigil_intensity(0.0)
				_set_sigil_scale(1.0)
	)


func _ready() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_magic_circle_backdrop.material = _backdrop_material
	if not _magic_circle_backdrop.resized.is_connected(_on_backdrop_resized):
		_magic_circle_backdrop.resized.connect(_on_backdrop_resized)
	_sync_backdrop_card_size()

	ButtonFeedback.attach(_texture_button, "ui_click", HapticsService.Preset.TAP)
	if not _texture_button.pressed.is_connected(_on_pressed):
		_texture_button.pressed.connect(_on_pressed)
	_connect_inventory_signal()
	_apply_data()


func _exit_tree() -> void:
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	_wobble_tween = null
	_kill_sigil_tween()
	if _magic_circle_backdrop != null and is_instance_valid(_magic_circle_backdrop) and _magic_circle_backdrop.resized.is_connected(_on_backdrop_resized):
		_magic_circle_backdrop.resized.disconnect(_on_backdrop_resized)
	if _texture_button != null and is_instance_valid(_texture_button) and _texture_button.pressed.is_connected(_on_pressed):
		_texture_button.pressed.disconnect(_on_pressed)
	_disconnect_member_signals()
	_disconnect_inventory_signal()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _data == null or _data.character == null:
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_apply_palette(MemberCardPalette.for_rarity(null, false))
		_update_hint_badges()
		return
	var character: Character = _data.character
	_update_level_text()
	_name_label.text = character.display_name.to_upper()
	var crest_tex: Texture2D = _resolve_crest_texture(character)
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)
	_character_visuals.init(character)
	_apply_active_state_visuals()
	_connect_inventory_signal()
	_update_hint_badges()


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
	var rarity_obj: Rarity = _data.character.rarity if _data.character != null else null
	var palette: MemberCardPalette = MemberCardPalette.for_rarity(rarity_obj, active)
	_apply_palette(palette)
	_character_visuals.modulate = Color.WHITE if active else Color(0.78, 0.81, 0.88, 0.90)
	_class_crest_icon.modulate = ACTIVE_CREST_MODULATE if active else INACTIVE_CREST_MODULATE


func _apply_palette(palette: MemberCardPalette) -> void:
	_card_palette = palette
	if _card_frame != null:
		_card_frame.set_palette(palette)
	if _inner_trim != null:
		_inner_trim.set_palette(palette)
	if _level_bar != null:
		_level_bar.set_palette(palette)
	if _name_bar != null:
		_name_bar.set_palette(palette)

	if _backdrop_material != null:
		_kill_sigil_tween()
		_backdrop_material.set_shader_parameter(&"bg_edge_color", palette.bg_edge)
		_backdrop_material.set_shader_parameter(&"bg_center_color", palette.bg_center)
		_backdrop_material.set_shader_parameter(&"sigil_color", palette.sigil_color)
		_backdrop_material.set_shader_parameter(&"sigil_core_color", palette.sigil_core)
		_backdrop_material.set_shader_parameter(&"glow_color", palette.glow_color)
		_backdrop_material.set_shader_parameter(&"sigil_intensity", palette.sigil_intensity)
		_backdrop_material.set_shader_parameter(&"sigil_scale", 1.0)
		_backdrop_material.set_shader_parameter(&"sigil_points", palette.sigil_points)
		_sync_backdrop_card_size()

	_apply_plaque_label_style(_level_prefix_label, palette)
	_apply_plaque_label_style(_level_label, palette)
	_apply_plaque_label_style(_name_label, palette)


func _apply_plaque_label_style(label: Label, palette: MemberCardPalette) -> void:
	if label == null:
		return
	label.add_theme_color_override(&"font_color", palette.plaque_text)
	label.add_theme_color_override(&"font_shadow_color", palette.plaque_text_shadow)
	label.add_theme_constant_override(&"shadow_offset_x", 0)
	label.add_theme_constant_override(&"shadow_offset_y", 1)
	label.add_theme_constant_override(&"outline_size", 0)


func _kill_sigil_tween() -> void:
	if _sigil_tween != null and _sigil_tween.is_valid():
		_sigil_tween.kill()
	_sigil_tween = null


func _set_sigil_intensity(value: float) -> void:
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter(&"sigil_intensity", value)


func _set_sigil_scale(value: float) -> void:
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter(&"sigil_scale", value)


func _sync_backdrop_card_size() -> void:
	if _backdrop_material == null or _magic_circle_backdrop == null:
		return
	var sz: Vector2 = _magic_circle_backdrop.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = Vector2(maxf(1.0, size.x - 24.0), maxf(1.0, size.y - 24.0))
	_backdrop_material.set_shader_parameter(&"card_size", sz)


func _update_hint_badges() -> void:
	if not is_node_ready():
		return
	if not _hints_enabled:
		_has_stat_points_hint = false
		_has_skill_points_hint = false
		_equippable_empty_slot_count = 0
		if _hint_icon != null:
			_hint_icon.visible = false
		return
	if _data == null or _data.character == null or not _data.is_active:
		_has_stat_points_hint = false
		_has_skill_points_hint = false
		_equippable_empty_slot_count = 0
		if _hint_icon != null:
			_hint_icon.visible = false
		return
	var character: Character = _data.character
	var pts: int = character.progression.available_stat_points if character.progression != null else 0
	_has_stat_points_hint = (pts > 0)
	_has_skill_points_hint = (character.get_available_skill_points() > 0)

	var empty_slot_counts: Dictionary = CharacterEquipmentController.get_equippable_empty_slot_counts(
		character,
		_resolve_inventory()
	)
	_equippable_empty_slot_count = empty_slot_counts.size()
	if _hint_icon != null:
		_hint_icon.visible = _has_stat_points_hint or _has_skill_points_hint or (_equippable_empty_slot_count > 0)


func _resolve_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_inventory() if gs != null else null


func _connect_inventory_signal() -> void:
	if not _hints_enabled:
		_disconnect_inventory_signal()
		return
	var inv: Inventory = _resolve_inventory()
	if inv == _connected_inventory:
		if _connected_inventory != null and is_instance_valid(_connected_inventory) and not _connected_inventory.changed.is_connected(_on_inventory_changed):
			_connected_inventory.changed.connect(_on_inventory_changed)
		return
	_disconnect_inventory_signal()
	_connected_inventory = inv
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and not _connected_inventory.changed.is_connected(_on_inventory_changed):
		_connected_inventory.changed.connect(_on_inventory_changed)


func _disconnect_inventory_signal() -> void:
	if _connected_inventory != null and is_instance_valid(_connected_inventory):
		if _connected_inventory.changed.is_connected(_on_inventory_changed):
			_connected_inventory.changed.disconnect(_on_inventory_changed)
	_connected_inventory = null


func _connect_member_signals() -> void:
	if _data == null:
		return
	if not _data.active_state_changed.is_connected(_on_active_state_changed):
		_data.active_state_changed.connect(_on_active_state_changed)
	if _data.character != null and is_instance_valid(_data.character):
		if not _data.character.changed.is_connected(_on_character_changed):
			_data.character.changed.connect(_on_character_changed)
		if _data.character.progression != null:
			if not _data.character.progression.level_up.is_connected(_on_level_up):
				_data.character.progression.level_up.connect(_on_level_up)
			if not _data.character.progression.stat_points_changed.is_connected(_on_stat_points_changed):
				_data.character.progression.stat_points_changed.connect(_on_stat_points_changed)


func _disconnect_member_signals() -> void:
	if _data == null or not is_instance_valid(_data):
		return
	if _data.active_state_changed.is_connected(_on_active_state_changed):
		_data.active_state_changed.disconnect(_on_active_state_changed)
	if _data.character != null and is_instance_valid(_data.character):
		if _data.character.changed.is_connected(_on_character_changed):
			_data.character.changed.disconnect(_on_character_changed)
		if _data.character.progression != null:
			if _data.character.progression.level_up.is_connected(_on_level_up):
				_data.character.progression.level_up.disconnect(_on_level_up)
			if _data.character.progression.stat_points_changed.is_connected(_on_stat_points_changed):
				_data.character.progression.stat_points_changed.disconnect(_on_stat_points_changed)


func _on_pressed() -> void:
	if _data == null:
		return
	clicked.emit(self, _data)


func _on_backdrop_resized() -> void:
	_sync_backdrop_card_size()


func _on_active_state_changed(_active_state: bool) -> void:
	_apply_active_state_visuals()
	_update_hint_badges()


func _on_level_up() -> void:
	_update_level_text()
	_update_hint_badges()


func _on_stat_points_changed() -> void:
	_update_hint_badges()


func _on_character_changed() -> void:
	if _data != null and _data.character != null and is_node_ready():
		_name_label.text = _data.character.display_name.to_upper()
		_update_level_text()
		_apply_active_state_visuals()
	_update_hint_badges()


func _on_inventory_changed() -> void:
	_update_hint_badges()
