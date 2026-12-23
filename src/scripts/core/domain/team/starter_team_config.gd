class_name StarterTeamConfig
extends Resource

## Resource configuring the initial hero roster and formation for fresh save files.

@export var members: Array[StarterMemberEntry] = []


func has_starter_content() -> bool:
	for entry: StarterMemberEntry in members:
		if entry != null and not entry.display_name.is_empty():
			return true
	return false


func create_team(
	team_id: String = TeamRepository.PLAYER_TEAM_ID,
	registry: ItemRegistry = null
) -> Team:
	var created_members: Array[Member] = []
	var used_positions: Dictionary = {}
	var seen_ids: Dictionary = {}

	for idx: int in range(members.size()):
		var entry: StarterMemberEntry = members[idx]
		if entry == null or entry.display_name.is_empty():
			continue

		var char_id: String = entry.character_id if not entry.character_id.is_empty() else ("starter_char_%d" % idx)
		if seen_ids.has(char_id):
			continue
		seen_ids[char_id] = true

		var resolved_class: String = entry.base_class_id if not entry.base_class_id.is_empty() else ClassVisualProfile.infer_class_from_legacy_sprite(entry.sprite_path)
		var appearance: CharacterAppearance = CharacterAppearance.new(
			entry.skin_tone,
			entry.hair_style,
			entry.hair_color
		)
		var eq_group: EquipmentGroup = EquipmentGroup.new()
		if registry != null:
			for def_id: String in entry.starter_equipment_ids:
				if def_id.is_empty():
					continue
				var item_obj: Item = registry.create_item_from_record("", def_id, ItemEnums.RarityType.COMMON)
				if item_obj is Equipment:
					eq_group.swap_or_add_equipment(item_obj as Equipment)

		var resolved_rarity: Rarity = registry.get_rarity(entry.rarity_type) if registry != null else null
		if resolved_rarity == null:
			resolved_rarity = Rarity.get_default(entry.rarity_type)

		var character: Character = Character.new(
			char_id,
			entry.display_name,
			entry.experience,
			entry.sprite_path,
			-1,
			resolved_class,
			appearance,
			eq_group,
			{},
			[],
			{},
			resolved_rarity
		)

		var resolved_active: bool = false
		var resolved_pos: int = -1
		if entry.is_active and used_positions.size() < Team.MAX_ACTIVE_CHARACTERS:
			if entry.position >= 0 and entry.position < Team.MAX_ACTIVE_CHARACTERS and not used_positions.has(entry.position):
				resolved_pos = entry.position
			else:
				for candidate: int in range(Team.MAX_ACTIVE_CHARACTERS):
					if not used_positions.has(candidate):
						resolved_pos = candidate
						break
			if resolved_pos >= 0:
				used_positions[resolved_pos] = true
				resolved_active = true

		created_members.append(Member.new(character, resolved_active, resolved_pos, entry.formation_position))

	return Team.new(created_members, team_id)
