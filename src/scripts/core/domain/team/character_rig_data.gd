class_name CharacterRigData
extends RefCounted

## Defines modular 40x40 pixel-art animation frames and per-frame integer pixel anchors.

const CANVAS_NATIVE_SIZE: int = 40

enum AnimState {
	IDLE = 0,
	WALK = 1,
	ATTACK = 2,
}

const VISIBLE_SLOTS: Array[ItemEnums.EquipmentSlot] = [
	ItemEnums.EquipmentSlot.OFF_HAND,
	ItemEnums.EquipmentSlot.LEGS,
	ItemEnums.EquipmentSlot.CHEST,
	ItemEnums.EquipmentSlot.HEAD,
	ItemEnums.EquipmentSlot.MAIN_HAND,
]

const BODY_IDLE_0: String = "res://assets/sprites/characters/base_idle_0.png"
const BODY_IDLE_1: String = "res://assets/sprites/characters/base_idle_1.png"
const BODY_WALK_0: String = "res://assets/sprites/characters/base_walk_0.png"
const BODY_WALK_1: String = "res://assets/sprites/characters/base_walk_1.png"
const BODY_HAND: String = "res://assets/sprites/characters/base_hand.png"


static func _make_anchors(
	off_hand: Vector2i = Vector2i.ZERO,
	body: Vector2i = Vector2i.ZERO,
	hair: Vector2i = Vector2i.ZERO,
	legs: Vector2i = Vector2i.ZERO,
	chest: Vector2i = Vector2i.ZERO,
	head: Vector2i = Vector2i.ZERO,
	main_hand: Vector2i = Vector2i.ZERO,
	hand: Vector2i = Vector2i.ZERO
) -> Dictionary:
	return {
		"off_hand": off_hand,
		"body": body,
		"hair": hair,
		"legs": legs,
		"chest": chest,
		"head": head,
		"main_hand": main_hand,
		"hand": hand,
	}


static func get_animation_frames(anim: AnimState) -> Array[Dictionary]:
	match anim:
		AnimState.WALK:
			return [
				{
					"body_texture_path": BODY_WALK_0,
					"duration": 0.18,
					"anchors": _make_anchors(),
				},
				{
					"body_texture_path": BODY_WALK_1,
					"duration": 0.18,
					"anchors": _make_anchors(
						Vector2i(0, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i(0, 1),
						Vector2i(0, 1),
						Vector2i(0, 1)
					),
				},
			]
		AnimState.ATTACK:
			return [
				{
					"body_texture_path": BODY_IDLE_0,
					"duration": 0.16,
					"anchors": _make_anchors(),
				},
				{
					"body_texture_path": BODY_IDLE_1,
					"duration": 0.18,
					"anchors": _make_anchors(
						Vector2i(-1, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i(0, 1),
						Vector2i(2, 1),
						Vector2i(2, 1)
					),
				},
				{
					"body_texture_path": BODY_IDLE_0,
					"duration": 0.14,
					"anchors": _make_anchors(),
				},
			]
		_:
			return [
				{
					"body_texture_path": BODY_IDLE_0,
					"duration": 0.55,
					"anchors": _make_anchors(),
				},
				{
					"body_texture_path": BODY_IDLE_1,
					"duration": 0.55,
					"anchors": _make_anchors(
						Vector2i(0, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i.ZERO,
						Vector2i(0, 1),
						Vector2i(0, 1),
						Vector2i(0, 1),
						Vector2i(0, 1)
					),
				},
			]
