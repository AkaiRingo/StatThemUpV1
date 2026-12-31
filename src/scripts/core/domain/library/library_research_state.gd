class_name LibraryResearchState
extends RefCounted

## Mutable runtime state tracking completed Library research nodes and active timed research slots.

signal changed()

var completed_node_ids: Dictionary = {}
var active_slots: Dictionary = {}


func _init(
	p_completed_node_ids: Dictionary = {},
	p_active_slots: Dictionary = {}
) -> void:
	for raw_id: Variant in p_completed_node_ids.keys():
		var nid: String = str(raw_id).strip_edges()
		if not nid.is_empty():
			completed_node_ids[nid] = maxi(0, int(p_completed_node_ids[raw_id]))
	for raw_slot: Variant in p_active_slots.keys():
		var slot_idx: int = maxi(0, int(raw_slot))
		var raw_entry: Variant = p_active_slots[raw_slot]
		if raw_entry is Dictionary:
			var entry_dict: Dictionary = raw_entry as Dictionary
			var nid: String = str(entry_dict.get("node_id", "")).strip_edges()
			if nid.is_empty():
				continue
			var paid_raw: Variant = entry_dict.get("paid_costs", {})
			var paid_dict: Dictionary = (paid_raw as Dictionary).duplicate(true) if paid_raw is Dictionary else {}
			active_slots[slot_idx] = {
				"node_id": nid,
				"started_at_utc": maxi(0, int(entry_dict.get("started_at_utc", 0))),
				"duration_seconds": maxi(0, int(entry_dict.get("duration_seconds", 0))),
				"paid_costs": paid_dict,
			}


func is_node_completed(node_id: String) -> bool:
	var clean: String = node_id.strip_edges()
	return not clean.is_empty() and completed_node_ids.has(clean)


func get_completed_node_ids() -> Array[String]:
	var out: Array[String] = []
	for raw_id: Variant in completed_node_ids.keys():
		var nid: String = str(raw_id).strip_edges()
		if not nid.is_empty():
			out.append(nid)
	out.sort()
	return out


func get_completed_at_utc(node_id: String) -> int:
	var clean: String = node_id.strip_edges()
	if not completed_node_ids.has(clean):
		return -1
	return maxi(0, int(completed_node_ids[clean]))


func mark_node_completed(node_id: String, completed_at_utc: int = -1) -> bool:
	var clean: String = node_id.strip_edges()
	if clean.is_empty() or completed_node_ids.has(clean):
		return false
	var ts: int = completed_at_utc if completed_at_utc >= 0 else int(Time.get_unix_time_from_system())
	completed_node_ids[clean] = maxi(0, ts)
	changed.emit()
	return true


func is_node_in_progress(node_id: String) -> bool:
	return find_slot_index_for_node(node_id) >= 0


func find_slot_index_for_node(node_id: String) -> int:
	var clean: String = node_id.strip_edges()
	if clean.is_empty():
		return -1
	for raw_slot: Variant in active_slots.keys():
		var entry: Dictionary = active_slots[raw_slot] as Dictionary
		if str(entry.get("node_id", "")) == clean:
			return int(raw_slot)
	return -1


func get_active_slot(slot_index: int) -> Dictionary:
	if not active_slots.has(slot_index):
		return {}
	return (active_slots[slot_index] as Dictionary).duplicate(true)


func get_active_slot_indices() -> Array[int]:
	var out: Array[int] = []
	for raw_slot: Variant in active_slots.keys():
		out.append(int(raw_slot))
	out.sort()
	return out


func get_active_slot_count() -> int:
	return active_slots.size()


func set_active_slot(
	slot_index: int,
	node_id: String,
	started_at_utc: int,
	duration_seconds: int,
	paid_costs: Dictionary = {}
) -> bool:
	var clean_id: String = node_id.strip_edges()
	if slot_index < 0 or clean_id.is_empty():
		return false
	active_slots[slot_index] = {
		"node_id": clean_id,
		"started_at_utc": maxi(0, started_at_utc),
		"duration_seconds": maxi(0, duration_seconds),
		"paid_costs": paid_costs.duplicate(true),
	}
	changed.emit()
	return true


func remove_active_slot(slot_index: int) -> Dictionary:
	if not active_slots.has(slot_index):
		return {}
	var removed: Dictionary = (active_slots[slot_index] as Dictionary).duplicate(true)
	active_slots.erase(slot_index)
	changed.emit()
	return removed


func complete_active_slot(slot_index: int, completed_at_utc: int = -1) -> String:
	if not active_slots.has(slot_index):
		return ""
	var entry: Dictionary = active_slots[slot_index] as Dictionary
	var node_id: String = str(entry.get("node_id", "")).strip_edges()
	if node_id.is_empty():
		return ""
	active_slots.erase(slot_index)
	var ts: int = completed_at_utc if completed_at_utc >= 0 else int(Time.get_unix_time_from_system())
	if not completed_node_ids.has(node_id):
		completed_node_ids[node_id] = maxi(0, ts)
	changed.emit()
	return node_id


func clear() -> void:
	if completed_node_ids.is_empty() and active_slots.is_empty():
		return
	completed_node_ids.clear()
	active_slots.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var slots_out: Dictionary = {}
	for raw_slot: Variant in active_slots.keys():
		slots_out[str(raw_slot)] = (active_slots[raw_slot] as Dictionary).duplicate(true)
	return {
		"completed_node_ids": completed_node_ids.duplicate(),
		"active_slots": slots_out,
	}


static func from_dict(data: Dictionary) -> LibraryResearchState:
	var raw_completed: Variant = data.get("completed_node_ids", {})
	var completed_dict: Dictionary = raw_completed as Dictionary if raw_completed is Dictionary else {}
	var raw_slots: Variant = data.get("active_slots", {})
	var slots_dict: Dictionary = raw_slots as Dictionary if raw_slots is Dictionary else {}
	return LibraryResearchState.new(completed_dict, slots_dict)
