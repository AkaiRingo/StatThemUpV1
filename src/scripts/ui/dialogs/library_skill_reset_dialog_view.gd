class_name LibrarySkillResetDialogView
extends PanelContainer

## Dedicated dialog displaying a single hero's active and frozen-EXP skills
## for Mastery Essence extraction (reset) and investment inside the Library.

const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")
const MASTERY_INVEST_SCENE: PackedScene = preload("res://scenes/ui/dialogs/mastery_invest_dialog_view.tscn")

@onready var _hero_visuals: CharacterVisuals = %HeroVisuals
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _hero_name_label: Label = %HeroNameLabel
@onready var _hero_meta_label: Label = %HeroMetaLabel
@onready var _mastery_pool_label: Label = %MasteryPoolLabel
@onready var _aurum_group: HBoxContainer = %AurumGroup
@onready var _aurum_label: Label = %AurumLabel
@onready var _skill_empty_label: Label = %SkillEmptyLabel
@onready var _skill_scroll: ScrollContainer = %SkillScroll
@onready var _skill_cards_list: VBoxContainer = %SkillCardsList

var _character: Character = null
var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null
var _account_override: AccountState = null
var _registry_override: ItemRegistry = null
var _toasts_override: ToastService = null

var _connected_character: Character = null
var _connected_inventory: Inventory = null
var _connected_wallet: Wallet = null
var _connected_account: AccountState = null

var _skill_card_nodes: Array[PanelContainer] = []
var _button_callbacks: Array[Dictionary] = []
var _refresh_pending: bool = false


func init(character: Character) -> void:
	_disconnect_domain_signals()
	_character = character
	_connect_domain_signals()
	if is_node_ready():
		_refresh_all()


func init_data(data: Variant) -> void:
	if data is Character:
		init(data as Character)
	elif data is Dictionary:
		var dict: Dictionary = data as Dictionary
		set_services(
			dict.get("dialogs", null) as DialogService,
			dict.get("inventory", null) as Inventory,
			dict.get("account_state", null) as AccountState,
			dict.get("registry", null) as ItemRegistry,
			dict.get("toasts", null) as ToastService
		)
		init(dict.get("character", null) as Character)
	else:
		init(null)


func set_services(
	dialogs_svc: DialogService,
	inventory: Inventory = null,
	account_state: AccountState = null,
	registry: ItemRegistry = null,
	toasts_svc: ToastService = null
) -> void:
	_disconnect_domain_signals()
	_dialogs_override = dialogs_svc
	_inventory_override = inventory
	_account_override = account_state
	_registry_override = registry
	_toasts_override = toasts_svc
	_connect_domain_signals()
	if is_node_ready():
		_refresh_all()


func get_character() -> Character:
	return _character


func get_skill_card_nodes() -> Array[PanelContainer]:
	return _skill_card_nodes.duplicate()


func get_hero_name_label() -> Label:
	return _hero_name_label


func get_hero_meta_label() -> Label:
	return _hero_meta_label


func get_mastery_pool_label() -> Label:
	return _mastery_pool_label


func get_aurum_label() -> Label:
	return _aurum_label


func get_skill_empty_label() -> Label:
	return _skill_empty_label


func _ready() -> void:
	_connect_domain_signals()
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_domain_signals()
	_clear_dynamic_callbacks()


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
	_refresh_header()
	_refresh_resources()
	_clear_dynamic_callbacks()
	_rebuild_skill_cards()


func _refresh_header() -> void:
	if _character == null:
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_hero_name_label.text = ""
		_hero_meta_label.text = ""
		return
	_hero_visuals.init(_character)
	var crest_tex: Texture2D = _resolve_crest_texture(_character)
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)
	var cls_name: String = _character.job.get_display_name() if _character.job != null else _character.base_class_id.capitalize()
	var lvl: int = _character.progression.level if _character.progression != null else 1
	var hero_name: String = _character.display_name if not _character.display_name.is_empty() else cls_name
	_hero_name_label.text = hero_name
	_hero_meta_label.text = "%s · %s%d" % [cls_name, tr("TEAM_LEVEL_PREFIX"), lvl]


func _refresh_resources() -> void:
	var acct: AccountState = _resolve_account_state()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0
	_mastery_pool_label.text = tr("LIBRARY_MASTERY_POOL_FMT") % GameConfig.format_number(pool_val)

	var inv: Inventory = _resolve_inventory()
	var aurum_str: String = inv.wallet.format_aurum() if (inv != null and inv.wallet != null) else "0"
	_aurum_label.text = aurum_str
	if _aurum_group != null:
		_aurum_group.tooltip_text = "%s: %s" % [tr("INVENTORY_AURUM"), aurum_str]


func _rebuild_skill_cards() -> void:
	_clear_container(_skill_cards_list)
	_skill_card_nodes.clear()

	if _character == null:
		_skill_empty_label.text = tr("LIBRARY_NO_CHARACTERS")
		_skill_empty_label.visible = true
		_skill_scroll.visible = false
		return

	var inv: Inventory = _resolve_inventory()
	var acct: AccountState = _resolve_account_state()
	var reg: ItemRegistry = _resolve_registry()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0

	var display_skills: Array[SkillDefinition] = []
	var frozen_flags: Dictionary = {}
	var seen_ids: Dictionary = {}
	for sk: SkillDefinition in _character.get_skills():
		if sk != null and not seen_ids.has(sk.id):
			seen_ids[sk.id] = true
			display_skills.append(sk)
	for sk: SkillDefinition in _character.get_unlocked_active_skills():
		if sk != null and not seen_ids.has(sk.id):
			seen_ids[sk.id] = true
			display_skills.append(sk)
	var all_exp: Dictionary = _character.get_all_skill_experience()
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

	_skill_empty_label.visible = false
	_skill_scroll.visible = true
	for sk: SkillDefinition in display_skills:
		var is_frozen: bool = bool(frozen_flags.get(sk.id, false))
		var card: PanelContainer = _build_skill_card(_character, sk, inv, pool_val, reg, is_frozen)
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
	var preview_color: Color = Color(0.54, 0.88, 1.0, 1.0)
	var preview_text: String = ""
	if int(preview["current_exp"]) <= 0:
		preview_text = tr("LIBRARY_RESET_AT_MIN_HINT")
		preview_color = Color(0.62, 0.66, 0.76, 1.0)
	else:
		var line: String = tr("LIBRARY_RESET_PREVIEW_FMT") % [
			GameConfig.format_number(int(preview["extracted_exp"])),
			GameConfig.format_number(int(preview["aurum_cost"])),
		]
		if rune_count > 0:
			line += " · " + (tr("LIBRARY_RESET_RUNES_RETURN_FMT") % rune_count)
		if not bool(preview["has_inventory_space"]):
			line += "\n" + tr("LIBRARY_RESET_INVENTORY_FULL_HINT")
			preview_color = Color(0.95, 0.48, 0.44, 1.0)
		elif not bool(preview["has_enough_aurum"]):
			line += "\n" + tr("LIBRARY_RESET_LOW_AURUM_HINT")
			preview_color = Color(0.95, 0.68, 0.38, 1.0)
		preview_text = line
	var preview_lbl: RichTextLabel = AurumTextFormatter.create_rich_text_label("ResetPreviewLabel", preview_color)
	AurumTextFormatter.apply_to_rich_text(preview_lbl, preview_text)
	root_vbox.add_child(preview_lbl)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override(&"separation", 10)
	root_vbox.add_child(btn_row)

	var reset_btn: AurumButton = AurumButton.new()
	reset_btn.name = "ResetButton"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.configure(
		tr("LIBRARY_SKILL_RESET_BTN"),
		int(preview["aurum_cost"]),
		not bool(preview["has_enough_aurum"])
	)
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


func _connect_domain_signals() -> void:
	if _character != null and _character != _connected_character:
		_connected_character = _character
		if not _connected_character.changed.is_connected(_on_domain_changed):
			_connected_character.changed.connect(_on_domain_changed)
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
	if _connected_character != null and is_instance_valid(_connected_character) and _connected_character.changed.is_connected(_on_domain_changed):
		_connected_character.changed.disconnect(_on_domain_changed)
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and _connected_inventory.changed.is_connected(_on_domain_changed):
		_connected_inventory.changed.disconnect(_on_domain_changed)
	if _connected_wallet != null and is_instance_valid(_connected_wallet) and _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
		_connected_wallet.aurum_changed.disconnect(_on_wallet_changed)
	if _connected_account != null and is_instance_valid(_connected_account) and _connected_account.changed.is_connected(_on_domain_changed):
		_connected_account.changed.disconnect(_on_domain_changed)
	_connected_character = null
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
		var raw_btn: Variant = entry.get("button", null)
		if raw_btn == null or not is_instance_valid(raw_btn):
			continue
		var btn: Button = raw_btn as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _clear_container(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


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


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
