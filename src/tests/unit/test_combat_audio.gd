extends GutTest

## Unit tests for combat SFX mapping in CombatVisualProfile and playback
## integration inside BattleArenaView (basic attacks, skills, outcomes, muting).

const ARENA_SCENE: PackedScene = preload("res://scenes/ui/components/battle_arena_view.tscn")


func _make_loaded_audio_manager() -> AudioManager:
	var am: AudioManager = AudioManager.new(12)
	add_child_autofree(am)
	am.reset_defaults()
	assert_eq(am.load_manifest(), 4 + CombatVisualProfile.COMBAT_SFX_IDS.size())
	return am


func _make_hero_unit(uid: String, class_id: String, slot: int = 0) -> CombatUnit:
	var ch: Character = Character.new(uid, class_id.capitalize(), 0, "", 0, class_id)
	var unit: CombatUnit = CombatUnit.from_member(Member.new(ch, true, slot), slot)
	return unit


func _make_enemy_unit(enemy_id: String, slot: int = 0) -> CombatUnit:
	return CombatUnit.from_enemy(EnemyDefinition.get_by_id(enemy_id), 1, 1, slot)


func _build_arena_with_units(hero: CombatUnit, enemy: CombatUnit, am: AudioManager) -> BattleArenaView:
	var arena: BattleArenaView = ARENA_SCENE.instantiate() as BattleArenaView
	add_child_autofree(arena)
	arena.set_audio_manager(am)
	var left_units: Array[CombatUnit] = [hero]
	var right_units: Array[CombatUnit] = [enemy]
	arena.rebuild_tokens(left_units, right_units)
	return arena


func test_all_basic_attacks_and_skills_map_to_registered_sfx() -> void:
	var am: AudioManager = _make_loaded_audio_manager()

	var archetypes: Array[CombatUnit] = [
		_make_hero_unit("h_knight", "knight", 0),
		_make_hero_unit("h_ranger", "ranger", 1),
		_make_hero_unit("h_mage", "mage", 2),
		_make_hero_unit("h_cleric", "cleric", 3),
		_make_enemy_unit("purple_slime", 0),
		_make_enemy_unit("mushroom", 1),
		_make_enemy_unit("wolf", 2),
		_make_enemy_unit("forest_archer", 3),
		_make_enemy_unit("razor_weed", 4),
		_make_enemy_unit("dandelion_healer", 5),
	]
	for unit: CombatUnit in archetypes:
		var basic_spec: Dictionary = CombatVisualProfile.get_basic_attack_spec(unit)
		var cast_sfx: String = CombatVisualProfile.get_cast_sfx_id(basic_spec)
		var impact_sfx: String = str(basic_spec.get("impact_sfx", ""))
		assert_false(cast_sfx.is_empty(), "Basic attack cast_sfx missing for %s." % unit.display_name)
		assert_true(am.has_sound(cast_sfx), "Basic attack cast_sfx '%s' not registered." % cast_sfx)
		assert_eq(am.get_sound_bus(cast_sfx), AudioManager.BUS_SFX)
		assert_false(impact_sfx.is_empty(), "Basic attack impact_sfx missing for %s." % unit.display_name)
		assert_true(am.has_sound(impact_sfx), "Basic attack impact_sfx '%s' not registered." % impact_sfx)
		assert_eq(am.get_sound_bus(impact_sfx), AudioManager.BUS_SFX)

	var all_skills: Array[SkillDefinition] = []
	for sk: SkillDefinition in SkillDefinition.all_hero_skills():
		all_skills.append(sk)
	for esk: SkillDefinition in SkillDefinition.all_enemy_skills():
		all_skills.append(esk)
	assert_eq(all_skills.size(), 37)

	var dummy_actor: CombatUnit = _make_hero_unit("dummy_actor", "knight", 0)
	for skill: SkillDefinition in all_skills:
		var spec: Dictionary = CombatVisualProfile.get_skill_spec(skill.id, dummy_actor)
		var cast_id: String = CombatVisualProfile.get_cast_sfx_id(spec)
		var impact_id: String = str(spec.get("impact_sfx", ""))
		assert_false(cast_id.is_empty(), "Skill '%s' missing cast_sfx." % skill.id)
		assert_true(am.has_sound(cast_id), "Skill '%s' cast_sfx '%s' not registered." % [skill.id, cast_id])
		assert_eq(am.get_sound_bus(cast_id), AudioManager.BUS_SFX)
		if not impact_id.is_empty():
			assert_true(am.has_sound(impact_id), "Skill '%s' impact_sfx '%s' not registered." % [skill.id, impact_id])
			assert_eq(am.get_sound_bus(impact_id), AudioManager.BUS_SFX)

	var outcome_ids: Array[String] = [
		CombatVisualProfile.SFX_IMPACT_HIT,
		CombatVisualProfile.SFX_IMPACT_CRIT,
		CombatVisualProfile.SFX_IMPACT_BLOCK,
		CombatVisualProfile.SFX_IMPACT_DODGE,
	]
	for oid: String in outcome_ids:
		assert_true(am.has_sound(oid), "Outcome SFX '%s' not registered." % oid)
		assert_eq(am.get_sound_bus(oid), AudioManager.BUS_SFX)


func test_arena_plays_cast_and_impact_sfx_for_attacks_skills_and_outcomes() -> void:
	# 1. Knight melee basic attack
	var am_melee: AudioManager = _make_loaded_audio_manager()
	var knight: CombatUnit = _make_hero_unit("ca_knight", "knight", 0)
	var goblin: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_melee: BattleArenaView = _build_arena_with_units(knight, goblin, am_melee)
	var ev_melee: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": knight.uid,
		"targets": [{"uid": goblin.uid, "damage": 25, "damage_type": int(CombatEnums.DamageType.PHYSICAL)}],
	})
	arena_melee.play_action_event(ev_melee, 1.0, false)
	assert_eq(am_melee.get_play_count(CombatVisualProfile.SFX_ATTACK_MELEE), 1)
	assert_eq(am_melee.get_play_count(CombatVisualProfile.SFX_IMPACT_HIT), 1)

	# 2. Ranger bow basic attack
	var am_bow: AudioManager = _make_loaded_audio_manager()
	var ranger: CombatUnit = _make_hero_unit("ca_ranger", "ranger", 0)
	var archer_enemy: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_bow: BattleArenaView = _build_arena_with_units(ranger, archer_enemy, am_bow)
	var ev_bow: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": ranger.uid,
		"targets": [{"uid": archer_enemy.uid, "damage": 20, "damage_type": int(CombatEnums.DamageType.PHYSICAL)}],
	})
	arena_bow.play_action_event(ev_bow, 1.0, false)
	assert_eq(am_bow.get_play_count(CombatVisualProfile.SFX_ATTACK_BOW), 1)
	assert_eq(am_bow.get_play_count(CombatVisualProfile.SFX_IMPACT_HIT), 1)

	# 3. Mage Fireball skill
	var am_fire: AudioManager = _make_loaded_audio_manager()
	var mage: CombatUnit = _make_hero_unit("ca_mage", "mage", 0)
	var fire_enemy: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_fire: BattleArenaView = _build_arena_with_units(mage, fire_enemy, am_fire)
	var ev_fire: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"actor_uid": mage.uid,
		"skill_id": "mage_fireball",
		"targets": [{"uid": fire_enemy.uid, "damage": 45, "damage_type": int(CombatEnums.DamageType.FIRE)}],
	})
	arena_fire.play_action_event(ev_fire, 1.0, false)
	assert_eq(am_fire.get_play_count(CombatVisualProfile.SFX_SKILL_FIRE), 1)
	assert_eq(am_fire.get_play_count(CombatVisualProfile.SFX_IMPACT_FIRE), 1)

	# 4. Mage Arcane Bolt (suppress_impact_vfx: true must NOT silence impact SFX)
	var am_bolt: AudioManager = _make_loaded_audio_manager()
	var mage_b: CombatUnit = _make_hero_unit("ca_mage_b", "mage", 0)
	var bolt_enemy: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_bolt: BattleArenaView = _build_arena_with_units(mage_b, bolt_enemy, am_bolt)
	var ev_bolt: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"actor_uid": mage_b.uid,
		"skill_id": "mage_arcane_bolt",
		"targets": [{"uid": bolt_enemy.uid, "damage": 30, "damage_type": int(CombatEnums.DamageType.MAGICAL)}],
	})
	arena_bolt.play_action_event(ev_bolt, 1.0, false)
	assert_eq(am_bolt.get_play_count(CombatVisualProfile.SFX_ATTACK_ARCANE), 1)
	assert_eq(am_bolt.get_play_count(CombatVisualProfile.SFX_IMPACT_MAGIC), 1)

	# 5. Heal, Shield, and Buff skills must not trigger sfx_impact_hit
	var am_sup: AudioManager = _make_loaded_audio_manager()
	var cleric: CombatUnit = _make_hero_unit("ca_cleric", "cleric", 0)
	var sup_enemy: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_sup: BattleArenaView = _build_arena_with_units(cleric, sup_enemy, am_sup)
	arena_sup.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"actor_uid": cleric.uid,
		"skill_id": "cleric_holy_mend",
		"targets": [{"uid": cleric.uid, "heal": 40}],
	}), 1.0, false)
	arena_sup.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"actor_uid": cleric.uid,
		"skill_id": "knight_iron_bastion",
		"targets": [{"uid": cleric.uid}],
	}), 1.0, false)
	arena_sup.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.SKILL_CAST,
		"actor_uid": cleric.uid,
		"skill_id": "ranger_wind_stride",
		"targets": [{"uid": cleric.uid}],
	}), 1.0, false)
	assert_eq(am_sup.get_play_count(CombatVisualProfile.SFX_SKILL_HEAL), 1)
	assert_eq(am_sup.get_play_count(CombatVisualProfile.SFX_SKILL_SHIELD), 1)
	assert_eq(am_sup.get_play_count(CombatVisualProfile.SFX_SKILL_BUFF), 1)
	assert_eq(am_sup.get_play_count(CombatVisualProfile.SFX_IMPACT_HIT), 0)

	# 6. Outcome overrides: crit, block/shield absorb, dodge
	var am_out: AudioManager = _make_loaded_audio_manager()
	var hero_out: CombatUnit = _make_hero_unit("ca_hero_out", "knight", 0)
	var enemy_out: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_out: BattleArenaView = _build_arena_with_units(hero_out, enemy_out, am_out)
	arena_out.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": hero_out.uid,
		"targets": [{"uid": enemy_out.uid, "damage": 50, "is_crit": true}],
	}), 1.0, false)
	arena_out.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": hero_out.uid,
		"targets": [{"uid": enemy_out.uid, "damage": 0, "shield_absorbed": 18}],
	}), 1.0, false)
	arena_out.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": hero_out.uid,
		"targets": [{"uid": enemy_out.uid, "is_dodged": true}],
	}), 1.0, false)
	assert_eq(am_out.get_play_count(CombatVisualProfile.SFX_IMPACT_CRIT), 1)
	assert_eq(am_out.get_play_count(CombatVisualProfile.SFX_IMPACT_BLOCK), 1)
	assert_eq(am_out.get_play_count(CombatVisualProfile.SFX_IMPACT_DODGE), 1)

	# 7. DOT_TICK, HOT_TICK, PASSIVE_TRIGGER produce zero combat attack/skill SFX
	var am_non: AudioManager = _make_loaded_audio_manager()
	var hero_non: CombatUnit = _make_hero_unit("ca_hero_non", "knight", 0)
	var enemy_non: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_non: BattleArenaView = _build_arena_with_units(hero_non, enemy_non, am_non)
	arena_non.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.DOT_TICK,
		"actor_uid": enemy_non.uid,
		"targets": [{"uid": enemy_non.uid, "damage": 10, "damage_type": int(CombatEnums.DamageType.POISON)}],
	}), 1.0, false)
	arena_non.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.HOT_TICK,
		"actor_uid": hero_non.uid,
		"targets": [{"uid": hero_non.uid, "heal": 12}],
	}), 1.0, false)
	arena_non.play_action_event(CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.PASSIVE_TRIGGER,
		"actor_uid": hero_non.uid,
		"targets": [{"uid": hero_non.uid, "heal": 8}],
	}), 1.0, false)
	for sfx_id: String in CombatVisualProfile.COMBAT_SFX_IDS:
		assert_eq(am_non.get_play_count(sfx_id), 0, "Non-attack event must not play '%s'." % sfx_id)

	# 8. set_audio_enabled(false) and muted SFX bus suppress playback
	var am_mute: AudioManager = _make_loaded_audio_manager()
	var hero_m: CombatUnit = _make_hero_unit("ca_hero_m", "knight", 0)
	var enemy_m: CombatUnit = _make_enemy_unit("goblin_raider", 0)
	var arena_m: BattleArenaView = _build_arena_with_units(hero_m, enemy_m, am_mute)
	var ev_m: CombatActionEvent = CombatActionEvent.new({
		"kind": CombatActionEvent.Kind.BASIC_ATTACK,
		"actor_uid": hero_m.uid,
		"targets": [{"uid": enemy_m.uid, "damage": 15}],
	})
	arena_m.set_audio_enabled(false)
	assert_false(arena_m.is_audio_enabled())
	arena_m.play_action_event(ev_m, 1.0, false)
	assert_eq(am_mute.get_play_count(CombatVisualProfile.SFX_ATTACK_MELEE), 0)
	assert_eq(am_mute.get_play_count(CombatVisualProfile.SFX_IMPACT_HIT), 0)

	arena_m.set_audio_enabled(true)
	am_mute.set_bus_muted(AudioManager.BUS_SFX, true)
	arena_m.play_action_event(ev_m, 1.0, false)
	assert_eq(am_mute.get_play_count(CombatVisualProfile.SFX_ATTACK_MELEE), 0)
	assert_eq(am_mute.get_play_count(CombatVisualProfile.SFX_IMPACT_HIT), 0)
