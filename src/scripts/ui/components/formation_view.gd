class_name FormationView
extends Control

## Displays active Team members placed on their assigned numbered formation slots.

const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")

@export var slots: Array[Control] = []

var _data: Array[Member] = []


func init(members: Array[Member]) -> void:
	_data = members.duplicate()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Array:
		var typed_members: Array[Member] = []
		for item: Variant in (data as Array):
			if item is Member:
				typed_members.append(item as Member)
		init(typed_members)
		return
	init([])


func get_slot(pos: int) -> Control:
	if pos < 0 or pos >= slots.size():
		return null
	return slots[pos]


func _ready() -> void:
	_clear_all_slots()
	_apply_data()


func _clear_all_slots() -> void:
	for slot: Control in slots:
		if slot == null:
			continue
		for child: Node in slot.get_children():
			slot.remove_child(child)
			child.queue_free()
		_apply_ground_highlight(slot, false)


func _apply_data() -> void:
	if not is_node_ready():
		return
	_clear_all_slots()
	if _data.is_empty():
		return
	for member: Member in _data:
		if not _is_valid_for_slot(member):
			continue
		var target_slot: Control = slots[member.position]
		if target_slot == null:
			continue
		var visuals: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
		visuals.name = "%sVisuals" % member.character.display_name
		visuals.auto_play = true
		visuals.init(member.character)
		target_slot.add_child(visuals)
		visuals.set_phase_offset(float(member.position) * 0.17)
		_apply_ground_highlight(target_slot, true)


func _is_valid_for_slot(member: Member) -> bool:
	return (
		member != null
		and member.character != null
		and member.is_active
		and member.position >= 0
		and member.position < slots.size()
	)


func _apply_ground_highlight(slot_marker: Control, occupied: bool) -> void:
	var parent_slot: Control = slot_marker.get_parent() as Control
	if parent_slot == null:
		return
	var ground: PanelContainer = parent_slot.get_node_or_null("Ground") as PanelContainer
	if ground == null:
		return
	var style: StyleBoxFlat = StyleBoxFlat.new()
	if occupied:
		style.bg_color = Color(0.26, 0.22, 0.31, 0.95)
		style.border_color = Color(0.949, 0.788, 0.298, 1.0)
	else:
		style.bg_color = Color(0.14, 0.15, 0.22, 0.85)
		style.border_color = Color(0.275, 0.306, 0.412, 0.85)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	ground.add_theme_stylebox_override(&"panel", style)
