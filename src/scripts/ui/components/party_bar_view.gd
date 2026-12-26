class_name PartyBarView
extends GridContainer

## 2x3 6-slot party HUD grid bound to active Team members, opening
## CharacterDetailView on hero/card tap and StatusEffectsDetailView on status-area tap.

signal character_selected(character: Character)
signal skill_slot_selected(character: Character, slot_index: int)
signal skill_info_requested(character: Character, skill: SkillDefinition, slot_index: int)
signal status_effects_selected(character: Character, effects: Array[Dictionary])

const MAX_PARTY_SLOTS: int = Team.MAX_ACTIVE_CHARACTERS
const CHARACTER_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/character_detail_view.tscn")
const STATUS_EFFECTS_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/status_effects_detail_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")

@export var auto_bind_game_state: bool = true
@export var auto_open_character_detail: bool = true
@export var auto_open_status_details: bool = true
@export var auto_open_skill_details: bool = true

@onready var _slot_holders: Array[Control] = [
	%PartySlot0,
	%PartySlot1,
	%PartySlot2,
	%PartySlot3,
	%PartySlot4,
	%PartySlot5,
]

@onready var _cards: Array[PartyUnitCard] = [
	%PartySlot0/Card,
	%PartySlot1/Card,
	%PartySlot2/Card,
	%PartySlot3/Card,
	%PartySlot4/Card,
	%PartySlot5/Card,
]

var _game_state: GameStateService = null
var _team: Team = null
var _dialogs_override: DialogService = null
var _has_combat_status_provider: bool = false
var _active_character: Character = null


func set_game_state(game_state: GameStateService) -> void:
	_disconnect_game_state_signals()
	_game_state = game_state
	_connect_game_state_signals()
	set_team(_game_state.get_team() if _game_state != null else null)


func get_game_state() -> GameStateService:
	return _game_state


func set_team(team: Team) -> void:
	_disconnect_team_signals()
	_team = team
	_connect_team_signals()
	refresh()


func get_team() -> Team:
	return _team


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_has_combat_status_provider(enabled: bool) -> void:
	_has_combat_status_provider = enabled


func set_active_character(character: Character) -> void:
	_active_character = character
	for card: PartyUnitCard in _cards:
		if card != null:
			card.set_active_turn_highlight(_active_character != null and card.get_character() == _active_character)


func get_active_character() -> Character:
	return _active_character


func get_slot_holders() -> Array[Control]:
	return _slot_holders.duplicate()


func get_cards() -> Array[PartyUnitCard]:
	return _cards.duplicate()


func get_card_at(index: int) -> PartyUnitCard:
	if index < 0 or index >= _cards.size():
		return null
	return _cards[index]


func get_card_for_character(character: Character) -> PartyUnitCard:
	if character == null:
		return null
	for card: PartyUnitCard in _cards:
		if card != null and card.get_character() == character:
			return card
	return null


func get_slot_count() -> int:
	return MAX_PARTY_SLOTS


func get_visible_card_count() -> int:
	var count: int = 0
	for card: PartyUnitCard in _cards:
		if card != null and card.visible and card.get_character() != null:
			count += 1
	return count


func refresh() -> void:
	if not is_node_ready():
		return

	var active: Array[Member] = []
	if _team != null:
		active = _team.active_members
	for i: int in range(MAX_PARTY_SLOTS):
		if i < _slot_holders.size() and _slot_holders[i] != null:
			_slot_holders[i].visible = true
		if i >= _cards.size() or _cards[i] == null:
			continue
		var card: PartyUnitCard = _cards[i]
		if i < active.size() and active[i] != null and active[i].character != null:
			card.init(active[i].character)
			if not _has_combat_status_provider and _team != null and _team.has_active_buffs():
				card.set_status_effects(_team.get_active_buff_ui_dicts())
			card.visible = true
		else:
			card.init(null)
			card.visible = true
		card.set_active_turn_highlight(_active_character != null and card.get_character() == _active_character)


func _ready() -> void:
	clip_contents = false
	for card: PartyUnitCard in _cards:
		if card == null:
			continue
		if not card.card_pressed.is_connected(_on_card_pressed):
			card.card_pressed.connect(_on_card_pressed)
		if not card.skill_slot_pressed.is_connected(_on_skill_slot_pressed):
			card.skill_slot_pressed.connect(_on_skill_slot_pressed)
		if not card.skill_slot_info_requested.is_connected(_on_skill_slot_info_requested):
			card.skill_slot_info_requested.connect(_on_skill_slot_info_requested)
		if not card.status_effects_pressed.is_connected(_on_status_effects_pressed):
			card.status_effects_pressed.connect(_on_status_effects_pressed)

	if auto_bind_game_state and _game_state == null and _team == null:
		var gs: GameStateService = _resolve_game_state()
		if gs != null:
			set_game_state(gs)

	refresh()


func _exit_tree() -> void:
	_disconnect_game_state_signals()
	_disconnect_team_signals()
	for card: PartyUnitCard in _cards:
		if card == null or not is_instance_valid(card):
			continue
		if card.card_pressed.is_connected(_on_card_pressed):
			card.card_pressed.disconnect(_on_card_pressed)
		if card.skill_slot_pressed.is_connected(_on_skill_slot_pressed):
			card.skill_slot_pressed.disconnect(_on_skill_slot_pressed)
		if card.skill_slot_info_requested.is_connected(_on_skill_slot_info_requested):
			card.skill_slot_info_requested.disconnect(_on_skill_slot_info_requested)
		if card.status_effects_pressed.is_connected(_on_status_effects_pressed):
			card.status_effects_pressed.disconnect(_on_status_effects_pressed)


func _connect_game_state_signals() -> void:
	if _game_state != null and not _game_state.team_loaded.is_connected(_on_team_loaded):
		_game_state.team_loaded.connect(_on_team_loaded)


func _disconnect_game_state_signals() -> void:
	if _game_state != null and is_instance_valid(_game_state) and _game_state.team_loaded.is_connected(_on_team_loaded):
		_game_state.team_loaded.disconnect(_on_team_loaded)


func _connect_team_signals() -> void:
	if _team == null:
		return
	if not _team.changed.is_connected(_on_team_changed):
		_team.changed.connect(_on_team_changed)
	if not _team.buffs_changed.is_connected(_on_team_buffs_changed):
		_team.buffs_changed.connect(_on_team_buffs_changed)


func _disconnect_team_signals() -> void:
	if _team == null or not is_instance_valid(_team):
		return
	if _team.changed.is_connected(_on_team_changed):
		_team.changed.disconnect(_on_team_changed)
	if _team.buffs_changed.is_connected(_on_team_buffs_changed):
		_team.buffs_changed.disconnect(_on_team_buffs_changed)


func _on_team_loaded(team: Team) -> void:
	set_team(team)


func _on_team_changed() -> void:
	refresh()


func _on_team_buffs_changed() -> void:
	if _has_combat_status_provider or _team == null or not is_node_ready():
		return
	var buffs_ui: Array[Dictionary] = _team.get_active_buff_ui_dicts()
	for card: PartyUnitCard in _cards:
		if card != null and card.get_character() != null:
			card.set_status_effects(buffs_ui)
			card.refresh_vitals(true)


func _on_card_pressed(character: Character) -> void:
	if character == null:
		return
	character_selected.emit(character)
	if not auto_open_character_detail:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var detail_view: CharacterDetailView = CHARACTER_DETAIL_SCENE.instantiate() as CharacterDetailView
	var gs: GameStateService = _resolve_game_state()
	var inv: Inventory = gs.get_inventory() if gs != null else null
	detail_view.set_services(dialogs_svc, inv, _resolve_toasts())
	detail_view.init(character)
	dialogs_svc.open(detail_view, false)


func _on_skill_slot_pressed(character: Character, slot_index: int) -> void:
	if character == null:
		return
	skill_slot_selected.emit(character, slot_index)


func _on_skill_slot_info_requested(character: Character, slot_index: int) -> void:
	if character == null:
		return
	var card: PartyUnitCard = get_card_for_character(character)
	var skill: SkillDefinition = card.resolve_skill_definition(slot_index) if card != null else null
	if skill == null:
		var skills: Array[SkillDefinition] = character.get_skills()
		if slot_index >= 0 and slot_index < skills.size():
			skill = skills[slot_index]
	if skill == null:
		return
	skill_info_requested.emit(character, skill, slot_index)
	if not auto_open_skill_details:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var skill_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
	skill_view.set_dialog_service(dialogs_svc)
	skill_view.init(skill, character)
	dialogs_svc.open(skill_view, false)


func _on_status_effects_pressed(character: Character) -> void:
	if character == null:
		return
	var card: PartyUnitCard = get_card_for_character(character)
	var effects: Array[Dictionary] = card.get_status_effects() if card != null else []
	status_effects_selected.emit(character, effects)
	if not auto_open_status_details:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return
	var status_view: StatusEffectsDetailView = STATUS_EFFECTS_DETAIL_SCENE.instantiate() as StatusEffectsDetailView
	status_view.init(character, effects)
	dialogs_svc.open(status_view, false)


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _resolve_game_state() -> GameStateService:
	if _game_state != null:
		return _game_state
	var node: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	return node if node != null else GameStateService.instance


func _resolve_toasts() -> ToastService:
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
