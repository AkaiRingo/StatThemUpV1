class_name UnitStatsContainerView
extends VBoxContainer

## Displays all categorized Character stats and provides +/- stat point allocation controls for primary stats.

signal stat_value_changed(stat: Stat, spent_points: int)

const STAT_VIEW_SCENE: PackedScene = preload("res://scenes/ui/components/stat_view.tscn")
const PRIMARY_STAT_VIEW_SCENE: PackedScene = preload("res://scenes/ui/components/primary_stat_view.tscn")

@onready var _vitality_stats_container: GridContainer = %VitalityStatsContainer
@onready var _offensive_stats_container: GridContainer = %OffensiveStatsContainer
@onready var _defensive_stats_container: GridContainer = %DefensiveStatsContainer
@onready var _elemental_stats_container: GridContainer = %ElementalStatsContainer
@onready var _utility_stats_container: GridContainer = %UtilityStatsContainer
@onready var _primary_stats_container: VBoxContainer = %PrimaryStatsContainer

var _character: Character = null
var _primary_views: Array[PrimaryStatView] = []
var _primary_views_by_type: Dictionary = {}
var _derived_views_by_type: Dictionary = {}
var _primary_callbacks: Array[Dictionary] = []
var _spent_stat_points: Dictionary = {} # Stat -> int
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _dialogs_override: DialogService = null


func init(character: Character) -> void:
	_character = character
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	for container: GridContainer in [
		_vitality_stats_container,
		_offensive_stats_container,
		_defensive_stats_container,
		_elemental_stats_container,
		_utility_stats_container,
	]:
		if container == null:
			continue
		for child: Node in container.get_children():
			if child is StatView:
				(child as StatView).set_dialog_service(service)
	for pview: PrimaryStatView in _primary_views:
		if pview != null:
			pview.set_dialog_service(service)


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	for container: GridContainer in [
		_vitality_stats_container,
		_offensive_stats_container,
		_defensive_stats_container,
		_elemental_stats_container,
		_utility_stats_container,
	]:
		if container == null:
			continue
		for child: Node in container.get_children():
			if child is StatView:
				(child as StatView).set_world_progress(progress)


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	for container: GridContainer in [
		_vitality_stats_container,
		_offensive_stats_container,
		_defensive_stats_container,
		_elemental_stats_container,
		_utility_stats_container,
	]:
		if container == null:
			continue
		for child: Node in container.get_children():
			if child is StatView:
				(child as StatView).set_account_state(account_state)


func get_spent_stat_points() -> Dictionary:
	return _spent_stat_points.duplicate()


func get_total_spent_points() -> int:
	var total: int = 0
	for val_var: Variant in _spent_stat_points.values():
		total += int(val_var)
	return total


func set_primary_add_disabled(disabled: bool) -> void:
	for view: PrimaryStatView in _primary_views:
		if view != null:
			view.set_add_disabled(disabled)


func set_remaining_available_points(remaining: int) -> void:
	for view: PrimaryStatView in _primary_views:
		if view != null:
			view.set_remaining_available_points(remaining)


func reset_spent_points() -> void:
	_spent_stat_points.clear()
	for view: PrimaryStatView in _primary_views:
		if view != null:
			view.reset()
	_update_derived_stat_previews()


func get_primary_stat_view(stat_type: StatEnums.Type) -> PrimaryStatView:
	return _primary_views_by_type.get(stat_type, null) as PrimaryStatView


func get_stat_view(stat_type: StatEnums.Type) -> StatView:
	if _derived_views_by_type.has(stat_type):
		return _derived_views_by_type[stat_type] as StatView
	var pview: PrimaryStatView = get_primary_stat_view(stat_type)
	return pview.get_stat_view() if pview != null else null


func _ready() -> void:
	_clear_all_containers()
	_apply_data()


func _exit_tree() -> void:
	_disconnect_primary_callbacks()


func _apply_data() -> void:
	if not is_node_ready() or _character == null:
		return
	_derived_views_by_type.clear()
	var total: StatGroup = _character.get_total_stats()
	_populate_category_grid(total.get_by_category(StatEnums.Category.VITALITY), _vitality_stats_container)
	_populate_category_grid(total.get_by_category(StatEnums.Category.OFFENSIVE), _offensive_stats_container)
	_populate_category_grid(total.get_by_category(StatEnums.Category.DEFENSIVE), _defensive_stats_container)
	_populate_category_grid(total.get_by_category(StatEnums.Category.ELEMENTAL), _elemental_stats_container)
	_populate_category_grid(total.get_by_category(StatEnums.Category.UTILITY), _utility_stats_container)
	_populate_primary_container(total.get_by_category(StatEnums.Category.PRIMARY))
	_update_derived_stat_previews()


func _populate_category_grid(stats: Array[Stat], container: GridContainer) -> void:
	_clear_container(container)
	for stat_obj: Stat in stats:
		if stat_obj == null:
			continue
		var view: StatView = STAT_VIEW_SCENE.instantiate() as StatView
		view.set_dialog_service(_dialogs_override)
		view.set_owner_character(_character)
		view.set_world_progress(_world_progress_override)
		view.set_account_state(_account_state_override)
		container.add_child(view)
		view.init(stat_obj, false, false)
		_derived_views_by_type[stat_obj.type] = view


func _populate_primary_container(stats: Array[Stat]) -> void:
	_disconnect_primary_callbacks()
	_primary_views.clear()
	_primary_views_by_type.clear()
	_spent_stat_points.clear()
	_clear_container(_primary_stats_container)
	if _character == null:
		return

	for stat_obj: Stat in stats:
		if stat_obj == null:
			continue
		var view: PrimaryStatView = PRIMARY_STAT_VIEW_SCENE.instantiate() as PrimaryStatView
		view.set_dialog_service(_dialogs_override)
		_primary_stats_container.add_child(view)
		view.init(_character, stat_obj, true)
		var cb: Callable = _on_primary_stat_value_changed
		view.value_changed.connect(cb)
		_primary_callbacks.append({"view": view, "cb": cb})
		_primary_views.append(view)
		_primary_views_by_type[stat_obj.type] = view


func _clear_all_containers() -> void:
	_disconnect_primary_callbacks()
	_primary_views.clear()
	_primary_views_by_type.clear()
	_derived_views_by_type.clear()
	_spent_stat_points.clear()
	for container: Container in [
		_vitality_stats_container,
		_offensive_stats_container,
		_defensive_stats_container,
		_elemental_stats_container,
		_utility_stats_container,
		_primary_stats_container,
	]:
		_clear_container(container)


func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _disconnect_primary_callbacks() -> void:
	for entry: Dictionary in _primary_callbacks:
		var view: PrimaryStatView = entry.get("view", null) as PrimaryStatView
		var cb: Callable = entry.get("cb", Callable()) as Callable
		if view != null and is_instance_valid(view) and cb.is_valid() and view.value_changed.is_connected(cb):
			view.value_changed.disconnect(cb)
	_primary_callbacks.clear()


func _update_derived_stat_previews() -> void:
	var effective_primary_deltas: Dictionary = {}
	var pending_primary_by_type: Dictionary = {}
	for p_stat_var: Variant in _spent_stat_points.keys():
		var p_stat: Stat = p_stat_var as Stat
		var spent_amt: int = int(_spent_stat_points[p_stat_var])
		if p_stat == null or spent_amt <= 0:
			continue
		pending_primary_by_type[p_stat.type] = spent_amt
		effective_primary_deltas[p_stat] = (
			_character.get_projected_primary_stat_delta(p_stat.type, spent_amt)
			if _character != null
			else spent_amt
		)
	for view_var: Variant in _derived_views_by_type.values():
		var view: StatView = view_var as StatView
		if view == null or not is_instance_valid(view):
			continue
		var stat_obj: Stat = view.get_stat()
		if stat_obj == null:
			continue
		var preview_delta: int = stat_obj.calculate_bound_delta(effective_primary_deltas)
		if _character != null and not pending_primary_by_type.is_empty():
			preview_delta += _character.get_projected_secondary_passive_delta(stat_obj.type, pending_primary_by_type)
		view.set_preview_delta(preview_delta)


func _on_primary_stat_value_changed(stat_obj: Stat, spent_points: int) -> void:
	if spent_points <= 0:
		_spent_stat_points.erase(stat_obj)
	else:
		_spent_stat_points[stat_obj] = spent_points
	_update_derived_stat_previews()
	stat_value_changed.emit(stat_obj, spent_points)
