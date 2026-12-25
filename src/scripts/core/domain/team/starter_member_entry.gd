class_name StarterMemberEntry
extends Resource

## Resource entry configuring an initial Character, appearance, class outfit, and starter gear.

@export var character_id: String = ""
@export var display_name: String = ""
@export_range(0, 999999999, 1) var experience: int = 0
@export_file("*.png") var sprite_path: String = Character.DEFAULT_SPRITE_PATH
@export var is_active: bool = false
@export_range(-1, 5, 1) var position: int = -1
@export var formation_position: Vector2 = Member.UNSET_FORMATION_POSITION
@export_enum("knight", "mage", "ranger", "cleric") var base_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
@export var skin_tone: CharacterAppearance.SkinTone = CharacterAppearance.SkinTone.FAIR
@export var hair_style: CharacterAppearance.HairStyle = CharacterAppearance.HairStyle.SHORT
@export var hair_color: CharacterAppearance.HairColor = CharacterAppearance.HairColor.BLONDE
@export var starter_equipment_ids: Array[String] = []
@export var rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export var starter_unlocked_skill_node_ids: Array[String] = []
@export var starter_equipped_active_skill_ids: Array[String] = []
@export var starter_equipped_passive_skill_ids: Array[String] = []


func _init(
	p_character_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = Character.DEFAULT_SPRITE_PATH,
	p_is_active: bool = false,
	p_position: int = -1,
	p_base_class_id: String = "",
	p_skin_tone: CharacterAppearance.SkinTone = CharacterAppearance.SkinTone.FAIR,
	p_hair_style: CharacterAppearance.HairStyle = CharacterAppearance.HairStyle.SHORT,
	p_hair_color: CharacterAppearance.HairColor = CharacterAppearance.HairColor.BLONDE,
	p_starter_equipment_ids: Array[String] = [],
	p_formation_position: Vector2 = Member.UNSET_FORMATION_POSITION,
	p_rarity_type: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
) -> void:
	character_id = p_character_id
	display_name = p_display_name
	experience = maxi(0, p_experience)
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else Character.DEFAULT_SPRITE_PATH
	is_active = p_is_active
	position = p_position if p_is_active else -1
	formation_position = p_formation_position
	base_class_id = p_base_class_id if not p_base_class_id.is_empty() else ClassVisualProfile.infer_class_from_legacy_sprite(sprite_path)
	skin_tone = p_skin_tone
	hair_style = p_hair_style
	hair_color = p_hair_color
	starter_equipment_ids = p_starter_equipment_ids.duplicate()
	rarity_type = p_rarity_type
