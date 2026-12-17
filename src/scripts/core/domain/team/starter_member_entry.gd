class_name StarterMemberEntry
extends Resource

## Resource entry configuring an initial Character and optional active slot for StarterTeamConfig.

@export var character_id: String = ""
@export var display_name: String = ""
@export_range(0, 999999999, 1) var experience: int = 0
@export_file("*.png") var sprite_path: String = Character.DEFAULT_SPRITE_PATH
@export var is_active: bool = false
@export_range(-1, 6, 1) var position: int = -1


func _init(
	p_character_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = Character.DEFAULT_SPRITE_PATH,
	p_is_active: bool = false,
	p_position: int = -1
) -> void:
	character_id = p_character_id
	display_name = p_display_name
	experience = maxi(0, p_experience)
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else Character.DEFAULT_SPRITE_PATH
	is_active = p_is_active
	position = p_position if p_is_active else -1
