class_name LibraryView
extends PanelContainer

## Library building view with Tab A (Skill Reset / Mastery Essence Extraction & Investment)
## and Tab B (deterministic 3-to-1 Rune Fusion with batch support).

const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")
const MASTERY_INVEST_SCENE: PackedScene = preload("res://scenes/ui/dialogs/mastery_invest_dialog_view.tscn")

@onready var _mastery_pool_label: Label = %MasteryPoolLabel
@onready var _aurum_label: Label = %AurumLabel
@onready var _skill_reset_tab_button: Button = %SkillResetTabButton
@onready var _rune_fusion_tab_button: Button = %RuneFusionTabButton
@onready var _skill_tree_reset_tab_button: Button = %SkillTreeResetTabButton
@onready var _skill_reset_tab: VBoxContainer = %SkillResetTab
@onready var _rune_fusion_tab: VBoxContainer = %RuneFusionTab
@onready var _skill_tree_reset_tab: VBoxContainer = %SkillTreeResetTab
@onready var _character_label: Label = %CharacterLabel
@onready var _character_option: OptionButton = %CharacterOptionButton
@onready var _skill_empty_label: Label = %SkillEmptyLabel
@onready var _skill_scroll: ScrollContainer = %SkillScroll
@onready var _skill_cards_list: VBoxContainer = %SkillCardsList
@onready var _fusion_empty_label: Label = %FusionEmptyLabel
@onready var _fusion_scroll: ScrollContainer = %FusionScroll
@onready var _fusion_list: VBoxContainer = %FusionList
@onready var _tree_reset_char_label: Label = %TreeResetCharLabel
@onready var _tree_reset_char_option: OptionButton = %TreeResetCharacterOptionButton
@onready var _tree_reset_empty_label: Label = %TreeResetEmptyLabel
@onready var _tree_reset_summary_card: PanelContainer = %TreeResetSummaryCard
@onready var _tree_reset_hero_label: Label = %TreeResetHeroLabel
@onready var _tree_reset_points_label: Label = %TreeResetPointsLabel
@onready var _tree_reset_spec_label: Label = %TreeResetSpecLabel
@onready var _tree_reset_runes_label: Label = %TreeResetRunesLabel
@onready var _tree_reset_frozen_note_label: Label = %TreeResetFrozenNoteLabel
@onready var _tree_reset_cost_label: Label = %TreeResetCostLabel
@onready var _tree_reset_hint_label: Label = %TreeResetHintLabel
@onready var _tree_reset_confirm_button: Button = %TreeResetConfirmButton

var _dialogs_override: DialogService = null
var _team_override: Team = null
var _inventory_override: Inventory = null
var _account_override: AccountState = null
var _registry_override: ItemRegistry = null
var _progress_override: WorldMapProgress = null
var _toasts_override: ToastService = null

var _connected_team: Team = null
var _connected_inventory: Inventory = null
var _connected_wallet: Wallet = null
var _connected_account: AccountState = null

var _active_tab: int = 0
var _selected_character_id: String = ""
var _character_ids: Array[String] = []
var _fusion_counts: Dictionary = {}
var _skill_card_nodes: Array[PanelContainer] = []
var _fusion_card_nodes: Array[PanelContainer] = []
var _button_callbacks: Array[Dictionary] = []
var _syncing_char_option: bool = false
var _refresh_pending: bool = false


func set_dialog_service(service: DialogService) -> void:
	_dialogs_override = service


func set_services(
	dialogs_svc: DialogService,
	team: Team = null,
	inventory: Inventory = null,
	account_state: AccountState = null,
	registry: ItemRegistry = null,
	progress: WorldMapProgress = null,
	toasts_svc: ToastService = null
) -> void:
	_disconnect_domain_signals()
	_dialogs_override = dialogs_svc
	_team_override = team
	_inventory_override = inventory
	_account_override = account_state
	_registry_override = registry
	_progress_override = progress
	_toasts_override = toasts_svc
	_connect_domain_signals()
	if is_node_ready():
		_refresh_all()


func init_data(data: Variant) -> void:
	if data is Dictionary:
		var dict: Dictionary = data as Dictionary
		set_services(
			dict.get("dialogs", null) as DialogService,
			dict.get("team", null) as Team,
			dict.get("inventory", null) as Inventory,
			dict.get("account_state", null) as AccountState,
			dict.get("registry", null) as ItemRegistry,
			dict.get("progress", null) as WorldMapProgress,
			dict.get("toasts", null) as ToastService
		)


func select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, 2)
	if is_node_ready():
		_sync_tabs()


func get_active_tab() -> int:
	return _active_tab


func get_skill_reset_tab_button() -> Button:
	return _skill_reset_tab_button


func get_rune_fusion_tab_button() -> Button:
	return _rune_fusion_tab_button


func get_skill_tree_reset_tab_button() -> Button:
	return _skill_tree_reset_tab_button


func get_tree_reset_button() -> Button:
	return _tree_reset_confirm_button


func get_tree_reset_character_option_button() -> OptionButton:
	return _tree_reset_char_option


func get_character_option_button() -> OptionButton:
	return _character_option


func get_skill_card_nodes() -> Array[PanelContainer]:
	return _skill_card_nodes.duplicate()


func get_fusion_card_nodes() -> Array[PanelContainer]:
	return _fusion_card_nodes.duplicate()


func _ready() -> void:
	ButtonFeedback.attach(_skill_reset_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_rune_fusion_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_skill_tree_reset_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_tree_reset_confirm_button, "ui_click", HapticsService.Preset.WARNING)
	if not _skill_reset_tab_button.pressed.is_connected(_on_skill_reset_tab_pressed):
		_skill_reset_tab_button.pressed.connect(_on_skill_reset_tab_pressed)
	if not _rune_fusion_tab_button.pressed.is_connected(_on_rune_fusion_tab_pressed):
		_rune_fusion_tab_button.pressed.connect(_on_rune_fusion_tab_pressed)
	if not _skill_tree_reset_tab_button.pressed.is_connected(_on_skill_tree_reset_tab_pressed):
		_skill_tree_reset_tab_button.pressed.connect(_on_skill_tree_reset_tab_pressed)
	if not _character_option.item_selected.is_connected(_on_character_selected):
		_character_option.item_selected.connect(_on_character_selected)
	if not _tree_reset_char_option.item_selected.is_connected(_on_character_selected):
		_tree_reset_char_option.item_selected.connect(_on_character_selected)
	if not _tree_reset_confirm_button.pressed.is_connected(_on_tree_reset_pressed):
		_tree_reset_confirm_button.pressed.connect(_on_tree_reset_pressed)
	_connect_domain_signals()
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_domain_signals()
	_clear_dynamic_callbacks()
	if _skill_reset_tab_button != null and is_instance_valid(_skill_reset_tab_button) and _skill_reset_tab_button.pressed.is_connected(_on_skill_reset_tab_pressed):
		_skill_reset_tab_button.pressed.disconnect(_on_skill_reset_tab_pressed)
	if _rune_fusion_tab_button != null and is_instance_valid(_rune_fusion_tab_button) and _rune_fusion_tab_button.pressed.is_connected(_on_rune_fusion_tab_pressed):
		_rune_fusion_tab_button.pressed.disconnect(_on_rune_fusion_tab_pressed)
	if _skill_tree_reset_tab_button != null and is_instance_valid(_skill_tree_reset_tab_button) and _skill_tree_reset_tab_button.pressed.is_connected(_on_skill_tree_reset_tab_pressed):
		_skill_tree_reset_tab_button.pressed.disconnect(_on_skill_tree_reset_tab_pressed)
	if _character_option != null and is_instance_valid(_character_option) and _character_option.item_selected.is_connected(_on_character_selected):
		_character_option.item_selected.disconnect(_on_character_selected)
	if _tree_reset_char_option != null and is_instance_valid(_tree_reset_char_option) and _tree_reset_char_option.item_selected.is_connected(_on_character_selected):
		_tree_reset_char_option.item_selected.disconnect(_on_character_selected)
	if _tree_reset_confirm_button != null and is_instance_valid(_tree_reset_confirm_button) and _tree_reset_confirm_button.pressed.is_connected(_on_tree_reset_pressed):
		_tree_reset_confirm_button.pressed.disconnect(_on_tree_reset_pressed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_all()


func _schedule_refresh() -> void:
	if _refresh_pending or not is_inside_tree():
		return
	_refresh_pending = true
	call_deferred("_refresh_all")


func _refresh_all() -> void:
	_refresh_pending = false
	if not is_node_ready() or not is_instance_valid(self):
		return
	_skill_reset_tab_button.text = tr("LIBRARY_TAB_SKILL_RESET")
	_rune_fusion_tab_button.text = tr("LIBRARY_TAB_RUNE_FUSION")
	_skill_tree_reset_tab_button.text = tr("LIBRARY_TAB_SKILLTREE_RESET")
	_character_label.text = tr("LIBRARY_CHARACTER_LABEL")
	_tree_reset_char_label.text = tr("LIBRARY_CHARACTER_LABEL")
	_skill_empty_label.text = tr("LIBRARY_NO_CHARACTERS")
	_tree_reset_empty_label.text = tr("LIBRARY_NO_CHARACTERS")
	_fusion_empty_label.text = tr("LIBRARY_FUSION_EMPTY")
	_tree_reset_confirm_button.text = tr("LIBRARY_TREE_RESET_BTN")
	_refresh_resources()
	_sync_tabs()
	_clear_dynamic_callbacks()
	_rebuild_skill_reset_tab()
	_rebuild_rune_fusion_tab()
	_rebuild_skill_tree_reset_tab()


func _refresh_resources() -> void:
	var acct: AccountState = _resolve_account_state()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0
	_mastery_pool_label.text = tr("LIBRARY_MASTERY_POOL_FMT") % GameConfig.format_number(pool_val)

	var inv: Inventory = _resolve_inventory()
	var aurum_str: String = inv.wallet.format_aurum() if (inv != null and inv.wallet != null) else "0"
	_aurum_label.text = "%s: %s" % [tr("INVENTORY_AURUM"), aurum_str]


func _sync_tabs() -> void:
	var on_reset: bool = (_active_tab == 0)
	var on_fusion: bool = (_active_tab == 1)
	var on_tree_reset: bool = (_active_tab == 2)
	_skill_reset_tab.visible = on_reset
	_rune_fusion_tab.visible = on_fusion
	_skill_tree_reset_tab.visible = on_tree_reset
	_skill_reset_tab_button.theme_type_variation = &"AccentButton" if on_reset else &""
	_rune_fusion_tab_button.theme_type_variation = &"AccentButton" if on_fusion else &""
	_skill_tree_reset_tab_button.theme_type_variation = &"AccentButton" if on_tree_reset else &""


func _rebuild_skill_reset_tab() -> void:
	_clear_container(_skill_cards_list)
	_skill_card_nodes.clear()
	_character_ids.clear()

	var team: Team = _resolve_team()
	var chars: Array[Character] = []
	if team != null:
		for m: Member in team.members:
			if m != null and m.character != null:
				chars.append(m.character)

	_syncing_char_option = true
	_character_option.clear()
	var selected_idx: int = 0
	for i: int in range(chars.size()):
		var ch: Character = chars[i]
		_character_ids.append(ch.id)
		var cls_name: String = ch.job.get_display_name() if ch.job != null else ch.base_class_id.capitalize()
		var lvl: int = ch.progression.level if ch.progression != null else 1
		var ch_name: String = ch.display_name if not ch.display_name.is_empty() else cls_name
		_character_option.add_item("%s (%s · Lv.%d)" % [ch_name, cls_name, lvl], i)
		if ch.id == _selected_character_id:
			selected_idx = i
	if not chars.is_empty():
		_character_option.select(selected_idx)
		_selected_character_id = chars[selected_idx].id
	else:
		_selected_character_id = ""
	_syncing_char_option = false

	_character_option.disabled = chars.is_empty()
	_skill_empty_label.visible = chars.is_empty()
	_skill_scroll.visible = not chars.is_empty()
	if chars.is_empty():
		return

	var selected_char: Character = chars[selected_idx]
	var inv: Inventory = _resolve_inventory()
	var acct: AccountState = _resolve_account_state()
	var reg: ItemRegistry = _resolve_registry()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0

	var display_skills: Array[SkillDefinition] = []
	var frozen_flags: Dictionary = {}
	var seen_ids: Dictionary = {}
	for sk: SkillDefinition in selected_char.get_skills():
		if sk != null and not seen_ids.has(sk.id):
			seen_ids[sk.id] = true
			display_skills.append(sk)
	for sk: SkillDefinition in selected_char.get_unlocked_active_skills():
		if sk != null and not seen_ids.has(sk.id):
			seen_ids[sk.id] = true
			display_skills.append(sk)
	var all_exp: Dictionary = selected_char.get_all_skill_experience()
	var frozen_ids: Array[String] = []
	for raw_sid: Variant in all_exp.keys():
		var f_sid: String = str(raw_sid).strip_edges()
		if not f_sid.is_empty() and int(all_exp[raw_sid]) > 0 and not seen_ids.has(f_sid):
			frozen_ids.append(f_sid)
	frozen_ids.sort()
	for f_sid: String in frozen_ids:
		var f_sk: SkillDefinition = SkillDefinition.get_by_id(f_sid)
		if f_sk != null:
			seen_ids[f_sid] = true
			frozen_flags[f_sid] = true
			display_skills.append(f_sk)

	if display_skills.is_empty():
		_skill_empty_label.text = tr("LIBRARY_NO_SKILLS_FOR_CHAR")
		_skill_empty_label.visible = true
		_skill_scroll.visible = false
		return

	for sk: SkillDefinition in display_skills:
		var is_frozen: bool = bool(frozen_flags.get(sk.id, false))
		var card: PanelContainer = _build_skill_card(selected_char, sk, inv, pool_val, reg, is_frozen)
		_skill_cards_list.add_child(card)
		_skill_card_nodes.append(card)


func _build_skill_card(
	character: Character,
	skill: SkillDefinition,
	inv: Inventory,
	pool_val: int,
	reg: ItemRegistry,
	is_frozen: bool = false
) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.name = "SkillCard_%s" % skill.id
	card.theme_type_variation = &"InsetPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 14)
	margin.add_theme_constant_override(&"margin_top", 12)
	margin.add_theme_constant_override(&"margin_right", 14)
	margin.add_theme_constant_override(&"margin_bottom", 12)
	card.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override(&"separation", 8)
	margin.add_child(root_vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 12)
	root_vbox.add_child(top_row)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.texture = skill.get_icon_texture()
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.custom_minimum_size = Vector2(64.0, 64.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_row.add_child(icon_rect)

	var meta_vbox: VBoxContainer = VBoxContainer.new()
	meta_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_vbox.add_theme_constant_override(&"separation", 2)
	top_row.add_child(meta_vbox)

	var name_lbl: Label = Label.new()
	name_lbl.name = "SkillNameLabel"
	name_lbl.text = (
		"%s (%s)" % [skill.get_localized_name(), tr("LIBRARY_SKILL_FROZEN_TAG")]
		if is_frozen
		else skill.get_localized_name()
	)
	name_lbl.add_theme_color_override(
		&"font_color",
		Color(0.68, 0.80, 0.96, 1.0) if is_frozen else Color(0.98, 0.84, 0.38, 1.0)
	)
	meta_vbox.add_child(name_lbl)

	var info: Dictionary = character.get_skill_progress_info(skill.id)
	var lvl: int = int(info["level"])
	var max_lvl: int = int(info["max_level"])
	var is_max: bool = bool(info["is_max_level"])
	var progress_str: String = (
		tr("SKILL_LEVEL_MAX_TAG")
		if is_max
		else (tr("SKILL_EXP_PROGRESS_FMT") % [
			GameConfig.format_number(int(info["current_in_level"])),
			GameConfig.format_number(int(info["required_for_level"])),
		])
	)
	var lvl_lbl: Label = Label.new()
	lvl_lbl.name = "SkillLevelLabel"
	lvl_lbl.text = "%s · %s" % [tr("SKILL_LEVEL_OF_MAX_FMT") % [lvl, max_lvl], progress_str]
	lvl_lbl.add_theme_color_override(&"font_color", Color(0.82, 0.86, 0.94, 1.0))
	meta_vbox.add_child(lvl_lbl)

	var preview: Dictionary = SkillMasteryService.preview_skill_reset(character, skill.id, inv, reg)
	var rune_count: int = int(preview["socketed_rune_count"])
	var preview_lbl: Label = Label.new()
	preview_lbl.name = "ResetPreviewLabel"
	preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if int(preview["current_exp"]) <= 0:
		preview_lbl.text = tr("LIBRARY_RESET_AT_MIN_HINT")
		preview_lbl.add_theme_color_override(&"font_color", Color(0.62, 0.66, 0.76, 1.0))
	else:
		var line: String = tr("LIBRARY_RESET_PREVIEW_FMT") % [
			GameConfig.format_number(int(preview["extracted_exp"])),
			GameConfig.format_number(int(preview["aurum_cost"])),
		]
		if rune_count > 0:
			line += " · " + (tr("LIBRARY_RESET_RUNES_RETURN_FMT") % rune_count)
		if not bool(preview["has_inventory_space"]):
			line += "\n" + tr("LIBRARY_RESET_INVENTORY_FULL_HINT")
			preview_lbl.add_theme_color_override(&"font_color", Color(0.95, 0.48, 0.44, 1.0))
		elif not bool(preview["has_enough_aurum"]):
			line += "\n" + tr("LIBRARY_RESET_LOW_AURUM_HINT")
			preview_lbl.add_theme_color_override(&"font_color", Color(0.95, 0.68, 0.38, 1.0))
		else:
			preview_lbl.add_theme_color_override(&"font_color", Color(0.54, 0.88, 1.0, 1.0))
		preview_lbl.text = line
	root_vbox.add_child(preview_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override(&"separation", 10)
	root_vbox.add_child(btn_row)

	var reset_btn: Button = Button.new()
	reset_btn.name = "ResetButton"
	reset_btn.text = tr("LIBRARY_SKILL_RESET_BTN")
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.custom_minimum_size = Vector2(0.0, 68.0)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.disabled = not bool(preview["can_reset"])
	ButtonFeedback.attach(reset_btn, "ui_click", HapticsService.Preset.WARNING)
	var reset_cb: Callable = _on_reset_skill_pressed.bind(character, skill)
	reset_btn.pressed.connect(reset_cb)
	_button_callbacks.append({"button": reset_btn, "callback": reset_cb})
	btn_row.add_child(reset_btn)

	var invest_btn: Button = Button.new()
	invest_btn.name = "InvestButton"
	invest_btn.text = tr("LIBRARY_SKILL_INVEST_BTN")
	invest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	invest_btn.custom_minimum_size = Vector2(0.0, 68.0)
	invest_btn.focus_mode = Control.FOCUS_NONE
	invest_btn.theme_type_variation = &"AccentButton"
	invest_btn.disabled = (is_max or pool_val <= 0 or is_frozen)
	ButtonFeedback.attach(invest_btn, "ui_click", HapticsService.Preset.TAP)
	var invest_cb: Callable = _on_invest_skill_pressed.bind(character, skill)
	invest_btn.pressed.connect(invest_cb)
	_button_callbacks.append({"button": invest_btn, "callback": invest_cb})
	btn_row.add_child(invest_btn)

	return card


func _rebuild_rune_fusion_tab() -> void:
	_clear_container(_fusion_list)
	_fusion_card_nodes.clear()

	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var groups: Array[Dictionary] = RuneFusionService.get_fusable_rune_groups(inv, reg)
	_fusion_empty_label.visible = groups.is_empty()
	_fusion_scroll.visible = not groups.is_empty()
	if groups.is_empty():
		return

	for group: Dictionary in groups:
		var card: PanelContainer = _build_fusion_card(group, inv, reg)
		_fusion_list.add_child(card)
		_fusion_card_nodes.append(card)


func _build_fusion_card(group: Dictionary, inv: Inventory, reg: ItemRegistry) -> PanelContainer:
	var key: String = str(group["key"])
	var r_def: RuneDefinition = group["definition"] as RuneDefinition
	var src_rarity: ItemEnums.RarityType = int(group["source_rarity"]) as ItemEnums.RarityType
	var tgt_rarity: ItemEnums.RarityType = int(group["target_rarity"]) as ItemEnums.RarityType
	var available: int = int(group["available_count"])
	var required: int = int(group["required_count"])
	var max_fusions: int = int(group["max_fusions"])
	var stored_count: int = int(_fusion_counts.get(key, 1))
	var chosen_count: int = clampi(stored_count, 1, maxi(1, max_fusions))
	_fusion_counts[key] = chosen_count

	var preview: Dictionary = RuneFusionService.preview_fusion(inv, r_def.id, src_rarity, chosen_count, reg)
	var src_col: Color = RarityColorMapper.map_type(src_rarity, 1.0)
	var tgt_col: Color = RarityColorMapper.map_type(tgt_rarity, 1.0)

	var card: PanelContainer = PanelContainer.new()
	card.name = "FusionCard_%s_%d" % [r_def.id, int(src_rarity)]
	card.theme_type_variation = &"InsetPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 14)
	margin.add_theme_constant_override(&"margin_top", 12)
	margin.add_theme_constant_override(&"margin_right", 14)
	margin.add_theme_constant_override(&"margin_bottom", 12)
	card.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override(&"separation", 8)
	margin.add_child(root_vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 12)
	root_vbox.add_child(top_row)

	var icon_frame: PanelContainer = PanelContainer.new()
	icon_frame.add_theme_stylebox_override(&"panel", RarityColorMapper.create_panel_style(Rarity.get_default(src_rarity)))
	top_row.add_child(icon_frame)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.texture = r_def.get_thumbnail()
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.custom_minimum_size = Vector2(56.0, 56.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_frame.add_child(icon_rect)

	var meta_vbox: VBoxContainer = VBoxContainer.new()
	meta_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_vbox.add_theme_constant_override(&"separation", 2)
	top_row.add_child(meta_vbox)

	var name_row: HBoxContainer = HBoxContainer.new()
	meta_vbox.add_child(name_row)

	var name_lbl: Label = Label.new()
	name_lbl.name = "RuneNameLabel"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text = r_def.get_localized_name()
	name_lbl.add_theme_color_override(&"font_color", src_col)
	name_row.add_child(name_lbl)

	var count_lbl: Label = Label.new()
	count_lbl.name = "AvailableCountLabel"
	count_lbl.text = tr("LIBRARY_FUSION_COUNT_FMT") % [available, required]
	count_lbl.add_theme_color_override(
		&"font_color",
		Color(0.46, 0.92, 0.58, 1.0) if max_fusions > 0 else Color(0.68, 0.72, 0.80, 1.0)
	)
	name_row.add_child(count_lbl)

	var rarity_lbl: Label = Label.new()
	rarity_lbl.name = "RarityTransitionLabel"
	rarity_lbl.text = "%s -> %s" % [ItemEnums.get_rarity_name(src_rarity), ItemEnums.get_rarity_name(tgt_rarity)]
	rarity_lbl.add_theme_color_override(&"font_color", tgt_col)
	meta_vbox.add_child(rarity_lbl)

	var effect_lbl: Label = Label.new()
	effect_lbl.name = "EffectPreviewLabel"
	effect_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect_lbl.text = "%s -> %s" % [str(group["source_effect_summary"]), str(group["target_effect_summary"])]
	effect_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.96, 1.0))
	root_vbox.add_child(effect_lbl)

	var ctrl_row: HBoxContainer = HBoxContainer.new()
	ctrl_row.add_theme_constant_override(&"separation", 8)
	root_vbox.add_child(ctrl_row)

	var minus_btn: Button = Button.new()
	minus_btn.name = "MinusButton"
	minus_btn.text = "-"
	minus_btn.custom_minimum_size = Vector2(64.0, 64.0)
	minus_btn.focus_mode = Control.FOCUS_NONE
	minus_btn.disabled = (max_fusions <= 0 or chosen_count <= 1)
	ButtonFeedback.attach(minus_btn, "ui_click", HapticsService.Preset.TAP)
	var minus_cb: Callable = _on_fusion_count_delta.bind(key, -1, max_fusions)
	minus_btn.pressed.connect(minus_cb)
	_button_callbacks.append({"button": minus_btn, "callback": minus_cb})
	ctrl_row.add_child(minus_btn)

	var chosen_lbl: Label = Label.new()
	chosen_lbl.name = "FusionCountLabel"
	chosen_lbl.custom_minimum_size = Vector2(64.0, 0.0)
	chosen_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chosen_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chosen_lbl.text = "x%d" % chosen_count
	ctrl_row.add_child(chosen_lbl)

	var plus_btn: Button = Button.new()
	plus_btn.name = "PlusButton"
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(64.0, 64.0)
	plus_btn.focus_mode = Control.FOCUS_NONE
	plus_btn.disabled = (max_fusions <= 0 or chosen_count >= max_fusions)
	ButtonFeedback.attach(plus_btn, "ui_click", HapticsService.Preset.TAP)
	var plus_cb: Callable = _on_fusion_count_delta.bind(key, 1, max_fusions)
	plus_btn.pressed.connect(plus_cb)
	_button_callbacks.append({"button": plus_btn, "callback": plus_cb})
	ctrl_row.add_child(plus_btn)

	var max_btn: Button = Button.new()
	max_btn.name = "MaxButton"
	max_btn.text = tr("LIBRARY_FUSION_MAX")
	max_btn.custom_minimum_size = Vector2(88.0, 64.0)
	max_btn.focus_mode = Control.FOCUS_NONE
	var max_affordable: int = int(group["max_affordable_fusions"])
	var target_max: int = maxi(1, max_affordable if max_affordable > 0 else max_fusions)
	max_btn.disabled = (max_fusions <= 0 or chosen_count == target_max)
	ButtonFeedback.attach(max_btn, "ui_click", HapticsService.Preset.TAP)
	var max_cb: Callable = _on_fusion_max_pressed.bind(key, target_max)
	max_btn.pressed.connect(max_cb)
	_button_callbacks.append({"button": max_btn, "callback": max_cb})
	ctrl_row.add_child(max_btn)

	var fuse_btn: Button = Button.new()
	fuse_btn.name = "FuseButton"
	fuse_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuse_btn.custom_minimum_size = Vector2(0.0, 64.0)
	fuse_btn.focus_mode = Control.FOCUS_NONE
	fuse_btn.theme_type_variation = &"AccentButton"
	fuse_btn.text = tr("LIBRARY_FUSION_BTN_FMT") % GameConfig.format_number(int(preview["total_aurum_cost"]))
	fuse_btn.disabled = not bool(preview["can_fuse"])
	ButtonFeedback.attach(fuse_btn, "ui_click", HapticsService.Preset.CONFIRM)
	var fuse_cb: Callable = _on_fuse_pressed.bind(key, r_def, src_rarity)
	fuse_btn.pressed.connect(fuse_cb)
	_button_callbacks.append({"button": fuse_btn, "callback": fuse_cb})
	ctrl_row.add_child(fuse_btn)

	if max_fusions <= 0:
		var hint_lbl: Label = Label.new()
		hint_lbl.name = "FusionHintLabel"
		hint_lbl.text = tr("LIBRARY_FUSION_NEED_MORE_FMT") % required
		hint_lbl.add_theme_color_override(&"font_color", Color(0.62, 0.66, 0.76, 1.0))
		root_vbox.add_child(hint_lbl)
	elif not bool(preview["can_fuse"]):
		var warn_lbl: Label = Label.new()
		warn_lbl.name = "FusionHintLabel"
		warn_lbl.text = str(preview["error_message"])
		warn_lbl.add_theme_color_override(&"font_color", Color(0.95, 0.56, 0.42, 1.0))
		root_vbox.add_child(warn_lbl)

	return card


func _rebuild_skill_tree_reset_tab() -> void:
	var team: Team = _resolve_team()
	var chars: Array[Character] = []
	if team != null:
		for m: Member in team.members:
			if m != null and m.character != null:
				chars.append(m.character)

	_syncing_char_option = true
	_tree_reset_char_option.clear()
	var selected_idx: int = 0
	for i: int in range(chars.size()):
		var ch: Character = chars[i]
		var cls_name: String = ch.job.get_display_name() if ch.job != null else ch.base_class_id.capitalize()
		var lvl: int = ch.progression.level if ch.progression != null else 1
		var ch_name: String = ch.display_name if not ch.display_name.is_empty() else cls_name
		_tree_reset_char_option.add_item("%s (%s · Lv.%d)" % [ch_name, cls_name, lvl], i)
		if ch.id == _selected_character_id:
			selected_idx = i
	if not chars.is_empty():
		_tree_reset_char_option.select(selected_idx)
	_syncing_char_option = false

	_tree_reset_char_option.disabled = chars.is_empty()
	_tree_reset_empty_label.visible = chars.is_empty()
	_tree_reset_summary_card.visible = not chars.is_empty()
	if chars.is_empty():
		return

	var selected_char: Character = chars[selected_idx]
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var preview: Dictionary = SkillTreeService.preview_tree_reset(selected_char, inv, reg)
	var cls_display: String = selected_char.job.get_display_name() if selected_char.job != null else selected_char.base_class_id.capitalize()
	var hero_name: String = selected_char.display_name if not selected_char.display_name.is_empty() else cls_display

	_tree_reset_hero_label.text = "%s · %s" % [hero_name, cls_display]
	_tree_reset_points_label.text = tr("LIBRARY_TREE_RESET_POINTS_FMT") % [
		int(preview["spent_points"]),
		selected_char.get_total_skill_points(),
	]
	var spec_name: String = str(preview["specialization_name"])
	_tree_reset_spec_label.text = (
		tr("LIBRARY_TREE_RESET_SPEC_FMT") % spec_name
		if not spec_name.is_empty()
		else tr("LIBRARY_TREE_RESET_SPEC_NONE")
	)
	_tree_reset_runes_label.text = tr("LIBRARY_TREE_RESET_RUNES_FMT") % int(preview["socketed_rune_count"])
	_tree_reset_frozen_note_label.text = tr("LIBRARY_TREE_RESET_FROZEN_NOTE")
	_tree_reset_cost_label.text = tr("LIBRARY_TREE_RESET_COST_FMT") % GameConfig.format_number(int(preview["aurum_cost"]))

	var err_msg: String = str(preview["error_message"])
	_tree_reset_hint_label.visible = not bool(preview["can_reset"]) and not err_msg.is_empty()
	_tree_reset_hint_label.text = err_msg
	_tree_reset_confirm_button.disabled = not bool(preview["can_reset"])


func _on_skill_reset_tab_pressed() -> void:
	select_tab(0)


func _on_rune_fusion_tab_pressed() -> void:
	select_tab(1)


func _on_skill_tree_reset_tab_pressed() -> void:
	select_tab(2)


func _on_character_selected(idx: int) -> void:
	if _syncing_char_option or idx < 0 or idx >= _character_ids.size():
		return
	_selected_character_id = _character_ids[idx]
	_clear_dynamic_callbacks()
	_rebuild_skill_reset_tab()
	_rebuild_rune_fusion_tab()
	_rebuild_skill_tree_reset_tab()


func _on_tree_reset_pressed() -> void:
	var team: Team = _resolve_team()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var dialogs_svc: DialogService = _resolve_dialogs()
	if team == null or inv == null or dialogs_svc == null:
		return
	var selected_char: Character = null
	for m: Member in team.members:
		if m != null and m.character != null and m.character.id == _selected_character_id:
			selected_char = m.character
			break
	if selected_char == null:
		return

	var preview: Dictionary = SkillTreeService.preview_tree_reset(selected_char, inv, reg)
	if not bool(preview["can_reset"]):
		_show_warning_toast(str(preview["error_message"]))
		return

	var body_text: String = tr("LIBRARY_TREE_RESET_CONFIRM_BODY_FMT") % [
		selected_char.display_name,
		int(preview["spent_points"]),
		GameConfig.format_number(int(preview["aurum_cost"])),
	]
	if int(preview["socketed_rune_count"]) > 0:
		body_text += "\n" + (tr("LIBRARY_RESET_CONFIRM_RUNES_FMT") % int(preview["socketed_rune_count"]))

	var confirm_view: ConfirmDialogView = CONFIRM_DIALOG_SCENE.instantiate() as ConfirmDialogView
	confirm_view.set_dialog_service(dialogs_svc)
	confirm_view.init_data({
		"title": tr("LIBRARY_TREE_RESET_CONFIRM_TITLE"),
		"body": body_text,
		"confirm_text": tr("LIBRARY_TREE_RESET_BTN"),
		"cancel_text": tr("BTN_CANCEL"),
		"destructive": true,
	})
	var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, false, Callable(), false))
	if not confirmed or not is_instance_valid(self):
		return

	var res: DomainResult = SkillTreeService.try_reset_tree(selected_char, inv, reg)
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	_show_success_toast(tr("TOAST_LIBRARY_TREE_RESET_DONE_FMT") % [
		selected_char.display_name,
		int(payload["refunded_points"]),
	])
	_schedule_refresh()


func _on_reset_skill_pressed(character: Character, skill: SkillDefinition) -> void:
	var inv: Inventory = _resolve_inventory()
	var acct: AccountState = _resolve_account_state()
	var reg: ItemRegistry = _resolve_registry()
	var dialogs_svc: DialogService = _resolve_dialogs()
	if character == null or skill == null or inv == null or acct == null or dialogs_svc == null:
		return

	var preview: Dictionary = SkillMasteryService.preview_skill_reset(character, skill.id, inv, reg)
	if not bool(preview["can_reset"]):
		_show_warning_toast(str(preview["error_message"]))
		return

	var body_text: String = tr("LIBRARY_RESET_CONFIRM_BODY_FMT") % [
		skill.get_localized_name(),
		GameConfig.format_number(int(preview["extracted_exp"])),
		GameConfig.format_number(int(preview["aurum_cost"])),
	]
	var rune_count: int = int(preview["socketed_rune_count"])
	if rune_count > 0:
		body_text += "\n" + (tr("LIBRARY_RESET_CONFIRM_RUNES_FMT") % rune_count)

	var confirm_view: ConfirmDialogView = CONFIRM_DIALOG_SCENE.instantiate() as ConfirmDialogView
	confirm_view.set_dialog_service(dialogs_svc)
	confirm_view.init_data({
		"title": tr("LIBRARY_RESET_CONFIRM_TITLE"),
		"body": body_text,
		"confirm_text": tr("LIBRARY_SKILL_RESET_BTN"),
		"cancel_text": tr("BTN_CANCEL"),
		"destructive": true,
	})
	var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, false, Callable(), false))
	if not confirmed or not is_instance_valid(self):
		return

	var res: DomainResult = SkillMasteryService.try_reset_skill(character, skill.id, inv, acct, reg)
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	_show_success_toast(tr("TOAST_LIBRARY_RESET_DONE_FMT") % [
		skill.get_localized_name(),
		GameConfig.format_number(int(payload["extracted_exp"])),
	])
	_schedule_refresh()


func _on_invest_skill_pressed(character: Character, skill: SkillDefinition) -> void:
	var dialogs_svc: DialogService = _resolve_dialogs()
	var acct: AccountState = _resolve_account_state()
	if dialogs_svc == null or character == null or skill == null or acct == null:
		return
	var invest_view: MasteryInvestDialogView = MASTERY_INVEST_SCENE.instantiate() as MasteryInvestDialogView
	invest_view.set_services(dialogs_svc, _resolve_toasts())
	invest_view.init(character, skill, acct)
	dialogs_svc.open(invest_view, false)


func _on_fusion_count_delta(key: String, delta: int, max_fusions: int) -> void:
	var cur: int = int(_fusion_counts.get(key, 1))
	_fusion_counts[key] = clampi(cur + delta, 1, maxi(1, max_fusions))
	_schedule_refresh()


func _on_fusion_max_pressed(key: String, max_val: int) -> void:
	_fusion_counts[key] = maxi(1, max_val)
	_schedule_refresh()


func _on_fuse_pressed(key: String, rune_def: RuneDefinition, src_rarity: ItemEnums.RarityType) -> void:
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var prog: WorldMapProgress = _resolve_progress()
	if inv == null or rune_def == null:
		return
	var count: int = maxi(1, int(_fusion_counts.get(key, 1)))
	var res: DomainResult = RuneFusionService.try_fuse_runes(inv, rune_def.id, src_rarity, count, reg, prog)
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	var tgt_rarity: ItemEnums.RarityType = int(payload["target_rarity"]) as ItemEnums.RarityType
	_fusion_counts[key] = 1
	_show_success_toast(tr("TOAST_RUNE_FUSED_FMT") % [
		int(payload["runes_created"]),
		rune_def.get_localized_name(),
		ItemEnums.get_rarity_name(tgt_rarity),
	])
	_schedule_refresh()


func _connect_domain_signals() -> void:
	var team: Team = _resolve_team()
	if team != null and team != _connected_team:
		_connected_team = team
		if not _connected_team.changed.is_connected(_on_domain_changed):
			_connected_team.changed.connect(_on_domain_changed)
	var inv: Inventory = _resolve_inventory()
	if inv != null and inv != _connected_inventory:
		_connected_inventory = inv
		if not _connected_inventory.changed.is_connected(_on_domain_changed):
			_connected_inventory.changed.connect(_on_domain_changed)
	if inv != null and inv.wallet != null and inv.wallet != _connected_wallet:
		_connected_wallet = inv.wallet
		if not _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
			_connected_wallet.aurum_changed.connect(_on_wallet_changed)
	var acct: AccountState = _resolve_account_state()
	if acct != null and acct != _connected_account:
		_connected_account = acct
		if not _connected_account.changed.is_connected(_on_domain_changed):
			_connected_account.changed.connect(_on_domain_changed)


func _disconnect_domain_signals() -> void:
	if _connected_team != null and is_instance_valid(_connected_team) and _connected_team.changed.is_connected(_on_domain_changed):
		_connected_team.changed.disconnect(_on_domain_changed)
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and _connected_inventory.changed.is_connected(_on_domain_changed):
		_connected_inventory.changed.disconnect(_on_domain_changed)
	if _connected_wallet != null and is_instance_valid(_connected_wallet) and _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
		_connected_wallet.aurum_changed.disconnect(_on_wallet_changed)
	if _connected_account != null and is_instance_valid(_connected_account) and _connected_account.changed.is_connected(_on_domain_changed):
		_connected_account.changed.disconnect(_on_domain_changed)
	_connected_team = null
	_connected_inventory = null
	_connected_wallet = null
	_connected_account = null


func _on_domain_changed() -> void:
	if is_node_ready():
		_schedule_refresh()


func _on_wallet_changed(_delta: int) -> void:
	if is_node_ready():
		_schedule_refresh()


func _clear_dynamic_callbacks() -> void:
	for entry: Dictionary in _button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _show_success_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_success(msg)


func _show_warning_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_warning(msg)


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _resolve_team() -> Team:
	if _team_override != null:
		return _team_override
	return GameStateService.instance.get_team() if GameStateService.instance != null else null


func _resolve_inventory() -> Inventory:
	if _inventory_override != null:
		return _inventory_override
	return GameStateService.instance.get_inventory() if GameStateService.instance != null else null


func _resolve_account_state() -> AccountState:
	if _account_override != null:
		return _account_override
	return GameStateService.instance.get_account_state() if GameStateService.instance != null else null


func _resolve_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	return GameStateService.instance.get_registry() if GameStateService.instance != null else null


func _resolve_progress() -> WorldMapProgress:
	if _progress_override != null:
		return _progress_override
	return GameStateService.instance.get_world_map_progress() if GameStateService.instance != null else null


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
