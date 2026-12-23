class_name CharacterRigData
extends RefCounted

## Defines modular 64x64 pixel-art animation frames and per-frame integer pixel anchors.

const CANVAS_NATIVE_SIZE: int = 64

enum AnimState {
	IDLE = 0,
	WALK = 1,
	ATTACK = 2,
}

const VISIBLE_SLOTS: Array[ItemEnums.EquipmentSlot] = [
	ItemEnums.EquipmentSlot.MAIN_HAND,
	ItemEnums.EquipmentSlot.HANDS,
	ItemEnums.EquipmentSlot.CHEST,
	ItemEnums.EquipmentSlot.LEGS,
	ItemEnums.EquipmentSlot.HEAD,
	ItemEnums.EquipmentSlot.OFF_HAND,
]

const BODY_OUTLINE: String = "res://assets/sprites/characters/chibi/base_outline.png"
const BODY_SKIN: String = "res://assets/sprites/characters/chibi/base_skin.png"
const BODY_EYES: String = "res://assets/sprites/characters/chibi/base_eyes.png"
const BODY_CLOTH: String = "res://assets/sprites/characters/chibi/base_cloth.png"


static func _make_anchors(
	main_hand: Vector2i = Vector2i.ZERO,
	body_outline: Vector2i = Vector2i.ZERO,
	body: Vector2i = Vector2i.ZERO,
	body_eyes: Vector2i = Vector2i.ZERO,
	body_cloth: Vector2i = Vector2i.ZERO,
	hair: Vector2i = Vector2i.ZERO,
	hands: Vector2i = Vector2i.ZERO,
	chest: Vector2i = Vector2i.ZERO,
	legs: Vector2i = Vector2i.ZERO,
	head: Vector2i = Vector2i.ZERO,
	off_hand: Vector2i = Vector2i.ZERO
) -> Dictionary:
	return {
		"main_hand": main_hand,
		"body_outline": body_outline,
		"body": body,
		"body_eyes": body_eyes,
		"body_cloth": body_cloth,
		"hair": hair,
		"hands": hands,
		"chest": chest,
		"legs": legs,
		"head": head,
		"off_hand": off_hand,
	}


static func _make_uniform_anchors(
	body_offset: Vector2i = Vector2i.ZERO,
	main_hand_offset: Vector2i = Vector2i.ZERO,
	off_hand_offset: Vector2i = Vector2i.ZERO
) -> Dictionary:
	return _make_anchors(
		main_hand_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		body_offset,
		off_hand_offset
	)


static func get_animation_frames(anim: AnimState) -> Array[Dictionary]:
	match anim:
		AnimState.WALK:
			return [
				{
					"duration": 0.18,
					"anchors": _make_uniform_anchors(),
				},
				{
					"duration": 0.18,
					"anchors": _make_uniform_anchors(Vector2i(0, -1), Vector2i(0, -1), Vector2i(0, -1)),
				},
			]
		AnimState.ATTACK:
			return [
				{
					"duration": 0.16,
					"anchors": _make_uniform_anchors(Vector2i.ZERO, Vector2i(-1, -1), Vector2i.ZERO),
				},
				{
					"duration": 0.18,
					"anchors": _make_uniform_anchors(Vector2i(1, 1), Vector2i(3, 1), Vector2i(0, 1)),
				},
				{
					"duration": 0.14,
					"anchors": _make_uniform_anchors(),
				},
			]
		_:
			return [
				{
					"duration": 0.55,
					"anchors": _make_uniform_anchors(),
				},
				{
					"duration": 0.55,
					"anchors": _make_uniform_anchors(Vector2i(0, 1), Vector2i(0, 1), Vector2i(0, 1)),
				},
			]
