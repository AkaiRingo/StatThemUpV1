class_name ClassVisualProfile
extends RefCounted

## Maps hero class IDs to base Chest/Legs pixel outfits overridden when gear is equipped.

const DEFAULT_CLASS_ID: String = "knight"
const KNOWN_CLASSES: Array[String] = ["knight", "mage", "ranger", "cleric"]

const _CLASS_OUTFIT_PATHS: Dictionary = {
	"knight": {
		ItemEnums.EquipmentSlot.CHEST: "res://assets/sprites/characters/class_knight_chest.png",
		ItemEnums.EquipmentSlot.LEGS: "res://assets/sprites/characters/class_knight_legs.png",
	},
	"mage": {
		ItemEnums.EquipmentSlot.CHEST: "res://assets/sprites/characters/class_mage_chest.png",
		ItemEnums.EquipmentSlot.LEGS: "res://assets/sprites/characters/class_mage_legs.png",
	},
	"ranger": {
		ItemEnums.EquipmentSlot.CHEST: "res://assets/sprites/characters/class_ranger_chest.png",
		ItemEnums.EquipmentSlot.LEGS: "res://assets/sprites/characters/class_ranger_legs.png",
	},
	"cleric": {
		ItemEnums.EquipmentSlot.CHEST: "res://assets/sprites/characters/class_cleric_chest.png",
		ItemEnums.EquipmentSlot.LEGS: "res://assets/sprites/characters/class_cleric_legs.png",
	},
}


static func normalize_class_id(class_id: String) -> String:
	var lowered: String = class_id.strip_edges().to_lower()
	if KNOWN_CLASSES.has(lowered):
		return lowered
	return DEFAULT_CLASS_ID


static func infer_class_from_legacy_sprite(sprite_path: String) -> String:
	var lowered: String = sprite_path.to_lower()
	for known: String in KNOWN_CLASSES:
		if lowered.contains(known):
			return known
	return DEFAULT_CLASS_ID


static func get_class_slot_texture_path(class_id: String, slot: ItemEnums.EquipmentSlot) -> String:
	var normalized: String = normalize_class_id(class_id)
	var slot_map: Dictionary = _CLASS_OUTFIT_PATHS.get(normalized, {}) as Dictionary
	return str(slot_map.get(slot, ""))
