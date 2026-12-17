class_name Character
extends RefCounted

## Hero domain entity holding identity, portrait sprite path, and level progression.

const DEFAULT_SPRITE_PATH: String = "res://assets/sprites/hero_knight.png"

var id: String = ""
var display_name: String = ""
var sprite_path: String = DEFAULT_SPRITE_PATH
var progression: ProgressionComponent = null


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = DEFAULT_SPRITE_PATH,
	p_available_stat_points: int = -1
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	display_name = p_display_name
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else DEFAULT_SPRITE_PATH
	progression = ProgressionComponent.new(p_experience, p_available_stat_points)


func get_sprite_texture() -> Texture2D:
	if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
		return ResourceLoader.load(sprite_path) as Texture2D
	if ResourceLoader.exists(DEFAULT_SPRITE_PATH):
		return ResourceLoader.load(DEFAULT_SPRITE_PATH) as Texture2D
	return null
