class_name LibraryTreeResetDialogView
extends PanelContainer

## Dedicated modal dialog showing all skill-tree reset details for a single hero,
## including invested points, specialization, socketed runes, frozen-EXP note, and Aurum cost.

signal tree_reset_completed(payload: Dictionary)

const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")

@onready var _hero_visuals: CharacterVisuals = %HeroVisuals
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _tree_reset_hero_label: Label = %TreeResetHeroLabel
@onready var _hero_level_label: Label = %HeroLevelLabel
@onready var _aurum_group: HBoxContainer = %AurumGroup
@onready var _aurum_label: Label = %AurumLabel
@onready var _tree_reset_summary_card: PanelContainer = %TreeResetSummaryCard
@onready var _tree_reset_points_label: Label = %TreeResetPointsLabel
@onready var _tree_reset_spec_label: Label = %TreeResetSpecLabel
@onready var _tree_reset_runes_label: Label = %TreeResetRunesLabel
@onready var _tree_reset_frozen_note_label: Label = %TreeResetFrozenNoteLabel
@onready var _tree_reset_cost_prefix_label: Label = %TreeResetCostPrefixLabel
@onready var _tree_reset_cost_label: Label = %TreeResetCostLabel
@onready var _tree_reset_hint_label: RichTextLabel = %TreeResetHintLabel
@onready var _tree_reset_confirm_button: AurumButton = %TreeResetConfirmButton

var _character: Character = null
var _dialogs_override: DialogService = null
var _inventory_override: Inventory = null
var _registry_override: ItemRegistry = null
var _toasts_override: ToastService = null

var _connected_character: Character = null
var _connected_inventory: Inventory = null
var _connected_wallet: Wallet = null

var _refresh_pending: bool = false
var _reset_in_progress: bool = false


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
			dict.get("registry", null) as ItemRegistry,
			dict.get("toasts", null) as ToastService
		)
		init(dict.get("character", null) as Character)
	else:
		init(null)


func set_services(
	dialogs_svc: DialogService,
	inventory: Inventory = null,
	registry: ItemRegistry = null,
	toasts_svc: ToastService = null
) -> void:
	_disconnect_domain_signals()
	_dialogs_override = dialogs_svc
	_inventory_override = inventory
	_registry_override = registry
	_toasts_override = toasts_svc
	_connect_domain_signals()
	if is_node_ready():
		_refresh_all()


func get_character() -> Character:
	return _character


func get_tree_reset_button() -> AurumButton:
	return _tree_reset_confirm_button


func get_hero_label() -> Label:
	return _tree_reset_hero_label


func get_points_label() -> Label:
	return _tree_reset_points_label


func get_spec_label() -> Label:
	return _tree_reset_spec_label


func get_runes_label() -> Label:
	return _tree_reset_runes_label


func get_frozen_note_label() -> Label:
	return _tree_reset_frozen_note_label


func get_cost_label() -> Label:
	return _tree_reset_cost_label


func get_hint_label() -> RichTextLabel:
	return _tree_reset_hint_label


func get_aurum_label() -> Label:
	return _aurum_label


func _ready() -> void:
	ButtonFeedback.attach(_tree_reset_confirm_button, "ui_click", HapticsService.Preset.WARNING)
	if not _tree_reset_confirm_button.pressed.is_connected(_on_tree_reset_pressed):
		_tree_reset_confirm_button.pressed.connect(_on_tree_reset_pressed)
	_connect_domain_signals()
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_domain_signals()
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

	_subtitle_label.text = tr("LIBRARY_TAB_SKILLTREE_RESET")
	_tree_reset_confirm_button.configure(tr("LIBRARY_TREE_RESET_BTN"), 0, false)

	var inv: Inventory = _resolve_inventory()
	var aurum_str: String = inv.wallet.format_aurum() if (inv != null and inv.wallet != null) else "0"
	_aurum_label.text = aurum_str
	if _aurum_group != null:
		_aurum_group.tooltip_text = "%s: %s" % [tr("INVENTORY_AURUM"), aurum_str]

	if _character == null:
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		_tree_reset_hero_label.text = ""
		_hero_level_label.text = ""
		_tree_reset_summary_card.visible = false
		_tree_reset_confirm_button.disabled = true
		return

	_hero_visuals.init(_character)
	var crest_tex: Texture2D = _resolve_crest_texture(_character)
	_class_crest_icon.texture = crest_tex
	_class_crest_icon.visible = (crest_tex != null)

	var cls_display: String = _character.job.get_display_name() if _character.job != null else _character.base_class_id.capitalize()
	var hero_name: String = _character.display_name if not _character.display_name.is_empty() else cls_display
	var lvl: int = _character.progression.level if _character.progression != null else 1
	_tree_reset_hero_label.text = hero_name
	_hero_level_label.text = "%s · %s%d" % [cls_display, tr("TEAM_LEVEL_PREFIX"), lvl]

	var reg: ItemRegistry = _resolve_registry()
	var preview: Dictionary = SkillTreeService.preview_tree_reset(_character, inv, reg)

	_tree_reset_summary_card.visible = true
	_tree_reset_points_label.text = tr("LIBRARY_TREE_RESET_POINTS_FMT") % [
		int(preview["spent_points"]),
		_character.get_total_skill_points(),
	]
	var spec_name: String = str(preview["specialization_name"])
	_tree_reset_spec_label.text = (
		tr("LIBRARY_TREE_RESET_SPEC_FMT") % spec_name
		if not spec_name.is_empty()
		else tr("LIBRARY_TREE_RESET_SPEC_NONE")
	)
	_tree_reset_runes_label.text = tr("LIBRARY_TREE_RESET_RUNES_FMT") % int(preview["socketed_rune_count"])
	_tree_reset_frozen_note_label.text = tr("LIBRARY_TREE_RESET_FROZEN_NOTE")
	_tree_reset_cost_prefix_label.text = tr("LIBRARY_COST_PREFIX")
	_tree_reset_cost_label.text = GameConfig.format_number(int(preview["aurum_cost"]))
	_tree_reset_confirm_button.configure(
		tr("LIBRARY_TREE_RESET_BTN"),
		int(preview["aurum_cost"]),
		not bool(preview["has_enough_aurum"])
	)

	var err_msg: String = str(preview["error_message"])
	_tree_reset_hint_label.visible = not bool(preview["can_reset"]) and not err_msg.is_empty()
	AurumTextFormatter.apply_to_rich_text(_tree_reset_hint_label, err_msg)
	_tree_reset_confirm_button.disabled = not bool(preview["can_reset"])


func _on_tree_reset_pressed() -> void:
	if _reset_in_progress or _character == null:
		return
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var dialogs_svc: DialogService = _resolve_dialogs()
	if inv == null or dialogs_svc == null:
		return

	var preview: Dictionary = SkillTreeService.preview_tree_reset(_character, inv, reg)
	if not bool(preview["can_reset"]):
		_show_warning_toast(str(preview["error_message"]))
		return

	var cls_display: String = _character.job.get_display_name() if _character.job != null else _character.base_class_id.capitalize()
	var hero_name: String = _character.display_name if not _character.display_name.is_empty() else cls_display
	var body_text: String = tr("LIBRARY_TREE_RESET_CONFIRM_BODY_FMT") % [
		hero_name,
		int(preview["spent_points"]),
		GameConfig.format_number(int(preview["aurum_cost"])),
	]
	if int(preview["socketed_rune_count"]) > 0:
		body_text += "\n" + (tr("LIBRARY_RESET_CONFIRM_RUNES_FMT") % int(preview["socketed_rune_count"]))

	_reset_in_progress = true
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
	if not is_instance_valid(self):
		return
	if not confirmed:
		_reset_in_progress = false
		return

	var res: DomainResult = SkillTreeService.try_reset_tree(_character, inv, reg)
	_reset_in_progress = false
	if res.is_failure():
		_show_warning_toast(res.error_message)
		_schedule_refresh()
		return

	var payload: Dictionary = res.value as Dictionary
	_show_success_toast(tr("TOAST_LIBRARY_TREE_RESET_DONE_FMT") % [
		hero_name,
		int(payload["refunded_points"]),
	])
	tree_reset_completed.emit(payload)

	var cur_dlg: DialogView = dialogs_svc.get_current_dialog()
	if cur_dlg != null and is_instance_valid(cur_dlg):
		var content_container: MarginContainer = cur_dlg.get_content_container()
		if content_container != null and content_container.get_child_count() > 0 and content_container.get_child(0) == self:
			dialogs_svc.close_with_result(payload)
			return
	_schedule_refresh()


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


func _disconnect_domain_signals() -> void:
	if _connected_character != null and is_instance_valid(_connected_character) and _connected_character.changed.is_connected(_on_domain_changed):
		_connected_character.changed.disconnect(_on_domain_changed)
	if _connected_inventory != null and is_instance_valid(_connected_inventory) and _connected_inventory.changed.is_connected(_on_domain_changed):
		_connected_inventory.changed.disconnect(_on_domain_changed)
	if _connected_wallet != null and is_instance_valid(_connected_wallet) and _connected_wallet.aurum_changed.is_connected(_on_wallet_changed):
		_connected_wallet.aurum_changed.disconnect(_on_wallet_changed)
	_connected_character = null
	_connected_inventory = null
	_connected_wallet = null


func _on_domain_changed() -> void:
	if is_node_ready():
		_schedule_refresh()


func _on_wallet_changed(_delta: int) -> void:
	if is_node_ready():
		_schedule_refresh()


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


func _resolve_registry() -> ItemRegistry:
	if _registry_override != null:
		return _registry_override
	return GameStateService.instance.get_registry() if GameStateService.instance != null else null


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
