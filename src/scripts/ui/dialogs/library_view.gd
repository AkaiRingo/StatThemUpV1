class_name LibraryView
extends PanelContainer

## Library building view with 4 bottom tabs:
## - Tab 0: Research (3-node feature unlock tree for Runes, Skill Reset, and Tree Reset)
## - Tab 1: Skill Reset (TeamView-styled 4-col hero grid opening LibrarySkillResetDialogView)
## - Tab 2: Rune Fusion (deterministic 3-to-1 Rune Fusion with batch support)
## - Tab 3: Tree Reset (TeamView-styled 4-col hero grid opening LibraryTreeResetDialogView)

const MEMBER_SCENE: PackedScene = preload("res://scenes/ui/components/member_view.tscn")
const SKILL_RESET_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_skill_reset_dialog_view.tscn")
const TREE_RESET_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_tree_reset_dialog_view.tscn")
const LIBRARY_NODE_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/library_node_detail_dialog_view.tscn")

const TAB_RESEARCH: int = 0
const TAB_SKILL_RESET: int = 1
const TAB_RUNE_FUSION: int = 2
const TAB_TREE_RESET: int = 3

const RESEARCH_CANVAS_WIDTH: float = 920.0
const RESEARCH_NODE_SIZE: float = 128.0
const RESEARCH_NODE_ICON_SIZE: float = 96.0
const RESEARCH_TOP_PAD: float = 24.0
const RESEARCH_ROW_STEP: float = 172.0
const RESEARCH_COL_CENTERS: Array[float] = [200.0, 460.0, 720.0]

const HINT_EXCLAMATION_TEX: Texture2D = preload("res://assets/icons/icon_hint_exclamation.png")
const RESEARCH_ANIM_ROW_DELAY: float = 0.08
const RESEARCH_ANIM_COL_STAGGER: float = 0.03
const RESEARCH_ANIM_FADE_DUR: float = 0.18
const RESEARCH_ANIM_SCALE_DUR: float = 0.24
const RESEARCH_ANIM_EDGE_DUR: float = 0.14
const RESEARCH_TICK_INTERVAL_SEC: float = 0.5

@onready var _mastery_pool_label: Label = %MasteryPoolLabel
@onready var _aurum_group: HBoxContainer = %AurumGroup
@onready var _aurum_label: Label = %AurumLabel
@onready var _tab_row: HBoxContainer = %TabRow
@onready var _research_tab_button: Button = %ResearchTabButton
@onready var _skill_reset_tab_button: Button = %SkillResetTabButton
@onready var _rune_fusion_tab_button: Button = %RuneFusionTabButton
@onready var _skill_tree_reset_tab_button: Button = %SkillTreeResetTabButton
@onready var _research_tab: VBoxContainer = %ResearchTab
@onready var _research_hint_label: Label = %ResearchHintLabel
@onready var _research_slots_section: PanelContainer = %ResearchSlotsSection
@onready var _research_slots_title_label: Label = %ResearchSlotsTitleLabel
@onready var _research_slots_list: VBoxContainer = %ResearchSlotsList
@onready var _research_tree_scroll: ScrollContainer = %ResearchTreeScroll
@onready var _research_tree_canvas: Control = %ResearchTreeCanvas
@onready var _research_edges_layer: Control = %ResearchEdgesLayer
@onready var _research_nodes_layer: Control = %ResearchNodesLayer
@onready var _skill_reset_tab: VBoxContainer = %SkillResetTab
@onready var _rune_fusion_tab: VBoxContainer = %RuneFusionTab
@onready var _skill_tree_reset_tab: VBoxContainer = %SkillTreeResetTab
@onready var _skill_reset_hint_label: Label = %SkillResetHintLabel
@onready var _skill_reset_members_scroll: ScrollContainer = %SkillResetMembersScroll
@onready var _skill_reset_members_container: GridContainer = %SkillResetMembersContainer
@onready var _skill_empty_label: Label = %SkillEmptyLabel
@onready var _rune_fusion_hint_label: Label = %RuneFusionHintLabel
@onready var _fusion_empty_label: Label = %FusionEmptyLabel
@onready var _fusion_scroll: ScrollContainer = %FusionScroll
@onready var _fusion_list: VBoxContainer = %FusionList
@onready var _tree_reset_hint_label: Label = %TreeResetHintLabel
@onready var _tree_reset_members_scroll: ScrollContainer = %TreeResetMembersScroll
@onready var _tree_reset_members_container: GridContainer = %TreeResetMembersContainer
@onready var _tree_reset_empty_label: Label = %TreeResetEmptyLabel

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

var _active_tab: int = TAB_RESEARCH
var _selected_research_node_id: String = ""
var _research_node_buttons: Dictionary = {}
var _research_button_callbacks: Array[Dictionary] = []
var _research_edge_segments: Array[Dictionary] = []
var _research_build_tween: Tween = null
var _pending_research_build_anim: bool = true
var _research_build_anim_scheduled: bool = false
var _research_unlock_fx: TreeUnlockFx = null
var _pending_research_unlock_fx: Dictionary = {}
var _fusion_counts: Dictionary = {}
var _fusion_card_nodes: Array[PanelContainer] = []
var _research_slot_cards: Array[PanelContainer] = []
var _research_slot_widgets: Array[Dictionary] = []
var _research_tick_accum: float = 0.0
var _clock_provider: Callable = Callable()
var _button_callbacks: Array[Dictionary] = []
var _refresh_pending: bool = false


func set_clock_provider(provider: Callable) -> void:
	_clock_provider = provider
	if is_node_ready():
		_refresh_research_slots()


func get_research_slot_cards() -> Array[PanelContainer]:
	return _research_slot_cards.duplicate()


func get_research_slots_title_label() -> Label:
	return _research_slots_title_label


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
	var prev_tab: int = _active_tab
	var target: int = clampi(tab_idx, TAB_RESEARCH, TAB_TREE_RESET)
	if not _is_tab_unlocked(target):
		target = TAB_RESEARCH
	_active_tab = target
	if _active_tab != TAB_RESEARCH:
		_pending_research_unlock_fx.clear()
		if _research_unlock_fx != null and is_instance_valid(_research_unlock_fx):
			_research_unlock_fx.clear()
	if is_node_ready():
		_sync_tabs()
		if prev_tab != TAB_RESEARCH and _active_tab == TAB_RESEARCH:
			_pending_research_build_anim = true
			_schedule_research_build_anim()


func select_research_node(node_id: String) -> void:
	if LibraryNodeDefinition.get_by_id(node_id) == null:
		return
	_selected_research_node_id = node_id
	if is_node_ready():
		_update_research_selection_borders()


func open_research_node_detail(node_id: String) -> DialogView:
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	if node == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var st_info: Dictionary = LibraryResearchService.get_node_status(acct, inv, node, _now_utc(), reg)
	var detail_view: LibraryNodeDetailDialogView = LIBRARY_NODE_DETAIL_SCENE.instantiate() as LibraryNodeDetailDialogView
	detail_view.init(node, st_info)
	var dialog_holder: Dictionary = {"dialog": null}
	detail_view.unlock_requested.connect(_on_research_node_unlock_requested.bind(dialog_holder))
	detail_view.claim_requested.connect(_on_research_node_claim_requested.bind(dialog_holder))
	detail_view.cancel_requested.connect(_on_research_node_cancel_requested.bind(dialog_holder))
	_selected_research_node_id = node.id
	_update_research_selection_borders()
	var dlg: DialogView = dialogs_svc.open(detail_view, false, _on_research_detail_closed.bind(node.id))
	dialog_holder["dialog"] = dlg
	return dlg


func get_active_tab() -> int:
	return _active_tab


func get_tab_row() -> HBoxContainer:
	return _tab_row


func get_research_tab_button() -> Button:
	return _research_tab_button


func get_skill_reset_tab_button() -> Button:
	return _skill_reset_tab_button


func get_rune_fusion_tab_button() -> Button:
	return _rune_fusion_tab_button


func get_skill_tree_reset_tab_button() -> Button:
	return _skill_tree_reset_tab_button


func get_research_node_button(node_id: String) -> Button:
	return _research_node_buttons.get(node_id, null) as Button


func get_research_unlock_fx() -> TreeUnlockFx:
	if (_research_unlock_fx == null or not is_instance_valid(_research_unlock_fx)) and _research_tree_canvas != null and is_instance_valid(_research_tree_canvas):
		_research_unlock_fx = TreeUnlockFx.ensure_on_canvas(_research_tree_canvas)
	return _research_unlock_fx


func get_skill_reset_hint_label() -> Label:
	return _skill_reset_hint_label


func get_rune_fusion_hint_label() -> Label:
	return _rune_fusion_hint_label


func get_tree_reset_hint_label() -> Label:
	return _tree_reset_hint_label


func get_skill_reset_member_views() -> Array[MemberView]:
	return _get_member_views(_skill_reset_members_container)


func get_tree_reset_member_views() -> Array[MemberView]:
	return _get_member_views(_tree_reset_members_container)


func get_fusion_card_nodes() -> Array[PanelContainer]:
	return _fusion_card_nodes.duplicate()


static func is_character_eligible_for_skill_reset(character: Character, mastery_pool: int = 0) -> bool:
	if character == null:
		return false
	var all_exp: Dictionary = character.get_all_skill_experience()
	for raw_sid: Variant in all_exp.keys():
		var sid: String = str(raw_sid).strip_edges()
		if not sid.is_empty() and int(all_exp[raw_sid]) > 0 and SkillDefinition.get_by_id(sid) != null:
			return true
	if mastery_pool > 0:
		var max_exp: int = SkillProgression.get_max_experience()
		for sk: SkillDefinition in character.get_skills():
			if sk != null and character.get_skill_experience(sk.id) < max_exp:
				return true
		for sk: SkillDefinition in character.get_unlocked_active_skills():
			if sk != null and character.get_skill_experience(sk.id) < max_exp:
				return true
	return false


static func is_character_eligible_for_tree_reset(character: Character) -> bool:
	return character != null and character.get_spent_skill_points() > 0


func open_skill_reset_for_character(character: Character) -> LibrarySkillResetDialogView:
	if character == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var dlg_view: LibrarySkillResetDialogView = SKILL_RESET_DIALOG_SCENE.instantiate() as LibrarySkillResetDialogView
	dlg_view.set_services(
		dialogs_svc,
		_resolve_inventory(),
		_resolve_account_state(),
		_resolve_registry(),
		_resolve_toasts()
	)
	dlg_view.init(character)
	dialogs_svc.open(dlg_view, false)
	return dlg_view


func open_tree_reset_for_character(character: Character) -> LibraryTreeResetDialogView:
	if character == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null
	var dlg_view: LibraryTreeResetDialogView = TREE_RESET_DIALOG_SCENE.instantiate() as LibraryTreeResetDialogView
	dlg_view.set_services(
		dialogs_svc,
		_resolve_inventory(),
		_resolve_registry(),
		_resolve_toasts()
	)
	dlg_view.init(character)
	dialogs_svc.open(dlg_view, false)
	return dlg_view


func _ready() -> void:
	ButtonFeedback.attach(_research_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_skill_reset_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_rune_fusion_tab_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_skill_tree_reset_tab_button, "ui_click", HapticsService.Preset.TAP)
	if not _research_tab_button.pressed.is_connected(_on_research_tab_pressed):
		_research_tab_button.pressed.connect(_on_research_tab_pressed)
	if not _skill_reset_tab_button.pressed.is_connected(_on_skill_reset_tab_pressed):
		_skill_reset_tab_button.pressed.connect(_on_skill_reset_tab_pressed)
	if not _rune_fusion_tab_button.pressed.is_connected(_on_rune_fusion_tab_pressed):
		_rune_fusion_tab_button.pressed.connect(_on_rune_fusion_tab_pressed)
	if not _skill_tree_reset_tab_button.pressed.is_connected(_on_skill_tree_reset_tab_pressed):
		_skill_tree_reset_tab_button.pressed.connect(_on_skill_tree_reset_tab_pressed)
	if not _research_edges_layer.draw.is_connected(_on_research_edges_draw):
		_research_edges_layer.draw.connect(_on_research_edges_draw)
	_connect_domain_signals()
	_research_unlock_fx = TreeUnlockFx.ensure_on_canvas(_research_tree_canvas)
	_refresh_all()
	_schedule_research_build_anim()


func _exit_tree() -> void:
	_kill_research_build_tween(true)
	if _research_unlock_fx != null and is_instance_valid(_research_unlock_fx):
		_research_unlock_fx.clear()
	_disconnect_domain_signals()
	_clear_dynamic_callbacks()
	_disconnect_member_views(_skill_reset_members_container, _on_skill_reset_member_clicked)
	_disconnect_member_views(_tree_reset_members_container, _on_tree_reset_member_clicked)
	if _research_tab_button != null and is_instance_valid(_research_tab_button) and _research_tab_button.pressed.is_connected(_on_research_tab_pressed):
		_research_tab_button.pressed.disconnect(_on_research_tab_pressed)
	if _skill_reset_tab_button != null and is_instance_valid(_skill_reset_tab_button) and _skill_reset_tab_button.pressed.is_connected(_on_skill_reset_tab_pressed):
		_skill_reset_tab_button.pressed.disconnect(_on_skill_reset_tab_pressed)
	if _rune_fusion_tab_button != null and is_instance_valid(_rune_fusion_tab_button) and _rune_fusion_tab_button.pressed.is_connected(_on_rune_fusion_tab_pressed):
		_rune_fusion_tab_button.pressed.disconnect(_on_rune_fusion_tab_pressed)
	if _skill_tree_reset_tab_button != null and is_instance_valid(_skill_tree_reset_tab_button) and _skill_tree_reset_tab_button.pressed.is_connected(_on_skill_tree_reset_tab_pressed):
		_skill_tree_reset_tab_button.pressed.disconnect(_on_skill_tree_reset_tab_pressed)
	if _research_edges_layer != null and is_instance_valid(_research_edges_layer) and _research_edges_layer.draw.is_connected(_on_research_edges_draw):
		_research_edges_layer.draw.disconnect(_on_research_edges_draw)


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
	_research_tab_button.text = tr("LIBRARY_TAB_RESEARCH")
	_skill_reset_tab_button.text = tr("LIBRARY_TAB_SKILL_RESET")
	_rune_fusion_tab_button.text = tr("LIBRARY_TAB_RUNE_FUSION")
	_skill_tree_reset_tab_button.text = tr("LIBRARY_TAB_SKILLTREE_RESET")
	_research_hint_label.text = tr("LIBRARY_RESEARCH_HINT")
	_skill_reset_hint_label.text = tr("LIBRARY_SKILL_RESET_CHOOSE_HERO")
	_rune_fusion_hint_label.text = tr("LIBRARY_RUNE_FUSION_HINT_FMT") % RuneFusionService.get_required_count()
	_tree_reset_hint_label.text = tr("LIBRARY_TREE_RESET_CHOOSE_HERO")
	_fusion_empty_label.text = tr("LIBRARY_FUSION_EMPTY")
	_refresh_resources()
	_clear_dynamic_callbacks()
	_refresh_research_tab()
	_rebuild_skill_reset_tab()
	_rebuild_rune_fusion_tab()
	_rebuild_skill_tree_reset_tab()
	_sync_tabs()
	if not _pending_research_unlock_fx.is_empty():
		var fx_payload: Dictionary = _pending_research_unlock_fx.duplicate(true)
		_pending_research_unlock_fx.clear()
		if _active_tab == TAB_RESEARCH:
			_pending_research_build_anim = false
			_kill_research_build_tween(true)
			_play_research_node_unlock_animation(fx_payload)


func _refresh_resources() -> void:
	var acct: AccountState = _resolve_account_state()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0
	_mastery_pool_label.text = tr("LIBRARY_MASTERY_POOL_FMT") % GameConfig.format_number(pool_val)

	var inv: Inventory = _resolve_inventory()
	var aurum_str: String = inv.wallet.format_aurum() if (inv != null and inv.wallet != null) else "0"
	_aurum_label.text = aurum_str
	if _aurum_group != null:
		_aurum_group.tooltip_text = "%s: %s" % [tr("INVENTORY_AURUM"), aurum_str]


func _is_tab_unlocked(tab_idx: int) -> bool:
	var acct: AccountState = _resolve_account_state()
	match tab_idx:
		TAB_SKILL_RESET:
			return LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_SKILL_RESET)
		TAB_RUNE_FUSION:
			return LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_RUNES)
		TAB_TREE_RESET:
			return LibraryFeatureService.is_feature_unlocked(acct, LibraryFeatureService.FEATURE_TREE_RESET)
		_:
			return true


func _sync_tabs() -> void:
	var skill_unlocked: bool = _is_tab_unlocked(TAB_SKILL_RESET)
	var rune_unlocked: bool = _is_tab_unlocked(TAB_RUNE_FUSION)
	var tree_unlocked: bool = _is_tab_unlocked(TAB_TREE_RESET)

	_skill_reset_tab_button.visible = skill_unlocked
	_rune_fusion_tab_button.visible = rune_unlocked
	_skill_tree_reset_tab_button.visible = tree_unlocked

	_skill_reset_tab_button.disabled = not skill_unlocked
	_rune_fusion_tab_button.disabled = not rune_unlocked
	_skill_tree_reset_tab_button.disabled = not tree_unlocked

	_skill_reset_tab_button.tooltip_text = "" if skill_unlocked else tr("LIBRARY_TAB_LOCKED_HINT")
	_rune_fusion_tab_button.tooltip_text = "" if rune_unlocked else tr("LIBRARY_TAB_LOCKED_HINT")
	_skill_tree_reset_tab_button.tooltip_text = "" if tree_unlocked else tr("LIBRARY_TAB_LOCKED_HINT")

	if not _is_tab_unlocked(_active_tab):
		_active_tab = TAB_RESEARCH

	var on_research: bool = (_active_tab == TAB_RESEARCH)
	var on_reset: bool = (_active_tab == TAB_SKILL_RESET)
	var on_fusion: bool = (_active_tab == TAB_RUNE_FUSION)
	var on_tree_reset: bool = (_active_tab == TAB_TREE_RESET)

	_research_tab.visible = on_research
	_skill_reset_tab.visible = on_reset
	_rune_fusion_tab.visible = on_fusion
	_skill_tree_reset_tab.visible = on_tree_reset

	_research_tab_button.theme_type_variation = &"AccentButton" if on_research else &""
	_skill_reset_tab_button.theme_type_variation = &"AccentButton" if on_reset else &""
	_rune_fusion_tab_button.theme_type_variation = &"AccentButton" if on_fusion else &""
	_skill_tree_reset_tab_button.theme_type_variation = &"AccentButton" if on_tree_reset else &""


func _process(delta: float) -> void:
	if _research_slot_widgets.is_empty() or _active_tab != TAB_RESEARCH or not visible:
		return
	_research_tick_accum += delta
	if _research_tick_accum < RESEARCH_TICK_INTERVAL_SEC:
		return
	_research_tick_accum = 0.0
	var now_ts: int = _now_utc()
	var any_flipped_ready: bool = false
	for widget: Dictionary in _research_slot_widgets:
		var was_ready: bool = bool(widget.get("was_ready", false))
		var entry: Dictionary = widget.get("entry", {}) as Dictionary
		var rem: int = LibraryResearchService.get_remaining_seconds(entry, now_ts)
		var is_ready: bool = (rem <= 0)
		if not was_ready and is_ready:
			any_flipped_ready = true
			continue
		var prog_bar: ProgressBar = widget.get("progress_bar", null) as ProgressBar
		if prog_bar != null and is_instance_valid(prog_bar):
			prog_bar.value = LibraryResearchService.get_progress_ratio(entry, now_ts) * 100.0
		var time_lbl: Label = widget.get("time_label", null) as Label
		if time_lbl != null and is_instance_valid(time_lbl):
			time_lbl.text = tr("LIBRARY_RESEARCH_READY_TAG") if is_ready else LibraryResearchNodeDefinition.format_duration(rem)
	if any_flipped_ready:
		_refresh_all()


func _refresh_research_tab() -> void:
	_kill_research_build_tween(true)
	if _research_unlock_fx != null and is_instance_valid(_research_unlock_fx):
		_research_unlock_fx.stop_control_tweens(true)
	_clear_research_buttons()
	_research_edge_segments.clear()
	_clear_container(_research_nodes_layer)
	_refresh_research_slots()

	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var now_ts: int = _now_utc()
	var nodes: Array[LibraryResearchNodeDefinition] = LibraryResearchTreeDefinition.all_nodes()
	if nodes.is_empty():
		return

	var max_row: int = 0
	for n: LibraryResearchNodeDefinition in nodes:
		if n.grid_row > max_row:
			max_row = n.grid_row
	var canvas_h: float = RESEARCH_TOP_PAD + float(max_row) * RESEARCH_ROW_STEP + RESEARCH_NODE_SIZE + 32.0
	_research_tree_canvas.custom_minimum_size = Vector2(RESEARCH_CANVAS_WIDTH, canvas_h)

	var centers: Dictionary = {}
	var rows_by_id: Dictionary = {}
	var states: Dictionary = {}
	for n: LibraryResearchNodeDefinition in nodes:
		var rect: Rect2 = _compute_research_node_rect(n)
		centers[n.id] = rect.get_center()
		rows_by_id[n.id] = n.grid_row
		states[n.id] = LibraryResearchService.get_node_status(acct, inv, n, now_ts, reg)

	for n: LibraryResearchNodeDefinition in nodes:
		var tgt_center: Vector2 = centers[n.id] as Vector2
		var st_info: Dictionary = states[n.id] as Dictionary
		var n_state: int = int(st_info["state"])
		for prereq_id: String in n.prerequisite_node_ids:
			if not centers.has(prereq_id):
				continue
			var src_center: Vector2 = centers[prereq_id] as Vector2
			var edge_col: Color = Color(0.32, 0.36, 0.46, 0.72)
			if n_state == LibraryResearchService.NodeState.COMPLETED:
				edge_col = Color(0.95, 0.78, 0.30, 0.95)
			elif n_state == LibraryResearchService.NodeState.READY_TO_CLAIM:
				edge_col = Color(0.42, 0.96, 0.56, 0.96)
			elif n_state == LibraryResearchService.NodeState.IN_PROGRESS:
				edge_col = Color(0.98, 0.72, 0.28, 0.94)
			elif n_state == LibraryResearchService.NodeState.AVAILABLE:
				edge_col = Color(0.42, 0.84, 1.0, 0.92)
			_research_edge_segments.append({
				"from": src_center,
				"to": tgt_center,
				"color": edge_col,
				"progress": 1.0,
				"src_row": int(rows_by_id.get(prereq_id, 0)),
				"tgt_row": n.grid_row,
			})

	for n: LibraryResearchNodeDefinition in nodes:
		var rect: Rect2 = _compute_research_node_rect(n)
		var st_info: Dictionary = states[n.id] as Dictionary
		var n_state: int = int(st_info["state"])
		var btn: Button = _build_research_node_button(n, n_state, rect)
		_research_nodes_layer.add_child(btn)
		_research_node_buttons[n.id] = btn

	_research_edges_layer.queue_redraw()


func _refresh_research_slots() -> void:
	_clear_container(_research_slots_list)
	_research_slot_cards.clear()
	_research_slot_widgets.clear()
	if _research_slots_section == null:
		return

	var acct: AccountState = _resolve_account_state()
	var st: LibraryResearchState = acct.research_state if acct != null else null
	var active_indices: Array[int] = st.get_active_slot_indices() if st != null else []
	var max_slots: int = LibraryResearchService.get_max_concurrent_slots(acct)
	_research_slots_title_label.text = tr("LIBRARY_RESEARCH_SLOTS_FMT") % [active_indices.size(), max_slots]

	if active_indices.is_empty():
		var idle_lbl: Label = Label.new()
		idle_lbl.name = "IdleSlotsLabel"
		idle_lbl.text = tr("LIBRARY_RESEARCH_SLOTS_IDLE")
		idle_lbl.add_theme_color_override(&"font_color", Color(0.68, 0.72, 0.80, 1.0))
		_research_slots_list.add_child(idle_lbl)
		return

	var now_ts: int = _now_utc()
	for slot_idx: int in active_indices:
		var entry: Dictionary = st.get_active_slot(slot_idx)
		var node_id: String = str(entry.get("node_id", ""))
		var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
		var remaining: int = LibraryResearchService.get_remaining_seconds(entry, now_ts)
		var is_ready: bool = (remaining <= 0)
		var ratio: float = LibraryResearchService.get_progress_ratio(entry, now_ts)

		var card: PanelContainer = PanelContainer.new()
		card.name = "ResearchSlotCard_%d" % slot_idx
		var card_style: StyleBoxFlat = StyleBoxFlat.new()
		card_style.bg_color = Color(0.11, 0.22, 0.16, 0.96) if is_ready else Color(0.14, 0.16, 0.22, 0.96)
		card_style.border_color = Color(0.42, 0.96, 0.56, 0.95) if is_ready else Color(0.96, 0.74, 0.30, 0.92)
		card_style.set_border_width_all(2)
		card_style.set_corner_radius_all(8)
		card.add_theme_stylebox_override(&"panel", card_style)

		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override(&"margin_left", 10)
		margin.add_theme_constant_override(&"margin_top", 8)
		margin.add_theme_constant_override(&"margin_right", 10)
		margin.add_theme_constant_override(&"margin_bottom", 8)
		card.add_child(margin)

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 10)
		margin.add_child(hbox)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.texture = node.get_icon_texture() if node != null else null
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.custom_minimum_size = Vector2(48.0, 48.0)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(icon_rect)

		var mid_vbox: VBoxContainer = VBoxContainer.new()
		mid_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_vbox.add_theme_constant_override(&"separation", 4)
		hbox.add_child(mid_vbox)

		var top_line: HBoxContainer = HBoxContainer.new()
		mid_vbox.add_child(top_line)

		var name_lbl: Label = Label.new()
		name_lbl.name = "SlotNodeNameLabel"
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.text = node.get_localized_name() if node != null else node_id
		top_line.add_child(name_lbl)

		var time_lbl: Label = Label.new()
		time_lbl.name = "SlotTimeLabel"
		time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		time_lbl.text = tr("LIBRARY_RESEARCH_READY_TAG") if is_ready else LibraryResearchNodeDefinition.format_duration(remaining)
		time_lbl.add_theme_color_override(
			&"font_color",
			Color(0.42, 0.96, 0.56, 1.0) if is_ready else Color(0.98, 0.84, 0.38, 1.0)
		)
		top_line.add_child(time_lbl)

		var bar: ProgressBar = ProgressBar.new()
		bar.name = "SlotProgressBar"
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 12.0)
		bar.max_value = 100.0
		bar.value = ratio * 100.0
		mid_vbox.add_child(bar)

		var action_btn: Button = Button.new()
		action_btn.name = "ClaimButton" if is_ready else "CancelButton"
		action_btn.focus_mode = Control.FOCUS_NONE
		action_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_ready:
			action_btn.text = tr("LIBRARY_RESEARCH_CLAIM_BTN")
			action_btn.theme_type_variation = &"AccentButton"
			var claim_cb: Callable = _on_slot_claim_pressed.bind(slot_idx, node_id)
			ButtonFeedback.attach(action_btn, "ui_click", HapticsService.Preset.CONFIRM)
			action_btn.pressed.connect(claim_cb)
			_button_callbacks.append({"button": action_btn, "callback": claim_cb})
		else:
			action_btn.text = tr("LIBRARY_RESEARCH_CANCEL_BTN")
			var cancel_cb: Callable = _on_slot_cancel_pressed.bind(slot_idx, node_id)
			ButtonFeedback.attach(action_btn, "ui_click", HapticsService.Preset.TAP)
			action_btn.pressed.connect(cancel_cb)
			_button_callbacks.append({"button": action_btn, "callback": cancel_cb})
		hbox.add_child(action_btn)

		_research_slots_list.add_child(card)
		_research_slot_cards.append(card)
		_research_slot_widgets.append({
			"slot_index": slot_idx,
			"entry": entry,
			"was_ready": is_ready,
			"progress_bar": bar,
			"time_label": time_lbl,
		})


func _make_research_node_style(n_state: int, is_selected: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(10)
	var border_w: int = 5 if is_selected else (4 if n_state != LibraryResearchService.NodeState.LOCKED else 3)
	style.set_border_width_all(border_w)
	match n_state:
		LibraryResearchService.NodeState.COMPLETED:
			style.bg_color = Color(0.22, 0.19, 0.10, 0.98)
			style.border_color = Color(1.0, 0.92, 0.56, 1.0) if is_selected else Color(0.92, 0.74, 0.28, 0.95)
		LibraryResearchService.NodeState.READY_TO_CLAIM:
			style.bg_color = Color(0.10, 0.24, 0.15, 0.98)
			style.border_color = Color(0.76, 1.0, 0.82, 1.0) if is_selected else Color(0.40, 0.96, 0.56, 0.98)
		LibraryResearchService.NodeState.IN_PROGRESS:
			style.bg_color = Color(0.24, 0.18, 0.10, 0.98)
			style.border_color = Color(1.0, 0.88, 0.52, 1.0) if is_selected else Color(0.96, 0.70, 0.24, 0.98)
		LibraryResearchService.NodeState.AVAILABLE:
			style.bg_color = Color(0.10, 0.20, 0.28, 0.98)
			style.border_color = Color(0.84, 0.98, 1.0, 1.0) if is_selected else Color(0.38, 0.82, 0.98, 0.98)
		_:
			style.bg_color = Color(0.11, 0.12, 0.17, 0.94)
			style.border_color = Color(0.68, 0.76, 0.92, 0.95) if is_selected else Color(0.30, 0.34, 0.44, 0.86)
	return style


func _update_research_selection_borders() -> void:
	for nid: Variant in _research_node_buttons.keys():
		var btn: Button = _research_node_buttons[nid] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var n_state: int = int(btn.get_meta("node_state", LibraryResearchService.NodeState.LOCKED))
		var style: StyleBoxFlat = _make_research_node_style(n_state, str(nid) == _selected_research_node_id)
		btn.add_theme_stylebox_override(&"normal", style)
		btn.add_theme_stylebox_override(&"hover", style)
		btn.add_theme_stylebox_override(&"pressed", style)
		btn.add_theme_stylebox_override(&"focus", style)


func _build_research_node_button(
	node: LibraryResearchNodeDefinition,
	n_state: int,
	rect: Rect2
) -> Button:
	var btn: Button = Button.new()
	btn.name = "ResearchNode_%s" % node.id
	btn.position = rect.position
	btn.size = rect.size
	btn.custom_minimum_size = rect.size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.text = ""
	btn.tooltip_text = node.get_localized_name()
	btn.set_meta("node_state", n_state)
	btn.set_meta("grid_row", node.grid_row)
	btn.set_meta("grid_col", node.grid_col)

	var style: StyleBoxFlat = _make_research_node_style(n_state, node.id == _selected_research_node_id)
	btn.add_theme_stylebox_override(&"normal", style)
	btn.add_theme_stylebox_override(&"hover", style)
	btn.add_theme_stylebox_override(&"pressed", style)
	btn.add_theme_stylebox_override(&"focus", style)

	var icon_offset: float = (RESEARCH_NODE_SIZE - RESEARCH_NODE_ICON_SIZE) * 0.5
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = "NodeIcon"
	icon_rect.texture = node.get_icon_texture()
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.position = Vector2(icon_offset, icon_offset)
	icon_rect.size = Vector2(RESEARCH_NODE_ICON_SIZE, RESEARCH_NODE_ICON_SIZE)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if n_state == LibraryResearchService.NodeState.LOCKED:
		icon_rect.modulate = Color(0.58, 0.60, 0.68, 0.82)
	btn.add_child(icon_rect)

	if n_state == LibraryResearchService.NodeState.READY_TO_CLAIM:
		var badge: TextureRect = TextureRect.new()
		badge.name = "ReadyBadgeIcon"
		badge.texture = HINT_EXCLAMATION_TEX
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.position = Vector2(RESEARCH_NODE_SIZE - 34.0, -6.0)
		badge.size = Vector2(38.0, 38.0)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(badge)

	ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
	var cb: Callable = _on_research_node_pressed.bind(node.id)
	btn.pressed.connect(cb)
	_research_button_callbacks.append({"button": btn, "callback": cb})
	return btn


func _compute_research_node_rect(node: LibraryResearchNodeDefinition) -> Rect2:
	var col_idx: int = clampi(node.grid_col, 0, RESEARCH_COL_CENTERS.size() - 1)
	var x: float = RESEARCH_COL_CENTERS[col_idx] - RESEARCH_NODE_SIZE * 0.5
	var y: float = RESEARCH_TOP_PAD + float(node.grid_row) * RESEARCH_ROW_STEP
	return Rect2(x, y, RESEARCH_NODE_SIZE, RESEARCH_NODE_SIZE)


func _schedule_research_build_anim() -> void:
	if not _pending_research_build_anim or _research_build_anim_scheduled or not is_inside_tree():
		return
	_research_build_anim_scheduled = true
	call_deferred("_run_pending_research_build_anim")


func _run_pending_research_build_anim() -> void:
	_research_build_anim_scheduled = false
	if not is_node_ready() or not is_instance_valid(self):
		return
	if not _pending_research_build_anim or _active_tab != TAB_RESEARCH:
		return
	_pending_research_build_anim = false
	_play_research_build_animation()


func _kill_research_build_tween(restore_final: bool) -> void:
	if _research_build_tween != null:
		if _research_build_tween.is_valid():
			_research_build_tween.kill()
		_research_build_tween = null
	if restore_final:
		for raw_btn: Variant in _research_node_buttons.values():
			var btn: Button = raw_btn as Button
			if btn != null and is_instance_valid(btn):
				btn.scale = Vector2.ONE
				btn.modulate.a = 1.0
		for i: int in range(_research_edge_segments.size()):
			_research_edge_segments[i]["progress"] = 1.0
		if _research_edges_layer != null and is_instance_valid(_research_edges_layer):
			_research_edges_layer.queue_redraw()


func _play_research_build_animation() -> void:
	_kill_research_build_tween(true)
	if _research_node_buttons.is_empty():
		return
	for raw_btn: Variant in _research_node_buttons.values():
		var btn: Button = raw_btn as Button
		if btn == null or not is_instance_valid(btn):
			continue
		btn.pivot_offset = btn.size * 0.5
		btn.scale = Vector2(0.72, 0.72)
		btn.modulate.a = 0.0
	for i: int in range(_research_edge_segments.size()):
		_research_edge_segments[i]["progress"] = 0.0
	_research_edges_layer.queue_redraw()

	_research_build_tween = create_tween()
	_research_build_tween.set_parallel(true)
	for raw_btn: Variant in _research_node_buttons.values():
		var btn: Button = raw_btn as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var r_idx: float = float(btn.get_meta("grid_row", 0))
		var c_idx: float = float(btn.get_meta("grid_col", 0))
		var delay_s: float = r_idx * RESEARCH_ANIM_ROW_DELAY + c_idx * RESEARCH_ANIM_COL_STAGGER
		_research_build_tween.tween_property(btn, ^"modulate:a", 1.0, RESEARCH_ANIM_FADE_DUR).set_delay(delay_s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_research_build_tween.tween_property(btn, ^"scale", Vector2.ONE, RESEARCH_ANIM_SCALE_DUR).set_delay(delay_s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	for i: int in range(_research_edge_segments.size()):
		var tgt_row: float = float(_research_edge_segments[i].get("tgt_row", 1))
		var edge_delay: float = maxf(0.0, tgt_row * RESEARCH_ANIM_ROW_DELAY - 0.04)
		_research_build_tween.tween_method(_set_research_edge_progress.bind(i), 0.0, 1.0, RESEARCH_ANIM_EDGE_DUR).set_delay(edge_delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_research_edge_progress(progress: float, edge_idx: int) -> void:
	if edge_idx < 0 or edge_idx >= _research_edge_segments.size():
		return
	_research_edge_segments[edge_idx]["progress"] = clampf(progress, 0.0, 1.0)
	if _research_edges_layer != null and is_instance_valid(_research_edges_layer):
		_research_edges_layer.queue_redraw()


func _clear_research_buttons() -> void:
	for entry: Dictionary in _research_button_callbacks:
		var raw_btn: Variant = entry.get("button", null)
		if raw_btn == null or not is_instance_valid(raw_btn):
			continue
		var btn: Button = raw_btn as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_research_button_callbacks.clear()
	_research_node_buttons.clear()


func _on_research_edges_draw() -> void:
	for seg: Dictionary in _research_edge_segments:
		var progress: float = float(seg.get("progress", 1.0))
		if progress <= 0.001:
			continue
		var from_pt: Vector2 = seg["from"] as Vector2
		var to_pt: Vector2 = seg["to"] as Vector2
		var col: Color = seg["color"] as Color
		_research_edges_layer.draw_line(from_pt, from_pt.lerp(to_pt, progress), col, 6.0, true)


func _on_research_node_pressed(node_id: String) -> void:
	open_research_node_detail(node_id)


func _on_research_detail_closed(node_id: String) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if _selected_research_node_id == node_id:
		_selected_research_node_id = ""
		_update_research_selection_borders()


func _on_research_node_unlock_requested(node_id: String, dialog_holder: Dictionary) -> void:
	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	if acct == null or node == null:
		return
	var snapshot: Dictionary = _capture_research_unlock_snapshot(node)
	var res: DomainResult = LibraryResearchService.try_start_research(acct, inv, reg, node.id, _now_utc())
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var payload: Dictionary = res.value as Dictionary
	if bool(payload.get("instant", true)):
		LibraryResearchService.sync_inventory_capacity(inv, acct)
		_queue_research_unlock_fx(node, snapshot)
		_show_success_toast(tr("TOAST_LIBRARY_NODE_UNLOCKED_FMT") % node.get_localized_name())
	else:
		_show_success_toast(tr("TOAST_LIBRARY_RESEARCH_STARTED_FMT") % node.get_localized_name())
	_schedule_refresh()

	var dialogs_svc: DialogService = _resolve_dialogs()
	var detail_dlg: DialogView = dialog_holder.get("dialog", null) as DialogView
	if dialogs_svc != null and detail_dlg != null and is_instance_valid(detail_dlg) and dialogs_svc.get_current_dialog() == detail_dlg:
		dialogs_svc.close_current()


func _on_research_node_claim_requested(node_id: String, slot_index: int, dialog_holder: Dictionary) -> void:
	var ok: bool = _claim_research_slot(slot_index, node_id)
	if not ok:
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	var detail_dlg: DialogView = dialog_holder.get("dialog", null) as DialogView
	if dialogs_svc != null and detail_dlg != null and is_instance_valid(detail_dlg) and dialogs_svc.get_current_dialog() == detail_dlg:
		dialogs_svc.close_current()


func _on_research_node_cancel_requested(node_id: String, slot_index: int, dialog_holder: Dictionary) -> void:
	var ok: bool = await _confirm_and_cancel_research_slot(slot_index, node_id)
	if not ok or not is_instance_valid(self):
		return
	var dialogs_svc: DialogService = _resolve_dialogs()
	var detail_dlg: DialogView = dialog_holder.get("dialog", null) as DialogView
	if dialogs_svc != null and detail_dlg != null and is_instance_valid(detail_dlg) and dialogs_svc.get_current_dialog() == detail_dlg:
		dialogs_svc.close_current()


func _on_slot_claim_pressed(slot_index: int, node_id: String) -> void:
	_claim_research_slot(slot_index, node_id)


func _on_slot_cancel_pressed(slot_index: int, node_id: String) -> void:
	_confirm_and_cancel_research_slot(slot_index, node_id)


func _claim_research_slot(slot_index: int, node_id: String) -> bool:
	var acct: AccountState = _resolve_account_state()
	if acct == null:
		return false
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	var snapshot: Dictionary = _capture_research_unlock_snapshot(node)
	var res: DomainResult = LibraryResearchService.try_claim_research(acct, slot_index, _now_utc())
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return false
	var label_name: String = node.get_localized_name() if node != null else node_id
	LibraryResearchService.sync_inventory_capacity(_resolve_inventory(), acct)
	_queue_research_unlock_fx(node, snapshot)
	_show_success_toast(tr("TOAST_LIBRARY_RESEARCH_CLAIMED_FMT") % label_name)
	_schedule_refresh()
	return true


func _capture_research_unlock_snapshot(node: LibraryResearchNodeDefinition) -> Dictionary:
	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var now_ts: int = _now_utc()

	var incoming_from_ids: Array[String] = []
	if node != null:
		for prereq_id: String in node.prerequisite_node_ids:
			if LibraryResearchService.is_node_completed(acct, prereq_id):
				incoming_from_ids.append(prereq_id)

	var pre_available: Dictionary = {}
	for candidate: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		var st_info: Dictionary = LibraryResearchService.get_node_status(acct, inv, candidate, now_ts, reg)
		if int(st_info["state"]) == LibraryResearchService.NodeState.AVAILABLE:
			pre_available[candidate.id] = true

	var pre_tabs: Dictionary = {
		TAB_SKILL_RESET: _is_tab_unlocked(TAB_SKILL_RESET),
		TAB_RUNE_FUSION: _is_tab_unlocked(TAB_RUNE_FUSION),
		TAB_TREE_RESET: _is_tab_unlocked(TAB_TREE_RESET),
	}
	return {
		"incoming_from_ids": incoming_from_ids,
		"pre_available": pre_available,
		"pre_tabs": pre_tabs,
	}


func _queue_research_unlock_fx(node: LibraryResearchNodeDefinition, snapshot: Dictionary) -> void:
	if node == null:
		return
	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var now_ts: int = _now_utc()

	var pre_available: Dictionary = snapshot.get("pre_available", {}) as Dictionary
	var newly_available_ids: Array[String] = []
	for candidate: LibraryResearchNodeDefinition in LibraryResearchTreeDefinition.all_nodes():
		if candidate.id == node.id:
			continue
		if not candidate.prerequisite_node_ids.has(node.id) or pre_available.has(candidate.id):
			continue
		var after_info: Dictionary = LibraryResearchService.get_node_status(acct, inv, candidate, now_ts, reg)
		if int(after_info["state"]) == LibraryResearchService.NodeState.AVAILABLE:
			newly_available_ids.append(candidate.id)

	var pre_tabs: Dictionary = snapshot.get("pre_tabs", {}) as Dictionary
	var newly_unlocked_tabs: Array[int] = []
	for tab_idx: int in [TAB_SKILL_RESET, TAB_RUNE_FUSION, TAB_TREE_RESET]:
		if not bool(pre_tabs.get(tab_idx, false)) and _is_tab_unlocked(tab_idx):
			newly_unlocked_tabs.append(tab_idx)

	var is_milestone: bool = (
		not newly_unlocked_tabs.is_empty()
		or node.unlock_kind == LibraryResearchNodeDefinition.UnlockKind.FEATURE
		or node.unlock_kind == LibraryResearchNodeDefinition.UnlockKind.CRAFTING_RECIPE
	)
	_pending_research_unlock_fx = {
		"node_id": node.id,
		"incoming_from_ids": snapshot.get("incoming_from_ids", [] as Array[String]),
		"newly_available_ids": newly_available_ids,
		"newly_unlocked_tabs": newly_unlocked_tabs,
		"milestone": is_milestone,
	}


func _play_research_node_unlock_animation(fx_payload: Dictionary) -> void:
	var node_id: String = str(fx_payload.get("node_id", ""))
	var node_def: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	if node_def == null:
		return
	_research_unlock_fx = TreeUnlockFx.ensure_on_canvas(_research_tree_canvas)
	if _research_unlock_fx == null:
		return

	var unlocked_btn: Button = _research_node_buttons.get(node_id, null) as Button
	var node_rect: Rect2 = _compute_research_node_rect(node_def)

	if _research_tree_scroll != null and is_instance_valid(_research_tree_scroll):
		var view_h: float = _research_tree_scroll.size.y
		if view_h > 0.0:
			var cur_y: float = float(_research_tree_scroll.scroll_vertical)
			if node_rect.position.y < cur_y or node_rect.end.y > cur_y + view_h:
				var max_scroll: float = maxf(0.0, _research_tree_canvas.custom_minimum_size.y - view_h)
				var target_y: float = clampf(node_rect.get_center().y - view_h * 0.5, 0.0, max_scroll)
				var scroll_tw: Tween = create_tween()
				scroll_tw.tween_property(_research_tree_scroll, ^"scroll_vertical", int(round(target_y)), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var incoming_pts: Array[Vector2] = []
	var raw_incoming: Variant = fx_payload.get("incoming_from_ids", [])
	if raw_incoming is Array:
		for raw_pid: Variant in raw_incoming as Array:
			var p_def: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(str(raw_pid))
			if p_def != null:
				incoming_pts.append(_compute_research_node_rect(p_def).get_center())

	var outgoing_targets: Array[Dictionary] = []
	var raw_outgoing: Variant = fx_payload.get("newly_available_ids", [])
	if raw_outgoing is Array:
		for raw_cid: Variant in raw_outgoing as Array:
			var cid: String = str(raw_cid)
			var c_def: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(cid)
			if c_def == null:
				continue
			outgoing_targets.append({
				"button": _research_node_buttons.get(cid, null) as Control,
				"rect": _compute_research_node_rect(c_def),
			})

	var highlight_controls: Array[Control] = []
	var raw_tabs: Variant = fx_payload.get("newly_unlocked_tabs", [])
	if raw_tabs is Array:
		for raw_tab: Variant in raw_tabs as Array:
			var tab_idx: int = int(raw_tab)
			var tab_btn: Button = null
			match tab_idx:
				TAB_SKILL_RESET:
					tab_btn = _skill_reset_tab_button
				TAB_RUNE_FUSION:
					tab_btn = _rune_fusion_tab_button
				TAB_TREE_RESET:
					tab_btn = _skill_tree_reset_tab_button
			if tab_btn != null and is_instance_valid(tab_btn) and tab_btn.visible:
				highlight_controls.append(tab_btn)

	_research_unlock_fx.play_unlock(
		unlocked_btn,
		node_rect,
		incoming_pts,
		outgoing_targets,
		bool(fx_payload.get("milestone", false)),
		TreeUnlockFx.GOLD_PRIMARY,
		highlight_controls
	)


func _confirm_and_cancel_research_slot(slot_index: int, node_id: String) -> bool:
	var acct: AccountState = _resolve_account_state()
	var inv: Inventory = _resolve_inventory()
	var reg: ItemRegistry = _resolve_registry()
	var dialogs_svc: DialogService = _resolve_dialogs()
	if acct == null or dialogs_svc == null:
		return false
	var node: LibraryResearchNodeDefinition = LibraryResearchTreeDefinition.get_by_id(node_id)
	var label_name: String = node.get_localized_name() if node != null else node_id
	var refund_preview: Dictionary = LibraryResearchService.preview_cancel_refund(acct, slot_index, inv, reg)
	if not bool(refund_preview.get("valid", false)):
		return false
	var pct: int = int(round(float(refund_preview.get("ratio", 0.0)) * 100.0))
	var aurum_refund: int = int(refund_preview.get("aurum_refund", 0))
	var body_text: String = tr("LIBRARY_RESEARCH_CANCEL_CONFIRM_BODY_FMT") % [
		label_name,
		pct,
		GameConfig.format_number(aurum_refund),
	]
	var accepted: bool = await dialogs_svc.confirm(
		tr("LIBRARY_RESEARCH_CANCEL_CONFIRM_TITLE"),
		body_text,
		tr("LIBRARY_RESEARCH_CANCEL_BTN"),
		tr("BTN_BACK")
	)
	if not accepted or not is_instance_valid(self):
		return false
	var cancel_res: DomainResult = LibraryResearchService.try_cancel_research(acct, inv, reg, slot_index)
	if cancel_res.is_failure():
		_show_warning_toast(cancel_res.error_message)
		return false
	_show_success_toast(tr("TOAST_LIBRARY_RESEARCH_CANCELLED_FMT") % [label_name, pct])
	_schedule_refresh()
	return true


func _now_utc() -> int:
	if _clock_provider.is_valid():
		return int(_clock_provider.call())
	return int(Time.get_unix_time_from_system())


func _rebuild_skill_reset_tab() -> void:
	var acct: AccountState = _resolve_account_state()
	var pool_val: int = acct.mastery_exp_pool if acct != null else 0
	_populate_character_grid(
		_skill_reset_members_container,
		_skill_reset_members_scroll,
		_skill_empty_label,
		_on_skill_reset_member_clicked,
		is_character_eligible_for_skill_reset.bind(pool_val),
		tr("LIBRARY_SKILL_RESET_EMPTY")
	)


func _rebuild_skill_tree_reset_tab() -> void:
	_populate_character_grid(
		_tree_reset_members_container,
		_tree_reset_members_scroll,
		_tree_reset_empty_label,
		_on_tree_reset_member_clicked,
		is_character_eligible_for_tree_reset,
		tr("LIBRARY_TREE_RESET_EMPTY")
	)


func _populate_character_grid(
	container: GridContainer,
	scroll: ScrollContainer,
	empty_label: Label,
	click_handler: Callable,
	filter_predicate: Callable = Callable(),
	filtered_empty_text: String = ""
) -> void:
	_disconnect_member_views(container, click_handler)
	_clear_container(container)

	var team: Team = _resolve_team()
	var total_heroes: int = 0
	var members: Array[Member] = []
	if team != null:
		for m: Member in team.members:
			if m != null and m.character != null:
				total_heroes += 1
				if not filter_predicate.is_valid() or bool(filter_predicate.call(m.character)):
					members.append(m)

	members.sort_custom(
		func(a: Member, b: Member) -> bool:
			if a.is_active != b.is_active:
				return a.is_active
			var a_rarity: int = int(a.character.get_rarity_type())
			var b_rarity: int = int(b.character.get_rarity_type())
			if a_rarity != b_rarity:
				return a_rarity > b_rarity
			return a.character.display_name.nocasecmp_to(b.character.display_name) < 0
	)

	for member: Member in members:
		var view: MemberView = MEMBER_SCENE.instantiate() as MemberView
		view.set_hints_enabled(false)
		view.init(member)
		view.clicked.connect(click_handler)
		container.add_child(view)

	if total_heroes > 0 and not filtered_empty_text.is_empty():
		empty_label.text = filtered_empty_text
	else:
		empty_label.text = tr("LIBRARY_NO_CHARACTERS")
	scroll.visible = not members.is_empty()
	empty_label.visible = members.is_empty()


func _get_member_views(container: GridContainer) -> Array[MemberView]:
	var views: Array[MemberView] = []
	if container == null:
		return views
	for child: Node in container.get_children():
		if child is MemberView:
			views.append(child as MemberView)
	return views


func _disconnect_member_views(container: GridContainer, click_handler: Callable) -> void:
	if container == null or not is_instance_valid(container):
		return
	for child: Node in container.get_children():
		if child is MemberView:
			var mv: MemberView = child as MemberView
			if mv.clicked.is_connected(click_handler):
				mv.clicked.disconnect(click_handler)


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
	minus_btn.theme_type_variation = &"CompactButton"
	minus_btn.text = "-"
	minus_btn.custom_minimum_size = Vector2(64.0, 0.0)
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
	plus_btn.theme_type_variation = &"CompactButton"
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(64.0, 0.0)
	plus_btn.focus_mode = Control.FOCUS_NONE
	plus_btn.disabled = (max_fusions <= 0 or chosen_count >= max_fusions)
	ButtonFeedback.attach(plus_btn, "ui_click", HapticsService.Preset.TAP)
	var plus_cb: Callable = _on_fusion_count_delta.bind(key, 1, max_fusions)
	plus_btn.pressed.connect(plus_cb)
	_button_callbacks.append({"button": plus_btn, "callback": plus_cb})
	ctrl_row.add_child(plus_btn)

	var max_btn: Button = Button.new()
	max_btn.name = "MaxButton"
	max_btn.theme_type_variation = &"CompactButton"
	max_btn.text = tr("LIBRARY_FUSION_MAX")
	max_btn.custom_minimum_size = Vector2(88.0, 0.0)
	max_btn.focus_mode = Control.FOCUS_NONE
	var max_affordable: int = int(group["max_affordable_fusions"])
	var target_max: int = maxi(1, max_affordable if max_affordable > 0 else max_fusions)
	max_btn.disabled = (max_fusions <= 0 or chosen_count == target_max)
	ButtonFeedback.attach(max_btn, "ui_click", HapticsService.Preset.TAP)
	var max_cb: Callable = _on_fusion_max_pressed.bind(key, target_max)
	max_btn.pressed.connect(max_cb)
	_button_callbacks.append({"button": max_btn, "callback": max_cb})
	ctrl_row.add_child(max_btn)

	var fuse_btn: AurumButton = AurumButton.new()
	fuse_btn.name = "FuseButton"
	fuse_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuse_btn.focus_mode = Control.FOCUS_NONE
	fuse_btn.theme_type_variation = &"AccentButton"
	fuse_btn.configure(
		tr("LIBRARY_FUSION_ACTION_BTN"),
		int(preview["total_aurum_cost"]),
		not bool(preview["has_enough_aurum"])
	)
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
		var warn_lbl: RichTextLabel = AurumTextFormatter.create_rich_text_label("FusionHintLabel", Color(0.95, 0.56, 0.42, 1.0))
		AurumTextFormatter.apply_to_rich_text(warn_lbl, str(preview["error_message"]))
		root_vbox.add_child(warn_lbl)

	return card


func _on_research_tab_pressed() -> void:
	select_tab(TAB_RESEARCH)


func _on_skill_reset_tab_pressed() -> void:
	select_tab(TAB_SKILL_RESET)


func _on_rune_fusion_tab_pressed() -> void:
	select_tab(TAB_RUNE_FUSION)


func _on_skill_tree_reset_tab_pressed() -> void:
	select_tab(TAB_TREE_RESET)


func _on_skill_reset_member_clicked(_member_view: MemberView, member: Member) -> void:
	if member == null or member.character == null:
		return
	open_skill_reset_for_character(member.character)


func _on_tree_reset_member_clicked(_member_view: MemberView, member: Member) -> void:
	if member == null or member.character == null:
		return
	open_tree_reset_for_character(member.character)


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
	_clear_research_buttons()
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
