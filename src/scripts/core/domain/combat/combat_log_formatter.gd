class_name CombatLogFormatter
extends RefCounted

## Shared i18n-aware formatter resolving text summaries, colors, and icons for CombatActionEvent
## in both live combat logs and event-sourced replays.

const ICON_COMBAT_DAMAGE: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const ICON_COMBAT_HEAL: Texture2D = preload("res://assets/icons/icon_combat_heal.png")
const ICON_STATUS_BURN: Texture2D = preload("res://assets/icons/icon_status_burn.png")
const ICON_STATUS_POISON: Texture2D = preload("res://assets/icons/icon_status_poison.png")

const COLOR_DEFAULT: Color = Color(0.88, 0.91, 0.97, 1.0)
const COLOR_HOT: Color = Color(0.46, 0.94, 0.60, 1.0)
const COLOR_POISON: Color = Color(0.62, 0.92, 0.42, 1.0)
const COLOR_BURN: Color = Color(1.0, 0.56, 0.30, 1.0)
const COLOR_STUN: Color = Color(0.68, 0.82, 0.98, 1.0)
const COLOR_SKILL: Color = Color(0.98, 0.86, 0.44, 1.0)
const COLOR_PASSIVE: Color = Color(0.56, 0.92, 0.78, 1.0)
const COLOR_VICTORY: Color = Color(0.98, 0.84, 0.38, 1.0)
const COLOR_DEFEAT: Color = Color(0.95, 0.38, 0.38, 1.0)


static func format_event_summary(event: CombatActionEvent, unit_names_by_uid: Dictionary = {}) -> String:
	if event == null:
		return ""
	var resolved_actor_name: String = str(unit_names_by_uid.get(event.actor_uid, event.actor_name))
	if resolved_actor_name.is_empty():
		resolved_actor_name = event.actor_name
	if resolved_actor_name.is_empty() and event.kind != CombatActionEvent.Kind.BATTLE_ENDED and not event.summary.is_empty():
		return event.summary

	match event.kind:
		CombatActionEvent.Kind.BASIC_ATTACK:
			if event.targets.is_empty():
				return event.summary
			var tgt: Dictionary = event.targets[0]
			var target_uid: String = str(tgt.get("uid", ""))
			var target_name: String = str(unit_names_by_uid.get(target_uid, tgt.get("name", "")))
			if target_name.is_empty():
				target_name = str(tgt.get("name", ""))
			var total_dmg: int = int(tgt.get("damage", 0)) + int(tgt.get("shield_absorbed", 0))
			var all_dodged: bool = bool(tgt.get("is_dodged", false))
			var any_crit: bool = bool(tgt.get("is_crit", false))
			var text: String = "%s -> %s" % [resolved_actor_name, target_name]
			if all_dodged:
				text += " (%s)" % TranslationServer.translate("BATTLE_DODGE")
			else:
				text += " -%d" % total_dmg
				if event.hit_count > 1:
					text += " (%s)" % (TranslationServer.translate("BATTLE_MULTI_HIT_FMT") % event.hit_count)
				elif any_crit:
					text += "!"
			return text

		CombatActionEvent.Kind.SKILL_CAST:
			var skill_label: String = event.skill_name
			if not event.skill_id.is_empty():
				var sk_def: SkillDefinition = SkillDefinition.get_by_id(event.skill_id)
				if sk_def != null:
					skill_label = sk_def.get_localized_name()
			if skill_label.is_empty():
				skill_label = event.skill_id
			var total_damage: int = 0
			var total_heal: int = 0
			var total_shield: int = 0
			for tgt_dict: Dictionary in event.targets:
				total_damage += int(tgt_dict.get("damage", 0)) + int(tgt_dict.get("shield_absorbed", 0))
				total_heal += int(tgt_dict.get("heal", 0))
				total_shield += int(tgt_dict.get("shield_granted", 0))
			if total_damage == 0 and total_heal == 0 and total_shield > 0:
				return TranslationServer.translate("BATTLE_LOG_SHIELD_FMT") % [resolved_actor_name, skill_label, total_shield]
			return "%s: %s" % [resolved_actor_name, skill_label]

		CombatActionEvent.Kind.DOT_TICK:
			var dot_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(event.status_id)
			var dot_name: String = dot_def.get_localized_name() if dot_def != null else event.status_id
			if event.status_stacks > 1:
				dot_name = "%s x%d" % [dot_name, event.status_stacks]
			var hp_dmg: int = 0
			var sh_abs: int = 0
			var killed: bool = false
			if not event.targets.is_empty():
				var dot_tgt: Dictionary = event.targets[0]
				hp_dmg = int(dot_tgt.get("damage", 0))
				sh_abs = int(dot_tgt.get("shield_absorbed", 0))
				killed = bool(dot_tgt.get("killed", false))
			var dot_text: String = ""
			if sh_abs > 0 and hp_dmg > 0:
				dot_text = TranslationServer.translate("BATTLE_LOG_DOT_SHIELD_PARTIAL_FMT") % [resolved_actor_name, dot_name, hp_dmg, sh_abs]
			elif sh_abs > 0:
				dot_text = TranslationServer.translate("BATTLE_LOG_DOT_SHIELD_ONLY_FMT") % [resolved_actor_name, dot_name, sh_abs]
			else:
				dot_text = TranslationServer.translate("BATTLE_LOG_DOT_FMT") % [resolved_actor_name, dot_name, hp_dmg]
			if killed:
				dot_text += " (%s)" % TranslationServer.translate("BATTLE_DEFEATED_TAG")
			return dot_text

		CombatActionEvent.Kind.HOT_TICK:
			var hot_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(event.status_id)
			var hot_name: String = hot_def.get_localized_name() if hot_def != null else event.status_id
			if event.status_stacks > 1:
				hot_name = "%s x%d" % [hot_name, event.status_stacks]
			var healed_amt: int = int(event.targets[0].get("heal", 0)) if not event.targets.is_empty() else 0
			return TranslationServer.translate("BATTLE_LOG_HOT_FMT") % [resolved_actor_name, hot_name, healed_amt]

		CombatActionEvent.Kind.STUN_SKIP:
			return "%s (%s)" % [resolved_actor_name, TranslationServer.translate("BATTLE_STUNNED")]

		CombatActionEvent.Kind.PASSIVE_TRIGGER:
			var passive_def: PassiveDefinition = PassiveDefinition.get_by_id(event.passive_id)
			var passive_name: String = passive_def.get_localized_name() if passive_def != null else event.passive_id
			var p_heal: int = int(event.targets[0].get("heal", 0)) if not event.targets.is_empty() else 0
			var p_target_name: String = resolved_actor_name
			if not event.targets.is_empty():
				var p_target_uid: String = str(event.targets[0].get("uid", ""))
				var p_fallback: String = str(event.targets[0].get("name", resolved_actor_name))
				p_target_name = str(unit_names_by_uid.get(p_target_uid, p_fallback))
				if p_target_name.is_empty():
					p_target_name = p_fallback
			if p_heal > 0:
				return TranslationServer.translate("BATTLE_LOG_PASSIVE_HEAL_FMT") % [resolved_actor_name, passive_name, p_target_name, p_heal]
			return TranslationServer.translate("BATTLE_LOG_PASSIVE_FMT") % [resolved_actor_name, passive_name]

		CombatActionEvent.Kind.BATTLE_ENDED:
			if event.outcome == int(CombatResult.Outcome.VICTORY):
				return str(TranslationServer.translate("BATTLE_VICTORY"))
			if event.timed_out:
				return str(TranslationServer.translate("BATTLE_TIME_UP"))
			return str(TranslationServer.translate("BATTLE_DEFEAT"))

	return event.summary


static func get_event_color(event: CombatActionEvent) -> Color:
	if event == null:
		return COLOR_DEFAULT
	match event.kind:
		CombatActionEvent.Kind.HOT_TICK:
			return COLOR_HOT
		CombatActionEvent.Kind.DOT_TICK:
			return COLOR_POISON if event.status_id == "poison" else COLOR_BURN
		CombatActionEvent.Kind.STUN_SKIP:
			return COLOR_STUN
		CombatActionEvent.Kind.SKILL_CAST:
			return COLOR_SKILL
		CombatActionEvent.Kind.PASSIVE_TRIGGER:
			return COLOR_PASSIVE
		CombatActionEvent.Kind.BATTLE_ENDED:
			return COLOR_VICTORY if event.outcome == int(CombatResult.Outcome.VICTORY) else COLOR_DEFEAT
	return COLOR_DEFAULT


static func get_event_icon(event: CombatActionEvent) -> Texture2D:
	if event == null:
		return null
	match event.kind:
		CombatActionEvent.Kind.BASIC_ATTACK:
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.SKILL_CAST:
			if not event.skill_id.is_empty():
				var sk_def: SkillDefinition = SkillDefinition.get_by_id(event.skill_id)
				if sk_def != null:
					var sk_icon: Texture2D = sk_def.get_icon_texture()
					if sk_icon != null:
						return sk_icon
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.DOT_TICK, CombatActionEvent.Kind.HOT_TICK:
			if not event.status_id.is_empty():
				var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(event.status_id)
				if st_def != null:
					var st_icon: Texture2D = st_def.get_icon_texture()
					if st_icon != null:
						return st_icon
			if event.kind == CombatActionEvent.Kind.HOT_TICK:
				return ICON_COMBAT_HEAL
			if not event.targets.is_empty():
				var dt: CombatEnums.DamageType = int(event.targets[0].get("damage_type", -1)) as CombatEnums.DamageType
				if dt == CombatEnums.DamageType.FIRE:
					return ICON_STATUS_BURN
				if dt == CombatEnums.DamageType.POISON:
					return ICON_STATUS_POISON
			return ICON_COMBAT_DAMAGE
		CombatActionEvent.Kind.STUN_SKIP:
			var stun_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id("stun")
			return stun_def.get_icon_texture() if stun_def != null else null
		CombatActionEvent.Kind.PASSIVE_TRIGGER:
			if not event.passive_id.is_empty():
				var p_def: PassiveDefinition = PassiveDefinition.get_by_id(event.passive_id)
				if p_def != null:
					var p_icon: Texture2D = p_def.get_icon_texture()
					if p_icon != null:
						return p_icon
			return ICON_COMBAT_HEAL
		CombatActionEvent.Kind.BATTLE_ENDED:
			return null
	return null
