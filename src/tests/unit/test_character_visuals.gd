extends GutTest

## Unit & integration tests for the hybrid modular paper-doll CharacterVisuals system:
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

	var hat_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/equip_head_wizard_hat.png") as Texture2D
	var plate_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/equip_chest_plate.png") as Texture2D
	var greaves_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/equip_legs_greaves.png") as Texture2D
	var sword_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/equip_main_sword.png") as Texture2D
	var shield_tex: Texture2D = ResourceLoader.load("res://assets/sprites/equipment/equip_off_shield.png") as Texture2D

	var hat_def: ArmorDefinition = ArmorDefinition.new(
		"eq_wizard_hat",
		"Wizard Hat",
		"Pointed hat",
		1,
		30,
		80,
		null,
		{StatEnums.Type.M_DAMAGE: 8},
		ItemEnums.EquipmentSlot.HEAD,
		"",
		rarity_profile,
		null,
		EquipmentVisual.new(hat_tex, false)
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

	registry.register_definition(hat_def)
	registry.register_definition(plate_def)
	registry.register_definition(greaves_def)
	registry.register_definition(sword_def)
	registry.register_definition(shield_def)
	registry.register_definition(ring_def)

	return {
		"registry": registry,
		"rarity": rare,
		"helm_def": registry.get_definition("eq_iron_helm") as ArmorDefinition,
		"hat_def": hat_def,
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
	var hat_def: ArmorDefinition = data["hat_def"] as ArmorDefinition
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
	var hat: Armor = Armor.new(hat_def, rare, null, "eq_hat_1")
	var replaced: Equipment = group.swap_or_add_equipment(hat)
	assert_eq(replaced, helm)
	assert_eq(group.get_by_slot(ItemEnums.EquipmentSlot.HEAD), hat)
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

	assert_eq(app.get_skin_ramp(app.skin_tone)["light"], Color("#be7e52"))
	assert_eq(app.get_hair_ramp(app.hair_color)["mid"], Color("#7d4930"))
	assert_eq(
		CharacterAppearance.get_hair_texture_path(CharacterAppearance.HairStyle.SPIKY),
		"res://assets/sprites/characters/hair_spiky.png"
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
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var hat_def: ArmorDefinition = data["hat_def"] as ArmorDefinition
	var plate_def: ArmorDefinition = data["plate_def"] as ArmorDefinition
	var greaves_def: ArmorDefinition = data["greaves_def"] as ArmorDefinition
	var sword_def: EquipmentDefinition = data["sword_def"] as EquipmentDefinition
	var shield_def: ArmorDefinition = data["shield_def"] as ArmorDefinition
	var ring_def: ArmorDefinition = data["ring_def"] as ArmorDefinition

	# Verify visible slots exclude HANDS and off-model jewelry
	assert_eq(
		CharacterRigData.VISIBLE_SLOTS,
		[
			ItemEnums.EquipmentSlot.OFF_HAND,
			ItemEnums.EquipmentSlot.LEGS,
			ItemEnums.EquipmentSlot.CHEST,
			ItemEnums.EquipmentSlot.HEAD,
			ItemEnums.EquipmentSlot.MAIN_HAND,
		]
	)

	var appearance: CharacterAppearance = CharacterAppearance.new(
		CharacterAppearance.SkinTone.WARM,
		CharacterAppearance.HairStyle.BOB,
		CharacterAppearance.HairColor.BROWN
	)
	var character: Character = Character.new("c_vis", "Lia", 500, "", -1, "mage", appearance)

	# Without gear: mage class chest & legs applied, hair visible, head/main_hand/off_hand empty
	var naked_layers: Array[Dictionary] = CharacterVisualResolver.resolve_layers(character)
	var map_naked: Dictionary = _layers_by_id(naked_layers)
	assert_eq((map_naked["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/class_mage_chest.png")
	assert_eq((map_naked["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/class_mage_legs.png")
	assert_eq((map_naked["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/hair_bob.png")
	assert_null(map_naked["head"]["texture"])
	assert_null(map_naked["main_hand"]["texture"])
	assert_null(map_naked["off_hand"]["texture"])

	# Equip Wizard Hat (hides_hair = false) + Power Ring (non-visual) -> hair remains visible!
	character.equipment_group.swap_or_add_equipment(Armor.new(hat_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(ring_def, rare))
	var map_hat: Dictionary = _layers_by_id(CharacterVisualResolver.resolve_layers(character))
	assert_eq((map_hat["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_head_wizard_hat.png")
	assert_eq((map_hat["hair"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/hair_bob.png")

	# Equip Iron Helm (hides_hair = true) + Plate + Greaves + Broadsword (offset 1,-1) + Shield
	character.equipment_group.swap_or_add_equipment(Armor.new(helm_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(plate_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(greaves_def, rare))
	character.equipment_group.swap_or_add_equipment(Equipment.new(sword_def, rare))
	character.equipment_group.swap_or_add_equipment(Armor.new(shield_def, rare))

	assert_eq(CharacterRigData.CANVAS_NATIVE_SIZE, 40)
	assert_eq(
		CharacterVisualResolver.LAYER_ORDER,
		["off_hand", "body", "hair", "legs", "chest", "head", "main_hand", "hand"]
	)

	var map_geared_f0: Dictionary = _layers_by_id(
		CharacterVisualResolver.resolve_layers(character, CharacterRigData.AnimState.IDLE, 0)
	)
	assert_eq((map_geared_f0["head"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_head_iron_helm.png")
	assert_null(map_geared_f0["hair"]["texture"], "Iron Helm with hides_hair=true must hide hair.")
	assert_eq((map_geared_f0["chest"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_chest_plate.png")
	assert_eq((map_geared_f0["legs"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_legs_greaves.png")
	assert_eq((map_geared_f0["main_hand"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_main_sword.png")
	assert_eq((map_geared_f0["off_hand"]["texture"] as Texture2D).resource_path, "res://assets/sprites/equipment/equip_off_shield.png")
	assert_eq((map_geared_f0["hand"]["texture"] as Texture2D).resource_path, "res://assets/sprites/characters/base_hand.png")
	assert_eq(map_geared_f0["hand"]["palette_mode"], "skin")
	assert_eq(map_geared_f0["main_hand"]["offset"], Vector2i(1, -1))

	# Frame 1 anchors shift upper body and hand by +1y while legs/body remain anchored at 0y
	var map_geared_f1: Dictionary = _layers_by_id(
		CharacterVisualResolver.resolve_layers(character, CharacterRigData.AnimState.IDLE, 1)
	)
	assert_eq(map_geared_f1["body"]["offset"], Vector2i(0, 0))
	assert_eq(map_geared_f1["legs"]["offset"], Vector2i(0, 0))
	assert_eq(map_geared_f1["chest"]["offset"], Vector2i(0, 1))
	assert_eq(map_geared_f1["head"]["offset"], Vector2i(0, 1))
	assert_eq(map_geared_f1["hand"]["offset"], Vector2i(0, 1))
	assert_eq(map_geared_f1["main_hand"]["offset"], Vector2i(1, 0))


func test_character_visuals_node_live_updates_pixel_anchors_shader_isolation_and_cleanup() -> void:
	var data: Dictionary = _make_test_registry()
	var rare: Rarity = data["rarity"] as Rarity
	var helm_def: ArmorDefinition = data["helm_def"] as ArmorDefinition
	var plate_def: ArmorDefinition = data["plate_def"] as ArmorDefinition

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
	host_a.custom_minimum_size = Vector2(120, 120)
	host_a.size = Vector2(120, 120)
	add_child_autofree(host_a)

	var vis_a: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	vis_a.auto_play = false
	vis_a.init(char_a)
	host_a.add_child(vis_a)

	var host_b: Control = Control.new()
	host_b.custom_minimum_size = Vector2(120, 120)
	host_b.size = Vector2(120, 120)
	add_child_autofree(host_b)

	var vis_b: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
	vis_b.auto_play = false
	vis_b.init(char_b)
	host_b.add_child(vis_b)
	await get_tree().process_frame

	# ShaderMaterial instances must be isolated per CharacterVisuals and shared between body & hand
	var mat_a: ShaderMaterial = vis_a.get_node("%BodyLayer").material as ShaderMaterial
	var mat_a_hand: ShaderMaterial = vis_a.get_node("%HandLayer").material as ShaderMaterial
	var mat_b: ShaderMaterial = vis_b.get_node("%BodyLayer").material as ShaderMaterial
	var mat_b_hair: ShaderMaterial = vis_b.get_node("%HairLayer").material as ShaderMaterial
	assert_not_null(mat_a)
	assert_eq(mat_a, mat_a_hand)
	assert_not_null(mat_b)
	assert_ne(mat_a, mat_b)
	assert_true(bool(mat_a.get_shader_parameter(&"enabled")))
	assert_eq(mat_a.get_shader_parameter(&"dst_light"), Color("#8a5436"))
	assert_true(bool(mat_b.get_shader_parameter(&"enabled")), "White #ffffff base swaps to FAIR skin ramp.")
	assert_eq(mat_b.get_shader_parameter(&"dst_light"), Color("#ffd9b5"))
	assert_false(bool(mat_b_hair.get_shader_parameter(&"enabled")), "Blonde base hair requires no swap when BLONDE selected.")

	# Live update: equipping plate & helm updates vis_a immediately without re-init
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/characters/class_ranger_chest.png")
	assert_eq(vis_a.get_layer_texture("hand").resource_path, "res://assets/sprites/characters/base_hand.png")
	assert_not_null(vis_a.get_layer_texture("hair"))

	char_a.equipment_group.swap_or_add_equipment(Armor.new(plate_def, rare))
	char_a.equipment_group.swap_or_add_equipment(Armor.new(helm_def, rare))
	assert_eq(vis_a.get_layer_texture("chest").resource_path, "res://assets/sprites/equipment/equip_chest_plate.png")
	assert_eq(vis_a.get_layer_texture("head").resource_path, "res://assets/sprites/equipment/equip_head_iron_helm.png")
	assert_null(vis_a.get_layer_texture("hair"))

	# Frame 1 pixel snapping on 120x120 canvas (40x40 native): 1 native pixel = 3px
	vis_a.set_animation_frame(1)
	assert_eq(vis_a.get_layer_offset("body"), Vector2.ZERO)
	assert_eq(vis_a.get_layer_offset("legs"), Vector2.ZERO)
	assert_eq(vis_a.get_layer_offset("chest"), Vector2(0.0, 3.0))
	assert_eq(vis_a.get_layer_offset("head"), Vector2(0.0, 3.0))
	assert_eq(vis_a.get_layer_offset("hand"), Vector2(0.0, 3.0))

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
	assert_true(helm_def.get_visual().hides_hair)
	assert_eq(
		helm_def.get_visual().get_texture().resource_path,
		"res://assets/sprites/equipment/equip_head_iron_helm.png"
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
	assert_not_null(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))
	assert_eq(mona.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD).definition.id, "eq_iron_helm")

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
	assert_not_null(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.HEAD))
	assert_not_null(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.CHEST))
	assert_eq(mona_reloaded.equipment_group.get_by_slot(ItemEnums.EquipmentSlot.CHEST).definition.id, "eq_plate_chest")


func _layers_by_id(layers: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in layers:
		out[str(entry.get("id", ""))] = entry
	return out
