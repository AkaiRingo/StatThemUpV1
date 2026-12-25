class_name ItemEnums
extends RefCounted

## Inventory and item domain enumerations with localization and display helpers.

enum ItemCategory {
	CONSUMABLE = 0,
	MATERIAL = 1,
	QUEST = 2,
	MISC = 3,
	ARMOR = 4,
	WEAPON = 5,
	RUNE = 6,
}

enum EquipmentSlot {
	HEAD = 0,
	CHEST = 1,
	LEGS = 2,
	MAIN_HAND = 3,
	HANDS = 4,
	OFF_HAND = 5,
	RING_LEFT = 6,
	NECKLACE = 7,
	RING_RIGHT = 8,
}

enum RarityType {
	COMMON = 1,
	UNCOMMON = 2,
	RARE = 3,
	EPIC = 4,
	LEGENDARY = 5,
	MYTHIC = 6,
}

enum SortProperty {
	NAME = 0,
	CATEGORY = 1,
	RARITY = 2,
}

enum SortDirection {
	ASCENDING = 0,
	DESCENDING = 1,
}

const FILTER_ALL: int = -1

const _RARITY_KEYS: Dictionary = {
	RarityType.COMMON: "RARITY_COMMON",
	RarityType.UNCOMMON: "RARITY_UNCOMMON",
	RarityType.RARE: "RARITY_RARE",
	RarityType.EPIC: "RARITY_EPIC",
	RarityType.LEGENDARY: "RARITY_LEGENDARY",
	RarityType.MYTHIC: "RARITY_MYTHIC",
}

const _SLOT_KEYS: Dictionary = {
	EquipmentSlot.HEAD: "SLOT_HEAD",
	EquipmentSlot.CHEST: "SLOT_CHEST",
	EquipmentSlot.LEGS: "SLOT_LEGS",
	EquipmentSlot.MAIN_HAND: "SLOT_MAIN_HAND",
	EquipmentSlot.HANDS: "SLOT_HANDS",
	EquipmentSlot.OFF_HAND: "SLOT_OFF_HAND",
	EquipmentSlot.RING_LEFT: "SLOT_RING_LEFT",
	EquipmentSlot.NECKLACE: "SLOT_NECKLACE",
	EquipmentSlot.RING_RIGHT: "SLOT_RING_RIGHT",
}

const _CATEGORY_KEYS: Dictionary = {
	ItemCategory.CONSUMABLE: "ITEM_CATEGORY_CONSUMABLE",
	ItemCategory.MATERIAL: "ITEM_CATEGORY_MATERIAL",
	ItemCategory.QUEST: "ITEM_CATEGORY_QUEST",
	ItemCategory.MISC: "ITEM_CATEGORY_MISC",
	ItemCategory.ARMOR: "ITEM_CATEGORY_ARMOR",
	ItemCategory.WEAPON: "ITEM_CATEGORY_WEAPON",
	ItemCategory.RUNE: "ITEM_CATEGORY_RUNE",
}

const _CATEGORY_ICON_PATHS: Dictionary = {
	FILTER_ALL: "res://assets/icons/icon_category_all.png",
	ItemCategory.WEAPON: "res://assets/icons/icon_category_weapon.png",
	ItemCategory.ARMOR: "res://assets/icons/icon_category_armor.png",
	ItemCategory.RUNE: "res://assets/icons/icon_category_rune.png",
	ItemCategory.CONSUMABLE: "res://assets/icons/icon_category_consumable.png",
	ItemCategory.MATERIAL: "res://assets/icons/icon_category_material.png",
	ItemCategory.QUEST: "res://assets/icons/icon_category_quest.png",
	ItemCategory.MISC: "res://assets/icons/icon_category_misc.png",
}

const _EQUIPMENT_SLOT_ICON_PATHS: Dictionary = {
	EquipmentSlot.HEAD: "res://assets/icons/icon_slot_head.png",
	EquipmentSlot.CHEST: "res://assets/icons/icon_slot_chest.png",
	EquipmentSlot.LEGS: "res://assets/icons/icon_slot_legs.png",
	EquipmentSlot.MAIN_HAND: "res://assets/icons/icon_slot_main_hand.png",
	EquipmentSlot.HANDS: "res://assets/icons/icon_slot_hands.png",
	EquipmentSlot.OFF_HAND: "res://assets/icons/icon_slot_off_hand.png",
	EquipmentSlot.RING_LEFT: "res://assets/icons/icon_slot_ring_left.png",
	EquipmentSlot.NECKLACE: "res://assets/icons/icon_slot_necklace.png",
	EquipmentSlot.RING_RIGHT: "res://assets/icons/icon_slot_ring_right.png",
}

const _SORT_PROPERTY_KEYS: Dictionary = {
	SortProperty.NAME: "SORT_NAME",
	SortProperty.CATEGORY: "SORT_CATEGORY",
	SortProperty.RARITY: "SORT_RARITY",
}

const _SORT_DIRECTION_KEYS: Dictionary = {
	SortDirection.ASCENDING: "SORT_ASC",
	SortDirection.DESCENDING: "SORT_DESC",
}


static func get_rarity_key(rarity_type: RarityType) -> String:
	return str(_RARITY_KEYS.get(rarity_type, "RARITY_COMMON"))


static func get_rarity_name(rarity_type: RarityType) -> String:
	return str(TranslationServer.translate(get_rarity_key(rarity_type)))


static func get_slot_key(slot: EquipmentSlot) -> String:
	return str(_SLOT_KEYS.get(slot, ""))


static func get_slot_name(slot: EquipmentSlot) -> String:
	var key: String = get_slot_key(slot)
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


static func get_category_key(category: ItemCategory) -> String:
	return str(_CATEGORY_KEYS.get(category, ""))


static func get_category_name(category: ItemCategory) -> String:
	var key: String = get_category_key(category)
	return str(TranslationServer.translate(key)) if not key.is_empty() else ""


static func get_category_icon_path(category_filter: int) -> String:
	return str(_CATEGORY_ICON_PATHS.get(category_filter, ""))


static func get_equipment_slot_icon_path(slot: EquipmentSlot) -> String:
	return str(_EQUIPMENT_SLOT_ICON_PATHS.get(slot, ""))


static func get_filter_label(category_filter: int) -> String:
	if category_filter == FILTER_ALL:
		return str(TranslationServer.translate("ITEM_CATEGORY_ALL"))
	return get_category_name(category_filter as ItemCategory)


static func all_categories() -> Array[ItemCategory]:
	return [
		ItemCategory.WEAPON,
		ItemCategory.ARMOR,
		ItemCategory.RUNE,
		ItemCategory.CONSUMABLE,
		ItemCategory.MATERIAL,
		ItemCategory.QUEST,
		ItemCategory.MISC,
	]


static func get_sort_property_key(prop: SortProperty) -> String:
	return str(_SORT_PROPERTY_KEYS.get(prop, "SORT_NAME"))


static func get_sort_direction_key(direction: SortDirection) -> String:
	return str(_SORT_DIRECTION_KEYS.get(direction, "SORT_ASC"))


static func all_equipment_slots() -> Array[EquipmentSlot]:
	return [
		EquipmentSlot.HEAD,
		EquipmentSlot.CHEST,
		EquipmentSlot.LEGS,
		EquipmentSlot.MAIN_HAND,
		EquipmentSlot.HANDS,
		EquipmentSlot.OFF_HAND,
		EquipmentSlot.RING_LEFT,
		EquipmentSlot.NECKLACE,
		EquipmentSlot.RING_RIGHT,
	]


static func all_rarity_types() -> Array[RarityType]:
	return [
		RarityType.COMMON,
		RarityType.UNCOMMON,
		RarityType.RARE,
		RarityType.EPIC,
		RarityType.LEGENDARY,
		RarityType.MYTHIC,
	]


static func all_sort_properties() -> Array[SortProperty]:
	return [
		SortProperty.NAME,
		SortProperty.CATEGORY,
		SortProperty.RARITY,
	]


static func all_sort_directions() -> Array[SortDirection]:
	return [
		SortDirection.ASCENDING,
		SortDirection.DESCENDING,
	]
