class_name GameConfig
extends RefCounted

## Shared domain configuration constants, ID generation, and number formatting.

const ITEM_MAX_STACK_SIZE: int = 999
const INVENTORY_DEFAULT_SIZE: int = 48
const RECIPE_YIELD_INCREASE_BY_RARITY: float = 1.2
const CHARACTER_STATS_PER_LEVEL: int = 5

static var _id_counter: int = 0


static func generate_id() -> String:
	_id_counter += 1
	return "%d-%08x" % [_id_counter, randi()]


static func format_number(value: int) -> String:
	var negative: bool = value < 0
	var raw: String = str(value)
	if negative:
		raw = raw.substr(1)
	var out: String = ""
	var count: int = 0
	for idx: int in range(raw.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = raw[idx] + out
		count += 1
	return ("-" + out) if negative else out
