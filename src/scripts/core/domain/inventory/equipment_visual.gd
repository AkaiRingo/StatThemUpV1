class_name EquipmentVisual
extends Resource

## Visual overlay configuration for equippable gear rendered on a Character's modular layers.

@export var overlay_texture: Texture2D = null
@export var hides_hair: bool = false
@export var pixel_offset: Vector2i = Vector2i.ZERO
@export var uses_equipment_hair: bool = false


func _init(
	p_overlay_texture: Texture2D = null,
	p_hides_hair: bool = false,
	p_pixel_offset: Vector2i = Vector2i.ZERO,
	p_uses_equipment_hair: bool = false
) -> void:
	overlay_texture = p_overlay_texture
	hides_hair = p_hides_hair
	pixel_offset = p_pixel_offset
	uses_equipment_hair = p_uses_equipment_hair


func get_texture() -> Texture2D:
	return overlay_texture
