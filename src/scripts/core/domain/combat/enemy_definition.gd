class_name EnemyDefinition
extends RefCounted

## Static enemy/boss archetype with TargetPreference AI priority, skills, scaled stats, and currency rewards.

var id: String = ""
var name_key: String = ""
var archetype_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
var visual_tint: Color = Color(1, 1, 1, 1)
var is_boss: bool = false
var target_preference: CombatEnums.TargetPreference = CombatEnums.TargetPreference.FRONT_FIRST
var base_stats: Dictionary = {}
var skill_ids: Array[String] = []
var base_exp_reward: int = 25
var base_aurum_reward: int = 12
var formation_role: String = "front"

static var _catalog: Array[EnemyDefinition] = []
static var _by_id: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	id = str(p_config.get("id", ""))
	name_key = str(p_config.get("name_key", ""))
	archetype_class_id = ClassVisualProfile.normalize_class_id(str(p_config.get("archetype_class_id", "knight")))
	var tint_val: Variant = p_config.get("visual_tint", Color(1, 1, 1, 1))
	if tint_val is Color:
		visual_tint = tint_val as Color
	is_boss = bool(p_config.get("is_boss", false))
	target_preference = int(p_config.get("target_preference", CombatEnums.TargetPreference.FRONT_FIRST)) as CombatEnums.TargetPreference
	var raw_stats: Variant = p_config.get("base_stats", {})
	if raw_stats is Dictionary:
		base_stats = (raw_stats as Dictionary).duplicate()
	var raw_skills: Variant = p_config.get("skill_ids", [])
	if raw_skills is Array:
		for s: Variant in raw_skills as Array:
			skill_ids.append(str(s))
	base_exp_reward = maxi(1, int(p_config.get("base_exp_reward", 25)))
	base_aurum_reward = maxi(1, int(p_config.get("base_aurum_reward", 12)))
	formation_role = str(p_config.get("formation_role", "front"))


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_skills() -> Array[SkillDefinition]:
	var out: Array[SkillDefinition] = []
	for sid: String in skill_ids:
		var skill: SkillDefinition = SkillDefinition.get_by_id(sid)
		if skill != null:
			out.append(skill)
	return out


func build_scaled_stats(map_tier: int, stage_number: int) -> StatGroup:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var factor: float = (1.0 + float(tier - 1) * 1.15) * (1.0 + float(stage - 1) * 0.10)
	if is_boss:
		factor *= 1.35

	var scaled_map: Dictionary = {
		StatEnums.Type.MAX_HEALTH: 90,
		StatEnums.Type.MAX_MANA: 60,
		StatEnums.Type.P_DAMAGE: 10,
		StatEnums.Type.M_DAMAGE: 8,
		StatEnums.Type.P_DEFENSE: 5,
		StatEnums.Type.M_DEFENSE: 4,
		StatEnums.Type.INITIATIVE: 10,
		StatEnums.Type.STRENGTH: 4,
		StatEnums.Type.DEXTERITY: 4,
		StatEnums.Type.INTELLIGENCE: 4,
		StatEnums.Type.WISDOM: 4,
		StatEnums.Type.ENDURANCE: 4,
		StatEnums.Type.CRIT_CHANCE: 5,
		StatEnums.Type.CRIT_DAMAGE: 150,
		StatEnums.Type.ATTACK_SPEED: 10,
	}
	for raw_k: Variant in base_stats.keys():
		scaled_map[raw_k] = int(base_stats[raw_k])

	var rate_stats: Array[StatEnums.Type] = [
		StatEnums.Type.CRIT_CHANCE,
		StatEnums.Type.CRIT_DAMAGE,
		StatEnums.Type.ATTACK_SPEED,
		StatEnums.Type.BLOCK_CHANCE,
		StatEnums.Type.EVASION,
	]
	var final_dict: Dictionary = {}
	for raw_k: Variant in scaled_map.keys():
		var st_type: StatEnums.Type = int(raw_k) as StatEnums.Type
		var raw_val: int = int(scaled_map[raw_k])
		if rate_stats.has(st_type):
			final_dict[st_type] = raw_val
		else:
			final_dict[st_type] = maxi(1, int(round(float(raw_val) * factor)))

	var group: StatGroup = StatGroup.new(StatEnums.ModifierCategory.BASE, final_dict)
	var scaling: StatScaling = StatScaling.new()
	scaling.register_bindings(group)
	return group


func calculate_exp_reward(map_tier: int, stage_number: int) -> int:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var mult: float = (1.0 + float(tier - 1) * 0.85) * (1.0 + float(stage - 1) * 0.08)
	return maxi(1, int(round(float(base_exp_reward) * mult)))


func calculate_aurum_reward(map_tier: int, stage_number: int) -> int:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var mult: float = (1.0 + float(tier - 1) * 0.75) * (1.0 + float(stage - 1) * 0.07)
	return maxi(1, int(round(float(base_aurum_reward) * mult)))


static func get_by_id(enemy_id: String) -> EnemyDefinition:
	_ensure_catalog()
	return _by_id.get(enemy_id, null) as EnemyDefinition


static func all_definitions() -> Array[EnemyDefinition]:
	_ensure_catalog()
	return _catalog.duplicate()


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	var configs: Array[Dictionary] = [
		{
			"id": "goblin_raider",
			"name_key": "ENEMY_GOBLIN_RAIDER_NAME",
			"archetype_class_id": "knight",
			"visual_tint": Color(0.55, 0.86, 0.52, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.FRONT_FIRST,
			"formation_role": "front",
			"base_exp_reward": 24,
			"base_aurum_reward": 12,
			"skill_ids": ["enemy_brutal_cleave"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 95,
				StatEnums.Type.P_DAMAGE: 12,
				StatEnums.Type.P_DEFENSE: 7,
				StatEnums.Type.INITIATIVE: 11,
				StatEnums.Type.ENDURANCE: 5,
				StatEnums.Type.STRENGTH: 5,
			},
		},
		{
			"id": "forest_archer",
			"name_key": "ENEMY_FOREST_ARCHER_NAME",
			"archetype_class_id": "ranger",
			"visual_tint": Color(0.68, 0.90, 0.58, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.BACKLINE_FIRST,
			"formation_role": "back",
			"base_exp_reward": 26,
			"base_aurum_reward": 13,
			"skill_ids": ["enemy_poison_spit"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 75,
				StatEnums.Type.P_DAMAGE: 15,
				StatEnums.Type.P_DEFENSE: 4,
				StatEnums.Type.DEXTERITY: 8,
				StatEnums.Type.INITIATIVE: 14,
				StatEnums.Type.CRIT_CHANCE: 10,
			},
		},
		{
			"id": "swamp_shaman",
			"name_key": "ENEMY_SWAMP_SHAMAN_NAME",
			"archetype_class_id": "cleric",
			"visual_tint": Color(0.58, 0.85, 0.78, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.LOWEST_HP,
			"formation_role": "back",
			"base_exp_reward": 28,
			"base_aurum_reward": 14,
			"skill_ids": ["enemy_dark_mend"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 82,
				StatEnums.Type.M_DAMAGE: 14,
				StatEnums.Type.M_DEFENSE: 7,
				StatEnums.Type.WISDOM: 7,
				StatEnums.Type.INITIATIVE: 12,
			},
		},
		{
			"id": "skeleton_guard",
			"name_key": "ENEMY_SKELETON_GUARD_NAME",
			"archetype_class_id": "knight",
			"visual_tint": Color(0.84, 0.86, 0.92, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.FRONT_FIRST,
			"formation_role": "front",
			"base_exp_reward": 34,
			"base_aurum_reward": 18,
			"skill_ids": ["enemy_brutal_cleave"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 125,
				StatEnums.Type.P_DAMAGE: 15,
				StatEnums.Type.P_DEFENSE: 10,
				StatEnums.Type.ENDURANCE: 7,
				StatEnums.Type.INITIATIVE: 10,
			},
		},
		{
			"id": "crypt_assassin",
			"name_key": "ENEMY_CRYPT_ASSASSIN_NAME",
			"archetype_class_id": "ranger",
			"visual_tint": Color(0.74, 0.65, 0.92, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.LOWEST_HP,
			"formation_role": "mid",
			"base_exp_reward": 38,
			"base_aurum_reward": 20,
			"skill_ids": ["enemy_poison_spit"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 92,
				StatEnums.Type.P_DAMAGE: 18,
				StatEnums.Type.DEXTERITY: 11,
				StatEnums.Type.INITIATIVE: 17,
				StatEnums.Type.CRIT_CHANCE: 15,
			},
		},
		{
			"id": "ash_pyromancer",
			"name_key": "ENEMY_ASH_PYROMANCER_NAME",
			"archetype_class_id": "mage",
			"visual_tint": Color(0.98, 0.62, 0.50, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.HIGHEST_DAMAGE,
			"formation_role": "back",
			"base_exp_reward": 40,
			"base_aurum_reward": 22,
			"skill_ids": ["mage_fireball"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 96,
				StatEnums.Type.M_DAMAGE: 19,
				StatEnums.Type.INTELLIGENCE: 9,
				StatEnums.Type.M_DEFENSE: 8,
				StatEnums.Type.INITIATIVE: 13,
			},
		},
		{
			"id": "frost_stalker",
			"name_key": "ENEMY_FROST_STALKER_NAME",
			"archetype_class_id": "ranger",
			"visual_tint": Color(0.62, 0.88, 1.0, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.HIGHEST_INITIATIVE,
			"formation_role": "mid",
			"base_exp_reward": 46,
			"base_aurum_reward": 26,
			"skill_ids": ["enemy_poison_spit"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 112,
				StatEnums.Type.P_DAMAGE: 20,
				StatEnums.Type.DEXTERITY: 12,
				StatEnums.Type.INITIATIVE: 18,
			},
		},
		{
			"id": "obsidian_sentinel",
			"name_key": "ENEMY_OBSIDIAN_SENTINEL_NAME",
			"archetype_class_id": "knight",
			"visual_tint": Color(0.58, 0.52, 0.72, 1),
			"is_boss": false,
			"target_preference": CombatEnums.TargetPreference.RANDOM,
			"formation_role": "front",
			"base_exp_reward": 50,
			"base_aurum_reward": 28,
			"skill_ids": ["enemy_brutal_cleave"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 145,
				StatEnums.Type.P_DAMAGE: 22,
				StatEnums.Type.P_DEFENSE: 13,
				StatEnums.Type.M_DEFENSE: 11,
				StatEnums.Type.ENDURANCE: 9,
				StatEnums.Type.INITIATIVE: 11,
			},
		},
		# 3 Chapter Bosses (every 10 stages)
		{
			"id": "boss_briar_warlord",
			"name_key": "ENEMY_BOSS_BRIAR_WARLORD_NAME",
			"archetype_class_id": "knight",
			"visual_tint": Color(0.95, 0.42, 0.36, 1),
			"is_boss": true,
			"target_preference": CombatEnums.TargetPreference.HIGHEST_DAMAGE,
			"formation_role": "front",
			"base_exp_reward": 95,
			"base_aurum_reward": 60,
			"skill_ids": ["enemy_brutal_cleave", "enemy_boss_cataclysm"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 260,
				StatEnums.Type.MAX_MANA: 120,
				StatEnums.Type.P_DAMAGE: 24,
				StatEnums.Type.M_DAMAGE: 16,
				StatEnums.Type.P_DEFENSE: 12,
				StatEnums.Type.M_DEFENSE: 9,
				StatEnums.Type.STRENGTH: 10,
				StatEnums.Type.ENDURANCE: 12,
				StatEnums.Type.INITIATIVE: 14,
			},
		},
		{
			"id": "boss_ash_lich",
			"name_key": "ENEMY_BOSS_ASH_LICH_NAME",
			"archetype_class_id": "mage",
			"visual_tint": Color(0.84, 0.44, 0.96, 1),
			"is_boss": true,
			"target_preference": CombatEnums.TargetPreference.BACKLINE_FIRST,
			"formation_role": "back",
			"base_exp_reward": 135,
			"base_aurum_reward": 85,
			"skill_ids": ["enemy_dark_mend", "enemy_boss_cataclysm"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 280,
				StatEnums.Type.MAX_MANA: 160,
				StatEnums.Type.M_DAMAGE: 28,
				StatEnums.Type.M_DEFENSE: 14,
				StatEnums.Type.P_DEFENSE: 10,
				StatEnums.Type.INTELLIGENCE: 14,
				StatEnums.Type.WISDOM: 12,
				StatEnums.Type.INITIATIVE: 16,
			},
		},
		{
			"id": "boss_obsidian_tyrant",
			"name_key": "ENEMY_BOSS_OBSIDIAN_TYRANT_NAME",
			"archetype_class_id": "knight",
			"visual_tint": Color(1.0, 0.72, 0.28, 1),
			"is_boss": true,
			"target_preference": CombatEnums.TargetPreference.HIGHEST_INITIATIVE,
			"formation_role": "front",
			"base_exp_reward": 180,
			"base_aurum_reward": 120,
			"skill_ids": ["enemy_brutal_cleave", "enemy_boss_cataclysm"],
			"base_stats": {
				StatEnums.Type.MAX_HEALTH: 340,
				StatEnums.Type.MAX_MANA: 160,
				StatEnums.Type.P_DAMAGE: 32,
				StatEnums.Type.M_DAMAGE: 26,
				StatEnums.Type.P_DEFENSE: 16,
				StatEnums.Type.M_DEFENSE: 14,
				StatEnums.Type.STRENGTH: 14,
				StatEnums.Type.DEXTERITY: 12,
				StatEnums.Type.ENDURANCE: 15,
				StatEnums.Type.INITIATIVE: 18,
			},
		},
	]

	for cfg: Dictionary in configs:
		var enemy_def: EnemyDefinition = EnemyDefinition.new(cfg)
		_catalog.append(enemy_def)
		_by_id[enemy_def.id] = enemy_def
