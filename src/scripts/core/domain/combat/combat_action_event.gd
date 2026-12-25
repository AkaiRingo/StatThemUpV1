class_name CombatActionEvent
extends RefCounted

## Structured combat telemetry event emitted after each turn resolution for UI feedback,
## combat logs, and deterministic event-sourced battle replays.

enum Kind {
	TURN_START,
	BASIC_ATTACK,
	SKILL_CAST,
	DOT_TICK,
	HOT_TICK,
	STUN_SKIP,
	UNIT_DEFEATED,
	BATTLE_ENDED,
	PASSIVE_TRIGGER,
}

var kind: Kind = Kind.BASIC_ATTACK
var seq: int = -1
var turn_number: int = 0
var elapsed_seconds: float = 0.0
var actor_uid: String = ""
var actor_name: String = ""
var source_uid: String = ""
var source_id: String = ""
var skill_id: String = ""
var skill_name: String = ""
var passive_id: String = ""
var status_id: String = ""
var status_stacks: int = 0
var hit_count: int = 1
var outcome: int = int(CombatResult.Outcome.ONGOING)
var timed_out: bool = false
var targets: Array[Dictionary] = []
var post_units: Dictionary = {}
var summary: String = ""


func _init(p_config: Dictionary = {}) -> void:
	kind = int(p_config.get("kind", Kind.BASIC_ATTACK)) as Kind
	seq = int(p_config.get("seq", -1))
	turn_number = maxi(0, int(p_config.get("turn_number", 0)))
	elapsed_seconds = maxf(0.0, float(p_config.get("elapsed_seconds", 0.0)))
	actor_uid = str(p_config.get("actor_uid", ""))
	actor_name = str(p_config.get("actor_name", ""))
	source_uid = str(p_config.get("source_uid", ""))
	source_id = str(p_config.get("source_id", ""))
	skill_id = str(p_config.get("skill_id", ""))
	skill_name = str(p_config.get("skill_name", ""))
	passive_id = str(p_config.get("passive_id", ""))
	status_id = str(p_config.get("status_id", ""))
	status_stacks = maxi(0, int(p_config.get("status_stacks", 0)))
	hit_count = maxi(0, int(p_config.get("hit_count", 1)))
	outcome = int(p_config.get("outcome", int(CombatResult.Outcome.ONGOING)))
	timed_out = bool(p_config.get("timed_out", false))
	var raw_targets: Variant = p_config.get("targets", [])
	if raw_targets is Array:
		for item: Variant in raw_targets as Array:
			if item is Dictionary:
				targets.append((item as Dictionary).duplicate(true))
	var raw_post_units: Variant = p_config.get("post_units", {})
	if raw_post_units is Dictionary:
		post_units = (raw_post_units as Dictionary).duplicate(true)
	summary = str(p_config.get("summary", ""))


func to_dict() -> Dictionary:
	var serialized_targets: Array[Dictionary] = []
	for item: Dictionary in targets:
		serialized_targets.append(item.duplicate(true))
	return {
		"kind": int(kind),
		"seq": seq,
		"turn_number": turn_number,
		"elapsed_seconds": elapsed_seconds,
		"actor_uid": actor_uid,
		"actor_name": actor_name,
		"source_uid": source_uid,
		"source_id": source_id,
		"skill_id": skill_id,
		"skill_name": skill_name,
		"passive_id": passive_id,
		"status_id": status_id,
		"status_stacks": status_stacks,
		"hit_count": hit_count,
		"outcome": outcome,
		"timed_out": timed_out,
		"targets": serialized_targets,
		"post_units": post_units.duplicate(true),
		"summary": summary,
	}


static func from_dict(data: Dictionary) -> CombatActionEvent:
	return CombatActionEvent.new(data)
