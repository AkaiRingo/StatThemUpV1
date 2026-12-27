class_name RewardView
extends PanelContainer

## Dialog view displaying rewarded ItemStacks (e.g., from scrapping equipment) via ItemGridView.

@onready var _item_grid_view: ItemGridView = %ItemGridView

var _rewards: Array[ItemStack] = []
var _currency_rewards: Array[CurrencyRewardEntry] = []
var _dialogs_override: DialogService = null


func init(rewards: Array[ItemStack], currency_rewards: Array[CurrencyRewardEntry] = []) -> void:
	_rewards = rewards.duplicate()
	_currency_rewards = currency_rewards.duplicate()
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Array:
		init(_to_item_stack_array(data))
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw: Variant = dict.get("rewards", dict.get("items", []))
		var raw_cur: Variant = dict.get("currency_rewards", [])
		init(_to_item_stack_array(raw), _to_currency_reward_array(raw_cur))


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service
	if is_node_ready() and _item_grid_view != null:
		_item_grid_view.set_dialog_service(service)


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _dialogs_override != null:
		_item_grid_view.set_dialog_service(_dialogs_override)
	var empty_chars: Array[Character] = []
	_item_grid_view.init(_rewards, _rewards.size() + _currency_rewards.size(), "", null, true, empty_chars, _currency_rewards)


func _to_item_stack_array(raw: Variant) -> Array[ItemStack]:
	var out: Array[ItemStack] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is ItemStack:
				out.append(entry as ItemStack)
	return out


func _to_currency_reward_array(raw: Variant) -> Array[CurrencyRewardEntry]:
	var out: Array[CurrencyRewardEntry] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is CurrencyRewardEntry:
				out.append(entry as CurrencyRewardEntry)
	return out
