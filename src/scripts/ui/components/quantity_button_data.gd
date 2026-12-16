class_name QuantityButtonData
extends RefCounted

## Configuration payload for QuantityButton defining selection bounds,
## action button text, and an optional total calculation callback.

var max_quantity: int = 1
var min_quantity: int = 1
var initial_quantity: int = 1
var text: String = ""
var total_func: Callable = Callable()


func _init(
	p_max_quantity: int = 1,
	p_text: String = "",
	p_total_func: Callable = Callable(),
	p_min_quantity: int = 1,
	p_initial_quantity: int = -1
) -> void:
	min_quantity = maxi(0, p_min_quantity)
	max_quantity = maxi(min_quantity, p_max_quantity)
	initial_quantity = min_quantity if p_initial_quantity < 0 else clampi(p_initial_quantity, min_quantity, max_quantity)
	text = p_text
	total_func = p_total_func


func has_total_func() -> bool:
	return total_func.is_valid()


static func from_dict(dict: Dictionary) -> QuantityButtonData:
	var max_q: int = int(dict.get("max_quantity", dict.get("quantity", 1)))
	var text_val: String = str(dict.get("text", ""))
	var raw_func: Variant = dict.get("total_func", Callable())
	var fn: Callable = raw_func as Callable if raw_func is Callable else Callable()
	var min_q: int = int(dict.get("min_quantity", 1))
	var initial_q: int = int(dict.get("initial_quantity", -1))
	return QuantityButtonData.new(max_q, text_val, fn, min_q, initial_q)
