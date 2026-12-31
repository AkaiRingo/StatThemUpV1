class_name DropChancesDialogView
extends PanelContainer

## Dialog displaying per-rarity drop chances for a single item on a specific stage.

@onready var _title_label: Label = %TitleLabel
@onready var _item_slot: SlotButtonView = %ItemSlot
@onready var _item_name_label: Label = %ItemNameLabel
@onready var _stage_subtitle_label: Label = %StageSubtitleLabel
@onready var _quantity_label: Label = %QuantityLabel
@onready var _overall_chance_label: Label = %OverallChanceLabel
@onready var _prestige_bonus_label: Label = %PrestigeBonusLabel
@onready var _rarity_panel: Control = %RarityPanel
@onready var _rarity_rows: VBoxContainer = %RarityRows

var _chance_info: Dictionary = {}
var _stage_subtitle: String = ""
var _row_count: int = 0


func init(
	chance_info: Dictionary,
	stage_subtitle: String = "",
	_dialogs_svc: DialogService = null
) -> void:
	_chance_info = chance_info.duplicate(true)
	_stage_subtitle = stage_subtitle
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		var info_raw: Variant = dict.get("chance_info", dict)
		var info_dict: Dictionary = info_raw as Dictionary if info_raw is Dictionary else {}
		init(info_dict, str(dict.get("stage_subtitle", "")))
	else:
		init({})


func get_chance_info() -> Dictionary:
	return _chance_info.duplicate(true)


func get_rarity_row_count() -> int:
	return _row_count


func _ready() -> void:
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	_title_label.text = tr("WORLD_MAP_DROP_CHANCES_TITLE")
	_clear_rarity_rows()
	var prestige_lv: int = maxi(0, int(_chance_info.get("prestige_level", 0)))
	var lib_drop_bonus_pct: float = maxf(0.0, float(_chance_info.get("library_drop_chance_bonus_pct", 0.0)))
	if _prestige_bonus_label != null:
		_prestige_bonus_label.visible = false
		_prestige_bonus_label.text = ""

	if bool(_chance_info.get("is_currency_reward", false)):
		var cur_entry: CurrencyRewardEntry = _chance_info.get("entry", null) as CurrencyRewardEntry
		_item_slot.init_currency_reward(cur_entry)
		_item_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_item_name_label.text = cur_entry.get_localized_title() if cur_entry != null else ""
		_stage_subtitle_label.text = _stage_subtitle
		_stage_subtitle_label.visible = not _stage_subtitle.is_empty()
		var cur_desc: String = cur_entry.get_localized_description() if cur_entry != null else ""
		_quantity_label.text = cur_desc
		_quantity_label.visible = not cur_desc.is_empty()
		var is_fc_cur: bool = (cur_entry != null and cur_entry.is_first_clear)
		_overall_chance_label.text = tr("WORLD_MAP_DROP_FIRST_CLEAR_GUARANTEED") if is_fc_cur else tr("WORLD_MAP_DROP_GUARANTEED")
		_rarity_panel.visible = false
		_row_count = 0
		return

	if bool(_chance_info.get("is_rune_drop", false)):
		var is_disc: bool = bool(_chance_info.get("is_discovered", false))
		_item_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage_subtitle_label.text = _stage_subtitle
		_stage_subtitle_label.visible = not _stage_subtitle.is_empty()
		if not is_disc:
			var unknown_tex: Texture2D = ResourceLoader.load("res://assets/icons/icon_rune_unknown.png") as Texture2D
			_item_slot.init_neutral_icon(unknown_tex, Color(0.32, 0.34, 0.42, 0.88))
			_item_name_label.text = tr("RUNE_UNKNOWN_TITLE")
			_quantity_label.visible = false
			_overall_chance_label.text = tr("RUNE_UNKNOWN_HINT")
			_rarity_panel.visible = false
			_row_count = 0
			return
		var r_def: ItemDefinition = _chance_info.get("definition", null) as ItemDefinition
		_item_slot.init_neutral_definition(r_def)
		_item_name_label.text = r_def.get_localized_name() if r_def != null else str(_chance_info.get("rune_definition_id", ""))
		_quantity_label.text = r_def.get_localized_description() if r_def != null else ""
		_quantity_label.visible = not _quantity_label.text.is_empty()
		var rune_pct: float = float(_chance_info.get("overall_chance_pct", 0.0))
		_overall_chance_label.text = tr("WORLD_MAP_DROP_RUNE_CHANCE_FMT") % ("%.1f%%" % rune_pct)
		if _prestige_bonus_label != null:
			if prestige_lv > 0:
				var r_mult: float = float(_chance_info.get("drop_chance_multiplier", PrestigeScaling.compute_drop_chance_multiplier(prestige_lv)))
				_prestige_bonus_label.text = tr("WORLD_MAP_DROP_PRESTIGE_CHANCE_FMT") % [prestige_lv, r_mult]
				_prestige_bonus_label.visible = true
			elif lib_drop_bonus_pct > 0.0:
				_prestige_bonus_label.text = tr("WORLD_MAP_DROP_LIBRARY_CHANCE_FMT") % int(round(lib_drop_bonus_pct * 100.0))
				_prestige_bonus_label.visible = true
		_rarity_panel.visible = true
		var raw_rune_rarities: Variant = _chance_info.get("rarity_chances", [])
		if raw_rune_rarities is Array:
			for raw_entry: Variant in raw_rune_rarities as Array:
				if not (raw_entry is Dictionary):
					continue
				var entry: Dictionary = raw_entry as Dictionary
				var rt: ItemEnums.RarityType = int(entry.get("rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
				var stage_pct: float = float(entry.get("stage_chance_pct", 0.0))
				_rarity_rows.add_child(_build_rarity_row(rt, stage_pct))
				_row_count += 1
		return

	_rarity_panel.visible = true
	if bool(_chance_info.get("is_character_drop", false)):
		var icon_tex: Texture2D = _chance_info.get("icon", null) as Texture2D
		var class_id: String = str(_chance_info.get("base_class_id", "ranger"))
		var job_def: JobDefinition = JobDefinition.get_for_class_id(class_id)
		var disp_name: String = str(_chance_info.get("display_name", job_def.get_display_name() if job_def != null else class_id.capitalize()))
		var drop_pct: float = clampf(float(_chance_info.get("drop_chance_pct", 0.0)), 0.0, 100.0)
		_item_slot.init_neutral_icon(icon_tex, Color(0.95, 0.78, 0.34, 0.96))
		_item_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_item_name_label.text = disp_name
		_stage_subtitle_label.text = _stage_subtitle
		_stage_subtitle_label.visible = not _stage_subtitle.is_empty()
		_quantity_label.visible = false
		_overall_chance_label.text = tr("WORLD_MAP_DROP_CHAR_CHANCE_FMT") % ("%.1f%%" % drop_pct)
		if _prestige_bonus_label != null:
			if prestige_lv > 0:
				var c_mult: float = float(_chance_info.get("drop_chance_multiplier", PrestigeScaling.compute_drop_chance_multiplier(prestige_lv)))
				_prestige_bonus_label.text = tr("WORLD_MAP_DROP_PRESTIGE_CHANCE_FMT") % [prestige_lv, c_mult]
				_prestige_bonus_label.visible = true
			elif lib_drop_bonus_pct > 0.0:
				_prestige_bonus_label.text = tr("WORLD_MAP_DROP_LIBRARY_CHANCE_FMT") % int(round(lib_drop_bonus_pct * 100.0))
				_prestige_bonus_label.visible = true
		var raw_char_rarities: Variant = _chance_info.get("rarity_chances", [])
		if raw_char_rarities is Array and not (raw_char_rarities as Array).is_empty():
			for raw_entry: Variant in raw_char_rarities as Array:
				if not (raw_entry is Dictionary):
					continue
				var entry: Dictionary = raw_entry as Dictionary
				var rt: ItemEnums.RarityType = int(entry.get("rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
				var stage_pct: float = float(entry.get("stage_chance_pct", 0.0))
				_rarity_rows.add_child(_build_rarity_row(rt, stage_pct))
				_row_count += 1
		else:
			_rarity_rows.add_child(_build_custom_chance_row(
				job_def.get_display_name() if job_def != null else class_id.capitalize(),
				drop_pct,
				Color(0.98, 0.84, 0.38, 1.0)
			))
			_row_count = 1
		return

	var def: ItemDefinition = _chance_info.get("definition", null) as ItemDefinition
	_item_slot.init_neutral_definition(def)
	_item_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_name_label.text = def.get_localized_name() if def != null else str(_chance_info.get("item_definition_id", ""))
	_stage_subtitle_label.text = _stage_subtitle
	_stage_subtitle_label.visible = not _stage_subtitle.is_empty()

	var min_q: int = maxi(1, int(_chance_info.get("min_quantity", 1)))
	var max_q: int = maxi(min_q, int(_chance_info.get("max_quantity", min_q)))
	if def != null and def.is_stackable():
		var qty_txt: String = str(min_q) if min_q == max_q else "%d-%d" % [min_q, max_q]
		_quantity_label.text = tr("WORLD_MAP_DROP_QTY_FMT") % qty_txt
		_quantity_label.visible = true
	else:
		_quantity_label.visible = false

	var is_mat_chance: bool = bool(_chance_info.get("is_material_chance_drop", false))
	var overall_pct: float = float(_chance_info.get("overall_chance_pct", 0.0))
	_overall_chance_label.text = tr("WORLD_MAP_DROP_OVERALL_FMT") % ("%.1f%%" % overall_pct)
	if _prestige_bonus_label != null:
		if prestige_lv > 0:
			if is_mat_chance:
				var m_mult: float = float(_chance_info.get("drop_chance_multiplier", PrestigeScaling.compute_drop_chance_multiplier(prestige_lv)))
				_prestige_bonus_label.text = tr("WORLD_MAP_DROP_PRESTIGE_CHANCE_FMT") % [prestige_lv, m_mult]
			else:
				var bonus_rolls: int = maxi(0, int(_chance_info.get("prestige_bonus_rolls", PrestigeScaling.compute_bonus_rolls(prestige_lv))))
				if bonus_rolls > 0:
					_prestige_bonus_label.text = tr("WORLD_MAP_DROP_PRESTIGE_ROLLS_FMT") % [prestige_lv, bonus_rolls]
				else:
					_prestige_bonus_label.text = tr("WORLD_MAP_DROP_PRESTIGE_RARITY_FMT") % prestige_lv
			_prestige_bonus_label.visible = true
		elif is_mat_chance and lib_drop_bonus_pct > 0.0:
			_prestige_bonus_label.text = tr("WORLD_MAP_DROP_LIBRARY_CHANCE_FMT") % int(round(lib_drop_bonus_pct * 100.0))
			_prestige_bonus_label.visible = true

	var raw_rarities: Variant = _chance_info.get("rarity_chances", [])
	if raw_rarities is Array:
		for raw_entry: Variant in raw_rarities as Array:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry as Dictionary
			var rt: ItemEnums.RarityType = int(entry.get("rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
			var stage_pct: float = float(entry.get("stage_chance_pct", 0.0))
			_rarity_rows.add_child(_build_rarity_row(rt, stage_pct))
			_row_count += 1


func _build_rarity_row(rt: ItemEnums.RarityType, stage_pct: float) -> PanelContainer:
	return _build_custom_chance_row(
		ItemEnums.get_rarity_name(rt),
		stage_pct,
		RarityColorMapper.map_type(rt, 1.0)
	)


func _build_custom_chance_row(label_text: String, stage_pct: float, accent_color: Color) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 56)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row_style: StyleBoxFlat = StyleBoxFlat.new()
	row_style.bg_color = Color(0.11, 0.13, 0.19, 0.94)
	row_style.border_width_left = 2
	row_style.border_width_top = 2
	row_style.border_width_right = 2
	row_style.border_width_bottom = 2
	row_style.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.85)
	row_style.set_corner_radius_all(6)
	row.add_theme_stylebox_override("panel", row_style)

	var bar: ProgressBar = ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = 100.0
	bar.value = clampf(stage_pct, 0.0, 100.0)
	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0, 0, 0, 0)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.28)
	bar_fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bar_bg)
	bar.add_theme_stylebox_override("fill", bar_fill)
	row.add_child(bar)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var name_lbl: Label = Label.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_color_override("font_color", accent_color)
	name_lbl.text = label_text
	hbox.add_child(name_lbl)

	var pct_lbl: Label = Label.new()
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pct_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	pct_lbl.text = ("%.2f%%" % stage_pct) if (stage_pct > 0.0 and stage_pct < 1.0) else ("%.1f%%" % stage_pct)
	hbox.add_child(pct_lbl)

	return row


func _clear_rarity_rows() -> void:
	_row_count = 0
	for child: Node in _rarity_rows.get_children():
		_rarity_rows.remove_child(child)
		child.queue_free()
