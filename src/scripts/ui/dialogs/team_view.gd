class_name TeamView
extends PanelContainer

## Team management dialog displaying up to 4 free-positioned active heroes, hero roster, and Squad Setup mode.

enum State {
	DEFAULT,
	SETUP,
}

signal state_changed(new_state: State)
signal character_detail_requested(character: Character)

const MEMBER_SCENE: PackedScene = preload("res://scenes/ui/components/member_view.tscn")
const FORMATION_SCENE: PackedScene = preload("res://scenes/ui/components/formation_view.tscn")
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")

@onready var _formation_container: PanelContainer = %FormationContainer
@onready var _members_scroll_container: ScrollContainer = %MembersScrollContainer
@onready var _members_container: GridContainer = %MembersContainer
@onready var _empty_filter_label: Label = %EmptyFilterLabel
@onready var _setup_indicator: Control = %SetupIndicator
@onready var _actions: HBoxContainer = %Actions
@onready var _class_filter_bar: ClassFilterBarView = %ClassFilterBarView
@onready var _toggle_state_button: Button = %ToggleStateButton

var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null
var _data: Team = null
var _current_state: State = State.DEFAULT
var _current_formation_view: FormationView = null
var _selected_class_filter: String = JobDefinition.FILTER_ALL
var _init_tween: Tween = null


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_inventory(inventory: Inventory) -> void:
	_inventory_override = inventory
	if is_node_ready():
		for mv: MemberView in get_member_views():
			mv.set_inventory(inventory)


func get_inventory() -> Inventory:
	return _get_inventory()


func init(data: Team) -> void:
	_data = data
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Team if data is Team else null)


func get_team() -> Team:
	return _data


func get_state() -> State:
	return _current_state


func get_formation_view() -> FormationView:
	return _current_formation_view


func get_member_views() -> Array[MemberView]:
	var views: Array[MemberView] = []
	for child: Node in _members_container.get_children():
		if child is MemberView:
			views.append(child as MemberView)
	return views


func get_selected_class_filter() -> String:
	return _selected_class_filter


func set_class_filter(class_filter: String) -> void:
	if is_node_ready():
		_class_filter_bar.select_filter(class_filter, false)
		_selected_class_filter = _class_filter_bar.get_selected_filter()
		if _data != null:
			_initialize_member_views()
	else:
		_selected_class_filter = class_filter


func get_class_filter_bar() -> ClassFilterBarView:
	return _class_filter_bar


func _ready() -> void:
	if _data == null:
		var gs: GameStateService = _get_game_state()
		if gs != null:
			_data = gs.get_team()
	_clear_children(_formation_container)
	_clear_children(_members_container)
	_setup_indicator.visible = false
	_apply_state_button_visuals()
	ButtonFeedback.attach(_toggle_state_button, "ui_click", HapticsService.Preset.TAP)
	if not _class_filter_bar.class_selected.is_connected(_on_class_filter_selected):
		_class_filter_bar.class_selected.connect(_on_class_filter_selected)
	_class_filter_bar.init(_selected_class_filter)
	if not _toggle_state_button.pressed.is_connected(_on_toggle_state_pressed):
		_toggle_state_button.pressed.connect(_on_toggle_state_pressed)
	_apply_data()


func _exit_tree() -> void:
	if _init_tween != null and _init_tween.is_valid():
		_init_tween.kill()
	_init_tween = null
	_disconnect_formation_signals()
	if _class_filter_bar != null and is_instance_valid(_class_filter_bar) and _class_filter_bar.class_selected.is_connected(_on_class_filter_selected):
		_class_filter_bar.class_selected.disconnect(_on_class_filter_selected)
	if _toggle_state_button != null and is_instance_valid(_toggle_state_button) and _toggle_state_button.pressed.is_connected(_on_toggle_state_pressed):
		_toggle_state_button.pressed.disconnect(_on_toggle_state_pressed)
	if _members_container != null and is_instance_valid(_members_container):
		for child: Node in _members_container.get_children():
			if child is MemberView:
				var mv: MemberView = child as MemberView
				if mv.clicked.is_connected(_on_member_clicked):
					mv.clicked.disconnect(_on_member_clicked)


func _apply_data() -> void:
	if not is_node_ready() or _data == null:
		return
	_initialize_formation()
	_initialize_member_views()
	_update_active_count()
	_play_init_animation()


func _initialize_formation() -> void:
	_disconnect_formation_signals()
	_clear_children(_formation_container)
	_current_formation_view = FORMATION_SCENE.instantiate() as FormationView
	_formation_container.add_child(_current_formation_view)
	if _current_formation_view != null and not _current_formation_view.member_formation_moved.is_connected(_on_formation_member_moved):
		_current_formation_view.member_formation_moved.connect(_on_formation_member_moved)
	_update_formation_view("")


func _disconnect_formation_signals() -> void:
	if _current_formation_view != null and is_instance_valid(_current_formation_view):
		if _current_formation_view.member_formation_moved.is_connected(_on_formation_member_moved):
			_current_formation_view.member_formation_moved.disconnect(_on_formation_member_moved)


func _initialize_member_views() -> void:
	for child: Node in _members_container.get_children():
		if child is MemberView:
			var existing: MemberView = child as MemberView
			if existing.clicked.is_connected(_on_member_clicked):
				existing.clicked.disconnect(_on_member_clicked)
	_clear_children(_members_container)

	var inv: Inventory = _get_inventory()
	for member: Member in _data.members:
		if member == null or member.character == null:
			continue
		if _selected_class_filter != JobDefinition.FILTER_ALL and member.character.base_class_id != _selected_class_filter:
			continue
		var view: MemberView = MEMBER_SCENE.instantiate() as MemberView
		if inv != null:
			view.set_inventory(inv)
		view.init(member)
		view.clicked.connect(_on_member_clicked)
		_members_container.add_child(view)

	_sort_member_views()
	var has_no_matches: bool = get_member_views().is_empty() and _selected_class_filter != JobDefinition.FILTER_ALL
	_members_scroll_container.visible = not has_no_matches
	_empty_filter_label.visible = has_no_matches


func _sort_member_views() -> void:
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


func _update_active_count() -> void:
	if _current_formation_view == null:
		return
	var active_count: int = _data.active_member_count if _data != null else 0
	_current_formation_view.set_active_count(active_count, Team.MAX_ACTIVE_CHARACTERS)


func _apply_state_button_visuals() -> void:
	if _current_state == State.DEFAULT:
		_toggle_state_button.text = "TEAM_SETUP_SQUAD"
		_toggle_state_button.theme_type_variation = &""
	else:
		_toggle_state_button.text = "BTN_DONE"
		_toggle_state_button.theme_type_variation = &"AccentButton"
	_setup_indicator.visible = (_current_state == State.SETUP)


func _on_toggle_state_pressed() -> void:
	_current_state = State.SETUP if _current_state == State.DEFAULT else State.DEFAULT
	_apply_state_button_visuals()
	if _current_state == State.DEFAULT:
		_sort_member_views()
	state_changed.emit(_current_state)


func _on_class_filter_selected(class_filter: String) -> void:
	_selected_class_filter = class_filter
	if _data != null:
		_initialize_member_views()


func _on_member_clicked(member_view: MemberView, member: Member) -> void:
	if member == null or member.character == null:
		return
	if _current_state == State.DEFAULT:
		_open_character_detail(member.character)
		return
	var result: MemberToggleResult = _toggle_member_in_formation(member)
	if result.was_activated and member_view != null:
		member_view.play_wobble()


func _on_formation_member_moved(member: Member, new_position: Vector2) -> void:
	if _data == null or member == null:
		return
	_data.set_member_formation_position(member, new_position)


func _open_character_detail(character: Character) -> void:
	character_detail_requested.emit(character)
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		push_warning("TeamView: DialogService not available.")
		return
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(dialogs_svc, _get_inventory())
	detail_view.init(character)
	dialogs_svc.open(detail_view, true)


func _toggle_member_in_formation(member: Member) -> MemberToggleResult:
	if _data == null:
		return MemberToggleResult.unchanged()
	var result: MemberToggleResult = _data.toggle_member(member)
	if result.was_activated or result.was_deactivated:
		var activated_char_id: String = member.character.id if (result.was_activated and member.character != null) else ""
		_update_formation_view(activated_char_id)
		_update_active_count()
	return result


func _update_formation_view(activated_character_id: String = "") -> void:
	if _current_formation_view == null or _data == null:
		return
	_current_formation_view.init(_data.members)
	if not activated_character_id.is_empty():
		_current_formation_view.play_spawn_tween(activated_character_id)


func _play_init_animation() -> void:
	if _init_tween != null and _init_tween.is_valid():
		_init_tween.kill()
	var ft: FluentTween = FluentTween.new(self)
	var member_actions: Array[Callable] = []
	for mv: MemberView in get_member_views():
		member_actions.append(ft.scale(mv, true, Vector2(0.9, 0.9), Vector2.ONE, 0.25))

	var action_tweens: Array[Callable] = []
	for child: Node in _actions.get_children():
		if child is Button:
			var btn: Button = child as Button
			btn.offset_transform_enabled = true
			btn.offset_transform_position = Vector2.ZERO
			action_tweens.append(ft.create_sequence_action([
				ft.fade(btn, true, 0.0, 0.12),
				ft.translate(btn, true, Vector2(0.0, 5.0), Vector2.ZERO, 0.1),
			]))

	var steps: Array[Callable] = []
	if not member_actions.is_empty():
		steps.append(ft.create_parallel_action(member_actions))
	if not action_tweens.is_empty():
		steps.append(ft.create_sequence_action([
			ft.delay(0.1),
			ft.create_sequence_action(action_tweens),
		]))
	if steps.is_empty():
		return
	_init_tween = ft.parallel(steps).play()


func _clear_children(container: Node) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _get_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	var gs: GameStateService = _get_game_state()
	return gs.get_inventory() if gs != null else null


func _get_game_state() -> GameStateService:
	var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
	return node if node != null else GameStateService.instance
