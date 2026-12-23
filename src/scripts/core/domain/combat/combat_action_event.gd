class_name CombatActionEvent
extends RefCounted

## Structured combat telemetry event emitted after each turn resolution for UI feedback & combat logs.

enum Kind {
	TURN_START,
	BASIC_ATTACK,
	SKILL_CAST,
	DOT_TICK,
	HOT_TICK,
	STUN_SKIP,
	UNIT_DEFEATED,
	BATTLE_ENDED,
}

var kind: Kind = Kind.BASIC_ATTACK
var turn_number: int = 0
var actor_uid: String = ""
var actor_name: String = ""
var skill_id: String = ""
var skill_name: String = ""
var status_id: String = ""
var status_stacks: int = 0
var hit_count: int = 1
var targets: Array[Dictionary] = []
var summary: String = ""


func _init(p_config: Dictionary = {}) -> void:
	kind = int(p_config.get("kind", Kind.BASIC_ATTACK)) as Kind
	turn_number = maxi(0, int(p_config.get("turn_number", 0)))
	actor_uid = str(p_config.get("actor_uid", ""))
	actor_name = str(p_config.get("actor_name", ""))
	skill_id = str(p_config.get("skill_id", ""))
	skill_name = str(p_config.get("skill_name", ""))
	status_id = str(p_config.get("status_id", ""))
	status_stacks = maxi(0, int(p_config.get("status_stacks", 0)))
	hit_count = maxi(0, int(p_config.get("hit_count", 1)))
	var raw_targets: Variant = p_config.get("targets", [])
	if raw_targets is Array:
		for item: Variant in raw_targets as Array:
			if item is Dictionary:
				targets.append((item as Dictionary).duplicate())
	summary = str(p_config.get("summary", ""))
