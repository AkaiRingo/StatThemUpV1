extends GutTest

## Unit & integration tests for the 64x64 modular paper-doll CharacterVisuals system:
## EquipmentGroup, CharacterAppearance, ClassVisualProfile, CharacterVisualResolver,
## CharacterVisuals node rendering/animation/shader isolation, and SQLite v4 persistence.

const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")
const IRON_HELM_PATH: String = "res://data/items/eq_iron_helm.tres"
const STARTER_TEAM_PATH: String = "res://data/starter_team.tres"
const TEST_DB: String = "user://test_character_visuals_unit.db"


func before_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)


func after_each() -> void:
	DatabaseService.remove_database_files(TEST_DB)


func _make_test_registry() -> Dictionary:
	var catalog: ItemCatalog = ItemRegistry.load_default_catalog()
	var registry: ItemRegistry = ItemRegistry.from_catalog(catalog)
	var rarity_profile: RarityProfile = registry.get_all_rarities_profile()
	var rare: Rarity = registry.get_rarity(ItemEnums.RarityType.RARE)

	var closed_helm_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_helm.png") as Texture2D
	var plate_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_chest.png") as Texture2D
	var greaves_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_feet.png") as Texture2D
	var sword_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_sword.png") as Texture2D
	var shield_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/chibi/viking_shield.png") as Texture2D

	var closed_helm_def: ArmorDefinition = ArmorDefinition.new(
		"eq_closed_helm",
		"Closed Helm",
		"Full-coverage helmet hiding hair",
		1,
		30,
		80,
		null,
		{StatEnums.Type.P_DEFENSE: 8},
		ItemEnums.EquipmentSlot.HEAD,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(closed_helm_tex, true)
	)
	var plate_def: ArmorDefinition = ArmorDefinition.new(
		"eq_plate_chest",
		"Steel Plate",
		"Heavy chestplate",
		1,
		80,
		200,
		null,
		{StatEnums.Type.P_DEFENSE: 18},
		ItemEnums.EquipmentSlot.CHEST,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(plate_tex, false)
	)
	var greaves_def: ArmorDefinition = ArmorDefinition.new(
		"eq_plate_greaves",
		"Steel Greaves",
		"Heavy greaves",
		1,
		60,
		150,
		null,
		{StatEnums.Type.P_DEFENSE: 12},
		ItemEnums.EquipmentSlot.LEGS,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(greaves_tex, false)
	)
	var sword_def: EquipmentDefinition = EquipmentDefinition.new(
		"eq_broadsword",
		"Broadsword",
		"Steel sword",
		1,
		ItemEnums.ItemCategory.WEAPON,
		75,
		180,
		null,
		{StatEnums.Type.P_DAMAGE: 15},
		ItemEnums.EquipmentSlot.MAIN_HAND,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(sword_tex, false, Vector2i(1, -1))
	)
	var shield_def: ArmorDefinition = ArmorDefinition.new(
		"eq_heater_shield",
		"Heater Shield",
		"Steel shield",
		1,
		55,
		140,
		null,
		{StatEnums.Type.P_DEFENSE: 14},
		ItemEnums.EquipmentSlot.OFF_HAND,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(shield_tex, false)
	)
	var ring_def: ArmorDefinition = ArmorDefinition.new(
		"eq_power_ring",
		"Power Ring",
		"Ring without character overlay",
		1,
		40,
		100,
		null,
		{StatEnums.Type.MAX_HEALTH: 25},
		ItemEnums.EquipmentSlot.RING_LEFT,
		"",
		rarity_profile,
		null,
		null
	)

	registry.register_definition(closed_helm_def)
	registry.register_definition(plate_def)
	registry.register_definition(greaves_def)
	registry.register_definition(sword_def)
	registry.register_definition(shield_def)
	registry.register_definition(ring_def)

	return {
		"registry": registry,
		"rarity": rare,
		"helm_def": registry.get_definition("eq_iron_helm") as ArmorDefinition,
		"closed_helm_def": closed_helm_def,
		"viking_helm_def": registry.get_definition("eq_viking_helm") as ArmorDefinition,
		"viking_chest_def": registry.get_definition("eq_viking_chest") as ArmorDefinition,
		"viking_hands_def": registry.get_definition("eq_viking_hands") as ArmorDefinition,
		"viking_feet_def": registry.get_definition("eq_viking_feet") as ArmorDefinition,
		"viking_sword_def": registry.get_definition("eq_viking_sword") as EquipmentDefinition,
		"viking_shield_def": registry.get_definition("eq_viking_shield") as ArmorDefinition,
		"mage_helm_def": registry.get_definition("eq_mage_helm") as ArmorDefinition,
		"mage_chest_def": registry.get_definition("eq_mage_chest") as ArmorDefinition,
		"mage_hands_def": registry.get_definition("eq_mage_hands") as ArmorDefinition,
		"mage_feet_def": registry.get_definition("eq_mage_feet") as ArmorDefinition,
		"priest_helm_def": registry.get_definition("eq_priest_helm") as ArmorDefinition,
		"priest_chest_def": registry.get_definition("eq_priest_chest") as ArmorDefinition,
		"priest_hands_def": registry.get_definition("eq_priest_hands") as ArmorDefinition,
		"priest_feet_def": registry.get_definition("eq_priest_feet") as ArmorDefinition,
		"ranger_helm_def": registry.get_definition("eq_ranger_helm") as ArmorDefinition,
		"ranger_chest_def": registry.get_definition("eq_ranger_chest") as ArmorDefinition,
		"ranger_hands_def": registry.get_definition("eq_ranger_hands") as ArmorDefinition,
		"ranger_feet_def": registry.get_definition("eq_ranger_feet") as ArmorDefinition,
		"plate_def": plate_def,
		"greaves_def": greaves_def,
		"sword_def": sword_def,
		"shield_def": shield_def,
		"ring_def": ring_def,
	}


func test_equipment_group_swap_dequip_stats_and_signals() -> void:
	var data: Dictionary = _make_test_registry()
	var rare: Rarity = data["rarity"] as Rarity
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var closed_helm_def: ArmorDefinition = data["closed_helm_def"] as ArmorDefinition
	var plate_def: ArmorDefinition = data["plate_def"] as ArmorDefinition

	var group: EquipmentGroup = EquipmentGroup.new()
	watch_signals(group)

	var helm: Armor = Armor.new(helm_def, rare, null, "eq_helm_1")
	var prev: Equipment = group.swap_or_add_equipment(helm)
	assert_null(prev)
	assert_eq(group.equipment.size(), 1)
	assert_eq(group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), helm)
	assert_signal_emitted(group, "equipment_added")
	assert_signal_emitted(group, "changed")

	var plate: Armor = Armor.new(plate_def, rare, null, "eq_plate_1")
	group.swap_or_add_equipment(plate)
	assert_eq(group.equipment.size(), 2)
	assert_gt(group.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), 0)

	# Swapping HEAD item replaces existing helm and emits removed + added
	var closed_helm: Armor = Armor.new(closed_helm_def, rare, null, "eq_closed_1")
	var replaced: Equipment = group.swap_or_add_equipment(closed_helm)
	assert_eq(replaced, helm)
	assert_eq(group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), closed_helm)
	assert_eq(group.equipment.size(), 2)
	assert_signal_emitted(group, "equipment_removed")

	# Dequip returns removed item and drops stat contribution
	var def_before_dequip: int = group.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value()
	var removed_plate: Equipment = group.dequip_by_slot(ItemEnums.EquipmentSlot.CHEST)
	assert_eq(removed_plate, plate)
	assert_null(group.get_by_slot(ItemEnums.EquipmentSlot.CHEST))
	assert_lt(group.get_total_stats().get_by_type(StatEnums.Type.P_DEFENSE).get_value(), def_before_dequip)


func test_character_appearance_ramps_serialization_and_signals() -> void:
	assert_eq(CharacterAppearance.HairColor.size(), 3)
	var app: CharacterAppearance = CharacterAppearance.new(
		CharacterAppearance.SkinTone.BRONZE,
		CharacterAppearance.HairStyle.SPIKY,
		CharacterAppearance.HairColor.BROWN
	)
	watch_signals(app)

	assert_eq(app.get_skin_ramp(app.skin_tone)["highlight"], Color("#d1996e"))
	assert_eq(app.get_skin_ramp(app.skin_tone)["light"], Color("#be7e52"))
	assert_eq(app.get_hair_ramp(app.hair_color)["mid"], Color("#7d4930"))
	assert_eq(app.get_hair_ramp(app.hair_color)["outline"], Color("#3b2016"))
	assert_eq(
		CharacterAppearance.get_hair_texture_path(CharacterAppearance.HairStyle.SPIKY),
		"res://assets/sprites/characters/chibi/hair_01.png"
	)
	assert_eq(
		CharacterAppearance.get_equipment_hair_texture_path(CharacterAppearance.HairStyle.SPIKY),
		"res://assets/sprites/characters/chibi/hair_equipment.png"
	)
	assert_eq(
		CharacterAppearance.get_equipment_hair_texture_path(CharacterAppearance.HairStyle.NONE),
		""
	)

	var restored: CharacterAppearance = CharacterAppearance.from_dict(app.to_dict())
	assert_eq(restored.skin_tone, CharacterAppearance.SkinTone.BRONZE)
	assert_eq(restored.hair_style, CharacterAppearance.HairStyle.SPIKY)
	assert_eq(restored.hair_color, CharacterAppearance.HairColor.BROWN)

	var legacy_clamped: CharacterAppearance = CharacterAppearance.from_dict({
		"skin_tone": 0,
		"hair_style": 1,
		"hair_color": 6,
	})
	assert_eq(legacy_clamped.hair_color, CharacterAppearance.HairColor.BLACK)

	app.hair_color = CharacterAppearance.HairColor.BLACK
	assert_signal_emitted(app, "changed")


func test_resolver_class_outfits_equipment_overrides_and_hair_hiding() -> void:
	var data: Dictionary = _make_test_registry()
	var rare: Rarity = data["rarity"] as Rarity
	var closed_helm_def: ArmorDefinition = data["closed_helm_def"] as ArmorDefinition
	var viking_helm_def: ArmorDefinition = data["viking_helm_def"] as ArmorDefinition
	var viking_chest_def: ArmorDefinition = data["viking_chest_def"] as ArmorDefinition
	var viking_hands_def: ArmorDefinition = data["viking_hands_def"] as ArmorDefinition
	var viking_feet_def: ArmorDefinition = data["viking_feet_def"] as ArmorDefinition
	var viking_shield_def: ArmorDefinition = data["viking_shield_def"] as ArmorDefinition
	var mage_helm_def: ArmorDefinition = data["mage_helm_def"] as ArmorDefinition
	var mage_chest_def: ArmorDefinition = data["mage_chest_def"] as ArmorDefinition
	var mage_hands_def: ArmorDefinition = data["mage_hands_def"] as ArmorDefinition
	var mage_feet_def: ArmorDefinition = data["mage_feet_def"] as ArmorDefinition
	var priest_helm_def: ArmorDefinition = data["priest_helm_def"] as ArmorDefinition
	var priest_chest_def: ArmorDefinition = data["priest_chest_def"] as ArmorDefinition
	var priest_hands_def: ArmorDefinition = data["priest_hands_def"] as ArmorDefinition
	var priest_feet_def: ArmorDefinition = data["priest_feet_def"] as ArmorDefinition
	var ranger_helm_def: ArmorDefinition = data["ranger_helm_def"] as ArmorDefinition
	var ranger_chest_def: ArmorDefinition = data["ranger_chest_def"] as ArmorDefinition
	var ranger_hands_def: ArmorDefinition = data["ranger_hands_def"] as ArmorDefinition
	var ranger_feet_def: ArmorDefinition = data["ranger_feet_def"] as ArmorDefinition
	var sword_def: EquipmentDefinition = data["sword_def"] as EquipmentDefinition
	var ring_def: ArmorDefinition = data["ring_def"] as ArmorDefinition

	# Verify visible slots place LEGS before HANDS and CHEST in canonical render order and exclude jewelry
	assert_eq(
		CharacterRigData.VISIBLE_SLOTS,
		[
			ItemEnums.EquipmentSlot.MAIN_HAND,
			ItemEnums.EquipmentSlot.LEGS,
			ItemEnums.EquipmentSlot.HANDS,
			ItemEnums.EquipmentSlot.CHEST,
			ItemEnums.EquipmentSlot.HEAD,
			ItemEnums.EquipmentSlot.OFF_HAND,
		]
	)
	assert_eq(CharacterRigData.CANVAS_NATIVE_SIZE, 64)
	assert_eq(
		CharacterVisualResolver.LAYER_ORDER,
		[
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
	)

	var appearance: CharacterAppearance = CharacterAppearance.new(
		CharacterAppearance.SkinTone.WARM,
		CharacterAppearance.HairStyle.BOB,
		CharacterAppearance.HairColor.BROWN
	)
	var character: Character = Character.new("c_vis", "Lia", 500, "", -1, "mage", appearance)

	# Without gear: 64x64 base body layers + hair_01; no legacy 40x40 class chest/legs overlays
	var map_naked: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_naked["body_outline"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/base_outline.png")
	assert_eq((map_naked["body"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/base_skin.png")
	assert_eq((map_naked["body_eyes"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/base_eyes.png")
	assert_eq((map_naked["body_cloth"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/base_cloth.png")
	assert_eq((map_naked["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_01.png")
	assert_eq(map_naked["body"]["palette_mode"], "skin")
	assert_eq(map_naked["body_outline"]["palette_mode"], "none")
	assert_eq(map_naked["body_eyes"]["palette_mode"], "none")
	assert_eq(map_naked["body_cloth"]["palette_mode"], "none")
	assert_eq(map_naked["hair"]["palette_mode"], "hair")
	assert_null(map_naked["hands"]["texture"])
	assert_null(map_naked["chest"]["texture"])
	assert_null(map_naked["legs"]["texture"])
	assert_null(map_naked["head"]["texture"])
	assert_null(map_naked["main_hand"]["texture"])
	assert_null(map_naked["off_hand"]["texture"])

	# Equip Viking Helm (uses_equipment_hair = true, hides_hair = false) + Power Ring (non-visual) -> switches to hair_equipment
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_helm_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(ring_def, rare))
	var map_viking_helm: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_viking_helm["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_helm.png")
	assert_eq((map_viking_helm["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")

	# HairStyle.NONE hides hair even when uses_equipment_hair = true
	character.appearance.hair_style = CharacterAppearance.HairStyle.NONE
	var map_bald: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_null(map_bald["hair"]["texture"])
	character.appearance.hair_style = CharacterAppearance.HairStyle.BOB

	# Equip full Viking set + offset broadsword
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_chest_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_hands_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_feet_def, rare))
	character.equipment_group.swap_or_add_equipment(Equipment.new(sword_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_shield_def, rare))

	var map_geared_f0: Dictionary = _layers_by_id(
		CharacterVisualResolver.resolve_layers(character, CharacterRigData.AnimState.IDLE, 0)
	)
	assert_eq((map_geared_f0["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_helm.png")
	assert_eq((map_geared_f0["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq((map_geared_f0["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_chest.png")
	assert_eq((map_geared_f0["hands"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_hands.png")
	assert_eq((map_geared_f0["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_feet.png")
	assert_eq((map_geared_f0["main_hand"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_sword.png")
	assert_eq((map_geared_f0["off_hand"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/viking_shield.png")
	assert_eq(map_geared_f0["main_hand"]["offset"], Vector2i(1, -1))

	# Closed helm with hides_hair=true hides hair completely
	character.equipment_group.swap_or_add_equipment(Armor.new(closed_helm_def, rare))
	var map_closed: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_null(map_closed["hair"]["texture"], "Helmet with hides_hair=true must hide hair.")

	# Restore Viking helm and verify IDLE frame 1 uniform bob & ATTACK frame 1 thrust offsets
	character.equipment_group.swap_or_add_equipment(Armor.new(viking_helm_def, rare))
	var map_idle_f1: Dictionary = _layers_by_id(
		CharacterVisualResolver.resolve_layers(character, CharacterRigData.AnimState.IDLE, 1)
	)
	for id_name: String in ["body_outline", "body", "body_eyes", "body_cloth", "hair", "hands", "chest", "legs", "head", "off_hand"]:
		assert_eq(map_idle_f1[id_name]["offset"], Vector2i(0, 1))
	assert_eq(map_idle_f1["main_hand"]["offset"], Vector2i(1, 0))

	var map_atk_f1: Dictionary = _layers_by_id(
		CharacterVisualResolver.resolve_layers(character, CharacterRigData.AnimState.ATTACK, 1)
	)
	for id_name: String in ["body_outline", "body", "body_eyes", "body_cloth", "hair", "hands", "chest", "legs", "head"]:
		assert_eq(map_atk_f1[id_name]["offset"], Vector2i(1, 1))
	assert_eq(map_atk_f1["main_hand"]["offset"], Vector2i(4, 0))
	assert_eq(map_atk_f1["off_hand"]["offset"], Vector2i(0, 1))

	# Equip full Mage set and verify resolved layers (mage hood uses equipment hair)
	character.equipment_group.swap_or_add_equipment(Armor.new(mage_helm_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(mage_chest_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(mage_hands_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(mage_feet_def, rare))
	var map_mage: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_mage["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/mage_helm.png")
	assert_eq((map_mage["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq((map_mage["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/mage_chest.png")
	assert_eq((map_mage["hands"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/mage_hands.png")
	assert_eq((map_mage["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/mage_feet.png")

	# Equip full Priest set and verify resolved layers (priest hood uses equipment hair)
	character.equipment_group.swap_or_add_equipment(Armor.new(priest_helm_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(priest_chest_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(priest_hands_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(priest_feet_def, rare))
	var map_priest: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_priest["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/priest_helm.png")
	assert_eq((map_priest["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq((map_priest["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/priest_chest.png")
	assert_eq((map_priest["hands"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/priest_hands.png")
	assert_eq((map_priest["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/priest_feet.png")

	# Equip full Ranger set and verify resolved layers (ranger hood uses equipment hair)
	character.equipment_group.swap_or_add_equipment(Armor.new(ranger_helm_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(ranger_chest_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(ranger_hands_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(ranger_feet_def, rare))
	var map_ranger: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_ranger["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/ranger_helm.png")
	assert_eq((map_ranger["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq((map_ranger["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/ranger_chest.png")
	assert_eq((map_ranger["hands"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/ranger_hands.png")
	assert_eq((map_ranger["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/chibi/ranger_feet.png")


func test_character_visuals_node_live_updates_pixel_anchors_shader_isolation_and_cleanup() -> void:
	var data: Dictionary = _make_test_registry()
	var rare: Rarity = data["rarity"] as Rarity
	var viking_helm_def: ArmorDefinition = data["viking_helm_def"] as ArmorDefinition
	var viking_chest_def: ArmorDefinition = data["viking_chest_def"] as ArmorDefinition
	var viking_hands_def: ArmorDefinition = data["viking_hands_def"] as ArmorDefinition
	var viking_feet_def: ArmorDefinition = data["viking_feet_def"] as ArmorDefinition
	var viking_sword_def: EquipmentDefinition = data["viking_sword_def"] as EquipmentDefinition
	var viking_shield_def: ArmorDefinition = data["viking_shield_def"] as ArmorDefinition
	var mage_helm_def: ArmorDefinition = data["mage_helm_def"] as ArmorDefinition
	var mage_chest_def: ArmorDefinition = data["mage_chest_def"] as ArmorDefinition
	var mage_hands_def: ArmorDefinition = data["mage_hands_def"] as ArmorDefinition
	var mage_feet_def: ArmorDefinition = data["mage_feet_def"] as ArmorDefinition
	var priest_helm_def: ArmorDefinition = data["priest_helm_def"] as ArmorDefinition
	var priest_chest_def: ArmorDefinition = data["priest_chest_def"] as ArmorDefinition
	var priest_hands_def: ArmorDefinition = data["priest_hands_def"] as ArmorDefinition
	var priest_feet_def: ArmorDefinition = data["priest_feet_def"] as ArmorDefinition
	var ranger_helm_def: ArmorDefinition = data["ranger_helm_def"] as ArmorDefinition
	var ranger_chest_def: ArmorDefinition = data["ranger_chest_def"] as ArmorDefinition
	var ranger_hands_def: ArmorDefinition = data["ranger_hands_def"] as ArmorDefinition
	var ranger_feet_def: ArmorDefinition = data["ranger_feet_def"] as ArmorDefinition
	var closed_helm_def: ArmorDefinition = data["closed_helm_def"] as ArmorDefinition

	var char_a: Character = Character.new(
		"c_a",
		"HeroA",
		0,
		"",
		-1,
		"ranger",
		CharacterAppearance.new(CharacterAppearance.SkinTone.DEEP, CharacterAppearance.HairStyle.SHORT, CharacterAppearance.HairColor.BLACK)
	)
	var char_b: Character = Character.new(
		"c_b",
		"HeroB",
		0,
		"",
		-1,
		"cleric",
		CharacterAppearance.new(CharacterAppearance.SkinTone.FAIR, CharacterAppearance.HairStyle.LONG, CharacterAppearance.HairColor.BLONDE)
	)

	var host_a: Control = Control.new()
	host_a.custom_minimum_size = Vector2(128, 128)
	host_a.size = Vector2(128, 128)
	add_child_autofree(host_a)

	var vis_a: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	vis_a.auto_play = false
	vis_a.init(char_a)
	host_a.add_child(vis_a)

	var host_b: Control = Control.new()
	host_b.custom_minimum_size = Vector2(128, 128)
	host_b.size = Vector2(128, 128)
	add_child_autofree(host_b)

	var vis_b: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	vis_b.auto_play = false
	vis_b.init(char_b)
	host_b.add_child(vis_b)
	await get_tree().process_frame

	# ShaderMaterial instances must be isolated per CharacterVisuals, only on skin & hair layers
	var mat_a: ShaderMaterial = vis_a.get_node("%BodyLayer").material as ShaderMaterial
	var mat_a_hair: ShaderMaterial = vis_a.get_node("%HairLayer").material as ShaderMaterial
	var mat_b: ShaderMaterial = vis_b.get_node("%BodyLayer").material as ShaderMaterial
	var mat_b_hair: ShaderMaterial = vis_b.get_node("%HairLayer").material as ShaderMaterial
	assert_not_null(mat_a)
	assert_not_null(mat_a_hair)
	assert_not_null(mat_b)
	assert_ne(mat_a, mat_b)
	assert_null(vis_a.get_node("%BodyOutlineLayer").material)
	assert_null(vis_a.get_node("%BodyEyesLayer").material)
	assert_null(vis_a.get_node("%BodyClothLayer").material)
	assert_null(vis_a.get_node("%HandsLayer").material)

	assert_true(bool(mat_a.get_shader_parameter(&"enabled")))
	assert_true(bool(mat_a.get_shader_parameter(&"use_luminance_ramp")))
	assert_true(bool(mat_a.get_shader_parameter(&"has_highlight")))
	assert_false(bool(mat_a.get_shader_parameter(&"has_outline")))
	assert_eq(mat_a.get_shader_parameter(&"dst_light"), Color("#8a5436"))

	assert_true(bool(mat_a_hair.get_shader_parameter(&"enabled")))
	assert_true(bool(mat_a_hair.get_shader_parameter(&"has_highlight")))
	assert_true(bool(mat_a_hair.get_shader_parameter(&"has_outline")))
	assert_eq(mat_a_hair.get_shader_parameter(&"dst_outline"), Color("#12121a"))

	assert_false(bool(mat_b.get_shader_parameter(&"enabled")), "FAIR skin matches base chibi skin 1:1 with no swap.")
	assert_false(bool(mat_b_hair.get_shader_parameter(&"enabled")), "BLONDE hair matches base chibi hair 1:1 with no swap.")

	# Live update: equipping full Viking set updates vis_a immediately without re-init
	assert_lt(vis_a.get_node("%LegsLayer").get_index(), vis_a.get_node("%ChestLayer").get_index())
	assert_null(vis_a.get_layer_texture("chest"))
	assert_eq(vis_a.get_layer_texture("hair").resource_path, "res://assets/sprites/characters/chibi/hair_01.png")

	char_a.equipment_group.swap_or_add_equipment(Armor.new(viking_helm_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(viking_chest_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(viking_hands_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(viking_feet_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Equipment.new(viking_sword_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(viking_shield_def, rare))
	assert_eq(vis_a.get_layer_texture("head").resource_path, "res://assets/sprites/equipment/chibi/viking_helm.png")
	assert_eq(vis_a.get_layer_texture("hair").resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/equipment/chibi/viking_chest.png")
	assert_eq(vis_a.get_layer_texture("hands").resource_path, "res://assets/sprites/equipment/chibi/viking_hands.png")
	assert_eq(vis_a.get_layer_texture("legs").resource_path, "res://assets/sprites/equipment/chibi/viking_feet.png")
	assert_eq(vis_a.get_layer_texture("main_hand").resource_path, "res://assets/sprites/equipment/chibi/viking_sword.png")
	assert_eq(vis_a.get_layer_texture("off_hand").resource_path, "res://assets/sprites/equipment/chibi/viking_shield.png")

	# Swapping to full Mage set updates vis_a live and uses equipment hair
	char_a.equipment_group.swap_or_add_equipment(Armor.new(mage_helm_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(mage_chest_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(mage_hands_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(mage_feet_def, rare))
	assert_eq(vis_a.get_layer_texture("head").resource_path, "res://assets/sprites/equipment/chibi/mage_helm.png")
	assert_eq(vis_a.get_layer_texture("hair").resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/equipment/chibi/mage_chest.png")
	assert_eq(vis_a.get_layer_texture("hands").resource_path, "res://assets/sprites/equipment/chibi/mage_hands.png")
	assert_eq(vis_a.get_layer_texture("legs").resource_path, "res://assets/sprites/equipment/chibi/mage_feet.png")

	# Swapping to full Priest set updates vis_a live and uses equipment hair
	char_a.equipment_group.swap_or_add_equipment(Armor.new(priest_helm_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(priest_chest_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(priest_hands_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(priest_feet_def, rare))
	assert_eq(vis_a.get_layer_texture("head").resource_path, "res://assets/sprites/equipment/chibi/priest_helm.png")
	assert_eq(vis_a.get_layer_texture("hair").resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/equipment/chibi/priest_chest.png")
	assert_eq(vis_a.get_layer_texture("hands").resource_path, "res://assets/sprites/equipment/chibi/priest_hands.png")
	assert_eq(vis_a.get_layer_texture("legs").resource_path, "res://assets/sprites/equipment/chibi/priest_feet.png")

	# Swapping to full Ranger set updates vis_a live and uses equipment hair
	char_a.equipment_group.swap_or_add_equipment(Armor.new(ranger_helm_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(ranger_chest_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(ranger_hands_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(ranger_feet_def, rare))
	assert_eq(vis_a.get_layer_texture("head").resource_path, "res://assets/sprites/equipment/chibi/ranger_helm.png")
	assert_eq(vis_a.get_layer_texture("hair").resource_path, "res://assets/sprites/characters/chibi/hair_equipment.png")
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/equipment/chibi/ranger_chest.png")
	assert_eq(vis_a.get_layer_texture("hands").resource_path, "res://assets/sprites/equipment/chibi/ranger_hands.png")
	assert_eq(vis_a.get_layer_texture("legs").resource_path, "res://assets/sprites/equipment/chibi/ranger_feet.png")

	# Swapping to closed helm hides hair live
	char_a.equipment_group.swap_or_add_equipment(Armor.new(closed_helm_def, rare))
	assert_null(vis_a.get_layer_texture("hair"))

	# Frame 1 pixel snapping on 128x128 canvas (64x64 native): 1 native pixel = 2px
	vis_a.set_animation_frame(1)
	assert_eq(vis_a.get_layer_offset("body_outline"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("body"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("legs"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("chest"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("hands"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("head"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("off_hand"), Vector2(0.0, 2.0))
	assert_eq(vis_a.get_layer_offset("main_hand"), Vector2(0.0, 2.0))

	vis_a.play_animation(CharacterRigData.AnimState.ATTACK, true)
	vis_a.set_animation_frame(1)
	assert_eq(vis_a.get_layer_offset("body"), Vector2(2.0, 2.0))
	assert_eq(vis_a.get_layer_offset("chest"), Vector2(2.0, 2.0))
	assert_eq(vis_a.get_layer_offset("main_hand"), Vector2(6.0, 2.0))
	assert_eq(vis_a.get_layer_offset("off_hand"), Vector2(0.0, 2.0))

	# Appearance change triggers live re-swap
	char_b.appearance.skin_tone = CharacterAppearance.SkinTone.BRONZE
	assert_true(bool(mat_b.get_shader_parameter(&"enabled")))
	assert_eq(mat_b.get_shader_parameter(&"dst_light"), Color("#be7e52"))

	# Verify clean signal disconnect in _exit_tree
	host_a.remove_child(vis_a)
	assert_false(char_a.visuals_changed.is_connected(Callable(vis_a, "_on_character_visuals_changed")))
	vis_a.free()


func test_eq_iron_helm_visual_resource_and_sqlite_v4_equipment_persistence() -> void:
	var helm_def: ArmorDefinition = ResourceLoader.load(IRON_HELM_PATH) as ArmorDefinition
	assert_not_null(helm_def)
	assert_not_null(helm_def.get_visual())
	assert_false(helm_def.get_visual().hides_hair)
	assert_true(helm_def.get_visual().uses_equipment_hair)
	assert_eq(
		helm_def.get_visual().get_texture().resource_path,
		"res://assets/sprites/equipment/chibi/viking_helm.png"
	)

	var settings_a: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_a)
	var starter: StarterTeamConfig = ResourceLoader.load(STARTER_TEAM_PATH) as StarterTeamConfig
	var data: Dictionary = _make_test_registry()
	var registry: ItemRegistry = data["registry"] as ItemRegistry
	var plate_def: ArmorDefinition = data["plate_def"] as ArmorDefinition
	var rare: Rarity = data["rarity"] as Rarity

	var gs_a: GameStateService = GameStateService.new(
		settings_a,
		registry,
		"vis_inv",
		null,
		"vis_team",
		starter
	)
	add_child_autofree(gs_a)

	var team_a: Team = gs_a.get_team()
	var mona: Character = team_a.members[0].character
	assert_eq(mona.display_name, "Mona")
	assert_eq(mona.base_class_id, "knight")
	assert_eq(mona.appearance.skin_tone, CharacterAppearance.SkinTone.FAIR)
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD).definition.id, "eq_viking_helm")
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.CHEST).definition.id, "eq_viking_chest")
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HANDS).definition.id, "eq_viking_hands")
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.LEGS).definition.id, "eq_viking_feet")
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.MAIN_HAND).definition.id, "eq_viking_sword")
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.OFF_HAND).definition.id, "eq_viking_shield")

	# Equip chestplate and modify appearance -> auto-saves to SQLite v4
	var plate: Armor = Armor.new(plate_def, rare, null, "mona_saved_plate")
	mona.equipment_group.swap_or_add_equipment(plate)
	mona.appearance.skin_tone = CharacterAppearance.SkinTone.TAN
	assert_false(gs_a.is_team_dirty(), "Equipment & appearance changes must trigger GameStateService auto-save.")

	# Reopen in fresh GameStateService and verify equipment + appearance + class persist
	var settings_b: AppSettingsService = AppSettingsService.new(TEST_DB)
	add_child_autofree(settings_b)
	var gs_b: GameStateService = GameStateService.new(
		settings_b,
		registry,
		"vis_inv",
		null,
		"vis_team",
		starter
	)
	add_child_autofree(gs_b)

	var team_b: Team = gs_b.get_team()
	var mona_reloaded: Character = team_b.members[0].character
	assert_eq(mona_reloaded.base_class_id, "knight")
	assert_eq(mona_reloaded.appearance.skin_tone, CharacterAppearance.SkinTone.TAN)
	assert_eq(mona_reloaded.appearance.hair_style, CharacterAppearance.HairStyle.LONG)
	assert_eq(mona_reloaded.appearance.hair_color, CharacterAppearance.HairColor.BROWN)
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD).definition.id, "eq_viking_helm")
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.CHEST).definition.id, "eq_plate_chest")
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HANDS).definition.id, "eq_viking_hands")
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.LEGS).definition.id, "eq_viking_feet")
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.MAIN_HAND).definition.id, "eq_viking_sword")
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.OFF_HAND).definition.id, "eq_viking_shield")


func test_static_sprite_mode_renders_single_texture_idle_bobs_and_supports_arena_lighting() -> void:
	var slime_tex: Texture2D = ResourceLoader.load("res://assets/sprites/enemies/enemy_green_slime.png") as Texture2D
	assert_not_null(slime_tex)
	assert_eq(slime_tex.get_size(), Vector2(64.0, 64.0))

	var host: Control = Control.new()
	host.custom_minimum_size = Vector2(160.0, 160.0)
	host.size = Vector2(160.0, 160.0)
	add_child_autofree(host)

	var vis: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	vis.auto_play = true
	host.add_child(vis)
	vis.init_static_sprite(slime_tex)
	await get_tree().process_frame

	assert_eq(vis.get_static_sprite_texture(), slime_tex)
	assert_eq(vis.get_layer_texture("body"), slime_tex)
	for hidden_layer: String in ["head", "chest", "hair", "body_outline", "main_hand", "off_hand"]:
		assert_null(vis.get_layer_texture(hidden_layer))

	vis.set_animation_frame(0)
	assert_eq(vis.get_layer_offset("body"), Vector2.ZERO)
	vis.set_animation_frame(1)
	assert_gt(vis.get_layer_offset("body").y, 0.0)

	vis.set_animation_frame(0)
	vis._process(0.60)
	assert_gt(vis.get_layer_offset("body").y, 0.0)

	vis.set_arena_lighting(true, {"enabled": true}, 0.10)
	assert_true(vis.is_arena_lighting_enabled())
	var body_mat: ShaderMaterial = (vis.get_node("%BodyLayer") as TextureRect).material as ShaderMaterial
	assert_not_null(body_mat)
	assert_false(bool(body_mat.get_shader_parameter(&"enabled")))
	assert_true(bool(body_mat.get_shader_parameter(&"arena_light_enabled")))


func _layers_by_id(layers: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in layers:
		out[str(entry.get("id", ""))] = entry
	return out
