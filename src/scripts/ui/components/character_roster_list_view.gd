class_name CharacterRosterListView
extends MarginContainer

## Reusable scrollable 4-column hero roster grid with sorting, class filtering, and optional exclusion.

signal member_clicked(member_view: MemberView, member: Member)

const MEMBER_SCENE: PackedScene = preload("res://scenes/ui/components/member_view.tscn")

@onready var _members_scroll_container: ScrollContainer = %MembersScrollContainer
@onready var _members_container: GridContainer = %MembersContainer
@onready var _empty_filter_label: Label = %EmptyFilterLabel

var _members: Array[Member] = []
var _class_filter: String = JobDefinition.FILTER_ALL
var _excluded_character_id: String = ""
var _hints_enabled: bool = true
var _inventory_override: Inventory = null
var _empty_text_key: String = "TEAM_FILTER_EMPTY"
var _show_empty_on_all: bool = false
var _list_min_height: float = 718.0


func init(
	members: Array[Member],
	class_filter: String = JobDefinition.FILTER_ALL,
	excluded_character_id: String = ""
) -> void:
	_members = members.duplicate()
	_class_filter = class_filter
	_excluded_character_id = excluded_character_id
	_rebuild()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var typed_members: Array[Member] = []
		var raw_members: Variant = dict.get("members", [])
		if raw_members is Array:
			for entry: Variant in raw_members as Array:
				if entry is Member:
					typed_members.append(entry as Member)
		init(
			typed_members,
			str(dict.get("class_filter", JobDefinition.FILTER_ALL)),
			str(dict.get("excluded_character_id", ""))
		)


func set_class_filter(class_filter: String) -> void:
	_class_filter = class_filter
	_rebuild()


func get_class_filter() -> String:
	return _class_filter


func set_excluded_character_id(character_id: String) -> void:
	_excluded_character_id = character_id
	_rebuild()


func set_hints_enabled(enabled: bool) -> void:
	_hints_enabled = enabled
	if is_node_ready():
		for mv: MemberView in get_member_views():
			mv.set_hints_enabled(enabled)


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory
	if is_node_ready():
		for mv: MemberView in get_member_views():
			mv.set_inventory(inventory)


func set_empty_text_key(key: String) -> void:
	_empty_text_key = key
	if is_node_ready():
		_empty_filter_label.text = tr(_empty_text_key)


func set_show_empty_on_all(show: bool) -> void:
	_show_empty_on_all = show
	if is_node_ready():
		_update_empty_state()


func set_list_min_height(height: float) -> void:
	_list_min_height = maxf(0.0, height)
	if is_node_ready():
		_members_scroll_container.custom_minimum_size.y = _list_min_height
		_empty_filter_label.custom_minimum_size.y = _list_min_height


func sort_member_views() -> void:
	if not is_node_ready():
		return
	var views: Array[MemberView] = get_member_views()
	views.sort_custom(
		func(a: MemberView, b: MemberView) -> bool:
			if a.is_active != b.is_active:
				return a.is_active
			if int(a.rarity_type) != int(b.rarity_type):
				return int(a.rarity_type) > int(b.rarity_type)
			return a.display_name.nocasecmp_to(b.display_name) < 0
	)
	for idx: int in range(views.size()):
		_members_container.move_child(views[idx], idx)


func get_member_views() -> Array[MemberView]:
	var views: Array[MemberView] = []
	if not is_node_ready() or _members_container == null:
		return views
	for child: Node in _members_container.get_children():
		if child is MemberView:
			views.append(child as MemberView)
	return views


func get_scroll_container() -> ScrollContainer:
	return _members_scroll_container


func get_members_container() -> GridContainer:
	return _members_container


func get_empty_label() -> Label:
	return _empty_filter_label


func _ready() -> void:
	_members_scroll_container.custom_minimum_size.y = _list_min_height
	_empty_filter_label.custom_minimum_size.y = _list_min_height
	_empty_filter_label.text = tr(_empty_text_key)
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_empty_filter_label.text = tr(_empty_text_key)


func _exit_tree() -> void:
	_disconnect_member_signals()


func _rebuild() -> void:
	if not is_node_ready():
		return
	_disconnect_member_signals()
	for child: Node in _members_container.get_children():
		_members_container.remove_child(child)
		child.queue_free()

	for member: Member in _members:
		if member == null or member.character == null:
			continue
		if not _excluded_character_id.is_empty() and member.character.id == _excluded_character_id:
			continue
		if _class_filter != JobDefinition.FILTER_ALL and member.character.base_class_id != _class_filter:
			continue
		var view: MemberView = MEMBER_SCENE.instantiate() as MemberView
		view.set_hints_enabled(_hints_enabled)
		if _inventory_override != null:
			view.set_inventory(_inventory_override)
		view.init(member)
		view.clicked.connect(_on_member_clicked)
		_members_container.add_child(view)

	sort_member_views()
	_empty_filter_label.text = tr(_empty_text_key)
	_update_empty_state()


func _update_empty_state() -> void:
	var has_no_matches: bool = get_member_views().is_empty() and (_show_empty_on_all or _class_filter != JobDefinition.FILTER_ALL)
	_members_scroll_container.visible = not has_no_matches
	_empty_filter_label.visible = has_no_matches


func _disconnect_member_signals() -> void:
	if _members_container == null or not is_instance_valid(_members_container):
		return
	for child: Node in _members_container.get_children():
		if child is MemberView:
			var mv: MemberView = child as MemberView
			if mv.clicked.is_connected(_on_member_clicked):
				mv.clicked.disconnect(_on_member_clicked)


func _on_member_clicked(member_view: MemberView, member: Member) -> void:
	member_clicked.emit(member_view, member)
