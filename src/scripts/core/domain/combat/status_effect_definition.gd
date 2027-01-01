class_name StatusEffectDefinition
extends RefCounted

## Static archetype describing a buff or debuff status effect, its stacking behavior, modifiers, and pixel icon.

var id: String = ""
var kind: CombatEnums.StatusKind = CombatEnums.StatusKind.DEF_UP
var name_key: String = ""
var description_key: String = ""
var is_debuff: bool = false
var is_permanent: bool = false
var icon_path: String = ""
var default_duration: int = 2
var max_stacks: int = 1
var stack_behavior: CombatEnums.StackBehavior = CombatEnums.StackBehavior.REFRESH_DURATION
var stat_percent_modifiers: Dictionary = {}
var stat_flat_modifiers: Dictionary = {}
var prevents_action: bool = false
var forces_taunt: bool = false
var dot_damage_type: CombatEnums.DamageType = CombatEnums.DamageType.PHYSICAL

const STAGE_BUFF_STAT_TYPES: Array[StatEnums.Type] = [
	StatEnums.Type.P_DAMAGE,
	StatEnums.Type.M_DAMAGE,
	StatEnums.Type.P_DEFENSE,
	StatEnums.Type.M_DEFENSE,
]

static var _catalog: Array[StatusEffectDefinition] = []
static var _by_id: Dictionary = {}
static var _by_kind: Dictionary = {}


static func is_stage_buff_stat(stat_type: StatEnums.Type) -> bool:
	return STAGE_BUFF_STAT_TYPES.has(stat_type)


static func compute_stage_buff_delta(stat_type: StatEnums.Type, base_value: int, bonus_ratio: float) -> int:
	if bonus_ratio <= 0.0 or base_value <= 0 or not is_stage_buff_stat(stat_type):
		return 0
	return maxi(0, int(round(float(base_value) * (1.0 + bonus_ratio))) - base_value)


static func build_stage_buff_percent_overrides(bonus_ratio: float) -> Dictionary:
	var out: Dictionary = {}
	if bonus_ratio <= 0.0:
		return out
	for stat_type: StatEnums.Type in STAGE_BUFF_STAT_TYPES:
		out[stat_type] = bonus_ratio
	return out


func _init(p_config: Dictionary = {}) -> void:
	id = str(p_config.get("id", ""))
	kind = int(p_config.get("kind", CombatEnums.StatusKind.DEF_UP)) as CombatEnums.StatusKind
	name_key = str(p_config.get("name_key", ""))
	description_key = str(p_config.get("description_key", ""))
	is_debuff = bool(p_config.get("is_debuff", false))
	is_permanent = bool(p_config.get("is_permanent", false))
	icon_path = str(p_config.get("icon_path", ""))
	default_duration = maxi(1, int(p_config.get("default_duration", 2)))
	max_stacks = maxi(1, int(p_config.get("max_stacks", 1)))
	stack_behavior = int(p_config.get("stack_behavior", CombatEnums.StackBehavior.REFRESH_DURATION)) as CombatEnums.StackBehavior
	var pct_raw: Variant = p_config.get("stat_percent_modifiers", {})
	if pct_raw is Dictionary:
		stat_percent_modifiers = (pct_raw as Dictionary).duplicate()
	var flat_raw: Variant = p_config.get("stat_flat_modifiers", {})
	if flat_raw is Dictionary:
		stat_flat_modifiers = (flat_raw as Dictionary).duplicate()
	prevents_action = bool(p_config.get("prevents_action", false))
	forces_taunt = bool(p_config.get("forces_taunt", false))
	dot_damage_type = int(p_config.get("dot_damage_type", CombatEnums.DamageType.PHYSICAL)) as CombatEnums.DamageType


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func get_icon_texture() -> Texture2D:
	if icon_path.is_empty() or not ResourceLoader.exists(icon_path):
		return null
	return ResourceLoader.load(icon_path) as Texture2D


static func get_by_id(effect_id: String) -> StatusEffectDefinition:
	_ensure_catalog()
	return _by_id.get(effect_id, null) as StatusEffectDefinition


static func get_by_kind(status_kind: CombatEnums.StatusKind) -> StatusEffectDefinition:
	_ensure_catalog()
	return _by_kind.get(status_kind, null) as StatusEffectDefinition


static func all_definitions() -> Array[StatusEffectDefinition]:
	_ensure_catalog()
	return _catalog.duplicate()


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	var entries: Array[Dictionary] = [
		{
			"id": "taunt",
			"kind": CombatEnums.StatusKind.TAUNT,
			"name_key": "STATUS_TAUNT_NAME",
			"description_key": "STATUS_TAUNT_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_taunt.png",
			"default_duration": 2,
			"forces_taunt": true,
			"stat_percent_modifiers": {StatEnums.Type.P_DEFENSE: 0.15, StatEnums.Type.M_DEFENSE: 0.15},
		},
		{
			"id": "def_up",
			"kind": CombatEnums.StatusKind.DEF_UP,
			"name_key": "STATUS_DEF_UP_NAME",
			"description_key": "STATUS_DEF_UP_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_def_up.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.P_DEFENSE: 0.30, StatEnums.Type.M_DEFENSE: 0.30},
		},
		{
			"id": "atk_up",
			"kind": CombatEnums.StatusKind.ATK_UP,
			"name_key": "STATUS_ATK_UP_NAME",
			"description_key": "STATUS_ATK_UP_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_atk_up.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.P_DAMAGE: 0.25, StatEnums.Type.M_DAMAGE: 0.25},
		},
		{
			"id": "haste",
			"kind": CombatEnums.StatusKind.HASTE,
			"name_key": "STATUS_HASTE_NAME",
			"description_key": "STATUS_HASTE_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_haste.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.INITIATIVE: 0.30},
			"stat_flat_modifiers": {StatEnums.Type.ATTACK_SPEED: 4},
		},
		{
			"id": "regen",
			"kind": CombatEnums.StatusKind.REGEN,
			"name_key": "STATUS_REGEN_NAME",
			"description_key": "STATUS_REGEN_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_regen.png",
			"default_duration": 2,
		},
		{
			"id": "shield",
			"kind": CombatEnums.StatusKind.SHIELD,
			"name_key": "STATUS_SHIELD_NAME",
			"description_key": "STATUS_SHIELD_DESC",
			"is_debuff": false,
			"icon_path": "res://assets/icons/icon_status_shield.png",
			"default_duration": 2,
			"stack_behavior": CombatEnums.StackBehavior.REPLACE_STRONGER,
		},
		{
			"id": "stun",
			"kind": CombatEnums.StatusKind.STUN,
			"name_key": "STATUS_STUN_NAME",
			"description_key": "STATUS_STUN_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_stun.png",
			"default_duration": 1,
			"prevents_action": true,
		},
		{
			"id": "burn",
			"kind": CombatEnums.StatusKind.BURN,
			"name_key": "STATUS_BURN_NAME",
			"description_key": "STATUS_BURN_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_burn.png",
			"default_duration": 2,
			"max_stacks": 3,
			"stack_behavior": CombatEnums.StackBehavior.STACK_INTENSITY,
			"dot_damage_type": CombatEnums.DamageType.FIRE,
		},
		{
			"id": "poison",
			"kind": CombatEnums.StatusKind.POISON,
			"name_key": "STATUS_POISON_NAME",
			"description_key": "STATUS_POISON_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_poison.png",
			"default_duration": 3,
			"max_stacks": 3,
			"stack_behavior": CombatEnums.StackBehavior.STACK_INTENSITY,
			"dot_damage_type": CombatEnums.DamageType.POISON,
		},
		{
			"id": "slow",
			"kind": CombatEnums.StatusKind.SLOW,
			"name_key": "STATUS_SLOW_NAME",
			"description_key": "STATUS_SLOW_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_slow.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.INITIATIVE: -0.30},
			"stat_flat_modifiers": {StatEnums.Type.ATTACK_SPEED: -4},
		},
		{
			"id": "def_down",
			"kind": CombatEnums.StatusKind.DEF_DOWN,
			"name_key": "STATUS_DEF_DOWN_NAME",
			"description_key": "STATUS_DEF_DOWN_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_def_down.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.P_DEFENSE: -0.25, StatEnums.Type.M_DEFENSE: -0.25},
		},
		{
			"id": "atk_down",
			"kind": CombatEnums.StatusKind.ATK_DOWN,
			"name_key": "STATUS_ATK_DOWN_NAME",
			"description_key": "STATUS_ATK_DOWN_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_atk_down.png",
			"default_duration": 2,
			"stat_percent_modifiers": {StatEnums.Type.P_DAMAGE: -0.25, StatEnums.Type.M_DAMAGE: -0.25},
		},
		{
			"id": "stage_buff",
			"kind": CombatEnums.StatusKind.STAGE_BUFF,
			"name_key": "STATUS_STAGE_BUFF_NAME",
			"description_key": "STATUS_STAGE_BUFF_DESC",
			"is_debuff": false,
			"is_permanent": true,
			"icon_path": "res://assets/icons/icon_status_stage_buff.png",
			"default_duration": 1,
			"stat_percent_modifiers": {
				StatEnums.Type.P_DAMAGE: 0.10,
				StatEnums.Type.M_DAMAGE: 0.10,
				StatEnums.Type.P_DEFENSE: 0.10,
				StatEnums.Type.M_DEFENSE: 0.10,
			},
		},
		{
			"id": "spore_poison",
			"kind": CombatEnums.StatusKind.SPORE_POISON,
			"name_key": "STATUS_SPORE_POISON_NAME",
			"description_key": "STATUS_SPORE_POISON_DESC",
			"is_debuff": true,
			"icon_path": "res://assets/icons/icon_status_spore_poison.png",
			"default_duration": 4,
			"max_stacks": 3,
			"stack_behavior": CombatEnums.StackBehavior.STACK_INTENSITY,
			"dot_damage_type": CombatEnums.DamageType.POISON,
		},
	]

	for entry: Dictionary in entries:
		var def_obj: StatusEffectDefinition = StatusEffectDefinition.new(entry)
		_catalog.append(def_obj)
		_by_id[def_obj.id] = def_obj
		_by_kind[def_obj.kind] = def_obj
