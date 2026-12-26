class_name EnemyDefinition
extends Resource

## Static enemy/boss archetype with TargetPreference AI priority, skills, scaled stats, and currency rewards.

const DEFAULT_CATALOG_PATH: String = "res://data/enemy_catalog.tres"

@export var id: String = ""
@export var name_key: String = ""
@export_enum("knight", "mage", "ranger", "cleric") var archetype_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
@export var visual_tint: Color = Color(1, 1, 1, 1)
@export var sprite_texture: Texture2D = null
@export var is_boss: bool = false
@export var target_preference: CombatEnums.TargetPreference = CombatEnums.TargetPreference.FRONT_FIRST
@export_enum("front", "mid", "back") var formation_role: String = "front"
@export var base_stats: Dictionary[StatEnums.Type, int] = {}
@export var skill_ids: Array[String] = []
@export_range(1, 999999999, 1) var base_exp_reward: int = 25
@export_range(1, 999999999, 1) var base_aurum_reward: int = 12

static var _catalog: Array[EnemyDefinition] = []
static var _by_id: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	id = str(p_config.get("id", ""))
	name_key = str(p_config.get("name_key", ""))
	archetype_class_id = ClassVisualProfile.normalize_class_id(str(p_config.get("archetype_class_id", "knight")))
	var tint_val: Variant = p_config.get("visual_tint", Color(1, 1, 1, 1))
	if tint_val is Color:
		visual_tint = tint_val as Color
	var sprite_val: Variant = p_config.get("sprite_texture", null)
	if sprite_val is Texture2D:
		sprite_texture = sprite_val as Texture2D
	is_boss = bool(p_config.get("is_boss", false))
	target_preference = int(p_config.get("target_preference", CombatEnums.TargetPreference.FRONT_FIRST)) as CombatEnums.TargetPreference
	var raw_stats: Variant = p_config.get("base_stats", {})
	if raw_stats is Dictionary:
		for raw_k: Variant in (raw_stats as Dictionary).keys():
			base_stats[int(raw_k) as StatEnums.Type] = int((raw_stats as Dictionary)[raw_k])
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


func build_scaled_stats(
	map_tier: int,
	stage_number: int,
	scale_multiplier: float = 1.0,
	effective_scale: float = -1.0,
	boss_scale_multiplier: float = 1.35,
	scale_base: float = 1.0,
	scale_step: float = 0.10,
	boss_override: int = -1
) -> StatGroup:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var eff_is_boss: bool = is_boss if boss_override < 0 else (boss_override > 0)
	var factor: float = 1.0
	if effective_scale > 0.0:
		factor = effective_scale * maxf(0.01, scale_multiplier)
	else:
		factor = (1.0 + float(tier - 1) * 1.15) * (maxf(0.01, scale_base) + float(stage - 1) * maxf(0.0, scale_step))
		if eff_is_boss:
			factor *= maxf(0.01, boss_scale_multiplier)
		factor *= maxf(0.01, scale_multiplier)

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
		StatEnums.Type.CRIT_RESISTANCE: 6 if eff_is_boss else 2,
		StatEnums.Type.AIM: 4,
		StatEnums.Type.EVASION: 3,
		StatEnums.Type.CRIT_DAMAGE: 150,
		StatEnums.Type.ATTACK_SPEED: 10,
	}
	for raw_k: Variant in base_stats.keys():
		scaled_map[raw_k] = int(base_stats[raw_k])

	var rate_stats: Array[StatEnums.Type] = [
		StatEnums.Type.CRIT_DAMAGE,
		StatEnums.Type.ATTACK_SPEED,
		StatEnums.Type.BLOCK_CHANCE,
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


func calculate_exp_reward(map_tier: int, stage_number: int, reward_multiplier: float = 1.0) -> int:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var mult: float = (1.0 + float(tier - 1) * 0.85) * (1.0 + float(stage - 1) * 0.08) * maxf(0.0, reward_multiplier)
	return maxi(1, int(round(float(base_exp_reward) * mult)))


func calculate_aurum_reward(map_tier: int, stage_number: int, reward_multiplier: float = 1.0) -> int:
	var tier: int = maxi(1, map_tier)
	var stage: int = maxi(1, stage_number)
	var mult: float = (1.0 + float(tier - 1) * 0.75) * (1.0 + float(stage - 1) * 0.07) * maxf(0.0, reward_multiplier)
	return maxi(1, int(round(float(base_aurum_reward) * mult)))


static func get_by_id(enemy_id: String) -> EnemyDefinition:
	_ensure_catalog()
	return _by_id.get(enemy_id, null) as EnemyDefinition


static func all_definitions() -> Array[EnemyDefinition]:
	_ensure_catalog()
	return _catalog.duplicate()


static func set_catalog(enemies: Array[EnemyDefinition]) -> void:
	_catalog.clear()
	_by_id.clear()
	for enemy_def: EnemyDefinition in enemies:
		if enemy_def == null or enemy_def.id.is_empty():
			continue
		_catalog.append(enemy_def)
		_by_id[enemy_def.id] = enemy_def


static func clear_catalog_cache() -> void:
	_catalog.clear()
	_by_id.clear()


static func load_default_catalog() -> EnemyCatalog:
	if ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		return ResourceLoader.load(DEFAULT_CATALOG_PATH) as EnemyCatalog
	return null


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return
	var active_cfg: GameConfiguration = GameConfiguration.get_active()
	if active_cfg != null and active_cfg.enemy_catalog != null:
		set_catalog(active_cfg.enemy_catalog.enemies)
		return
	var cat: EnemyCatalog = load_default_catalog()
	if cat != null:
		set_catalog(cat.enemies)
