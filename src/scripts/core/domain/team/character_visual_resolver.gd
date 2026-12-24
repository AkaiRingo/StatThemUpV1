class_name CharacterVisualResolver
extends RefCounted

## Resolves ordered 11-layer Texture2D stacks, pixel anchors, and palette-swap specs for a Character.

const LAYER_ORDER: Array[String] = [
	"main_hand",
	"body_outline",
	"body",
	"body_eyes",
	"body_cloth",
	"hair",
	"legs",
	"hands",
	"chest",
	"head",
	"off_hand",
]

const _LAYER_TO_SLOT: Dictionary = {
	"main_hand": ItemEnums.EquipmentSlot.MAIN_HAND,
	"legs": ItemEnums.EquipmentSlot.LEGS,
	"hands": ItemEnums.EquipmentSlot.HANDS,
	"chest": ItemEnums.EquipmentSlot.CHEST,
	"head": ItemEnums.EquipmentSlot.HEAD,
	"off_hand": ItemEnums.EquipmentSlot.OFF_HAND,
}


static func resolve_layers(
	character: Character,
	anim: CharacterRigData.AnimState = CharacterRigData.AnimState.IDLE,
	frame_index: int = 0
) -> Array[Dictionary]:
	var frames: Array[Dictionary] = CharacterRigData.get_animation_frames(anim)
	var safe_idx: int = posmod(frame_index, frames.size()) if not frames.is_empty() else 0
	var frame: Dictionary = frames[safe_idx] if not frames.is_empty() else {}
	var anchors: Dictionary = frame.get("anchors", {}) as Dictionary

	if character == null:
		return _empty_layers(anchors)

	var appearance: CharacterAppearance = character.appearance if character.appearance != null else CharacterAppearance.new()
	var eq_group: EquipmentGroup = character.equipment_group if character.equipment_group != null else EquipmentGroup.new()
	var class_id: String = ClassVisualProfile.normalize_class_id(character.base_class_id)

	var head_visual: EquipmentVisual = _get_slot_equipment_visual(eq_group, ItemEnums.EquipmentSlot.HEAD)
	var hides_hair: bool = head_visual != null and head_visual.hides_hair
	var uses_equipment_hair: bool = head_visual != null and head_visual.uses_equipment_hair

	var layers: Array[Dictionary] = []
	for layer_id: String in LAYER_ORDER:
		var base_offset: Vector2i = anchors.get(layer_id, Vector2i.ZERO) as Vector2i
		var tex: Texture2D = null
		var final_offset: Vector2i = base_offset
		var palette_mode: String = "none"
		var src_ramp: Dictionary = {}
		var dst_ramp: Dictionary = {}

		if layer_id == "body_outline":
			tex = _load_texture(CharacterRigData.BODY_OUTLINE)
		elif layer_id == "body":
			tex = _load_texture(CharacterRigData.BODY_SKIN)
			palette_mode = "skin"
			src_ramp = CharacterAppearance.get_base_skin_ramp()
			dst_ramp = CharacterAppearance.get_skin_ramp(appearance.skin_tone)
		elif layer_id == "body_eyes":
			tex = _load_texture(CharacterRigData.BODY_EYES)
		elif layer_id == "body_cloth":
			tex = _load_texture(CharacterRigData.BODY_CLOTH)
		elif layer_id == "hair":
			if not hides_hair and appearance.hair_style != CharacterAppearance.HairStyle.NONE:
				var hair_path: String = (
					CharacterAppearance.get_equipment_hair_texture_path(appearance.hair_style)
					if uses_equipment_hair
					else CharacterAppearance.get_hair_texture_path(appearance.hair_style)
				)
				tex = _load_texture(hair_path)
				palette_mode = "hair"
				src_ramp = CharacterAppearance.get_base_hair_ramp()
				dst_ramp = CharacterAppearance.get_hair_ramp(appearance.hair_color)
		else:
			var slot: ItemEnums.EquipmentSlot = int(_LAYER_TO_SLOT[layer_id]) as ItemEnums.EquipmentSlot
			var eq_visual: EquipmentVisual = _get_slot_equipment_visual(eq_group, slot)
			if eq_visual != null and eq_visual.get_texture() != null:
				tex = eq_visual.get_texture()
				final_offset = base_offset + eq_visual.pixel_offset
			elif slot == ItemEnums.EquipmentSlot.CHEST or slot == ItemEnums.EquipmentSlot.LEGS:
				var class_path: String = ClassVisualProfile.get_class_slot_texture_path(class_id, slot)
				tex = _load_texture(class_path)

		layers.append({
			"id": layer_id,
			"texture": tex,
			"offset": final_offset,
			"palette_mode": palette_mode,
			"src_ramp": src_ramp,
			"dst_ramp": dst_ramp,
		})

	return layers


static func _get_slot_equipment_visual(
	eq_group: EquipmentGroup,
	slot: ItemEnums.EquipmentSlot
) -> EquipmentVisual:
	if eq_group == null or not CharacterRigData.VISIBLE_SLOTS.has(slot):
		return null
	var eq: Equipment = eq_group.get_by_slot(slot)
	if eq == null or not (eq.definition is EquipmentDefinition):
		return null
	return (eq.definition as EquipmentDefinition).get_visual()


static func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Texture2D


static func _empty_layers(anchors: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for layer_id: String in LAYER_ORDER:
		var base_offset: Vector2i = anchors.get(layer_id, Vector2i.ZERO) as Vector2i
		out.append({
			"id": layer_id,
			"texture": null,
			"offset": base_offset,
			"palette_mode": "none",
			"src_ramp": {},
			"dst_ramp": {},
		})
	return out
