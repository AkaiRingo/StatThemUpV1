class_name SimpleStatContainerView
extends GridContainer

## Two-column GridContainer displaying a summary Array[Stat] via interactive StatView items.

const STAT_VIEW_SCENE: PackedScene = preload("res://scenes/ui/components/stat_view.tscn")

var _stats: Array[Stat] = []
var _compare_baselines: Dictionary = {}
var _owner_character: Character = null
var _world_progress_override: WorldMapProgress = null
var _account_state_override: AccountState = null
var _dialogs_override: DialogService = null
var _include_stage_buff: bool = true


func init(stats: Array[Stat], compare_baselines: Dictionary = {}) -> void:
	_stats = stats.duplicate()
	_compare_baselines = compare_baselines.duplicate()
	_apply_data()


func init_data(data: Variant) -> void:
	var out: Array[Stat] = []
	if data is Array:
		for item: Variant in (data as Array):
			if item is Stat:
				out.append(item as Stat)
	init(out)


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_dialog_service(service)


func set_owner_character(character: Character) -> void:
	_owner_character = character
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_owner_character(character)


func set_world_progress(progress: WorldMapProgress) -> void:
	_world_progress_override = progress
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_world_progress(progress)


func set_account_state(account_state: AccountState) -> void:
	_account_state_override = account_state
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_account_state(account_state)


func set_include_stage_buff(enabled: bool) -> void:
	_include_stage_buff = enabled
	for child: Node in get_children():
		if child is StatView:
			(child as StatView).set_include_stage_buff(enabled)


func get_stat_view(stat_type: StatEnums.Type) -> StatView:
	for child: Node in get_children():
		if child is StatView:
			var sv: StatView = child as StatView
			if sv.get_stat() != null and sv.get_stat().type == stat_type:
				return sv
	return null


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()

	for stat_obj: Stat in _stats:
		if stat_obj == null:
			continue
		var view: StatView = STAT_VIEW_SCENE.instantiate() as StatView
		view.set_dialog_service(_dialogs_override)
		view.set_owner_character(_owner_character)
		view.set_world_progress(_world_progress_override)
		view.set_account_state(_account_state_override)
		view.set_include_stage_buff(_include_stage_buff)
		add_child(view)
		view.init(stat_obj, false, false)
		if _compare_baselines.has(stat_obj.type):
			view.set_compare_baseline(int(_compare_baselines[stat_obj.type]))
