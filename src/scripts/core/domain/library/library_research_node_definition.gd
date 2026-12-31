class_name LibraryResearchNodeDefinition
extends Resource

## Resource definition for a node in the Library research skill tree.

enum UnlockKind {
	FEATURE = 0,
	CRAFTING_RECIPE = 1,
	STAT_BONUS = 2,
}

const BONUS_EXP_PCT: String = "exp_bonus_pct"
const BONUS_AURUM_PCT: String = "aurum_bonus_pct"
const BONUS_INVENTORY_SLOTS: String = "inventory_slots"
const BONUS_DROP_CHANCE_PCT: String = "drop_chance_bonus_pct"
const BONUS_CLEARED_STAGE_BUFF_PCT: String = "cleared_stage_buff_pct"
const BONUS_OFFLINE_EXP_PCT: String = "offline_exp_bonus_pct"
const BONUS_RESEARCH_SLOTS: String = "research_slots"
const BONUS_RESEARCH_SPEED_PCT: String = "research_speed_pct"
const BONUS_AFK_CAP_HOURS: String = "afk_cap_bonus_hours"
const BONUS_HERO_STAT_FLAT: String = "hero_stat_flat"
const BONUS_HERO_STAT_PCT: String = "hero_stat_pct"

@export var id: String = ""
@export var name_key: String = ""
@export var description_key: String = ""
@export var icon: Texture2D = null
@export var prerequisite_node_ids: Array[String] = []
@export_range(0, 99, 1) var grid_row: int = 0
@export_range(0, 9, 1) var grid_col: int = 1
@export_range(0, 6048000, 1) var duration_seconds: int = 0
@export_range(0, 999999999, 1) var aurum_cost: int = 0
@export var material_costs: Array[Dictionary] = []
@export var unlock_kind: UnlockKind = UnlockKind.FEATURE
@export var unlock_target_id: String = ""
@export var bonus_effects: Dictionary = {}

var icon_path: String = ""

var feature_id: String:
	get:
		return unlock_target_id if unlock_kind == UnlockKind.FEATURE else ""
	set(value):
		unlock_kind = UnlockKind.FEATURE
		unlock_target_id = value.strip_edges()


func is_instant() -> bool:
	return duration_seconds <= 0


func get_localized_name() -> String:
	return str(TranslationServer.translate(name_key)) if not name_key.is_empty() else id


func get_localized_description() -> String:
	return str(TranslationServer.translate(description_key)) if not description_key.is_empty() else ""


func get_icon_texture() -> Texture2D:
	if icon != null:
		return icon
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		return ResourceLoader.load(icon_path) as Texture2D
	return null


func get_normalized_material_costs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_entry: Dictionary in material_costs:
		var item_id: String = str(raw_entry.get("item_id", "")).strip_edges()
		var qty: int = maxi(0, int(raw_entry.get("quantity", 0)))
		if item_id.is_empty() or qty <= 0:
			continue
		var rarity_val: ItemEnums.RarityType = StageChapterLoader.parse_rarity_type(
			raw_entry.get("rarity", ItemEnums.RarityType.COMMON),
			ItemEnums.RarityType.COMMON
		)
		out.append({
			"item_id": item_id,
			"quantity": qty,
			"rarity": rarity_val,
		})
	return out


static func format_duration(total_seconds: int) -> String:
	var sec: int = maxi(0, total_seconds)
	if sec >= 86400:
		var days: int = int(sec / 86400)
		var rem_day: int = sec % 86400
		var d_hours: int = int(rem_day / 3600)
		var d_mins: int = int((rem_day % 3600) / 60)
		return "%dd %02d:%02d" % [days, d_hours, d_mins]
	var hours: int = int(sec / 3600)
	var rem_hr: int = sec % 3600
	var mins: int = int(rem_hr / 60)
	var secs: int = rem_hr % 60
	return "%02d:%02d:%02d" % [hours, mins, secs]
