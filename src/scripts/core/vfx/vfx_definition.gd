class_name VfxDefinition
extends RefCounted

## Metadata and compiled SpriteFrames resource for a pixelfx sprite sheet.

var id: String = ""
var effect_name: String = ""
var animation_name: StringName = &"default"
var sprite_frames: SpriteFrames = null
var fps: float = 24.0
var loop: bool = false
var frame_count: int = 0
var frame_size: Vector2i = Vector2i.ZERO
var pivot: Vector2 = Vector2.ZERO
var hit_times: PackedFloat32Array = PackedFloat32Array()
var freeze_times: PackedFloat32Array = PackedFloat32Array()


func get_sprite_offset(flip_h: bool = false) -> Vector2:
	var base: Vector2 = Vector2(frame_size) * 0.5 - pivot
	return Vector2(-base.x if flip_h else base.x, base.y)
