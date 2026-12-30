class_name AfkState
extends RefCounted

## Persistent offline-only AFK farming session. Accumulates elapsed UTC time
## exclusively while the player has left the game (is_away == true), freezes while
## in-game, preserves sub-hour remainder seconds across claims, and enforces an
## extendable 8h default cap.

signal changed()

const SECONDS_PER_VICTORY: int = 3600
const DEFAULT_CAP_HOURS: int = 8
const MIN_CAP_HOURS: int = 1
const MAX_CAP_HOURS: int = 24

var is_away: bool = false
var target_map_id: String = ""
var target_stage: int = 1
var target_prestige: int = 0
var away_since_utc: int = 0
var accumulated_seconds: int = 0
var cap_hours: int = DEFAULT_CAP_HOURS


func _init(p_config: Dictionary = {}) -> void:
	is_away = bool(p_config.get("is_away", p_config.get("is_active", false)))
	target_map_id = str(p_config.get("target_map_id", ""))
	target_stage = maxi(1, int(p_config.get("target_stage", 1)))
	target_prestige = PrestigeScaling.clamp_prestige(int(p_config.get("target_prestige", 0)))
	away_since_utc = maxi(0, int(p_config.get("away_since_utc", p_config.get("last_claim_utc", 0))))
	cap_hours = clampi(int(p_config.get("cap_hours", DEFAULT_CAP_HOURS)), MIN_CAP_HOURS, MAX_CAP_HOURS)
	var raw_acc: int = int(p_config.get("accumulated_seconds", p_config.get("remainder_seconds", 0)))
	accumulated_seconds = clampi(raw_acc, 0, get_cap_seconds())


func get_cap_seconds() -> int:
	return cap_hours * SECONDS_PER_VICTORY


func set_cap_hours(new_cap_hours: int) -> void:
	var clamped_cap: int = clampi(new_cap_hours, MIN_CAP_HOURS, MAX_CAP_HOURS)
	var clamped_acc: int = clampi(accumulated_seconds, 0, clamped_cap * SECONDS_PER_VICTORY)
	if clamped_cap == cap_hours and clamped_acc == accumulated_seconds:
		return
	cap_hours = clamped_cap
	accumulated_seconds = clamped_acc
	changed.emit()


func extend_cap_hours(extra_hours: int) -> void:
	if extra_hours <= 0:
		return
	set_cap_hours(cap_hours + extra_hours)


func begin_offline_session(
	map_id: String,
	stage_number: int,
	now_utc: int = -1,
	prestige_level: int = 0
) -> bool:
	var map_def: MapDefinition = MapDefinition.get_by_id(map_id) if not map_id.is_empty() else null
	if map_def == null:
		map_def = MapDefinition.get_first_map()
	if map_def == null:
		return false

	if is_away:
		return true

	is_away = true
	target_map_id = map_def.id
	target_stage = clampi(stage_number, 1, maxi(1, map_def.get_effective_stage_count()))
	target_prestige = PrestigeScaling.clamp_prestige(prestige_level)
	away_since_utc = _resolve_now_utc(now_utc)
	accumulated_seconds = clampi(accumulated_seconds, 0, get_cap_seconds())
	changed.emit()
	return true


func end_offline_session(now_utc: int = -1) -> int:
	if not is_away:
		return 0

	var resolved_now: int = _resolve_now_utc(now_utc)
	var raw_elapsed: int = maxi(0, resolved_now - away_since_utc)
	var cap_sec: int = get_cap_seconds()
	var prev_acc: int = clampi(accumulated_seconds, 0, cap_sec)
	accumulated_seconds = mini(cap_sec, prev_acc + raw_elapsed)
	var added_seconds: int = maxi(0, accumulated_seconds - prev_acc)
	is_away = false
	away_since_utc = 0
	changed.emit()
	return added_seconds


func compute_progress(now_utc: int = -1) -> Dictionary:
	var cap_sec: int = get_cap_seconds()
	var resolved_now: int = _resolve_now_utc(now_utc)
	var raw_elapsed: int = maxi(0, resolved_now - away_since_utc) if is_away else 0
	var total_before_cap: int = clampi(accumulated_seconds, 0, cap_sec) + raw_elapsed
	var capped_total: int = mini(total_before_cap, cap_sec)
	var victories: int = int(capped_total / SECONDS_PER_VICTORY)
	var next_remainder: int = capped_total % SECONDS_PER_VICTORY
	var is_capped: bool = total_before_cap >= cap_sec and cap_sec > 0
	var seconds_to_next: int = 0 if is_capped else (SECONDS_PER_VICTORY - next_remainder)

	return {
		"is_away": is_away,
		"elapsed_seconds": capped_total,
		"raw_elapsed_seconds": raw_elapsed,
		"cap_seconds": cap_sec,
		"victories_ready": victories,
		"remainder_seconds": next_remainder,
		"seconds_to_next_victory": seconds_to_next,
		"is_capped": is_capped,
	}


func get_victories_ready(now_utc: int = -1) -> int:
	var info: Dictionary = compute_progress(now_utc)
	return int(info["victories_ready"])


func consume_claimed_victories(now_utc: int = -1) -> int:
	var resolved_now: int = _resolve_now_utc(now_utc)
	var info: Dictionary = compute_progress(resolved_now)
	var victories: int = int(info["victories_ready"])
	if victories <= 0:
		return 0

	accumulated_seconds = int(info["remainder_seconds"])
	if is_away:
		away_since_utc = resolved_now
	changed.emit()
	return victories


func to_dict() -> Dictionary:
	return {
		"is_away": is_away,
		"target_map_id": target_map_id,
		"target_stage": target_stage,
		"target_prestige": target_prestige,
		"away_since_utc": away_since_utc,
		"accumulated_seconds": accumulated_seconds,
		"cap_hours": cap_hours,
	}


static func from_dict(data: Dictionary) -> AfkState:
	return AfkState.new(data)


static func _resolve_now_utc(now_utc: int) -> int:
	if now_utc >= 0:
		return now_utc
	return int(Time.get_unix_time_from_system())
