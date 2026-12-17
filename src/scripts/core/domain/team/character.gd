class_name Character
extends RefCounted

## Hero domain entity holding identity, appearance, base class outfit, equipment, and progression.

signal visuals_changed()

const DEFAULT_SPRITE_PATH: String = "res://assets/sprites/hero_knight.png"

var id: String = ""
var display_name: String = ""
var sprite_path: String = DEFAULT_SPRITE_PATH
var base_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
var appearance: CharacterAppearance = null
var equipment_group: EquipmentGroup = null
var progression: ProgressionComponent = null


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = DEFAULT_SPRITE_PATH,
	p_available_stat_points: int = -1,
	p_base_class_id: String = "",
	p_appearance: CharacterAppearance = null,
	p_equipment_group: EquipmentGroup = null
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	display_name = p_display_name
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else DEFAULT_SPRITE_PATH
	if not p_base_class_id.is_empty():
		base_class_id = ClassVisualProfile.normalize_class_id(p_base_class_id)
	else:
		base_class_id = ClassVisualProfile.infer_class_from_legacy_sprite(sprite_path)
	appearance = p_appearance if p_appearance != null else CharacterAppearance.new()
	equipment_group = p_equipment_group if p_equipment_group != null else EquipmentGroup.new()
	progression = ProgressionComponent.new(p_experience, p_available_stat_points)
	_connect_visual_signals()


func set_appearance(new_appearance: CharacterAppearance) -> void:
	_disconnect_appearance_signal()
	appearance = new_appearance if new_appearance != null else CharacterAppearance.new()
	_connect_appearance_signal()
	visuals_changed.emit()


func set_equipment_group(new_group: EquipmentGroup) -> void:
	_disconnect_equipment_signal()
	equipment_group = new_group if new_group != null else EquipmentGroup.new()
	_connect_equipment_signal()
	visuals_changed.emit()


func get_sprite_texture() -> Texture2D:
	if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
		return ResourceLoader.load(sprite_path) as Texture2D
	if ResourceLoader.exists(DEFAULT_SPRITE_PATH):
		return ResourceLoader.load(DEFAULT_SPRITE_PATH) as Texture2D
	return null


func _connect_visual_signals() -> void:
	_connect_appearance_signal()
	_connect_equipment_signal()


func _connect_appearance_signal() -> void:
	if appearance != null and not appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.connect(_on_visuals_source_changed)


func _disconnect_appearance_signal() -> void:
	if appearance != null and appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.disconnect(_on_visuals_source_changed)


func _connect_equipment_signal() -> void:
	if equipment_group != null and not equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.connect(_on_visuals_source_changed)


func _disconnect_equipment_signal() -> void:
	if equipment_group != null and equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.disconnect(_on_visuals_source_changed)


func _on_visuals_source_changed() -> void:
	visuals_changed.emit()
