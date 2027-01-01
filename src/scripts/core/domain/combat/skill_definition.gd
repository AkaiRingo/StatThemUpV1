class_name SkillDefinition
extends RefCounted

## Static definition of an active hero or enemy combat skill, including mana cost, cooldown, targeting, and effects.

var id: String = ""
var class_id: String = ""
var slot_index: int = 0
var name_key: String = ""
var description_key: String = ""
var icon_path: String = ""
var mana_cost: int = 0
var cooldown_turns: int = 0
var target_type: CombatEnums.TargetType = CombatEnums.TargetType.SINGLE_ENEMY
var effects: Array[SkillEffectData] = []

static var _hero_catalog: Array[SkillDefinition] = []
static var _enemy_catalog: Array[SkillDefinition] = []
static var _by_id: Dictionary = {}
static var _by_class: Dictionary = {}


func _init(p_config: Dictionary = {}) -> void:
	id = str(p_config.get("id", ""))
	class_id = str(p_config.get("class_id", ""))
	slot_index = int(p_config.get("slot_index", 0))
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	icon_path = str(p_config.get("icon_path", ""))
	mana_cost = maxi(0, int(p_config.get("mana_cost", 0)))
	cooldown_turns = maxi(0, int(p_config.get("cooldown_turns", 0)))
	target_type = int(p_config.get("target_type", CombatEnums.TargetType.SINGLE_ENEMY)) as CombatEnums.TargetType
	var raw_effects: Variant = p_config.get("effects", [])
	if raw_effects is Array:
		for item: Variant in raw_effects as Array:
			if item is SkillEffectData:
				effects.append(item as SkillEffectData)


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_raw_description_template() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func get_localized_description(owner: Character = null) -> String:
	return SkillDescriptionFormatter.format_plain(self, owner)


func get_localized_bbcode_description(owner: Character = null) -> String:
	return SkillDescriptionFormatter.format_bbcode(self, owner)


func get_icon_texture() -> Texture2D:
	if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
		return null
	return ResourceLoader.load(icon_path) as Texture2D


func to_card_slot_dict(cooldown: int = 0, reserved: bool = false, disabled: bool = false) -> Dictionary:
	return {
		"id": id,
		"name_key": name_key,
		"description_key": description_key,
		"icon_path": icon_path,
		"cooldown": maxi(0, cooldown),
		"reserved": reserved,
		"disabled": disabled,
	}


static func get_by_id(skill_id: String) -> SkillDefinition:
	_ensure_catalog()
	return _by_id.get(skill_id, null) as SkillDefinition


static func get_skills_for_class(p_class_id: String) -> Array[SkillDefinition]:
	_ensure_catalog()
	var normalized: String = ClassVisualProfile.normalize_class_id(p_class_id)
	var list: Variant = _by_class.get(normalized, [])
	var out: Array[SkillDefinition] = []
	if list is Array:
		for skill: Variant in list as Array:
			if skill is SkillDefinition:
				out.append(skill as SkillDefinition)
	return out


static func all_hero_skills() -> Array[SkillDefinition]:
	_ensure_catalog()
	return _hero_catalog.duplicate()


static func all_enemy_skills() -> Array[SkillDefinition]:
	_ensure_catalog()
	return _enemy_catalog.duplicate()


static func _ensure_catalog() -> void:
	if not _hero_catalog.is_empty():
		return

	var hero_configs: Array[Dictionary] = [
		# Knight (6 active skills)
		{
			"id": "knight_shield_bash",
			"class_id": "knight",
			"slot_index": 0,
			"name_key": "SKILL_SHIELD_BASH_NAME",
			"description_key": "SKILL_SHIELD_BASH_DESC",
			"icon_path": "res://assets/icons/icon_skill_shield_bash.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.35),
				SkillEffectData.apply_status("stun", 1, 0.60),
			],
		},
		{
			"id": "knight_iron_bastion",
			"class_id": "knight",
			"slot_index": 1,
			"name_key": "SKILL_IRON_BASTION_NAME",
			"description_key": "SKILL_IRON_BASTION_DESC",
			"icon_path": "res://assets/icons/icon_skill_iron_bastion.png",
			"mana_cost": 25,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.SELF,
			"effects": [
				SkillEffectData.apply_status("taunt", 2, 1.0),
				SkillEffectData.apply_status("def_up", 2, 1.0),
				SkillEffectData.shield(StatEnums.Type.MAX_HEALTH, 0.25, 2),
			],
		},
		{
			"id": "knight_valiant_cleave",
			"class_id": "knight",
			"slot_index": 2,
			"name_key": "SKILL_VALIANT_CLEAVE_NAME",
			"description_key": "SKILL_VALIANT_CLEAVE_DESC",
			"icon_path": "res://assets/icons/icon_skill_valiant_cleave.png",
			"mana_cost": 35,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.15),
				SkillEffectData.apply_status("atk_down", 2, 1.0),
			],
		},
		{
			"id": "knight_guard_strike",
			"class_id": "knight",
			"slot_index": 3,
			"name_key": "SKILL_GUARD_STRIKE_NAME",
			"description_key": "SKILL_GUARD_STRIKE_DESC",
			"icon_path": "res://assets/icons/icon_skill_guard_strike.png",
			"mana_cost": 16,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.25),
				SkillEffectData.apply_status("atk_down", 2, 0.70),
			],
		},
		{
			"id": "knight_aegis_wall",
			"class_id": "knight",
			"slot_index": 4,
			"name_key": "SKILL_AEGIS_WALL_NAME",
			"description_key": "SKILL_AEGIS_WALL_DESC",
			"icon_path": "res://assets/icons/icon_skill_aegis_wall.png",
			"mana_cost": 34,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.shield(StatEnums.Type.MAX_HEALTH, 0.22, 2),
				SkillEffectData.apply_status("def_up", 2, 1.0),
			],
		},
		{
			"id": "knight_crushing_blow",
			"class_id": "knight",
			"slot_index": 5,
			"name_key": "SKILL_CRUSHING_BLOW_NAME",
			"description_key": "SKILL_CRUSHING_BLOW_DESC",
			"icon_path": "res://assets/icons/icon_skill_crushing_blow.png",
			"mana_cost": 32,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.85),
				SkillEffectData.apply_status("def_down", 2, 1.0),
			],
		},
		# Mage (6 active skills)
		{
			"id": "mage_fireball",
			"class_id": "mage",
			"slot_index": 0,
			"name_key": "SKILL_FIREBALL_NAME",
			"description_key": "SKILL_FIREBALL_DESC",
			"icon_path": "res://assets/icons/icon_skill_fireball.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.FIRE, StatEnums.Type.M_DAMAGE, 1.50),
				SkillEffectData.apply_status("burn", 2, 1.0),
			],
		},
		{
			"id": "mage_frost_nova",
			"class_id": "mage",
			"slot_index": 1,
			"name_key": "SKILL_FROST_NOVA_NAME",
			"description_key": "SKILL_FROST_NOVA_DESC",
			"icon_path": "res://assets/icons/icon_skill_frost_nova.png",
			"mana_cost": 30,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.ICE, StatEnums.Type.M_DAMAGE, 1.05),
				SkillEffectData.apply_status("slow", 2, 1.0),
			],
		},
		{
			"id": "mage_arcane_meteor",
			"class_id": "mage",
			"slot_index": 2,
			"name_key": "SKILL_ARCANE_METEOR_NAME",
			"description_key": "SKILL_ARCANE_METEOR_DESC",
			"icon_path": "res://assets/icons/icon_skill_arcane_meteor.png",
			"mana_cost": 45,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.MAGICAL, StatEnums.Type.M_DAMAGE, 1.65),
				SkillEffectData.apply_status("def_down", 2, 1.0),
			],
		},
		{
			"id": "mage_arcane_bolt",
			"class_id": "mage",
			"slot_index": 3,
			"name_key": "SKILL_ARCANE_BOLT_NAME",
			"description_key": "SKILL_ARCANE_BOLT_DESC",
			"icon_path": "res://assets/icons/icon_skill_arcane_bolt.png",
			"mana_cost": 15,
			"cooldown_turns": 1,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.MAGICAL, StatEnums.Type.M_DAMAGE, 1.30),
			],
		},
		{
			"id": "mage_arcane_barrier",
			"class_id": "mage",
			"slot_index": 4,
			"name_key": "SKILL_ARCANE_BARRIER_NAME",
			"description_key": "SKILL_ARCANE_BARRIER_DESC",
			"icon_path": "res://assets/icons/icon_skill_arcane_barrier.png",
			"mana_cost": 22,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.SELF,
			"effects": [
				SkillEffectData.shield(StatEnums.Type.M_DAMAGE, 1.40, 2),
				SkillEffectData.apply_status("atk_up", 2, 1.0),
			],
		},
		{
			"id": "mage_ice_lance",
			"class_id": "mage",
			"slot_index": 5,
			"name_key": "SKILL_ICE_LANCE_NAME",
			"description_key": "SKILL_ICE_LANCE_DESC",
			"icon_path": "res://assets/icons/icon_skill_ice_lance.png",
			"mana_cost": 30,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.ICE, StatEnums.Type.M_DAMAGE, 1.75, 0, 20),
				SkillEffectData.apply_status("stun", 1, 0.50),
			],
		},
		# Ranger (6 active skills)
		{
			"id": "ranger_piercing_shot",
			"class_id": "ranger",
			"slot_index": 0,
			"name_key": "SKILL_PIERCING_SHOT_NAME",
			"description_key": "SKILL_PIERCING_SHOT_DESC",
			"icon_path": "res://assets/icons/icon_skill_piercing_shot.png",
			"mana_cost": 18,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.55, 0, 20),
				SkillEffectData.apply_status("def_down", 2, 1.0),
			],
		},
		{
			"id": "ranger_venom_volley",
			"class_id": "ranger",
			"slot_index": 1,
			"name_key": "SKILL_VENOM_VOLLEY_NAME",
			"description_key": "SKILL_VENOM_VOLLEY_DESC",
			"icon_path": "res://assets/icons/icon_skill_venom_volley.png",
			"mana_cost": 28,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.P_DAMAGE, 1.00),
				SkillEffectData.apply_status("poison", 3, 1.0),
			],
		},
		{
			"id": "ranger_wind_stride",
			"class_id": "ranger",
			"slot_index": 2,
			"name_key": "SKILL_WIND_STRIDE_NAME",
			"description_key": "SKILL_WIND_STRIDE_DESC",
			"icon_path": "res://assets/icons/icon_skill_wind_stride.png",
			"mana_cost": 25,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.apply_status("haste", 2, 1.0),
				SkillEffectData.apply_status("atk_up", 2, 1.0),
			],
		},
		{
			"id": "ranger_quick_shot",
			"class_id": "ranger",
			"slot_index": 3,
			"name_key": "SKILL_QUICK_SHOT_NAME",
			"description_key": "SKILL_QUICK_SHOT_DESC",
			"icon_path": "res://assets/icons/icon_skill_quick_shot.png",
			"mana_cost": 14,
			"cooldown_turns": 1,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.25, 0, 10),
			],
		},
		{
			"id": "ranger_snipe",
			"class_id": "ranger",
			"slot_index": 4,
			"name_key": "SKILL_SNIPE_NAME",
			"description_key": "SKILL_SNIPE_DESC",
			"icon_path": "res://assets/icons/icon_skill_snipe.png",
			"mana_cost": 34,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 2.00, 0, 30),
			],
		},
		{
			"id": "ranger_toxic_trap",
			"class_id": "ranger",
			"slot_index": 5,
			"name_key": "SKILL_TOXIC_TRAP_NAME",
			"description_key": "SKILL_TOXIC_TRAP_DESC",
			"icon_path": "res://assets/icons/icon_skill_toxic_trap.png",
			"mana_cost": 34,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.P_DAMAGE, 1.25),
				SkillEffectData.apply_status("poison", 3, 1.0),
				SkillEffectData.apply_status("slow", 2, 1.0),
			],
		},
		# Cleric (6 active skills)
		{
			"id": "cleric_holy_mend",
			"class_id": "cleric",
			"slot_index": 0,
			"name_key": "SKILL_HOLY_MEND_NAME",
			"description_key": "SKILL_HOLY_MEND_DESC",
			"icon_path": "res://assets/icons/icon_skill_holy_mend.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.LOWEST_HP_ALLY,
			"effects": [
				SkillEffectData.heal(StatEnums.Type.M_DAMAGE, 1.45, 0.15),
				SkillEffectData.cleanse(1),
			],
		},
		{
			"id": "cleric_radiant_aegis",
			"class_id": "cleric",
			"slot_index": 1,
			"name_key": "SKILL_RADIANT_AEGIS_NAME",
			"description_key": "SKILL_RADIANT_AEGIS_DESC",
			"icon_path": "res://assets/icons/icon_skill_radiant_aegis.png",
			"mana_cost": 30,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.apply_status("regen", 2, 1.0),
				SkillEffectData.shield(StatEnums.Type.MAX_HEALTH, 0.20, 2),
			],
		},
		{
			"id": "cleric_sanctuary_light",
			"class_id": "cleric",
			"slot_index": 2,
			"name_key": "SKILL_SANCTUARY_LIGHT_NAME",
			"description_key": "SKILL_SANCTUARY_LIGHT_DESC",
			"icon_path": "res://assets/icons/icon_skill_sanctuary_light.png",
			"mana_cost": 40,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.heal(StatEnums.Type.M_DAMAGE, 1.15),
				SkillEffectData.apply_status("def_up", 2, 1.0),
				SkillEffectData.cleanse(1),
			],
		},
		{
			"id": "cleric_smite_light",
			"class_id": "cleric",
			"slot_index": 3,
			"name_key": "SKILL_SMITE_LIGHT_NAME",
			"description_key": "SKILL_SMITE_LIGHT_DESC",
			"icon_path": "res://assets/icons/icon_skill_smite_light.png",
			"mana_cost": 16,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.MAGICAL, StatEnums.Type.M_DAMAGE, 1.30),
				SkillEffectData.apply_status("atk_down", 2, 0.75),
			],
		},
		{
			"id": "cleric_divine_burst",
			"class_id": "cleric",
			"slot_index": 4,
			"name_key": "SKILL_DIVINE_BURST_NAME",
			"description_key": "SKILL_DIVINE_BURST_DESC",
			"icon_path": "res://assets/icons/icon_skill_divine_burst.png",
			"mana_cost": 42,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.heal(StatEnums.Type.M_DAMAGE, 1.35, 0.12),
				SkillEffectData.cleanse(2),
			],
		},
		{
			"id": "cleric_guardian_ward",
			"class_id": "cleric",
			"slot_index": 5,
			"name_key": "SKILL_GUARDIAN_WARD_NAME",
			"description_key": "SKILL_GUARDIAN_WARD_DESC",
			"icon_path": "res://assets/icons/icon_skill_guardian_ward.png",
			"mana_cost": 38,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.shield(StatEnums.Type.MAX_HEALTH, 0.28, 2),
				SkillEffectData.apply_status("regen", 3, 1.0),
				SkillEffectData.apply_status("def_up", 2, 1.0),
			],
		},
	]

	for cfg: Dictionary in hero_configs:
		var skill: SkillDefinition = SkillDefinition.new(cfg)
		_hero_catalog.append(skill)
		_by_id[skill.id] = skill
		if not _by_class.has(skill.class_id):
			_by_class[skill.class_id] = []
		(_by_class[skill.class_id] as Array).append(skill)

	var enemy_configs: Array[Dictionary] = [
		{
			"id": "enemy_brutal_cleave",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_BRUTAL_CLEAVE_NAME",
			"description_key": "SKILL_ENEMY_BRUTAL_CLEAVE_DESC",
			"icon_path": "res://assets/icons/icon_skill_valiant_cleave.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.35),
				SkillEffectData.apply_status("def_down", 2, 0.75),
			],
		},
		{
			"id": "enemy_poison_spit",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_POISON_SPIT_NAME",
			"description_key": "SKILL_ENEMY_POISON_SPIT_DESC",
			"icon_path": "res://assets/icons/icon_skill_venom_volley.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.P_DAMAGE, 1.15),
				SkillEffectData.apply_status("poison", 3, 1.0),
			],
		},
		{
			"id": "enemy_dark_mend",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_DARK_MEND_NAME",
			"description_key": "SKILL_ENEMY_DARK_MEND_DESC",
			"icon_path": "res://assets/icons/icon_skill_holy_mend.png",
			"mana_cost": 24,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.LOWEST_HP_ALLY,
			"effects": [
				SkillEffectData.heal(StatEnums.Type.M_DAMAGE, 1.25, 0.12),
				SkillEffectData.apply_status("atk_up", 2, 1.0),
			],
		},
		{
			"id": "enemy_boss_cataclysm",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_CATACLYSM_NAME",
			"description_key": "SKILL_ENEMY_CATACLYSM_DESC",
			"icon_path": "res://assets/icons/icon_skill_arcane_meteor.png",
			"mana_cost": 35,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.FIRE, StatEnums.Type.M_DAMAGE, 1.30),
				SkillEffectData.apply_status("burn", 2, 1.0),
				SkillEffectData.apply_status("slow", 2, 0.75),
			],
		},
		{
			"id": "enemy_boss_slime_slam",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_SLIME_SLAM_NAME",
			"description_key": "SKILL_ENEMY_SLIME_SLAM_DESC",
			"icon_path": "res://assets/icons/icon_skill_toxic_trap.png",
			"mana_cost": 35,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.P_DAMAGE, 0.90),
				SkillEffectData.apply_status("poison", 2, 1.0),
				SkillEffectData.apply_status("slow", 2, 0.75),
			],
		},
		{
			"id": "enemy_feral_bite",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_FERAL_BITE_NAME",
			"description_key": "SKILL_ENEMY_FERAL_BITE_DESC",
			"icon_path": "res://assets/icons/icon_skill_valiant_cleave.png",
			"mana_cost": 18,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.PHYSICAL, StatEnums.Type.P_DAMAGE, 1.30, 0, 15),
				SkillEffectData.apply_status("def_down", 2, 0.70),
			],
		},
		{
			"id": "enemy_alpha_howl",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_ALPHA_HOWL_NAME",
			"description_key": "SKILL_ENEMY_ALPHA_HOWL_DESC",
			"icon_path": "res://assets/icons/icon_skill_wind_stride.png",
			"mana_cost": 30,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.apply_status("atk_up", 2, 1.0),
				SkillEffectData.apply_status("haste", 2, 1.0),
			],
		},
		{
			"id": "enemy_spore_toxin",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_SPORE_TOXIN_NAME",
			"description_key": "SKILL_ENEMY_SPORE_TOXIN_DESC",
			"icon_path": "res://assets/icons/icon_skill_venom_volley.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.M_DAMAGE, 0.80),
				SkillEffectData.apply_status("spore_poison", 4, 1.0),
			],
		},
		{
			"id": "enemy_mycelium_blight",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_MYCELIUM_BLIGHT_NAME",
			"description_key": "SKILL_ENEMY_MYCELIUM_BLIGHT_DESC",
			"icon_path": "res://assets/icons/icon_skill_toxic_trap.png",
			"mana_cost": 36,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.POISON, StatEnums.Type.M_DAMAGE, 0.60),
				SkillEffectData.apply_status("spore_poison", 4, 1.0),
				SkillEffectData.apply_status("slow", 2, 0.60),
			],
		},
		{
			"id": "enemy_paper_cut",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_PAPER_CUT_NAME",
			"description_key": "SKILL_ENEMY_PAPER_CUT_DESC",
			"icon_path": "res://assets/icons/icon_skill_valiant_cleave.png",
			"mana_cost": 20,
			"cooldown_turns": 2,
			"target_type": CombatEnums.TargetType.SINGLE_ENEMY,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.TRUE, StatEnums.Type.P_DAMAGE, 0.78, 0, 15),
			],
		},
		{
			"id": "enemy_grass_blade_sever",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_GRASS_BLADE_SEVER_NAME",
			"description_key": "SKILL_ENEMY_GRASS_BLADE_SEVER_DESC",
			"icon_path": "res://assets/icons/icon_skill_crushing_blow.png",
			"mana_cost": 36,
			"cooldown_turns": 4,
			"target_type": CombatEnums.TargetType.ALL_ENEMIES,
			"effects": [
				SkillEffectData.damage(CombatEnums.DamageType.TRUE, StatEnums.Type.P_DAMAGE, 0.52),
				SkillEffectData.apply_status("def_down", 2, 0.75),
			],
		},
		{
			"id": "enemy_pollen_patch",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_POLLEN_PATCH_NAME",
			"description_key": "SKILL_ENEMY_POLLEN_PATCH_DESC",
			"icon_path": "res://assets/icons/icon_skill_holy_mend.png",
			"mana_cost": 24,
			"cooldown_turns": 3,
			"target_type": CombatEnums.TargetType.LOWEST_HP_ALLY,
			"effects": [
				SkillEffectData.heal(StatEnums.Type.M_DAMAGE, 1.15, 0.04),
			],
		},
		{
			"id": "enemy_soothing_breeze",
			"class_id": "enemy",
			"slot_index": 0,
			"name_key": "SKILL_ENEMY_SOOTHING_BREEZE_NAME",
			"description_key": "SKILL_ENEMY_SOOTHING_BREEZE_DESC",
			"icon_path": "res://assets/icons/icon_skill_sanctuary_light.png",
			"mana_cost": 32,
			"cooldown_turns": 5,
			"target_type": CombatEnums.TargetType.ALL_ALLIES,
			"effects": [
				SkillEffectData.apply_status("regen", 2, 1.0),
			],
		},
	]

	for e_cfg: Dictionary in enemy_configs:
		var enemy_skill: SkillDefinition = SkillDefinition.new(e_cfg)
		_enemy_catalog.append(enemy_skill)
		_by_id[enemy_skill.id] = enemy_skill
