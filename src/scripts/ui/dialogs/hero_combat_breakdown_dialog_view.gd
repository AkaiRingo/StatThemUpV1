class_name HeroCombatBreakdownDialogView
extends PanelContainer

## Dialog displaying per-ability damage and healing breakdown for a hero in the Combat Meter.

const ICON_BASIC_ATTACK: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const DAMAGE_BAR_COLOR: Color = Color(0.84, 0.30, 0.24, 0.72)
const HEALING_BAR_COLOR: Color = Color(0.20, 0.68, 0.38, 0.72)

@onready var _hero_visuals: CharacterVisuals = %HeroVisuals
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _hero_name_label: Label = %HeroNameLabel
@onready var _summary_label: Label = %SummaryLabel
@onready var _damage_header_label: Label = %DamageHeaderLabel
@onready var _damage_total_label: Label = %DamageTotalLabel
@onready var _damage_rows: VBoxContainer = %DamageRows
@onready var _damage_empty_label: Label = %DamageEmptyLabel
@onready var _healing_header_label: Label = %HealingHeaderLabel
@onready var _healing_total_label: Label = %HealingTotalLabel
@onready var _healing_rows: VBoxContainer = %HealingRows
@onready var _healing_empty_label: Label = %HealingEmptyLabel

var _unit: CombatUnit = null
var _elapsed_seconds: float = 0.0
var _per_second: bool = false
var _damage_entries: Array[Dictionary] = []
var _healing_entries: Array[Dictionary] = []


func init(unit: CombatUnit, elapsed_seconds: float = 0.0, per_second: bool = false) -> void:
	_unit = unit
	_elapsed_seconds = maxf(0.0, elapsed_seconds)
	_per_second = per_second
	_apply_data()


func init_data(data: Variant) -> void:
	if data is CombatUnit:
		init(data as CombatUnit, 0.0, false)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var raw_unit: Variant = dict.get("unit", null)
		var u_obj: CombatUnit = raw_unit as CombatUnit if raw_unit is CombatUnit else null
		init(u_obj, float(dict.get("elapsed_seconds", 0.0)), bool(dict.get("per_second", false)))
	else:
		init(null, 0.0, false)


func get_unit() -> CombatUnit:
	return _unit


func get_damage_row_count() -> int:
	if not is_node_ready() or _damage_rows == null:
		return 0
	return _damage_rows.get_child_count()


func get_healing_row_count() -> int:
	if not is_node_ready() or _healing_rows == null:
		return 0
	return _healing_rows.get_child_count()


func get_damage_entries() -> Array[Dictionary]:
	return _damage_entries.duplicate(true)


func get_healing_entries() -> Array[Dictionary]:
	return _healing_entries.duplicate(true)


func _ready() -> void:
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	_damage_entries = _unit.get_damage_breakdown_entries() if _unit != null else []
	_healing_entries = _unit.get_healing_breakdown_entries() if _unit != null else []

	if not is_node_ready():
		return

	_damage_header_label.text = tr("HERO_BREAKDOWN_DAMAGE")
	_healing_header_label.text = tr("HERO_BREAKDOWN_HEALING")
	_damage_empty_label.text = tr("HERO_BREAKDOWN_NONE")
	_healing_empty_label.text = tr("HERO_BREAKDOWN_NONE")
	_clear_container(_damage_rows)
	_clear_container(_healing_rows)

	if _unit == null:
		_hero_name_label.text = ""
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_summary_label.text = ""
		_damage_total_label.text = "0"
		_healing_total_label.text = "0"
		_damage_empty_label.visible = true
		_healing_empty_label.visible = true
		return

	_hero_name_label.text = _unit.display_name
	if _unit.character != null:
		_hero_visuals.init(_unit.character)
		var crest: Texture2D = _resolve_crest_texture(_unit.character)
		_class_crest_icon.texture = crest
		_class_crest_icon.visible = (crest != null)
	else:
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false

	_summary_label.text = tr("HERO_BREAKDOWN_SUMMARY_FMT") % [
		_format_metric(_unit.damage_done),
		_format_metric(_unit.healing_done),
		_format_metric(_unit.damage_taken),
	]
	_damage_total_label.text = _format_metric(_unit.damage_done)
	_healing_total_label.text = _format_metric(_unit.healing_done)

	_render_rows(_damage_rows, _damage_empty_label, _damage_entries, "damage", DAMAGE_BAR_COLOR)
	_render_rows(_healing_rows, _healing_empty_label, _healing_entries, "healing", HEALING_BAR_COLOR)


func _render_rows(
	container: VBoxContainer,
	empty_label: Label,
	entries: Array[Dictionary],
	value_key: String,
	fill_color: Color
) -> void:
	if entries.is_empty():
		empty_label.visible = true
		return
	empty_label.visible = false
	var max_val: int = 1
	for entry: Dictionary in entries:
		max_val = maxi(max_val, int(entry.get(value_key, 0)))

	for entry: Dictionary in entries:
		var source_id: String = str(entry.get("id", ""))
		var val: int = int(entry.get(value_key, 0))
		var pct: int = int(entry.get("percent", 0))
		var disp: Dictionary = _resolve_ability_display(source_id)
		var row: PanelContainer = _build_row(
			str(disp["name"]),
			disp["icon"] as Texture2D,
			val,
			max_val,
			pct,
			fill_color
		)
		container.add_child(row)


func _build_row(
	ability_name: String,
	icon_tex: Texture2D,
	val: int,
	max_val: int,
	pct: int,
	fill_color: Color
) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 56)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row_bg: StyleBoxFlat = StyleBoxFlat.new()
	row_bg.bg_color = Color(0.11, 0.13, 0.19, 0.92)
	row_bg.border_width_left = 1
	row_bg.border_width_top = 1
	row_bg.border_width_right = 1
	row_bg.border_width_bottom = 1
	row_bg.border_color = Color(0.20, 0.24, 0.34, 0.85)
	row_bg.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", row_bg)

	var bar: ProgressBar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = float(maxi(1, max_val))
	bar.value = float(val)
	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0, 0, 0, 0)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = fill_color
	bar_fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bar_bg)
	bar.add_theme_stylebox_override("fill", bar_fill)
	row.add_child(bar)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(40, 40)
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = icon_tex
	icon_rect.visible = (icon_tex != null)
	hbox.add_child(icon_rect)

	var name_lbl: Label = Label.new()
	name_lbl.text = ability_name
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 1.0))
	hbox.add_child(name_lbl)

	var val_lbl: Label = Label.new()
	val_lbl.text = "%s (%d%%)" % [_format_metric(val), pct]
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88, 1.0))
	hbox.add_child(val_lbl)

	return row


func _resolve_ability_display(source_id: String) -> Dictionary:
	if source_id.is_empty() or source_id == CombatUnit.BASIC_ATTACK_SOURCE_ID:
		return {
			"name": tr("BATTLE_BASIC_ATTACK"),
			"icon": ICON_BASIC_ATTACK,
		}
	if source_id.begins_with("status:"):
		var status_id: String = source_id.substr(7)
		var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(status_id)
		if st_def != null:
			return {
				"name": st_def.get_localized_name(),
				"icon": st_def.get_icon_texture(),
			}
	var sk_def: SkillDefinition = SkillDefinition.get_by_id(source_id)
	if sk_def != null:
		return {
			"name": sk_def.get_localized_name(),
			"icon": sk_def.get_icon_texture(),
		}
	return {
		"name": source_id,
		"icon": ICON_BASIC_ATTACK,
	}


func _format_metric(total_val: int) -> String:
	if _per_second:
		if total_val <= 0:
			return "0.0/s"
		var rate: float = float(total_val) / maxf(1.0, _elapsed_seconds)
		return "%.1f/s" % rate
	return str(total_val)


func _resolve_crest_texture(character: Character) -> Texture2D:
	if character == null:
		return null
	if character.job != null:
		var tex: Texture2D = character.job.get_crest_icon_texture()
		if tex != null:
			return tex
	var crest_path: String = JobDefinition.get_crest_icon_path(character.base_class_id)
	if not crest_path.is_empty() and ResourceLoader.exists(crest_path):
		return ResourceLoader.load(crest_path) as Texture2D
	return null


func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
