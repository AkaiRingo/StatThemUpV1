class_name SkillTreeDialogView
extends PanelContainer

## Scrollable vertical class skill tree displaying icon-only node buttons connected by edge lines.
## Tapping a node opens its normal detail dialog (SkillDetailView or PassiveDetailDialogView)
## as a stacked keep-parent dialog with an unlock footer and specialization confirmation.

const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")
const SKILL_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/skill_detail_view.tscn")
const PASSIVE_DETAIL_SCENE: PackedScene = preload("res://scenes/ui/dialogs/passive_detail_dialog_view.tscn")
const LOCK_ICON_TEX: Texture2D = preload("res://assets/icons/icon_skilltree_lock.png")

const CANVAS_WIDTH: float = 920.0
const NODE_SIZE: float = 128.0
const NODE_ICON_SIZE: float = 96.0
const ROW_STEP: float = 172.0
const TOP_PAD: float = 24.0
const SPEC_GAP: float = 132.0
const SPEC_SPLIT_ROW: int = 4
const BRANCH_LABEL_WIDTH: float = 380.0
const COL_CENTERS: Array[float] = [200.0, 460.0, 720.0]

const ANIM_ROW_DELAY: float = 0.065
const ANIM_COL_STAGGER: float = 0.025
const ANIM_FADE_DUR: float = 0.16
const ANIM_SCALE_DUR: float = 0.22
const ANIM_EDGE_DUR: float = 0.12

@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _header_title_label: Label = %HeaderTitleLabel
@onready var _specialization_label: Label = %SpecializationLabel
@onready var _available_points_label: Label = %AvailablePointsLabel
@onready var _next_point_label: Label = %NextPointLabel
@onready var _tree_canvas: Control = %TreeCanvas
@onready var _tree_edges_layer: Control = %TreeEdgesLayer
@onready var _nodes_layer: Control = %NodesLayer

var _character: Character = null
var _tree: SkillTreeDefinition = null
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _inventory_override: Inventory = null
var _registry_override: ItemRegistry = null
var _account_state_override: AccountState = null
var _selected_node_id: String = ""
var _node_buttons: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []
var _edge_segments: Array[Dictionary] = []
var _spec_banner_controls: Array[Control] = []
var _build_tween: Tween = null
var _pending_build_animation: bool = true
var _refresh_pending: bool = false
var _unlock_in_progress: bool = false
var _unlock_fx: TreeUnlockFx = null
var _pending_unlock_fx: Dictionary = {}
var _branch_labels_by_id: Dictionary = {}


func init(character: Character) -> void:
	var char_changed: bool = (character != _character)
	_disconnect_character_signals()
	_character = character
	_tree = character.get_skill_tree() if character != null else null
	_selected_node_id = ""
	if char_changed:
		_pending_build_animation = true
		_pending_unlock_fx.clear()
		if _unlock_fx != null and is_instance_valid(_unlock_fx):
			_unlock_fx.clear()
	_connect_character_signals()
	if is_node_ready():
		_refresh_all()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func set_services(
	dialogs_svc: DialogService,
	toasts_svc: ToastService = null,
	inventory: Inventory = null,
	registry: ItemRegistry = null,
	account_state: AccountState = null
) -> void:
	_dialogs_override = dialogs_svc
	_toasts_override = toasts_svc
	_inventory_override = inventory
	_registry_override = registry
	_account_state_override = account_state


func get_node_button(node_id: String) -> Button:
	return _node_buttons.get(node_id, null) as Button


func get_available_points_label() -> Label:
	return _available_points_label


func get_specialization_label() -> Label:
	return _specialization_label


func get_next_point_label() -> Label:
	return _next_point_label


func get_selected_node_id() -> String:
	return _selected_node_id


func get_unlock_fx() -> TreeUnlockFx:
	if (_unlock_fx == null or not is_instance_valid(_unlock_fx)) and _tree_canvas != null and is_instance_valid(_tree_canvas):
		_unlock_fx = TreeUnlockFx.ensure_on_canvas(_tree_canvas)
	return _unlock_fx


func open_node_detail(node_id: String) -> DialogView:
	if _character == null or _tree == null:
		return null
	var node: SkillTreeNodeDefinition = _tree.get_node_by_id(node_id)
	if node == null:
		return null
	var dialogs_svc: DialogService = _resolve_dialogs()
	if dialogs_svc == null:
		return null

	var dialog_holder: Dictionary = {"dialog": null}
	var unlock_cb: Callable = _on_unlock_node_requested.bind(node.id, dialog_holder)
	var content: Control = null

	match node.node_type:
		SkillTreeNodeDefinition.NodeType.ACTIVE_SKILL:
			var sk: SkillDefinition = node.get_skill()
			if sk == null:
				return null
			var skill_view: SkillDetailView = SKILL_DETAIL_SCENE.instantiate() as SkillDetailView
			skill_view.set_services(dialogs_svc, _inventory_override, _toasts_override, _registry_override, _account_state_override)
			skill_view.init(sk, _character)
			skill_view.configure_skill_tree_node(_tree, node, unlock_cb)
			content = skill_view
		SkillTreeNodeDefinition.NodeType.PASSIVE_SKILL:
			var p: PassiveDefinition = node.get_passive()
			if p == null:
				return null
			var passive_view: PassiveDetailDialogView = PASSIVE_DETAIL_SCENE.instantiate() as PassiveDetailDialogView
			passive_view.init(p, _character)
			passive_view.configure_skill_tree_node(_character, _tree, node, unlock_cb)
			content = passive_view
		_:
			var stat_view: PassiveDetailDialogView = PASSIVE_DETAIL_SCENE.instantiate() as PassiveDetailDialogView
			stat_view.init_stat_bonus(node)
			stat_view.configure_skill_tree_node(_character, _tree, node, unlock_cb)
			content = stat_view

	_selected_node_id = node.id
	_update_node_selection_borders()
	var dlg: DialogView = dialogs_svc.open(content, false, _on_node_detail_closed.bind(node.id))
	dialog_holder["dialog"] = dlg
	return dlg


func _ready() -> void:
	if not _tree_edges_layer.draw.is_connected(_on_edges_draw):
		_tree_edges_layer.draw.connect(_on_edges_draw)
	_unlock_fx = TreeUnlockFx.ensure_on_canvas(_tree_canvas)
	_refresh_all()


func _exit_tree() -> void:
	_kill_build_tween(true)
	if _unlock_fx != null and is_instance_valid(_unlock_fx):
		_unlock_fx.clear()
	_disconnect_character_signals()
	_clear_dynamic_callbacks()
	if _tree_edges_layer != null and is_instance_valid(_tree_edges_layer) and _tree_edges_layer.draw.is_connected(_on_edges_draw):
		_tree_edges_layer.draw.disconnect(_on_edges_draw)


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
	_rebuild_tree()
	_update_node_selection_borders()
	_tree_edges_layer.queue_redraw()
	if _pending_build_animation:
		_pending_build_animation = false
		_pending_unlock_fx.clear()
		_play_tree_build_animation()
	elif not _pending_unlock_fx.is_empty():
		var fx_payload: Dictionary = _pending_unlock_fx.duplicate(true)
		_pending_unlock_fx.clear()
		_play_node_unlock_animation(fx_payload)


func _refresh_header() -> void:
	if _character == null:
		_class_crest_icon.texture = null
		_header_title_label.text = tr("CHARACTER_SKILL_TREE")
		_specialization_label.text = ""
		_available_points_label.text = ""
		_next_point_label.text = ""
		return
	var cls_name: String = _character.job.get_display_name() if _character.job != null else _character.base_class_id.capitalize()
	var ch_name: String = _character.display_name if not _character.display_name.is_empty() else cls_name
	_class_crest_icon.texture = _character.job.get_crest_icon_texture() if _character.job != null else null
	_header_title_label.text = "%s · %s" % [ch_name, cls_name]

	var spec_name: String = _character.get_chosen_specialization_name()
	if spec_name.is_empty():
		_specialization_label.text = tr("SKILLTREE_SPEC_NONE_FMT") % GameConfiguration.get_skill_tree_specialization_min_level()
		_specialization_label.add_theme_color_override(&"font_color", Color(0.72, 0.78, 0.88, 1.0))
	else:
		_specialization_label.text = tr("SKILLTREE_SPEC_ACTIVE_FMT") % spec_name
		_specialization_label.add_theme_color_override(&"font_color", Color(0.98, 0.84, 0.38, 1.0))

	_available_points_label.text = tr("SKILLTREE_POINTS_FMT") % _character.get_available_skill_points()
	_next_point_label.text = tr("SKILLTREE_NEXT_POINT_FMT") % _character.get_next_skill_point_level()


func _rebuild_tree() -> void:
	_kill_build_tween(true)
	if _unlock_fx != null and is_instance_valid(_unlock_fx):
		_unlock_fx.stop_control_tweens(true)
	_clear_dynamic_callbacks()
	_node_buttons.clear()
	_edge_segments.clear()
	_spec_banner_controls.clear()
	_branch_labels_by_id.clear()
	for child: Node in _nodes_layer.get_children():
		_nodes_layer.remove_child(child)
		child.queue_free()

	if _character == null or _tree == null:
		return

	var max_row: int = _tree.get_max_row()
	var has_spec_gap: float = SPEC_GAP if max_row >= SPEC_SPLIT_ROW else 0.0
	var canvas_h: float = TOP_PAD + float(max_row) * ROW_STEP + has_spec_gap + NODE_SIZE + 32.0
	_tree_canvas.custom_minimum_size = Vector2(CANVAS_WIDTH, canvas_h)

	var node_centers: Dictionary = {}
	var node_rows: Dictionary = {}
	var node_states: Dictionary = {}
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n == null:
			continue
		node_centers[n.id] = _compute_node_rect(n).get_center()
		node_rows[n.id] = n.grid_row
		node_states[n.id] = SkillTreeService.get_node_state(_character, n)

	# Build edge segments behind nodes
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n == null:
			continue
		var tgt_center: Vector2 = node_centers[n.id] as Vector2
		var n_state: int = int((node_states[n.id] as Dictionary)["state"])
		for prereq_id: String in n.prerequisite_node_ids:
			if not node_centers.has(prereq_id):
				continue
			var src_center: Vector2 = node_centers[prereq_id] as Vector2
			var edge_color: Color = Color(0.32, 0.36, 0.46, 0.72)
			if n_state == SkillTreeService.NodeState.UNLOCKED:
				edge_color = Color(0.95, 0.78, 0.30, 0.95)
			elif n_state == SkillTreeService.NodeState.AVAILABLE:
				edge_color = Color(0.42, 0.84, 1.0, 0.92)
			elif n_state == SkillTreeService.NodeState.EXCLUDED:
				edge_color = Color(0.28, 0.24, 0.28, 0.55)
			_edge_segments.append({
				"from": src_center,
				"to": tgt_center,
				"color": edge_color,
				"progress": 1.0,
				"src_row": int(node_rows.get(prereq_id, 0)),
				"tgt_row": n.grid_row,
			})

	# Add Specialization divider banner & branch column labels between row 3 and row 4
	var spec_y: float = TOP_PAD + float(SPEC_SPLIT_ROW - 1) * ROW_STEP + NODE_SIZE + 26.0
	var divider_lbl: Label = Label.new()
	divider_lbl.text = tr("SKILLTREE_SPEC_DIVIDER_FMT") % GameConfiguration.get_skill_tree_specialization_min_level()
	divider_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	divider_lbl.add_theme_color_override(&"font_color", Color(0.98, 0.84, 0.42, 0.95))
	divider_lbl.position = Vector2(0.0, spec_y)
	divider_lbl.size = Vector2(CANVAS_WIDTH, 54.0)
	_nodes_layer.add_child(divider_lbl)
	_spec_banner_controls.append(divider_lbl)

	var branch_ids: Array[String] = []
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n != null and n.is_exclusive() and not branch_ids.has(n.exclusive_branch_id):
			branch_ids.append(n.exclusive_branch_id)
	for b_idx: int in range(mini(2, branch_ids.size())):
		var b_id: String = branch_ids[b_idx]
		var col_idx: int = 0 if b_idx == 0 else 2
		var b_lbl: Label = Label.new()
		b_lbl.text = _tree.get_branch_display_name(b_id)
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var is_chosen: bool = (_character.get_chosen_specialization_branch_id() == b_id)
		b_lbl.add_theme_color_override(
			&"font_color",
			Color(0.98, 0.84, 0.38, 1.0) if is_chosen else Color(0.76, 0.84, 0.96, 0.9)
		)
		b_lbl.position = Vector2(COL_CENTERS[col_idx] - BRANCH_LABEL_WIDTH * 0.5, spec_y + 62.0)
		b_lbl.size = Vector2(BRANCH_LABEL_WIDTH, 54.0)
		_nodes_layer.add_child(b_lbl)
		_spec_banner_controls.append(b_lbl)
		_branch_labels_by_id[b_id] = b_lbl

	# Render clickable icon-only node buttons
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n == null:
			continue
		var state_info: Dictionary = node_states[n.id] as Dictionary
		var rect: Rect2 = _compute_node_rect(n)
		var btn: Button = _build_node_button(n, state_info, rect)
		_nodes_layer.add_child(btn)
		_node_buttons[n.id] = btn


func _build_node_button(
	node: SkillTreeNodeDefinition,
	state_info: Dictionary,
	rect: Rect2
) -> Button:
	var n_state: int = int(state_info["state"])
	var btn: Button = Button.new()
	btn.name = "TreeNode_%s" % node.id
	btn.position = rect.position
	btn.size = rect.size
	btn.custom_minimum_size = rect.size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.text = ""
	btn.tooltip_text = node.get_localized_title()
	btn.set_meta("node_state", n_state)
	btn.set_meta("grid_row", node.grid_row)
	btn.set_meta("grid_col", node.grid_col)

	var style: StyleBoxFlat = _make_node_style(n_state, node.id == _selected_node_id)
	btn.add_theme_stylebox_override(&"normal", style)
	btn.add_theme_stylebox_override(&"hover", style)
	btn.add_theme_stylebox_override(&"pressed", style)
	btn.add_theme_stylebox_override(&"focus", style)

	var icon_offset: float = (NODE_SIZE - NODE_ICON_SIZE) * 0.5
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = "NodeIcon"
	icon_rect.texture = node.get_icon_texture()
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.position = Vector2(icon_offset, icon_offset)
	icon_rect.size = Vector2(NODE_ICON_SIZE, NODE_ICON_SIZE)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if n_state == SkillTreeService.NodeState.LOCKED:
		icon_rect.modulate = Color(0.58, 0.60, 0.68, 0.82)
	elif n_state == SkillTreeService.NodeState.EXCLUDED:
		icon_rect.modulate = Color(0.35, 0.35, 0.40, 0.58)
	btn.add_child(icon_rect)

	if n_state == SkillTreeService.NodeState.EXCLUDED:
		var lock_rect: TextureRect = TextureRect.new()
		lock_rect.name = "LockOverlay"
		lock_rect.texture = LOCK_ICON_TEX
		lock_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lock_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_rect.position = Vector2(74.0, 74.0)
		lock_rect.size = Vector2(44.0, 44.0)
		lock_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(lock_rect)

	ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
	var cb: Callable = _on_node_button_pressed.bind(node.id)
	btn.pressed.connect(cb)
	_button_callbacks.append({"button": btn, "callback": cb})
	return btn


func _make_node_style(n_state: int, is_selected: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(10)
	var border_w: int = 5 if is_selected else (4 if (n_state == SkillTreeService.NodeState.UNLOCKED or n_state == SkillTreeService.NodeState.AVAILABLE) else 3)
	style.set_border_width_all(border_w)
	match n_state:
		SkillTreeService.NodeState.UNLOCKED:
			style.bg_color = Color(0.22, 0.19, 0.10, 0.98)
			style.border_color = Color(1.0, 0.92, 0.56, 1.0) if is_selected else Color(0.92, 0.74, 0.28, 0.95)
		SkillTreeService.NodeState.AVAILABLE:
			style.bg_color = Color(0.10, 0.20, 0.28, 0.98)
			style.border_color = Color(0.84, 0.98, 1.0, 1.0) if is_selected else Color(0.38, 0.82, 0.98, 0.98)
		SkillTreeService.NodeState.EXCLUDED:
			style.bg_color = Color(0.09, 0.09, 0.11, 0.86)
			style.border_color = Color(0.55, 0.42, 0.46, 0.95) if is_selected else Color(0.26, 0.26, 0.30, 0.78)
		_:
			style.bg_color = Color(0.11, 0.12, 0.17, 0.94)
			style.border_color = Color(0.68, 0.76, 0.92, 0.95) if is_selected else Color(0.30, 0.34, 0.44, 0.86)
	return style


func _update_node_selection_borders() -> void:
	for nid: Variant in _node_buttons.keys():
		var btn: Button = _node_buttons[nid] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var n_state: int = int(btn.get_meta("node_state", SkillTreeService.NodeState.LOCKED))
		var style: StyleBoxFlat = _make_node_style(n_state, str(nid) == _selected_node_id)
		btn.add_theme_stylebox_override(&"normal", style)
		btn.add_theme_stylebox_override(&"hover", style)
		btn.add_theme_stylebox_override(&"pressed", style)
		btn.add_theme_stylebox_override(&"focus", style)


func _compute_node_rect(node: SkillTreeNodeDefinition) -> Rect2:
	var col_idx: int = clampi(node.grid_col, 0, COL_CENTERS.size() - 1)
	var extra_y: float = SPEC_GAP if node.grid_row >= SPEC_SPLIT_ROW else 0.0
	var x: float = COL_CENTERS[col_idx] - NODE_SIZE * 0.5
	var y: float = TOP_PAD + float(node.grid_row) * ROW_STEP + extra_y
	return Rect2(x, y, NODE_SIZE, NODE_SIZE)


func _kill_build_tween(restore_final: bool) -> void:
	if _build_tween != null:
		if _build_tween.is_valid():
			_build_tween.kill()
		_build_tween = null
	if restore_final:
		for raw_btn: Variant in _node_buttons.values():
			var btn: Button = raw_btn as Button
			if btn != null and is_instance_valid(btn):
				btn.scale = Vector2.ONE
				btn.modulate.a = 1.0
		for banner: Control in _spec_banner_controls:
			if banner != null and is_instance_valid(banner):
				banner.modulate.a = 1.0
		for i: int in range(_edge_segments.size()):
			_edge_segments[i]["progress"] = 1.0
		if _tree_edges_layer != null and is_instance_valid(_tree_edges_layer):
			_tree_edges_layer.queue_redraw()


func _play_tree_build_animation() -> void:
	_kill_build_tween(true)
	if _node_buttons.is_empty():
		return
	for raw_btn: Variant in _node_buttons.values():
		var btn: Button = raw_btn as Button
		if btn == null or not is_instance_valid(btn):
			continue
		btn.pivot_offset = btn.size * 0.5
		btn.scale = Vector2(0.72, 0.72)
		btn.modulate.a = 0.0
	for banner: Control in _spec_banner_controls:
		if banner != null and is_instance_valid(banner):
			banner.modulate.a = 0.0
	for i: int in range(_edge_segments.size()):
		_edge_segments[i]["progress"] = 0.0
	_tree_edges_layer.queue_redraw()

	_build_tween = create_tween()
	_build_tween.set_parallel(true)
	for raw_btn: Variant in _node_buttons.values():
		var btn: Button = raw_btn as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var r_idx: float = float(btn.get_meta("grid_row", 0))
		var c_idx: float = float(btn.get_meta("grid_col", 0))
		var delay_s: float = r_idx * ANIM_ROW_DELAY + c_idx * ANIM_COL_STAGGER
		_build_tween.tween_property(btn, ^"modulate:a", 1.0, ANIM_FADE_DUR).set_delay(delay_s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_build_tween.tween_property(btn, ^"scale", Vector2.ONE, ANIM_SCALE_DUR).set_delay(delay_s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	for i: int in range(_edge_segments.size()):
		var tgt_row: float = float(_edge_segments[i].get("tgt_row", 1))
		var edge_delay: float = maxf(0.0, tgt_row * ANIM_ROW_DELAY - 0.04)
		_build_tween.tween_method(_set_edge_progress.bind(i), 0.0, 1.0, ANIM_EDGE_DUR).set_delay(edge_delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var banner_delay: float = maxf(0.0, (float(SPEC_SPLIT_ROW) - 0.5) * ANIM_ROW_DELAY)
	for banner: Control in _spec_banner_controls:
		if banner != null and is_instance_valid(banner):
			_build_tween.tween_property(banner, ^"modulate:a", 1.0, 0.18).set_delay(banner_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_edge_progress(progress: float, edge_idx: int) -> void:
	if edge_idx < 0 or edge_idx >= _edge_segments.size():
		return
	_edge_segments[edge_idx]["progress"] = clampf(progress, 0.0, 1.0)
	if _tree_edges_layer != null and is_instance_valid(_tree_edges_layer):
		_tree_edges_layer.queue_redraw()


func _on_edges_draw() -> void:
	for seg: Dictionary in _edge_segments:
		var progress: float = float(seg.get("progress", 1.0))
		if progress <= 0.001:
			continue
		var from_pt: Vector2 = seg["from"] as Vector2
		var to_pt: Vector2 = seg["to"] as Vector2
		var col: Color = seg["color"] as Color
		_tree_edges_layer.draw_line(from_pt, from_pt.lerp(to_pt, progress), col, 6.0, true)


func _on_node_button_pressed(node_id: String) -> void:
	open_node_detail(node_id)


func _on_node_detail_closed(node_id: String) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if _selected_node_id == node_id:
		_selected_node_id = ""
		_update_node_selection_borders()


func _on_unlock_node_requested(node_id: String, dialog_holder: Dictionary) -> void:
	if _unlock_in_progress or _character == null or _tree == null or node_id.is_empty():
		return
	var node: SkillTreeNodeDefinition = _tree.get_node_by_id(node_id)
	if node == null:
		return
	var state_info: Dictionary = SkillTreeService.get_node_state(_character, node)
	if not bool(state_info["can_unlock"]):
		return

	_unlock_in_progress = true
	var dialogs_svc: DialogService = _resolve_dialogs()
	if bool(state_info["is_specialization_entry"]) and dialogs_svc != null:
		var chosen_name: String = _tree.get_branch_display_name(node.exclusive_branch_id)
		var other_name: String = ""
		for bid: String in _tree.get_exclusive_branch_ids(node.exclusive_group_id):
			if bid != node.exclusive_branch_id:
				other_name = _tree.get_branch_display_name(bid)
				break
		var confirm_view: ConfirmDialogView = CONFIRM_DIALOG_SCENE.instantiate() as ConfirmDialogView
		confirm_view.set_dialog_service(dialogs_svc)
		confirm_view.init_data({
			"title": tr("SKILLTREE_SPEC_CONFIRM_TITLE"),
			"body": tr("SKILLTREE_SPEC_CONFIRM_BODY_FMT") % [chosen_name, other_name],
			"confirm_text": tr("SKILLTREE_SPEC_CONFIRM_BTN"),
			"cancel_text": tr("BTN_CANCEL"),
			"destructive": true,
		})
		var confirmed: bool = bool(await dialogs_svc.open_and_wait(confirm_view, false, Callable(), false))
		if not is_instance_valid(self):
			return
		if not confirmed:
			_unlock_in_progress = false
			return

	var active_prereq_ids: Array[String] = []
	for prereq_id: String in node.prerequisite_node_ids:
		if _character.is_skill_node_unlocked(prereq_id):
			active_prereq_ids.append(prereq_id)
	var pre_available: Dictionary = {}
	for candidate: SkillTreeNodeDefinition in _tree.nodes:
		if candidate == null:
			continue
		var cand_state: Dictionary = SkillTreeService.get_node_state(_character, candidate)
		if int(cand_state["state"]) == SkillTreeService.NodeState.AVAILABLE:
			pre_available[candidate.id] = true
	var is_milestone: bool = bool(state_info["is_specialization_entry"])
	var chosen_branch_id: String = node.exclusive_branch_id if is_milestone else ""

	var res: DomainResult = SkillTreeService.try_unlock_node(_character, node.id)
	_unlock_in_progress = false
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return

	var newly_available_ids: Array[String] = []
	for candidate: SkillTreeNodeDefinition in _tree.nodes:
		if candidate == null or candidate.id == node.id:
			continue
		if not candidate.prerequisite_node_ids.has(node.id) or pre_available.has(candidate.id):
			continue
		var after_state: Dictionary = SkillTreeService.get_node_state(_character, candidate)
		if int(after_state["state"]) == SkillTreeService.NodeState.AVAILABLE:
			newly_available_ids.append(candidate.id)

	_pending_unlock_fx = {
		"node_id": node.id,
		"incoming_from_ids": active_prereq_ids,
		"newly_available_ids": newly_available_ids,
		"milestone": is_milestone,
		"branch_id": chosen_branch_id,
	}

	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_success(tr("TOAST_SKILLTREE_UNLOCKED_FMT") % node.get_localized_title())
	_schedule_refresh()

	var detail_dlg: DialogView = dialog_holder.get("dialog", null) as DialogView
	if dialogs_svc != null and detail_dlg != null and is_instance_valid(detail_dlg) and dialogs_svc.get_current_dialog() == detail_dlg:
		dialogs_svc.close_current()


func _play_node_unlock_animation(fx_payload: Dictionary) -> void:
	if _tree == null:
		return
	var node_id: String = str(fx_payload.get("node_id", ""))
	var node_def: SkillTreeNodeDefinition = _tree.get_node_by_id(node_id)
	if node_def == null:
		return
	_unlock_fx = TreeUnlockFx.ensure_on_canvas(_tree_canvas)
	if _unlock_fx == null:
		return

	var unlocked_btn: Button = _node_buttons.get(node_id, null) as Button
	var node_rect: Rect2 = _compute_node_rect(node_def)

	var incoming_pts: Array[Vector2] = []
	var raw_incoming: Variant = fx_payload.get("incoming_from_ids", [])
	if raw_incoming is Array:
		for raw_pid: Variant in raw_incoming as Array:
			var p_def: SkillTreeNodeDefinition = _tree.get_node_by_id(str(raw_pid))
			if p_def != null:
				incoming_pts.append(_compute_node_rect(p_def).get_center())

	var outgoing_targets: Array[Dictionary] = []
	var raw_outgoing: Variant = fx_payload.get("newly_available_ids", [])
	if raw_outgoing is Array:
		for raw_cid: Variant in raw_outgoing as Array:
			var cid: String = str(raw_cid)
			var c_def: SkillTreeNodeDefinition = _tree.get_node_by_id(cid)
			if c_def == null:
				continue
			outgoing_targets.append({
				"button": _node_buttons.get(cid, null) as Control,
				"rect": _compute_node_rect(c_def),
			})

	var is_milestone: bool = bool(fx_payload.get("milestone", false))
	var highlight_controls: Array[Control] = []
	if _available_points_label != null and is_instance_valid(_available_points_label):
		highlight_controls.append(_available_points_label)
	if is_milestone:
		if _specialization_label != null and is_instance_valid(_specialization_label):
			highlight_controls.append(_specialization_label)
		var branch_id: String = str(fx_payload.get("branch_id", ""))
		var branch_lbl: Control = _branch_labels_by_id.get(branch_id, null) as Control
		if branch_lbl != null and is_instance_valid(branch_lbl):
			highlight_controls.append(branch_lbl)

	_unlock_fx.play_unlock(
		unlocked_btn,
		node_rect,
		incoming_pts,
		outgoing_targets,
		is_milestone,
		TreeUnlockFx.GOLD_PRIMARY,
		highlight_controls
	)


func _connect_character_signals() -> void:
	if _character != null and not _character.changed.is_connected(_on_character_changed):
		_character.changed.connect(_on_character_changed)


func _disconnect_character_signals() -> void:
	if _character != null and is_instance_valid(_character) and _character.changed.is_connected(_on_character_changed):
		_character.changed.disconnect(_on_character_changed)


func _on_character_changed() -> void:
	if is_node_ready():
		_schedule_refresh()


func _clear_dynamic_callbacks() -> void:
	for entry: Dictionary in _button_callbacks:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callback", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_button_callbacks.clear()


func _show_warning_toast(msg: String) -> void:
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_warning(msg)


func _resolve_dialogs() -> DialogService:
	if _dialogs_override != null:
		return _dialogs_override
	var node: DialogService = (get_node_or_null("/root/Dialogs") as DialogService) if is_inside_tree() else null
	return node if node != null else DialogService.instance


func _resolve_toasts() -> ToastService:
	if _toasts_override != null:
		return _toasts_override
	var node: ToastService = (get_node_or_null("/root/Toasts") as ToastService) if is_inside_tree() else null
	return node if node != null else ToastService.instance
