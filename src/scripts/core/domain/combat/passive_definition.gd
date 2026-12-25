class_name PassiveDefinition
extends Resource

## Definition of a passive class ability granting static flat stats and/or compact combat hooks.

@export var id: String = ""
@export var class_id: String = ""
@export var name_key: String = ""
@export var description_key: String = ""
@export_file("*.png") var icon_path: String = ""
@export var stat_bonuses: Dictionary = {}
@export var combat_effects: Dictionary = {}

static var _catalog: Array[PassiveDefinition] = []
static var _by_id: Dictionary = {}
static var _by_class: Dictionary = {}


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func get_icon_texture() -> Texture2D:
	if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
		return null
	return ResourceLoader.load(icon_path) as Texture2D


func get_stat_bonuses_typed() -> Dictionary:
	var out: Dictionary = {}
	for raw_k: Variant in stat_bonuses.keys():
		var val: int = int(stat_bonuses[raw_k])
		if val == 0:
			continue
		var s_type: StatEnums.Type = int(str(raw_k)) as StatEnums.Type
		out[s_type] = int(out.get(s_type, 0)) + val
	return out


func format_stat_bonuses_summary() -> String:
	var typed: Dictionary = get_stat_bonuses_typed()
	if typed.is_empty():
		return ""
	var parts: Array[String] = []
	for s_type: StatEnums.Type in StatEnums.all_types():
		if not typed.has(s_type):
			continue
		var amt: int = int(typed[s_type])
		if amt == 0:
			continue
		var label: String = StatEnums.get_short_name(s_type)
		if label.is_empty():
			label = StatEnums.get_long_name(s_type)
		var sign_str: String = "+" if amt > 0 else ""
		parts.append("%s%d %s" % [sign_str, amt, label])
	return ", ".join(parts)


static func get_by_id(passive_id: String) -> PassiveDefinition:
	_ensure_catalog()
	return _by_id.get(passive_id.strip_edges(), null) as PassiveDefinition


static func get_passives_for_class(p_class_id: String) -> Array[PassiveDefinition]:
	_ensure_catalog()
	var normalized: String = ClassVisualProfile.normalize_class_id(p_class_id)
	var list: Variant = _by_class.get(normalized, [])
	var out: Array[PassiveDefinition] = []
	if list is Array:
		for item: Variant in list as Array:
			if item is PassiveDefinition:
				out.append(item as PassiveDefinition)
	return out


static func all_passives() -> Array[PassiveDefinition]:
	_ensure_catalog()
	return _catalog.duplicate()


static func _make(cfg: Dictionary) -> PassiveDefinition:
	var p: PassiveDefinition = PassiveDefinition.new()
	p.id = str(cfg.get("id", ""))
	p.class_id = str(cfg.get("class_id", ""))
	p.name_key = str(cfg.get("name_key", ""))
	p.description_key = str(cfg.get("description_key", ""))
	p.icon_path = str(cfg.get("icon_path", ""))
	p.stat_bonuses = (cfg.get("stat_bonuses", {}) as Dictionary).duplicate()
	p.combat_effects = (cfg.get("combat_effects", {}) as Dictionary).duplicate(true)
	return p


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	var configs: Array[Dictionary] = [
		# Knight (6 passives)
		{
			"id": "passive_knight_bulwark",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_BULWARK_NAME",
			"description_key": "PASSIVE_KNIGHT_BULWARK_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_bulwark.png",
			"stat_bonuses": {
				int(StatEnums.Type.P_DEFENSE): 12,
				int(StatEnums.Type.M_DEFENSE): 8,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_knight_battle_vigor",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_BATTLE_VIGOR_NAME",
			"description_key": "PASSIVE_KNIGHT_BATTLE_VIGOR_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_battle_vigor.png",
			"stat_bonuses": {
				int(StatEnums.Type.STRENGTH): 10,
				int(StatEnums.Type.BLOCK_CHANCE): 5,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_knight_fortress",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_FORTRESS_NAME",
			"description_key": "PASSIVE_KNIGHT_FORTRESS_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_fortress.png",
			"stat_bonuses": {
				int(StatEnums.Type.BLOCK_CHANCE): 10,
			},
			"combat_effects": {
				"battle_start_self_shield_hp_ratio": 0.15,
				"battle_start_shield_duration": 2,
			},
		},
		{
			"id": "passive_knight_unyielding",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_UNYIELDING_NAME",
			"description_key": "PASSIVE_KNIGHT_UNYIELDING_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_unyielding.png",
			"stat_bonuses": {
				int(StatEnums.Type.ENDURANCE): 10,
			},
			"combat_effects": {
				"low_hp_self_rescue_threshold": 0.35,
				"low_hp_self_rescue_heal_ratio": 0.20,
				"low_hp_self_rescue_status": "def_up",
				"low_hp_self_rescue_duration": 2,
			},
		},
		{
			"id": "passive_knight_crushing_momentum",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_CRUSHING_MOMENTUM_NAME",
			"description_key": "PASSIVE_KNIGHT_CRUSHING_MOMENTUM_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_crushing_momentum.png",
			"stat_bonuses": {
				int(StatEnums.Type.STRENGTH): 8,
			},
			"combat_effects": {
				"damage_bonus_pct_by_type": {int(CombatEnums.DamageType.PHYSICAL): 0.15},
			},
		},
		{
			"id": "passive_knight_warlord_rush",
			"class_id": "knight",
			"name_key": "PASSIVE_KNIGHT_WARLORD_RUSH_NAME",
			"description_key": "PASSIVE_KNIGHT_WARLORD_RUSH_DESC",
			"icon_path": "res://assets/icons/icon_passive_knight_warlord_rush.png",
			"stat_bonuses": {
				int(StatEnums.Type.ATTACK_SPEED): 10,
			},
			"combat_effects": {
				"on_action_bonus_mana": 5,
			},
		},
		# Mage (6 passives)
		{
			"id": "passive_mage_mana_flow",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_MANA_FLOW_NAME",
			"description_key": "PASSIVE_MAGE_MANA_FLOW_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_mana_flow.png",
			"stat_bonuses": {
				int(StatEnums.Type.MANA_REGENERATION): 6,
				int(StatEnums.Type.MAX_MANA): 25,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_mage_arcane_focus",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_ARCANE_FOCUS_NAME",
			"description_key": "PASSIVE_MAGE_ARCANE_FOCUS_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_arcane_focus.png",
			"stat_bonuses": {
				int(StatEnums.Type.M_DAMAGE): 12,
				int(StatEnums.Type.CRIT_CHANCE): 14,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_mage_wildfire",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_WILDFIRE_NAME",
			"description_key": "PASSIVE_MAGE_WILDFIRE_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_wildfire.png",
			"stat_bonuses": {
				int(StatEnums.Type.FIRE_DAMAGE): 10,
			},
			"combat_effects": {
				"damage_bonus_pct_by_type": {int(CombatEnums.DamageType.FIRE): 0.20},
				"dot_potency_bonus_pct_by_status": {"burn": 0.20},
			},
		},
		{
			"id": "passive_mage_critical_heat",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_CRITICAL_HEAT_NAME",
			"description_key": "PASSIVE_MAGE_CRITICAL_HEAT_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_critical_heat.png",
			"stat_bonuses": {
				int(StatEnums.Type.CRIT_CHANCE): 18,
				int(StatEnums.Type.CRIT_DAMAGE): 25,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_mage_frostbite",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_FROSTBITE_NAME",
			"description_key": "PASSIVE_MAGE_FROSTBITE_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_frostbite.png",
			"stat_bonuses": {
				int(StatEnums.Type.M_DAMAGE): 8,
			},
			"combat_effects": {
				"damage_bonus_pct_by_type": {int(CombatEnums.DamageType.ICE): 0.20},
				"bonus_damage_vs_cc_pct": 0.15,
			},
		},
		{
			"id": "passive_mage_ice_barrier",
			"class_id": "mage",
			"name_key": "PASSIVE_MAGE_ICE_BARRIER_NAME",
			"description_key": "PASSIVE_MAGE_ICE_BARRIER_DESC",
			"icon_path": "res://assets/icons/icon_passive_mage_ice_barrier.png",
			"stat_bonuses": {
				int(StatEnums.Type.M_DEFENSE): 12,
			},
			"combat_effects": {
				"battle_start_self_shield_mdmg_ratio": 1.20,
				"battle_start_shield_duration": 2,
			},
		},
		# Ranger (6 passives)
		{
			"id": "passive_ranger_keen_eye",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_KEEN_EYE_NAME",
			"description_key": "PASSIVE_RANGER_KEEN_EYE_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_keen_eye.png",
			"stat_bonuses": {
				int(StatEnums.Type.AIM): 18,
				int(StatEnums.Type.CRIT_CHANCE): 12,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_ranger_nimble_step",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_NIMBLE_STEP_NAME",
			"description_key": "PASSIVE_RANGER_NIMBLE_STEP_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_nimble_step.png",
			"stat_bonuses": {
				int(StatEnums.Type.EVASION): 16,
				int(StatEnums.Type.ATTACK_SPEED): 12,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_ranger_deadeye",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_DEADEYE_NAME",
			"description_key": "PASSIVE_RANGER_DEADEYE_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_deadeye.png",
			"stat_bonuses": {
				int(StatEnums.Type.CRIT_DAMAGE): 25,
			},
			"combat_effects": {
				"single_target_damage_bonus_pct": 0.15,
			},
		},
		{
			"id": "passive_ranger_hawkeye_focus",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_HAWKEYE_FOCUS_NAME",
			"description_key": "PASSIVE_RANGER_HAWKEYE_FOCUS_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_hawkeye_focus.png",
			"stat_bonuses": {
				int(StatEnums.Type.CRIT_CHANCE): 10,
			},
			"combat_effects": {
				"on_crit_bonus_mana": 8,
			},
		},
		{
			"id": "passive_ranger_virulent_toxins",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_VIRULENT_TOXINS_NAME",
			"description_key": "PASSIVE_RANGER_VIRULENT_TOXINS_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_virulent_toxins.png",
			"stat_bonuses": {
				int(StatEnums.Type.POISON_DAMAGE): 10,
			},
			"combat_effects": {
				"damage_bonus_pct_by_type": {int(CombatEnums.DamageType.POISON): 0.25},
				"dot_potency_bonus_pct_by_status": {"poison": 0.25},
			},
		},
		{
			"id": "passive_ranger_pack_hunter",
			"class_id": "ranger",
			"name_key": "PASSIVE_RANGER_PACK_HUNTER_NAME",
			"description_key": "PASSIVE_RANGER_PACK_HUNTER_DESC",
			"icon_path": "res://assets/icons/icon_passive_ranger_pack_hunter.png",
			"stat_bonuses": {
				int(StatEnums.Type.INITIATIVE): 14,
				int(StatEnums.Type.ATTACK_SPEED): 14,
			},
			"combat_effects": {},
		},
		# Cleric (6 passives)
		{
			"id": "passive_cleric_devotion",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_DEVOTION_NAME",
			"description_key": "PASSIVE_CLERIC_DEVOTION_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_devotion.png",
			"stat_bonuses": {
				int(StatEnums.Type.MANA_REGENERATION): 6,
				int(StatEnums.Type.WISDOM): 10,
			},
			"combat_effects": {},
		},
		{
			"id": "passive_cleric_blessed_mending",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_BLESSED_MENDING_NAME",
			"description_key": "PASSIVE_CLERIC_BLESSED_MENDING_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_blessed_mending.png",
			"stat_bonuses": {
				int(StatEnums.Type.M_DAMAGE): 10,
			},
			"combat_effects": {
				"heal_bonus_pct": 0.15,
			},
		},
		{
			"id": "passive_cleric_radiant_grace",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_RADIANT_GRACE_NAME",
			"description_key": "PASSIVE_CLERIC_RADIANT_GRACE_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_radiant_grace.png",
			"stat_bonuses": {
				int(StatEnums.Type.WISDOM): 10,
			},
			"combat_effects": {
				"heal_bonus_pct": 0.20,
			},
		},
		{
			"id": "passive_cleric_miracle_rescue",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_MIRACLE_RESCUE_NAME",
			"description_key": "PASSIVE_CLERIC_MIRACLE_RESCUE_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_miracle_rescue.png",
			"stat_bonuses": {
				int(StatEnums.Type.MAX_MANA): 25,
			},
			"combat_effects": {
				"low_hp_ally_rescue_threshold": 0.30,
				"low_hp_ally_rescue_heal_ratio": 0.22,
			},
		},
		{
			"id": "passive_cleric_sacred_ward",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_SACRED_WARD_NAME",
			"description_key": "PASSIVE_CLERIC_SACRED_WARD_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_sacred_ward.png",
			"stat_bonuses": {
				int(StatEnums.Type.M_DEFENSE): 10,
			},
			"combat_effects": {
				"shield_bonus_pct": 0.25,
			},
		},
		{
			"id": "passive_cleric_aegis_oath",
			"class_id": "cleric",
			"name_key": "PASSIVE_CLERIC_AEGIS_OATH_NAME",
			"description_key": "PASSIVE_CLERIC_AEGIS_OATH_DESC",
			"icon_path": "res://assets/icons/icon_passive_cleric_aegis_oath.png",
			"stat_bonuses": {
				int(StatEnums.Type.ENDURANCE): 10,
			},
			"combat_effects": {
				"battle_start_team_shield_hp_ratio": 0.12,
				"battle_start_shield_duration": 2,
			},
		},
	]

	for cfg: Dictionary in configs:
		var p: PassiveDefinition = _make(cfg)
		_catalog.append(p)
		_by_id[p.id] = p
		if not _by_class.has(p.class_id):
			_by_class[p.class_id] = []
		(_by_class[p.class_id] as Array).append(p)
