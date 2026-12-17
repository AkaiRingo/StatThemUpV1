class_name CharacterVisuals
extends Control

## Displays a Character's crisp nearest-filtered pixel-art portrait sprite.

@onready var _sprite_rect: TextureRect = %SpriteRect

var _character: Character = null


func init(character: Character) -> void:
	_character = character
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func get_character() -> Character:
	return _character


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_sprite_rect.texture = _character.get_sprite_texture() if _character != null else null
