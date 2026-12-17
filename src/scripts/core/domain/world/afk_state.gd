class_name AfkState
extends RefCounted

## Persistent AFK farming session tracking a cleared stage target, UTC elapsed time,
## exact non-rounding remainder seconds, and an extendable 8h default accumulation cap.

signal changed()

const SECONDS_PER_VICTORY: int = 3600
const DEFAULT_CAP_HOURS: int = 8
const MIN_CAP_HOURS: int = 1
const MAX_CAP_HOURS: int = 24

var is_active: bool = false
var target_map_id: String = ""
var target_stage: int = 1
var last_claim_utc: int = 0
var remainder_seconds: int = 0
var cap_hours: int = DEFAULT_CAP_HOURS


func _init(p_config: Dictionary = {}) -> void:
	is_active = bool(p_config.get("is_active", false))
	target_map_id = str(p_config.get("target_map_id", ""))
	target_stage = maxi(1, int(p_config.get("target_stage", 1)))
	last_claim_utc = maxi(0, int(p_config.get("last_claim_utc", 0)))
	remainder_seconds = maxi(0, int(p_config.get("remainder_seconds", 0)))
	cap_hours = clampi(int(p_config.get("cap_hours", DEFAULT_CAP_HOURS)), MIN_CAP_HOURS, MAX_CAP_HOURS)


func get_cap_seconds() -> int:
	return cap_hours * SECONDS_PER_VICTORY


func set_cap_hours(new_cap_hours: int) -> void:
	var clamped: int = clampi(new_cap_hours, MIN_CAP_HOURS, MAX_CAP_HOURS)
	if clamped == cap_hours:
		return
	cap_hours = clamped
	changed.emit()


func extend_cap_hours(extra_hours: int) -> void:
	if extra_hours <= 0:
		return
	set_cap_hours(cap_hours + extra_hours)


func start_or_set_target(
	map_id: String,
	stage_number: int,
	progress: WorldMapProgress,
	now_utc: int = -1
) -> bool:
	if progress == null or not progress.is_stage_cleared(map_id, stage_number):
		return false
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id)
	if map_def == null:
		return false

	if is_active and target_map_id == map_id and target_stage == stage_number:
		return true

	is_active = true
	target_map_id = map_id
	target_stage = clampi(stage_number, 1, map_def.stage_count)
	last_claim_utc = _resolve_now_utc(now_utc)
	remainder_seconds = 0
	changed.emit()
	return true


func stop() -> void:
	if not is_active and target_map_id.is_empty() and remainder_seconds == 0:
		return
	is_active = false
	target_map_id = ""
	target_stage = 1
	last_claim_utc = 0
	remainder_seconds = 0
	changed.emit()


func compute_progress(now_utc: int = -1) -> Dictionary:
	var cap_sec: int = get_cap_seconds()
	if not is_active or target_map_id.is_empty() or MapDefinition.get_by_id(target_map_id) == null:
		return {
			"is_active": false,
			"elapsed_seconds": 0,
			"raw_elapsed_seconds": 0,
			"cap_seconds": cap_sec,
			"victories_ready": 0,
			"remainder_seconds": 0,
			"seconds_to_next_victory": SECONDS_PER_VICTORY,
			"is_capped": false,
		}

	var resolved_now: int = _resolve_now_utc(now_utc)
	var raw_elapsed: int = maxi(0, resolved_now - last_claim_utc)
	var total_before_cap: int = remainder_seconds + raw_elapsed
	var capped_total: int = mini(total_before_cap, cap_sec)
	var victories: int = int(capped_total / SECONDS_PER_VICTORY)
	var next_remainder: int = capped_total % SECONDS_PER_VICTORY
	var is_capped: bool = total_before_cap >= cap_sec
	var seconds_to_next: int = 0 if is_capped else (SECONDS_PER_VICTORY - next_remainder)

	return {
		"is_active": true,
		"elapsed_seconds": capped_total,
		"raw_elapsed_seconds": raw_elapsed,
		"cap_seconds": cap_sec,
		"victories_ready": victories,
		"remainder_seconds": next_remainder,
		"seconds_to_next_victory": seconds_to_next,
		"is_capped": is_capped,
	}


func consume_claimed_victories(now_utc: int = -1) -> int:
	var resolved_now: int = _resolve_now_utc(now_utc)
	var info: Dictionary = compute_progress(resolved_now)
	if not bool(info["is_active"]):
		return 0
	var victories: int = int(info["victories_ready"])
	if victories <= 0:
		return 0

	last_claim_utc = resolved_now
	remainder_seconds = int(info["remainder_seconds"])
	changed.emit()
	return victories


func to_dict() -> Dictionary:
	return {
		"is_active": is_active,
		"target_map_id": target_map_id,
		"target_stage": target_stage,
		"last_claim_utc": last_claim_utc,
		"remainder_seconds": remainder_seconds,
		"cap_hours": cap_hours,
	}


static func from_dict(data: Dictionary) -> AfkState:
	return AfkState.new(data)


static func _resolve_now_utc(now_utc: int) -> int:
	if now_utc >= 0:
		return now_utc
	return int(Time.get_unix_time_from_system())
