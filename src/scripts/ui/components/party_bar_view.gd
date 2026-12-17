class_name PartyBarView
extends GridContainer

## Event-driven 3x2 party bar above BottomNavigation displaying up to 6 active heroes from Team.

signal character_inspected(character: Character)

const PARTY_CARD_SCENE: PackedScene = preload("res://scenes/ui/components/party_unit_card.tscn")
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const MAX_PARTY_SLOTS: int = Team.MAX_ACTIVE_CHARACTERS
const GRID_COLUMNS: int = 3
const CARD_HEIGHT: float = 320.0

@export var auto_open_character_detail: bool = true

var _slot_holders: Array[Control] = []
var _cards: Array[PartyUnitCard] = []
var _card_by_char_id: Dictionary = {}
var _team: Team = null
var _has_explicit_team: bool = false
var _game_state_override: GameStateService = null
var _connected_game_state: GameStateService = null
var _dialogs_override: DialogService = null


func set_team(team: Team) -> void:
	if team != null:
		_has_explicit_team = true
		_disconnect_game_state()
		_bind_team(team)
		return
	_has_explicit_team = false
	if is_node_ready():
		_connect_game_state()
		var gs: GameStateService = _get_game_state()
		_bind_team(gs.get_team() if gs != null else null)
	else:
		_bind_team(null)


func set_game_state(service: GameStateService) -> void:
	_disconnect_game_state()
	_game_state_override = service
	if not _has_explicit_team and is_node_ready():
		_connect_game_state()
		var gs: GameStateService = _get_game_state()
		_bind_team(gs.get_team() if gs != null else null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func get_team() -> Team:
	return _team


func get_cards() -> Array[PartyUnitCard]:
	return _cards.duplicate()


func get_visible_card_count() -> int:
	var count: int = 0
	for card: PartyUnitCard in _cards:
		if card != null and card.visible:
			count += 1
	return count


func get_visible_slot_holder_count() -> int:
	var count: int = 0
	for holder: Control in _slot_holders:
		if holder != null and holder.visible:
			count += 1
	return count


func get_card_for_character(character_id: String) -> PartyUnitCard:
	return _card_by_char_id.get(character_id, null) as PartyUnitCard


func _ready() -> void:
	columns = GRID_COLUMNS
	add_theme_constant_override(&"h_separation", 10)
	add_theme_constant_override(&"v_separation", 10)
	_ensure_card_pool()
	if not _has_explicit_team:
		_connect_game_state()
		var gs: GameStateService = _get_game_state()
		_bind_team(gs.get_team() if gs != null else null)
	else:
		_refresh_party()


func _exit_tree() -> void:
	_disconnect_game_state()
	_disconnect_team_signals()
	for card: PartyUnitCard in _cards:
		if card != null and is_instance_valid(card) and card.character_pressed.is_connected(_on_card_character_pressed):
			card.character_pressed.disconnect(_on_card_character_pressed)


func _ensure_card_pool() -> void:
	if not _cards.is_empty():
		return
	for i: int in range(MAX_PARTY_SLOTS):
		var holder: Control = Control.new()
		holder.name = "PartySlot%d" % i
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.custom_minimum_size = Vector2(0.0, CARD_HEIGHT)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.visible = (i < GRID_COLUMNS)

		var card: PartyUnitCard = PARTY_CARD_SCENE.instantiate() as PartyUnitCard
		card.visible = false
		card.character_pressed.connect(_on_card_character_pressed)

		holder.add_child(card)
		card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(holder)

		_slot_holders.append(holder)
		_cards.append(card)


func _bind_team(team: Team) -> void:
	if _team != team:
		_disconnect_team_signals()
		_team = team
		_connect_team_signals()
	_refresh_party()


func _refresh_party() -> void:
	if not is_node_ready():
		return
	_ensure_card_pool()
	_card_by_char_id.clear()

	var ordered_active: Array[Member] = []
	if _team != null:
		ordered_active = _team.active_members
		ordered_active.sort_custom(
			func(a: Member, b: Member) -> bool:
				return a.position < b.position
		)

	var show_second_row: bool = ordered_active.size() > GRID_COLUMNS
	for i: int in range(MAX_PARTY_SLOTS):
		if i < _slot_holders.size():
			_slot_holders[i].visible = (i < GRID_COLUMNS) or show_second_row
		var card: PartyUnitCard = _cards[i]
		if i < ordered_active.size() and ordered_active[i] != null and ordered_active[i].character != null:
			var ch: Character = ordered_active[i].character
			card.bind_character(ch)
			_card_by_char_id[ch.id] = card
		else:
			card.bind_character(null)


func _get_game_state() -> GameStateService:
	if _game_state_override != null and is_instance_valid(_game_state_override):
		return _game_state_override
	var node: GameStateService = get_node_or_null("/root/GameState") as GameStateService
	return node if node != null else GameStateService.instance


func _get_dialogs() -> DialogService:
	if _dialogs_override != null and is_instance_valid(_dialogs_override):
		return _dialogs_override
	var node: DialogService = get_node_or_null("/root/Dialogs") as DialogService
	return node if node != null else DialogService.instance


func _connect_game_state() -> void:
	var gs: GameStateService = _get_game_state()
	if gs != null and not gs.team_loaded.is_connected(_on_game_state_team_loaded):
		gs.team_loaded.connect(_on_game_state_team_loaded)
		_connected_game_state = gs


func _disconnect_game_state() -> void:
	if _connected_game_state != null and is_instance_valid(_connected_game_state):
		if _connected_game_state.team_loaded.is_connected(_on_game_state_team_loaded):
			_connected_game_state.team_loaded.disconnect(_on_game_state_team_loaded)
	_connected_game_state = null


func _connect_team_signals() -> void:
	if _team != null and not _team.changed.is_connected(_on_team_changed):
		_team.changed.connect(_on_team_changed)


func _disconnect_team_signals() -> void:
	if _team != null and _team.changed.is_connected(_on_team_changed):
		_team.changed.disconnect(_on_team_changed)


func _on_game_state_team_loaded(new_team: Team) -> void:
	if _has_explicit_team:
		return
	_bind_team(new_team)


func _on_team_changed() -> void:
	_refresh_party()


func _on_card_character_pressed(character: Character) -> void:
	if character == null:
		return
	character_inspected.emit(character)
	if not auto_open_character_detail:
		return
	var dialogs_svc: DialogService = _get_dialogs()
	if dialogs_svc == null:
		push_warning("PartyBarView: DialogService not available.")
		return
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	detail_view.set_services(dialogs_svc)
	detail_view.init(character)
	dialogs_svc.open(detail_view, true)
