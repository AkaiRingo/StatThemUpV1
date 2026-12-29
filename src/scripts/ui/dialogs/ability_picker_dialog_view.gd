class_name AbilityPickerDialogView
extends PanelContainer

## Reusable dialog listing unlocked active skills or passive skills to equip into a slot.

@onready var _title_label: Label = %TitleLabel
@onready var _empty_label: Label = %EmptyLabel
@onready var _list_scroll: ScrollContainer = %ListScroll
@onready var _items_list: VBoxContainer = %ItemsList

var _title_text: String = ""
var _empty_text: String = ""
var _entries: Array[Dictionary] = []
var _dialogs_override: DialogService = null
var _callbacks: Array[Dictionary] = []


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func init_active_skills(
	skills: Array[SkillDefinition],
	owner: Character,
	title_text: String,
	empty_text: String = ""
) -> void:
	_title_text = title_text
	_empty_text = empty_text if not empty_text.is_empty() else tr("CHARACTER_NO_UNLOCKED_ACTIVES")
	_entries.clear()
	for sk: SkillDefinition in skills:
		if sk == null:
			continue
		var sk_lvl: int = owner.get_skill_level(sk.id) if owner != null else 1
		var resolved: Dictionary = SkillModifierResolver.resolve_skill(sk, owner)
		var meta: String = "%s · %s" % [
			tr("SKILL_LEVEL_SHORT_FMT") % sk_lvl,
			tr("SKILL_MANA_CD_FMT") % [int(resolved["mana_cost"]), int(resolved["cooldown_turns"])],
		]
		_entries.append({
			"id": sk.id,
			"title": sk.get_localized_name(),
			"meta": meta,
			"description": sk.get_localized_bbcode_description(owner),
			"use_bbcode": true,
			"icon": sk.get_icon_texture(),
			"accent": Color(0.98, 0.84, 0.38, 1.0),
		})
	if is_node_ready():
		_rebuild()


func init_passives(
	passives: Array[PassiveDefinition],
	title_text: String,
	empty_text: String = "",
	owner: Character = null
) -> void:
	_title_text = title_text
	_empty_text = empty_text if not empty_text.is_empty() else tr("CHARACTER_NO_UNLOCKED_PASSIVES")
	_entries.clear()
	for p: PassiveDefinition in passives:
		if p == null:
			continue
		var stats_summary: String = p.format_stat_bonuses_summary(owner)
		_entries.append({
			"id": p.id,
			"title": p.get_localized_name(),
			"meta": stats_summary if not stats_summary.is_empty() else tr("SKILLTREE_TYPE_PASSIVE"),
			"description": p.get_localized_description(),
			"icon": p.get_icon_texture(),
			"accent": Color(0.54, 0.88, 1.0, 1.0),
		})
	if is_node_ready():
		_rebuild()


func get_option_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for entry: Dictionary in _callbacks:
		var btn: Button = entry.get("button", null) as Button
		if btn != null and is_instance_valid(btn):
			out.append(btn)
	return out


func _ready() -> void:
	_rebuild()


func _exit_tree() -> void:
	_clear_callbacks()


func _rebuild() -> void:
	if not is_node_ready():
		return
	_clear_callbacks()
	for child: Node in _items_list.get_children():
		_items_list.remove_child(child)
		child.queue_free()

	_title_label.text = _title_text
	_empty_label.text = _empty_text
	var has_items: bool = not _entries.is_empty()
	_empty_label.visible = not has_items
	_list_scroll.visible = has_items
	if not has_items:
		return

	for entry: Dictionary in _entries:
		var card: PanelContainer = PanelContainer.new()
		card.theme_type_variation = &"InsetPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override(&"margin_left", 14)
		margin.add_theme_constant_override(&"margin_top", 12)
		margin.add_theme_constant_override(&"margin_right", 14)
		margin.add_theme_constant_override(&"margin_bottom", 12)
		card.add_child(margin)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 14)
		margin.add_child(row)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = entry.get("icon", null) as Texture2D
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.custom_minimum_size = Vector2(72.0, 72.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon_rect)

		var text_vbox: VBoxContainer = VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.add_theme_constant_override(&"separation", 4)
		row.add_child(text_vbox)

		var title_lbl: Label = Label.new()
		title_lbl.text = str(entry.get("title", ""))
		title_lbl.add_theme_color_override(&"font_color", entry.get("accent", Color.WHITE) as Color)
		text_vbox.add_child(title_lbl)

		var meta_lbl: Label = Label.new()
		meta_lbl.text = str(entry.get("meta", ""))
		meta_lbl.add_theme_color_override(&"font_color", Color(0.68, 0.88, 0.72, 1.0))
		text_vbox.add_child(meta_lbl)

		if bool(entry.get("use_bbcode", false)):
			var desc_rt: RichTextLabel = RichTextLabel.new()
			desc_rt.bbcode_enabled = true
			desc_rt.fit_content = true
			desc_rt.scroll_active = false
			desc_rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			desc_rt.text = str(entry.get("description", ""))
			desc_rt.add_theme_color_override(&"default_color", Color(0.84, 0.88, 0.96, 1.0))
			text_vbox.add_child(desc_rt)
		else:
			var desc_lbl: Label = Label.new()
			desc_lbl.text = str(entry.get("description", ""))
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.96, 1.0))
			text_vbox.add_child(desc_lbl)

		var equip_btn: Button = Button.new()
		equip_btn.name = "PickButton_%s" % str(entry.get("id", ""))
		equip_btn.text = tr("BTN_EQUIP")
		equip_btn.custom_minimum_size = Vector2(150.0, 68.0)
		equip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		equip_btn.focus_mode = Control.FOCUS_NONE
		equip_btn.theme_type_variation = &"AccentButton"
		ButtonFeedback.attach(equip_btn, "ui_click", HapticsService.Preset.CONFIRM)
		var cb: Callable = _on_pick_pressed.bind(str(entry.get("id", "")))
		equip_btn.pressed.connect(cb)
		_callbacks.append({"button": equip_btn, "callback": cb})
		row.add_child(equip_btn)

		_items_list.add_child(card)


func _on_pick_pressed(selected_id: String) -> void:
	var svc: DialogService = _get_dialogs()
	if svc != null:
		svc.close_with_result(selected_id)


func _clear_callbacks() -> void:
	for entry: Dictionary in _callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_callbacks.clear()


func _get_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance
