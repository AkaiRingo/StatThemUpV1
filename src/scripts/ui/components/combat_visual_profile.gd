class_name CombatVisualProfile
extends RefCounted

## Central presentation mapping for combat attack styles (melee leap vs ranged projectile),
## per-skill pixelfx delivery specs, and looping status-effect overlay definitions.

enum AttackStyle {
	MELEE = 0,
	RANGED = 1,
}

enum DeliveryMode {
	MELEE_LEAP = 0,
	MELEE_CENTER_CLEAVE = 1,
	PROJECTILE = 2,
	PROJECTILE_VOLLEY = 3,
	TARGET_VFX = 4,
	AOE_CENTER_VFX = 5,
	SELF_VFX = 6,
}

const MAX_STATUS_OVERLAYS_PER_UNIT: int = 3
const PROJECTILE_PACE_SCALE: float = 0.90
const ABILITY_PACE_SCALE: float = 0.90
const MELEE_ENEMY_IDS: Array[String] = ["crypt_assassin", "frost_stalker", "wolf", "boss_alpha_wolf", "boss_elite_mushroom"]
const POISON_SPITTER_ENEMY_IDS: Array[String] = ["purple_slime", "mushroom"]
const IMPACT_CENTER_VFX_NAMES: Array[String] = [
	"spark_burst",
	"vfx_impact_hit",
	"vfx_impact_crit",
	"vfx_impact_block",
	"vfx_fire_burst",
]

const _SKILL_SPECS: Dictionary = {
	"knight_shield_bash": {
		"delivery": DeliveryMode.MELEE_LEAP,
		"cast_accent_color": Color(1.0, 0.44, 0.36, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"cast_vfx": "vfx_shield_bash",
		"cast_scale": 2.5,
		"cast_speed_scale": 1.0,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.2,
		"impact_tint": Color(1.0, 0.56, 0.44, 1.0),
	},
	"knight_iron_bastion": {
		"delivery": DeliveryMode.SELF_VFX,
		"cast_accent_color": Color(1.0, 0.88, 0.45, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "vfx_iron_bastion",
		"impact_scale": 2.5,
		"impact_tint": Color(1.0, 0.90, 0.56, 1.0),
		"impact_additive": false,
	},
	"knight_valiant_cleave": {
		"delivery": DeliveryMode.MELEE_CENTER_CLEAVE,
		"cast_accent_color": Color(0.55, 0.85, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"cast_vfx": "vfx_melee_cleave",
		"cast_scale": 2.5,
		"cast_speed_scale": 1.0,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.2,
	},
	"knight_guard_strike": {
		"delivery": DeliveryMode.MELEE_LEAP,
		"cast_accent_color": Color(0.72, 0.86, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.2,
		"cast_vfx": "vfx_guard_strike",
		"cast_scale": 2.3,
		"cast_speed_scale": 1.05,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.1,
	},
	"knight_aegis_wall": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.45, 0.80, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.35,
		"aoe_vfx": "vfx_iron_bastion",
		"aoe_scale": 2.6,
		"aoe_tint": Color(0.45, 0.80, 1.15, 1.0),
		"aoe_additive": false,
		"impact_vfx": "vfx_iron_bastion",
		"impact_scale": 2.0,
		"impact_tint": Color(0.45, 0.80, 1.15, 1.0),
		"impact_additive": false,
	},
	"knight_crushing_blow": {
		"delivery": DeliveryMode.MELEE_LEAP,
		"cast_accent_color": Color(1.0, 0.56, 0.38, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.4,
		"cast_vfx": "vfx_melee_cleave",
		"cast_scale": 2.6,
		"cast_speed_scale": 0.95,
		"impact_vfx": "vfx_impact_crit",
		"impact_scale": 2.5,
		"impact_tint": Color(1.0, 0.65, 0.42, 1.0),
	},
	"mage_arcane_bolt": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_arcane",
		"projectile_scale": 3.8,
		"projectile_arc": 4.0,
		"projectile_additive": false,
		"projectile_duration": 0.30,
		"trail_color": Color(0.74, 0.52, 1.0, 1.0),
		"trail_width": 10.0,
		"cast_accent_color": Color(0.78, 0.56, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "",
		"suppress_impact_vfx": true,
	},
	"mage_arcane_barrier": {
		"delivery": DeliveryMode.SELF_VFX,
		"cast_accent_color": Color(0.84, 0.44, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "vfx_radiant_aegis",
		"impact_scale": 2.4,
		"impact_tint": Color(0.84, 0.44, 1.0, 1.0),
		"impact_additive": false,
	},
	"mage_ice_lance": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_pierce",
		"projectile_scale": 2.6,
		"projectile_arc": 0.0,
		"projectile_speed_mult": 1.3,
		"projectile_duration": 0.30,
		"projectile_additive": false,
		"trail_color": Color(0.54, 0.88, 1.0, 1.0),
		"trail_width": 7.0,
		"cast_accent_color": Color(0.58, 0.92, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.4,
		"impact_vfx": "vfx_frost_nova",
		"impact_scale": 2.2,
		"impact_speed_scale": 1.15,
	},
	"ranger_quick_shot": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_arrow",
		"projectile_scale": 2.4,
		"projectile_arc": 6.0,
		"projectile_speed_mult": 1.3,
		"projectile_duration": 0.26,
		"projectile_additive": false,
		"trail_color": Color(0.66, 0.95, 0.70, 1.0),
		"trail_width": 4.0,
		"cast_accent_color": Color(0.62, 0.95, 0.66, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.15,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.0,
	},
	"ranger_snipe": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_pierce",
		"projectile_scale": 2.7,
		"projectile_arc": 0.0,
		"projectile_speed_mult": 1.45,
		"projectile_duration": 0.28,
		"projectile_additive": false,
		"trail_color": Color(1.0, 0.86, 0.42, 1.0),
		"trail_width": 7.0,
		"cast_accent_color": Color(1.0, 0.84, 0.38, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.45,
		"impact_vfx": "vfx_impact_crit",
		"impact_scale": 2.7,
		"impact_tint": Color(1.0, 0.88, 0.46, 1.0),
	},
	"ranger_toxic_trap": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.46, 0.96, 0.38, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"aoe_vfx": "vfx_poison_splash",
		"aoe_scale": 2.6,
		"aoe_speed_scale": 1.0,
		"impact_vfx": "vfx_poison_splash",
		"impact_scale": 2.1,
	},
	"cleric_smite_light": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_holy",
		"projectile_scale": 2.4,
		"projectile_arc": 10.0,
		"projectile_additive": false,
		"projectile_duration": 0.32,
		"trail_color": Color(1.0, 0.92, 0.56, 1.0),
		"trail_width": 6.0,
		"cast_accent_color": Color(1.0, 0.92, 0.58, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.3,
		"impact_tint": Color(1.0, 0.94, 0.62, 1.0),
	},
	"cleric_divine_burst": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(1.0, 0.95, 0.66, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.4,
		"aoe_vfx": "vfx_heal_aoe",
		"aoe_scale": 2.6,
		"aoe_additive": false,
		"impact_vfx": "vfx_holy_heal",
		"impact_scale": 2.1,
		"impact_additive": false,
	},
	"cleric_guardian_ward": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.36, 0.98, 0.60, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.4,
		"aoe_vfx": "vfx_heal_aoe",
		"aoe_scale": 2.7,
		"aoe_tint": Color(0.42, 1.0, 0.65, 1.0),
		"aoe_additive": false,
		"impact_vfx": "vfx_radiant_aegis",
		"impact_scale": 2.0,
		"impact_tint": Color(0.42, 1.0, 0.65, 1.0),
		"impact_additive": false,
	},
	"mage_fireball": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_fireball",
		"projectile_scale": 2.5,
		"projectile_arc": 14.0,
		"projectile_additive": false,
		"projectile_duration": 0.34,
		"trail_color": Color(1.0, 0.52, 0.16, 1.0),
		"trail_width": 8.0,
		"cast_accent_color": Color(1.0, 0.58, 0.22, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.4,
		"impact_vfx": "vfx_fire_burst",
		"impact_scale": 2.5,
		"impact_speed_scale": 1.0,
		"impact_additive": false,
	},
	"mage_frost_nova": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.58, 0.90, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.35,
		"aoe_vfx": "vfx_frost_nova",
		"aoe_scale": 2.5,
		"aoe_speed_scale": 1.0,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.2,
		"impact_tint": Color(0.60, 0.92, 1.0, 1.0),
	},
	"mage_arcane_meteor": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.76, 0.58, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.5,
		"aoe_vfx": "vfx_arcane_burst",
		"aoe_scale": 2.5,
		"aoe_speed_scale": 1.0,
		"aoe_additive": false,
		"impact_vfx": "vfx_impact_crit",
		"impact_scale": 2.2,
		"impact_tint": Color(0.84, 0.72, 1.0, 1.0),
	},
	"ranger_piercing_shot": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_pierce",
		"projectile_scale": 2.5,
		"projectile_arc": 0.0,
		"projectile_speed_mult": 1.25,
		"projectile_duration": 0.34,
		"projectile_additive": false,
		"trail_color": Color(0.55, 0.92, 1.0, 1.0),
		"trail_width": 7.0,
		"cast_accent_color": Color(0.55, 0.94, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.35,
		"impact_vfx": "vfx_impact_crit",
		"impact_scale": 2.5,
		"impact_tint": Color(0.70, 0.96, 1.0, 1.0),
	},
	"ranger_venom_volley": {
		"delivery": DeliveryMode.PROJECTILE_VOLLEY,
		"projectile_vfx": "vfx_proj_venom_arrow",
		"projectile_scale": 2.5,
		"projectile_arc": 32.0,
		"projectile_duration": 0.34,
		"projectile_additive": false,
		"trail_color": Color(0.42, 0.95, 0.36, 1.0),
		"trail_width": 5.0,
		"cast_accent_color": Color(0.45, 0.98, 0.42, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"impact_vfx": "vfx_poison_splash",
		"impact_scale": 2.5,
		"impact_speed_scale": 1.0,
	},
	"ranger_wind_stride": {
		"delivery": DeliveryMode.TARGET_VFX,
		"cast_accent_color": Color(0.55, 0.95, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"impact_vfx": "vfx_wind_stride",
		"impact_scale": 2.5,
		"impact_additive": false,
	},
	"cleric_holy_mend": {
		"delivery": DeliveryMode.TARGET_VFX,
		"cast_accent_color": Color(1.0, 0.94, 0.62, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "vfx_holy_heal",
		"impact_scale": 2.5,
		"impact_speed_scale": 1.0,
		"impact_additive": false,
	},
	"cleric_radiant_aegis": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(1.0, 0.95, 0.46, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.35,
		"aoe_vfx": "vfx_radiant_aegis",
		"aoe_scale": 2.5,
		"aoe_speed_scale": 1.0,
		"aoe_tint": Color(1.15, 1.02, 0.50, 1.0),
		"aoe_additive": false,
	},
	"cleric_sanctuary_light": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(1.0, 0.95, 0.68, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.45,
		"aoe_vfx": "vfx_heal_aoe",
		"aoe_scale": 2.5,
		"aoe_speed_scale": 1.0,
		"aoe_additive": false,
		"impact_vfx": "vfx_holy_heal",
		"impact_scale": 2.3,
		"impact_speed_scale": 1.0,
		"impact_additive": false,
	},
	"enemy_brutal_cleave": {
		"delivery": DeliveryMode.MELEE_LEAP,
		"cast_accent_color": Color(1.0, 0.45, 0.38, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"cast_vfx": "vfx_melee_cleave",
		"cast_scale": 2.25,
		"cast_speed_scale": 1.0,
		"cast_tint": Color(1.0, 0.42, 0.36, 1.0),
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.3,
	},
	"enemy_poison_spit": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_poison",
		"projectile_scale": 2.5,
		"projectile_arc": 22.0,
		"projectile_additive": false,
		"projectile_duration": 0.34,
		"trail_color": Color(0.32, 0.95, 0.48, 1.0),
		"trail_width": 6.0,
		"cast_accent_color": Color(0.36, 0.96, 0.50, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.2,
		"impact_vfx": "vfx_poison_splash",
		"impact_scale": 2.5,
		"impact_speed_scale": 1.0,
	},
	"enemy_dark_mend": {
		"delivery": DeliveryMode.TARGET_VFX,
		"cast_accent_color": Color(0.78, 0.45, 1.0, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.3,
		"impact_vfx": "vfx_holy_heal",
		"impact_scale": 2.5,
		"impact_speed_scale": 1.0,
		"impact_tint": Color(0.80, 0.48, 1.0, 1.0),
		"impact_additive": false,
	},
	"enemy_boss_cataclysm": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(1.0, 0.46, 0.20, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.65,
		"aoe_vfx": "vfx_boss_cataclysm",
		"aoe_scale": 2.65,
		"aoe_speed_scale": 1.0,
		"aoe_additive": false,
		"impact_vfx": "vfx_impact_crit",
		"impact_scale": 2.3,
		"impact_tint": Color(1.0, 0.56, 0.28, 1.0),
	},
	"enemy_boss_slime_slam": {
		"delivery": DeliveryMode.MELEE_CENTER_CLEAVE,
		"cast_accent_color": Color(0.48, 0.96, 0.36, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.55,
		"cast_vfx": "vfx_boss_slime_slam",
		"cast_scale": 2.65,
		"cast_speed_scale": 1.0,
		"cast_additive": false,
		"impact_vfx": "vfx_poison_splash",
		"impact_scale": 2.2,
		"impact_speed_scale": 1.0,
	},
	"enemy_feral_bite": {
		"delivery": DeliveryMode.MELEE_LEAP,
		"cast_accent_color": Color(0.95, 0.36, 0.30, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"cast_vfx": "vfx_melee_slash",
		"cast_scale": 2.35,
		"cast_speed_scale": 1.1,
		"cast_tint": Color(0.95, 0.38, 0.32, 1.0),
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.3,
		"impact_tint": Color(1.0, 0.48, 0.38, 1.0),
	},
	"enemy_alpha_howl": {
		"delivery": DeliveryMode.TARGET_VFX,
		"cast_accent_color": Color(1.0, 0.72, 0.34, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.45,
		"impact_vfx": "vfx_wind_stride",
		"impact_scale": 2.5,
		"impact_tint": Color(1.0, 0.74, 0.36, 1.0),
		"impact_additive": false,
	},
	"enemy_spore_toxin": {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_slime_purple",
		"projectile_scale": 2.6,
		"projectile_arc": 20.0,
		"projectile_additive": false,
		"projectile_duration": 0.34,
		"trail_color": Color(0.72, 0.40, 0.96, 1.0),
		"trail_width": 6.5,
		"cast_accent_color": Color(0.76, 0.44, 0.98, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.25,
		"impact_vfx": "vfx_slime_purple_splash",
		"impact_scale": 2.55,
		"impact_speed_scale": 1.0,
	},
	"enemy_mycelium_blight": {
		"delivery": DeliveryMode.AOE_CENTER_VFX,
		"cast_accent_color": Color(0.74, 0.38, 0.96, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.6,
		"aoe_vfx": "vfx_poison_splash",
		"aoe_scale": 2.85,
		"aoe_speed_scale": 0.95,
		"aoe_tint": Color(0.84, 0.56, 1.0, 1.0),
		"impact_vfx": "vfx_slime_purple_splash",
		"impact_scale": 2.35,
		"impact_speed_scale": 1.0,
	},
}

const _STATUS_LOOP_SPECS: Dictionary = {
	CombatEnums.StatusKind.STUN: {
		"vfx_name": "vfx_status_stunned",
		"priority": 100,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.SHIELD: {
		"vfx_name": "vfx_status_shield",
		"priority": 90,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.BURN: {
		"vfx_name": "vfx_status_burn",
		"priority": 80,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.SPORE_POISON: {
		"vfx_name": "vfx_status_poison",
		"priority": 78,
		"scale": 2.65,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.POISON: {
		"vfx_name": "vfx_status_poison",
		"priority": 75,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.TAUNT: {
		"vfx_name": "vfx_status_taunt",
		"priority": 70,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": true,
	},
	CombatEnums.StatusKind.HASTE: {
		"vfx_name": "vfx_status_haste",
		"priority": 60,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.SLOW: {
		"vfx_name": "vfx_status_slow",
		"priority": 55,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.REGEN: {
		"vfx_name": "vfx_status_regen",
		"priority": 50,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.ATK_UP: {
		"vfx_name": "vfx_status_buff",
		"priority": 30,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.DEF_UP: {
		"vfx_name": "vfx_status_buff",
		"priority": 30,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.ATK_DOWN: {
		"vfx_name": "vfx_status_debuff",
		"priority": 25,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
	CombatEnums.StatusKind.DEF_DOWN: {
		"vfx_name": "vfx_status_debuff",
		"priority": 25,
		"scale": 2.5,
		"offset": Vector2(0.0, 0.0),
		"additive": false,
		"behind": false,
	},
}


static func uses_impact_center_anchor(vfx_name: String) -> bool:
	return IMPACT_CENTER_VFX_NAMES.has(vfx_name)


static func get_unit_class_id(unit: CombatUnit) -> String:
	if unit == null:
		return ClassVisualProfile.DEFAULT_CLASS_ID
	if unit.character != null:
		return ClassVisualProfile.normalize_class_id(unit.character.base_class_id)
	if unit.enemy_def != null:
		return ClassVisualProfile.normalize_class_id(unit.enemy_def.archetype_class_id)
	if not unit.fallback_archetype_class_id.is_empty():
		return ClassVisualProfile.normalize_class_id(unit.fallback_archetype_class_id)
	return ClassVisualProfile.DEFAULT_CLASS_ID


static func get_unit_attack_style(unit: CombatUnit) -> AttackStyle:
	if unit == null:
		return AttackStyle.MELEE
	if unit.enemy_def != null:
		if MELEE_ENEMY_IDS.has(unit.enemy_def.id):
			return AttackStyle.MELEE
		var arch: String = ClassVisualProfile.normalize_class_id(unit.enemy_def.archetype_class_id)
		return AttackStyle.MELEE if arch == "knight" else AttackStyle.RANGED
	var cls_id: String = get_unit_class_id(unit)
	return AttackStyle.MELEE if cls_id == "knight" else AttackStyle.RANGED


static func get_basic_attack_spec(actor: CombatUnit) -> Dictionary:
	if get_unit_attack_style(actor) == AttackStyle.MELEE:
		return {
			"delivery": DeliveryMode.MELEE_LEAP,
			"cast_accent_color": Color(1.0, 0.90, 0.58, 1.0),
			"muzzle_vfx": "spark_burst",
			"muzzle_scale": 1.15,
			"cast_vfx": "vfx_melee_slash",
			"cast_scale": 2.5,
			"cast_speed_scale": 1.0,
			"impact_vfx": "vfx_impact_hit",
			"impact_scale": 2.5,
		}

	if actor != null and actor.enemy_def != null and POISON_SPITTER_ENEMY_IDS.has(actor.enemy_def.id):
		return {
			"delivery": DeliveryMode.PROJECTILE,
			"projectile_vfx": "vfx_proj_slime_purple",
			"projectile_scale": 2.5,
			"projectile_arc": 22.0,
			"projectile_additive": false,
			"projectile_duration": 0.34,
			"trail_color": Color(0.68, 0.44, 0.92, 1.0),
			"trail_width": 6.0,
			"cast_accent_color": Color(0.76, 0.54, 0.96, 1.0),
			"muzzle_vfx": "spark_burst",
			"muzzle_scale": 1.15,
			"impact_vfx": "vfx_slime_purple_splash",
			"impact_scale": 2.4,
			"impact_speed_scale": 1.0,
		}

	var cls_id: String = get_unit_class_id(actor)
	match cls_id:
		"mage":
			return {
				"delivery": DeliveryMode.PROJECTILE,
				"projectile_vfx": "vfx_proj_arcane",
				"projectile_scale": 2.5,
				"projectile_arc": 6.0,
				"projectile_additive": false,
				"projectile_duration": 0.34,
				"trail_color": Color(0.68, 0.56, 1.0, 1.0),
				"trail_width": 6.0,
				"cast_accent_color": Color(0.76, 0.62, 1.0, 1.0),
				"muzzle_vfx": "spark_burst",
				"muzzle_scale": 1.2,
				"impact_vfx": "vfx_impact_hit",
				"impact_scale": 2.3,
				"impact_tint": Color(0.82, 0.68, 1.0, 1.0),
				"impact_additive": false,
			}
		"cleric":
			return {
				"delivery": DeliveryMode.PROJECTILE,
				"projectile_vfx": "vfx_proj_holy",
				"projectile_scale": 2.5,
				"projectile_arc": 6.0,
				"projectile_additive": false,
				"projectile_duration": 0.34,
				"trail_color": Color(1.0, 0.88, 0.42, 1.0),
				"trail_width": 6.0,
				"cast_accent_color": Color(1.0, 0.92, 0.55, 1.0),
				"muzzle_vfx": "spark_burst",
				"muzzle_scale": 1.2,
				"impact_vfx": "vfx_impact_hit",
				"impact_scale": 2.3,
				"impact_tint": Color(1.0, 0.92, 0.55, 1.0),
				"impact_additive": false,
			}
	return {
		"delivery": DeliveryMode.PROJECTILE,
		"projectile_vfx": "vfx_proj_arrow",
		"projectile_scale": 2.5,
		"projectile_arc": 28.0,
		"projectile_additive": false,
		"projectile_duration": 0.34,
		"trail_color": Color(1.0, 0.93, 0.72, 1.0),
		"trail_width": 5.0,
		"cast_accent_color": Color(1.0, 0.92, 0.65, 1.0),
		"muzzle_vfx": "spark_burst",
		"muzzle_scale": 1.1,
		"impact_vfx": "vfx_impact_hit",
		"impact_scale": 2.5,
	}


static func get_skill_spec(skill_id: String, actor: CombatUnit) -> Dictionary:
	if _SKILL_SPECS.has(skill_id):
		var spec: Dictionary = (_SKILL_SPECS[skill_id] as Dictionary).duplicate()
		if skill_id == "enemy_poison_spit" and actor != null and actor.enemy_def != null and POISON_SPITTER_ENEMY_IDS.has(actor.enemy_def.id):
			spec["projectile_vfx"] = "vfx_proj_slime_purple"
			spec["trail_color"] = Color(0.68, 0.44, 0.92, 1.0)
			spec["cast_accent_color"] = Color(0.76, 0.54, 0.96, 1.0)
			spec["impact_vfx"] = "vfx_slime_purple_splash"
		return spec
	return get_basic_attack_spec(actor)


const _SHIELD_SOURCE_VISUALS: Dictionary = {
	"knight_iron_bastion": {
		"tint": Color(1.0, 0.84, 0.36, 1.0),
		"scale": Vector2(2.55, 2.55),
	},
	"knight_aegis_wall": {
		"tint": Color(0.36, 0.72, 1.0, 1.0),
		"scale": Vector2(2.65, 2.35),
	},
	"passive_knight_fortress": {
		"tint": Color(0.95, 0.58, 0.28, 1.0),
		"scale": Vector2(2.75, 2.60),
	},
	"mage_arcane_barrier": {
		"tint": Color(0.84, 0.44, 1.0, 1.0),
		"scale": Vector2(2.50, 2.50),
	},
	"passive_mage_ice_barrier": {
		"tint": Color(0.58, 0.98, 1.0, 1.0),
		"scale": Vector2(2.45, 2.45),
	},
	"cleric_radiant_aegis": {
		"tint": Color(1.0, 0.95, 0.46, 1.0),
		"scale": Vector2(2.60, 2.60),
	},
	"cleric_guardian_ward": {
		"tint": Color(0.36, 0.98, 0.60, 1.0),
		"scale": Vector2(2.55, 2.55),
	},
	"passive_cleric_aegis_oath": {
		"tint": Color(1.0, 0.68, 0.88, 1.0),
		"scale": Vector2(2.50, 2.65),
	},
}


static func get_shield_source_visual(source_skill_id: String) -> Dictionary:
	var key: String = source_skill_id.strip_edges()
	if _SHIELD_SOURCE_VISUALS.has(key):
		return (_SHIELD_SOURCE_VISUALS[key] as Dictionary).duplicate()
	return {
		"tint": Color.WHITE,
		"scale": Vector2(2.5, 2.5),
	}


static func get_status_loop_spec(kind: CombatEnums.StatusKind) -> Dictionary:
	if _STATUS_LOOP_SPECS.has(kind):
		return (_STATUS_LOOP_SPECS[kind] as Dictionary).duplicate()
	return {}
