class_name StatContributionsView
extends PanelContainer

## Dialog content breaking down a Stat's contributions by ModifierCategory and total value.

const KEY_VALUE_PAIR_SCENE: PackedScene = preload("res://scenes/ui/components/key_value_pair_view.tscn")

@onready var _stat_title_label: Label = %StatTitleLabel
@onready var _description_label: Label = %DescriptionLabel
@onready var _description_separator: HSeparator = %DescriptionSeparator
@onready var _contributions: VBoxContainer = %Contributions
@onready var _total: KeyValuePairView = %Total
@onready var _stage_estimate_panel: PanelContainer = %StageEstimatePanel
@onready var _stage_estimate_label: Label = %StageEstimateLabel

var _stat: Stat = null
var _character: Character = null
var _encounter_override: StageEncounter = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _connected_progress: WorldMapProgress = null
var _connected_account_state: AccountState = null
var _include_stage_buff: bool = true


func init(
	stat: Stat,
	character: Character = null,
	encounter_override: StageEncounter = null,
	world_progress_override: WorldMapProgress = null,
	include_stage_buff: bool = true,
	account_state_override: AccountState = null
) -> void:
	_stat = stat
	_character = character
	_encounter_override = encounter_override
	_world_progress_override = world_progress_override
	_include_stage_buff = include_stage_buff
	_account_state_override = account_state_override
	_sync_progress_signal()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Stat:
		init(data as Stat)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_stat: Variant = dict.get("stat", null)
		var raw_char: Variant = dict.get("character", null)
		var raw_enc: Variant = dict.get("encounter", null)
		var raw_prog: Variant = dict.get("world_progress", null)
		var raw_acct: Variant = dict.get("account_state", null)
		var include_buff: bool = bool(dict.get("include_stage_buff", true))
		if raw_stat is Stat:
			init(
				raw_stat as Stat,
				raw_char as Character if raw_char is Character else null,
				raw_enc as StageEncounter if raw_enc is StageEncounter else null,
				raw_prog as WorldMapProgress if raw_prog is WorldMapProgress else null,
				include_buff,
				raw_acct as AccountState if raw_acct is AccountState else null
			)


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	_sync_progress_signal()
	if is_node_ready():
		_apply_data()


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	_sync_progress_signal()
	if is_node_ready():
		_apply_data()


func get_description_label() -> Label:
	return _description_label


func get_stage_estimate_label() -> Label:
	return _stage_estimate_label


func is_stage_estimate_visible() -> bool:
	return _stage_estimate_panel != null and _stage_estimate_panel.visible


func _ready() -> void:
	_apply_data()


func _exit_tree() -> void:
	_disconnect_progress_signal()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	_sync_progress_signal()
	for child: Node in _contributions.get_children():
		_contributions.remove_child(child)
		child.queue_free()

	if _stat == null:
		_stat_title_label.text = ""
		_description_label.text = ""
		_description_label.visible = false
		_description_separator.visible = false
		_stage_estimate_label.text = ""
		_stage_estimate_panel.visible = false
		return

	_stat_title_label.text = _stat.get_display_name_long()
	var desc: String = _stat.get_description()
	_description_label.text = desc
	_description_label.visible = not desc.is_empty()

	var contribs: Dictionary = _stat.get_contributions()
	var keys: Array = contribs.keys()
	keys.sort()
	for raw_cat: Variant in keys:
		var mod_cat: StatEnums.ModifierCategory = int(raw_cat) as StatEnums.ModifierCategory
		var row: KeyValuePairView = KEY_VALUE_PAIR_SCENE.instantiate() as KeyValuePairView
		_contributions.add_child(row)
		row.init("+ %s" % StatEnums.get_modifier_name(mod_cat), GameConfig.format_number(int(contribs[raw_cat])))

	var base_total: int = _stat.get_value()
	var breakdown_entries: Array[Dictionary] = []
	var bonus_total: int = 0
	if _character != null:
		var mods: GlobalModifiers = GlobalModifierResolver.resolve(
			_resolve_account_state(),
			_resolve_world_progress(),
			_encounter_override
		)
		breakdown_entries = mods.get_stat_breakdown_entries(_stat.type, base_total, _include_stage_buff)
		for entry: Dictionary in breakdown_entries:
			var mod_row: KeyValuePairView = KEY_VALUE_PAIR_SCENE.instantiate() as KeyValuePairView
			mod_row.name = str(entry.get("node_name", "GlobalModifierRow"))
			_contributions.add_child(mod_row)
			mod_row.init(str(entry.get("label", "")), str(entry.get("value_text", "0")))
			bonus_total += int(entry.get("delta", 0))

	_description_separator.visible = (not contribs.is_empty()) or (not breakdown_entries.is_empty())
	_total.init("= %s" % _stat.get_display_name_long(), GameConfig.format_number(base_total + bonus_total))
	_update_stage_estimate()


func _update_stage_estimate() -> void:
	if _stat == null or _character == null or not CombatRatingFormula.is_rating_stat(_stat.type):
		_stage_estimate_label.text = ""
		_stage_estimate_panel.visible = false
		return

	var enc: StageEncounter = _resolve_stage_encounter()
	var hero_level: int = _character.progression.level if _character.progression != null else 1
	var summary: Dictionary = CombatRatingFormula.estimate_stage_rating_summary(
		_stat.type,
		_stat.get_value(),
		hero_level,
		enc
	)
	if summary.is_empty():
		_stage_estimate_label.text = ""
		_stage_estimate_panel.visible = false
		return

	_stage_estimate_label.text = str(summary["text"])
	_stage_estimate_panel.visible = true


func _resolve_world_progress() -> WorldMapProgress:
	if _world_progress_override != null:
		return _world_progress_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_world_map_progress() if gs != null else null


func _resolve_account_state() -> AccountState:
	if _account_state_override != null:
		return _account_state_override
	var gs: GameStateService = (get_node_or_null("/root/GameState") as GameStateService) if is_inside_tree() else null
	if gs == null:
		gs = GameStateService.instance
	return gs.get_account_state() if gs != null else null


func _sync_progress_signal() -> void:
	var target_prog: WorldMapProgress = null
	var target_acct: AccountState = null
	if _character != null and _stat != null:
		target_acct = _resolve_account_state()
		if _include_stage_buff and StatusEffectDefinition.is_stage_buff_stat(_stat.type):
			target_prog = _resolve_world_progress()
	if target_prog != _connected_progress:
		if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.disconnect(_on_world_progress_changed)
		_connected_progress = target_prog
		if _connected_progress != null and not _connected_progress.changed.is_connected(_on_world_progress_changed):
			_connected_progress.changed.connect(_on_world_progress_changed)
	if target_acct != _connected_account_state:
		if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
		_connected_account_state = target_acct
		if _connected_account_state != null and not _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
			_connected_account_state.library_nodes_changed.connect(_on_world_progress_changed)


func _disconnect_progress_signal() -> void:
	if _connected_progress != null and is_instance_valid(_connected_progress) and _connected_progress.changed.is_connected(_on_world_progress_changed):
		_connected_progress.changed.disconnect(_on_world_progress_changed)
	_connected_progress = null
	if _connected_account_state != null and is_instance_valid(_connected_account_state) and _connected_account_state.library_nodes_changed.is_connected(_on_world_progress_changed):
		_connected_account_state.library_nodes_changed.disconnect(_on_world_progress_changed)
	_connected_account_state = null


func _on_world_progress_changed() -> void:
	if is_node_ready():
		_apply_data()


func _resolve_stage_encounter() -> StageEncounter:
	if _encounter_override != null:
		return _encounter_override
	var prog: WorldMapProgress = _resolve_world_progress()
	if prog != null and not prog.selected_map_id.is_empty():
		var sel_map: MapDefinition = MapDefinition.get_by_id(prog.selected_map_id)
		if sel_map != null:
			return sel_map.build_encounter(maxi(1, prog.selected_stage), prog.selected_prestige)
	var first_map: MapDefinition = MapDefinition.get_first_map()
	return first_map.build_encounter(1) if first_map != null else null
