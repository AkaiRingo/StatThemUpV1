class_name CombatReplayRecord
extends RefCounted

## Versioned self-contained combat replay document (meta, symmetric setup, and event stream).

const SCHEMA_VERSION: int = 1
const MODE_PVE_STAGE: String = "pve_stage"
const MODE_BALANCING_SIM: String = "balancing_sim"
const MODE_PVP_ARENA: String = "pvp_arena"
const MODE_TOURNAMENT_MATCH: String = "tournament_match"
const ENCODING_JSON: String = "json"
const ENCODING_GZIP_BASE64: String = "gzip_base64"

var replay_id: String = ""
var schema_version: int = SCHEMA_VERSION
var battle_mode: String = MODE_PVE_STAGE
var created_at_utc: int = 0
var map_id: String = ""
var stage_number: int = 1
var prestige_level: int = 0
var is_boss_stage: bool = false
var outcome: int = int(CombatResult.Outcome.ONGOING)
var timed_out: bool = false
var turns_taken: int = 0
var elapsed_seconds: float = 0.0
var side_a_label: String = ""
var side_b_label: String = ""
var is_pinned: bool = false
var summary: Dictionary = {}
var setup: Dictionary = {}
var events: Array[CombatActionEvent] = []


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	replay_id = str(p_config.get("replay_id", ""))
	schema_version = int(p_config.get("schema_version", SCHEMA_VERSION))
	battle_mode = str(p_config.get("battle_mode", MODE_PVE_STAGE))
	if battle_mode.is_empty():
		battle_mode = MODE_PVE_STAGE
	created_at_utc = maxi(0, int(p_config.get("created_at_utc", 0)))
	map_id = str(p_config.get("map_id", ""))
	stage_number = maxi(1, int(p_config.get("stage_number", 1)))
	prestige_level = maxi(0, int(p_config.get("prestige_level", 0)))
	is_boss_stage = bool(p_config.get("is_boss_stage", false))
	outcome = int(p_config.get("outcome", int(CombatResult.Outcome.ONGOING)))
	timed_out = bool(p_config.get("timed_out", false))
	turns_taken = maxi(0, int(p_config.get("turns_taken", 0)))
	elapsed_seconds = maxf(0.0, float(p_config.get("elapsed_seconds", 0.0)))
	side_a_label = str(p_config.get("side_a_label", ""))
	side_b_label = str(p_config.get("side_b_label", ""))
	is_pinned = bool(p_config.get("is_pinned", false))
	var raw_summary: Variant = p_config.get("summary", {})
	if raw_summary is Dictionary:
		summary = (raw_summary as Dictionary).duplicate(true)
	var raw_setup: Variant = p_config.get("setup", {})
	if raw_setup is Dictionary:
		setup = (raw_setup as Dictionary).duplicate(true)
	var raw_events: Variant = p_config.get("events", [])
	if raw_events is Array:
		for ev_var: Variant in raw_events as Array:
			if ev_var is CombatActionEvent:
				events.append(CombatActionEvent.from_dict((ev_var as CombatActionEvent).to_dict()))
			elif ev_var is Dictionary:
				events.append(CombatActionEvent.from_dict(ev_var as Dictionary))


func is_schema_supported() -> bool:
	return schema_version == SCHEMA_VERSION


func to_meta_dict() -> Dictionary:
	return {
		"replay_id": replay_id,
		"schema_version": schema_version,
		"battle_mode": battle_mode,
		"created_at_utc": created_at_utc,
		"map_id": map_id,
		"stage_number": stage_number,
		"prestige_level": prestige_level,
		"is_boss_stage": is_boss_stage,
		"outcome": outcome,
		"timed_out": timed_out,
		"turns_taken": turns_taken,
		"elapsed_seconds": elapsed_seconds,
		"side_a_label": side_a_label,
		"side_b_label": side_b_label,
		"is_pinned": is_pinned,
		"summary": summary.duplicate(true),
	}


func to_payload_dict() -> Dictionary:
	var serialized_events: Array[Dictionary] = []
	for ev: CombatActionEvent in events:
		if ev != null:
			serialized_events.append(ev.to_dict())
	return {
		"setup": setup.duplicate(true),
		"events": serialized_events,
	}


func to_dict() -> Dictionary:
	var payload: Dictionary = to_payload_dict()
	return {
		"meta": to_meta_dict(),
		"setup": payload["setup"],
		"events": payload["events"],
	}


static func from_dict(data: Dictionary) -> CombatReplayRecord:
	if data.is_empty():
		return null
	var meta_dict: Dictionary = {}
	var raw_meta: Variant = data.get("meta", {})
	if raw_meta is Dictionary:
		meta_dict = raw_meta as Dictionary
	var payload_dict: Dictionary = {
		"setup": data.get("setup", {}),
		"events": data.get("events", []),
	}
	return from_meta_and_payload(meta_dict, payload_dict)


static func from_meta_and_payload(meta_dict: Dictionary, payload_dict: Dictionary) -> CombatReplayRecord:
	var cfg: Dictionary = meta_dict.duplicate(true)
	var raw_summary: Variant = cfg.get("summary", {})
	if raw_summary is String:
		var parsed_sum: Variant = JSON.parse_string(str(raw_summary))
		cfg["summary"] = parsed_sum as Dictionary if parsed_sum is Dictionary else {}
	elif not (raw_summary is Dictionary):
		cfg["summary"] = {}
	cfg["setup"] = payload_dict.get("setup", {})
	cfg["events"] = payload_dict.get("events", [])
	return CombatReplayRecord.new(cfg)


static func encode_payload(payload_dict: Dictionary, encoding: String = ENCODING_JSON) -> String:
	var json_str: String = JSON.stringify(payload_dict)
	if encoding == ENCODING_GZIP_BASE64:
		var compressed: PackedByteArray = json_str.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
		return Marshalls.raw_to_base64(compressed)
	return json_str


static func decode_payload(raw_data: String, encoding: String = ENCODING_JSON) -> Dictionary:
	if raw_data.is_empty():
		return {}
	var json_str: String = raw_data
	if encoding == ENCODING_GZIP_BASE64:
		var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(raw_data)
		if raw_bytes.is_empty():
			return {}
		var decompressed: PackedByteArray = raw_bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if decompressed.is_empty():
			return {}
		json_str = decompressed.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_str)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func save_to_json_file(file_path: String, pretty: bool = false) -> bool:
	if file_path.is_empty():
		return false
	var abs_path: String = ProjectSettings.globalize_path(file_path) if (file_path.begins_with("res://") or file_path.begins_with("user://")) else file_path
	var parent_dir: String = abs_path.get_base_dir()
	if not parent_dir.is_empty() and not DirAccess.dir_exists_absolute(parent_dir):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
			return false
	var file: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if file == null:
		return false
	var indent: String = "\t" if pretty else ""
	file.store_string(JSON.stringify(to_dict(), indent))
	file.close()
	return true


static func load_from_json_file(file_path: String) -> CombatReplayRecord:
	if file_path.is_empty():
		return null
	var abs_path: String = ProjectSettings.globalize_path(file_path) if (file_path.begins_with("res://") or file_path.begins_with("user://")) else file_path
	if not FileAccess.file_exists(abs_path):
		return null
	var raw_text: String = FileAccess.get_file_as_string(abs_path)
	if raw_text.is_empty():
		return null
	var parsed: Variant = JSON.parse_string(raw_text)
	if parsed is Dictionary:
		return CombatReplayRecord.from_dict(parsed as Dictionary)
	return null
