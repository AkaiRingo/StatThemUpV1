class_name SkillTreeDialogView
extends PanelContainer

## Scrollable vertical class skill tree with 4 node states, edge lines, sticky node inspector,
## and explicit confirmation before locking into an exclusive Lv. 25 specialization branch.

const CONFIRM_DIALOG_SCENE: PackedScene = preload("res://scenes/ui/dialogs/confirm_dialog_view.tscn")
const LOCK_ICON_TEX: Texture2D = preload("res://assets/icons/icon_skilltree_lock.png")

const CANVAS_WIDTH: float = 920.0
const NODE_WIDTH: float = 264.0
const NODE_HEIGHT: float = 122.0
const ROW_STEP: float = 160.0
const TOP_PAD: float = 24.0
const SPEC_GAP: float = 72.0
const SPEC_SPLIT_ROW: int = 4
const COL_CENTERS: Array[float] = [164.0, 460.0, 756.0]

@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _header_title_label: Label = %HeaderTitleLabel
@onready var _specialization_label: Label = %SpecializationLabel
@onready var _available_points_label: Label = %AvailablePointsLabel
@onready var _next_point_label: Label = %NextPointLabel
@onready var _tree_canvas: Control = %TreeCanvas
@onready var _tree_edges_layer: Control = %TreeEdgesLayer
@onready var _nodes_layer: Control = %NodesLayer
@onready var _inspector_icon: TextureRect = %InspectorIcon
@onready var _inspector_type_label: Label = %InspectorTypeLabel
@onready var _inspector_title_label: Label = %InspectorTitleLabel
@onready var _inspector_desc_label: Label = %InspectorDescLabel
@onready var _inspector_status_label: Label = %InspectorStatusLabel
@onready var _unlock_button: Button = %UnlockNodeButton

var _character: Character = null
var _tree: SkillTreeDefinition = null
var _dialogs_override: DialogService = null
var _toasts_override: ToastService = null
var _selected_node_id: String = ""
var _node_buttons: Dictionary = {}
var _button_callbacks: Array[Dictionary] = []
var _edge_segments: Array[Dictionary] = []
var _refresh_pending: bool = false


func init(character: Character) -> void:
	_disconnect_character_signals()
	_character = character
	_tree = character.get_skill_tree() if character != null else null
	_selected_node_id = ""
	_connect_character_signals()
	if is_node_ready():
		_refresh_all()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func set_services(dialogs_svc: DialogService, toasts_svc: ToastService = null) -> void:
	_dialogs_override = dialogs_svc
	_toasts_override = toasts_svc


func get_node_button(node_id: String) -> Button:
	return _node_buttons.get(node_id, null) as Button


func get_unlock_button() -> Button:
	return _unlock_button


func get_available_points_label() -> Label:
	return _available_points_label


func get_specialization_label() -> Label:
	return _specialization_label


func get_next_point_label() -> Label:
	return _next_point_label


func get_selected_node_id() -> String:
	return _selected_node_id


func select_node(node_id: String) -> void:
	_selected_node_id = node_id
	if is_node_ready():
		_update_inspector()
		_update_node_selection_borders()


func _ready() -> void:
	ButtonFeedback.attach(_unlock_button, "ui_click", HapticsService.Preset.CONFIRM)
	if not _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.connect(_on_unlock_pressed)
	if not _tree_edges_layer.draw.is_connected(_on_edges_draw):
		_tree_edges_layer.draw.connect(_on_edges_draw)
	_refresh_all()


func _exit_tree() -> void:
	_disconnect_character_signals()
	_clear_dynamic_callbacks()
	if _unlock_button != null and is_instance_valid(_unlock_button) and _unlock_button.pressed.is_connected(_on_unlock_pressed):
		_unlock_button.pressed.disconnect(_on_unlock_pressed)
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
	_ensure_selected_node()
	_update_inspector()
	_update_node_selection_borders()
	_tree_edges_layer.queue_redraw()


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
	_clear_dynamic_callbacks()
	_node_buttons.clear()
	_edge_segments.clear()
	for child: Node in _nodes_layer.get_children():
		_nodes_layer.remove_child(child)
		child.queue_free()

	if _character == null or _tree == null:
		return

	var max_row: int = _tree.get_max_row()
	var canvas_h: float = TOP_PAD + float(max_row + 1) * ROW_STEP + SPEC_GAP + 28.0
	_tree_canvas.custom_minimum_size = Vector2(CANVAS_WIDTH, canvas_h)

	var node_centers: Dictionary = {}
	var node_states: Dictionary = {}
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n == null:
			continue
		node_centers[n.id] = _compute_node_rect(n).get_center()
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
			_edge_segments.append({"from": src_center, "to": tgt_center, "color": edge_color})

	# Add Specialization divider banner & branch column labels before row 4
	var spec_y: float = TOP_PAD + float(SPEC_SPLIT_ROW) * ROW_STEP - 12.0
	var divider_lbl: Label = Label.new()
	divider_lbl.text = tr("SKILLTREE_SPEC_DIVIDER_FMT") % GameConfiguration.get_skill_tree_specialization_min_level()
	divider_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	divider_lbl.add_theme_color_override(&"font_color", Color(0.98, 0.84, 0.42, 0.95))
	divider_lbl.add_theme_font_size_override(&"font_size", 32)
	divider_lbl.position = Vector2(0.0, spec_y)
	divider_lbl.size = Vector2(CANVAS_WIDTH, 38.0)
	_nodes_layer.add_child(divider_lbl)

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
		b_lbl.add_theme_font_size_override(&"font_size", 28)
		b_lbl.position = Vector2(COL_CENTERS[col_idx] - NODE_WIDTH * 0.5, spec_y + 38.0)
		b_lbl.size = Vector2(NODE_WIDTH, 32.0)
		_nodes_layer.add_child(b_lbl)

	# Render clickable node cards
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
	btn.text = ""
	btn.set_meta("node_state", n_state)

	var style: StyleBoxFlat = _make_node_style(n_state, node.id == _selected_node_id)
	btn.add_theme_stylebox_override(&"normal", style)
	btn.add_theme_stylebox_override(&"hover", style)
	btn.add_theme_stylebox_override(&"pressed", style)
	btn.add_theme_stylebox_override(&"focus", style)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.position = Vector2(10.0, 10.0)
	hbox.size = rect.size - Vector2(20.0, 20.0)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override(&"separation", 10)
	btn.add_child(hbox)

	var icon_wrap: Control = Control.new()
	icon_wrap.custom_minimum_size = Vector2(56.0, 56.0)
	icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(icon_wrap)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.texture = node.get_icon_texture()
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.position = Vector2.ZERO
	icon_rect.size = Vector2(56.0, 56.0)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if n_state == SkillTreeService.NodeState.LOCKED:
		icon_rect.modulate = Color(0.62, 0.64, 0.72, 0.85)
	elif n_state == SkillTreeService.NodeState.EXCLUDED:
		icon_rect.modulate = Color(0.38, 0.38, 0.42, 0.65)
	icon_wrap.add_child(icon_rect)

	if n_state == SkillTreeService.NodeState.EXCLUDED:
		var lock_rect: TextureRect = TextureRect.new()
		lock_rect.texture = LOCK_ICON_TEX
		lock_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lock_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_rect.position = Vector2(26.0, 26.0)
		lock_rect.size = Vector2(30.0, 30.0)
		lock_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_wrap.add_child(lock_rect)

	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override(&"separation", 2)
	hbox.add_child(text_col)

	var title_lbl: Label = Label.new()
	title_lbl.text = node.get_localized_title()
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.max_lines_visible = 2
	title_lbl.add_theme_font_size_override(&"font_size", 24)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match n_state:
		SkillTreeService.NodeState.UNLOCKED:
			title_lbl.add_theme_color_override(&"font_color", Color(0.98, 0.88, 0.48, 1.0))
		SkillTreeService.NodeState.AVAILABLE:
			title_lbl.add_theme_color_override(&"font_color", Color(0.76, 0.94, 1.0, 1.0))
		SkillTreeService.NodeState.EXCLUDED:
			title_lbl.add_theme_color_override(&"font_color", Color(0.48, 0.48, 0.54, 1.0))
		_:
			title_lbl.add_theme_color_override(&"font_color", Color(0.70, 0.74, 0.84, 1.0))
	text_col.add_child(title_lbl)

	var tag_lbl: Label = Label.new()
	var req_lvl: int = int(state_info.get("required_level", 1))
	var tag_text: String = _get_node_type_short_label(node.node_type)
	if n_state == SkillTreeService.NodeState.LOCKED and str(state_info["reason_code"]) == SkillTreeService.ERROR_LEVEL_TOO_LOW:
		tag_text += " · Lv.%d" % req_lvl
	elif n_state == SkillTreeService.NodeState.EXCLUDED:
		tag_text = tr("SKILLTREE_STATE_EXCLUDED")
	elif n_state == SkillTreeService.NodeState.UNLOCKED:
		tag_text += " · 1/1"
	tag_lbl.text = tag_text
	tag_lbl.add_theme_font_size_override(&"font_size", 20)
	tag_lbl.add_theme_color_override(
		&"font_color",
		Color(0.54, 0.88, 1.0, 0.95) if n_state == SkillTreeService.NodeState.AVAILABLE else Color(0.66, 0.70, 0.80, 0.9)
	)
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(tag_lbl)

	ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
	var cb: Callable = _on_node_button_pressed.bind(node.id)
	btn.pressed.connect(cb)
	_button_callbacks.append({"button": btn, "callback": cb})
	return btn


func _make_node_style(n_state: int, is_selected: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.set_border_width_all(4 if is_selected else 2)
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


func _ensure_selected_node() -> void:
	if _tree == null or _character == null:
		_selected_node_id = ""
		return
	if not _selected_node_id.is_empty() and _tree.get_node_by_id(_selected_node_id) != null:
		return
	for n: SkillTreeNodeDefinition in _tree.nodes:
		if n != null and int(SkillTreeService.get_node_state(_character, n)["state"]) == SkillTreeService.NodeState.AVAILABLE:
			_selected_node_id = n.id
			return
	if not _tree.nodes.is_empty() and _tree.nodes[0] != null:
		_selected_node_id = _tree.nodes[0].id


func _update_inspector() -> void:
	if _character == null or _tree == null or _selected_node_id.is_empty():
		_inspector_icon.texture = null
		_inspector_type_label.text = ""
		_inspector_title_label.text = ""
		_inspector_desc_label.text = ""
		_inspector_status_label.text = ""
		_unlock_button.disabled = true
		_unlock_button.text = tr("SKILLTREE_UNLOCK_BTN")
		return

	var node: SkillTreeNodeDefinition = _tree.get_node_by_id(_selected_node_id)
	if node == null:
		return
	var state_info: Dictionary = SkillTreeService.get_node_state(_character, node)
	var n_state: int = int(state_info["state"])
	_inspector_icon.texture = node.get_icon_texture()
	var type_label: String = _get_node_type_long_label(node.node_type)
	if node.is_exclusive():
		type_label += " · %s" % _tree.get_branch_display_name(node.exclusive_branch_id)
	_inspector_type_label.text = type_label
	_inspector_title_label.text = node.get_localized_title()
	_inspector_desc_label.text = node.get_localized_description(_character)
	_inspector_status_label.text = str(state_info["reason_text"])
	match n_state:
		SkillTreeService.NodeState.UNLOCKED:
			_inspector_status_label.add_theme_color_override(&"font_color", Color(0.98, 0.84, 0.38, 1.0))
			_unlock_button.text = tr("SKILLTREE_STATE_UNLOCKED")
		SkillTreeService.NodeState.AVAILABLE:
			_inspector_status_label.add_theme_color_override(&"font_color", Color(0.46, 0.92, 0.58, 1.0))
			_unlock_button.text = tr("SKILLTREE_UNLOCK_BTN")
		SkillTreeService.NodeState.EXCLUDED:
			_inspector_status_label.add_theme_color_override(&"font_color", Color(0.95, 0.50, 0.46, 1.0))
			_unlock_button.text = tr("SKILLTREE_STATE_EXCLUDED")
		_:
			_inspector_status_label.add_theme_color_override(&"font_color", Color(0.84, 0.72, 0.56, 1.0))
			_unlock_button.text = tr("SKILLTREE_UNLOCK_BTN")
	_unlock_button.disabled = not bool(state_info["can_unlock"])


func _compute_node_rect(node: SkillTreeNodeDefinition) -> Rect2:
	var col_idx: int = clampi(node.grid_col, 0, COL_CENTERS.size() - 1)
	var extra_y: float = SPEC_GAP if node.grid_row >= SPEC_SPLIT_ROW else 0.0
	var x: float = COL_CENTERS[col_idx] - NODE_WIDTH * 0.5
	var y: float = TOP_PAD + float(node.grid_row) * ROW_STEP + extra_y
	return Rect2(x, y, NODE_WIDTH, NODE_HEIGHT)


func _get_node_type_short_label(node_type: SkillTreeNodeDefinition.NodeType) -> String:
	match node_type:
		SkillTreeNodeDefinition.NodeType.ACTIVE_SKILL:
			return tr("SKILLTREE_TYPE_ACTIVE_SHORT")
		SkillTreeNodeDefinition.NodeType.PASSIVE_SKILL:
			return tr("SKILLTREE_TYPE_PASSIVE_SHORT")
		_:
			return tr("SKILLTREE_TYPE_STAT_SHORT")


func _get_node_type_long_label(node_type: SkillTreeNodeDefinition.NodeType) -> String:
	match node_type:
		SkillTreeNodeDefinition.NodeType.ACTIVE_SKILL:
			return tr("SKILLTREE_TYPE_ACTIVE")
		SkillTreeNodeDefinition.NodeType.PASSIVE_SKILL:
			return tr("SKILLTREE_TYPE_PASSIVE")
		_:
			return tr("SKILLTREE_TYPE_STAT")


func _on_edges_draw() -> void:
	for seg: Dictionary in _edge_segments:
		var from_pt: Vector2 = seg["from"] as Vector2
		var to_pt: Vector2 = seg["to"] as Vector2
		var col: Color = seg["color"] as Color
		_tree_edges_layer.draw_line(from_pt, to_pt, col, 6.0, true)


func _on_node_button_pressed(node_id: String) -> void:
	select_node(node_id)


func _on_unlock_pressed() -> void:
	if _character == null or _tree == null or _selected_node_id.is_empty():
		return
	var node: SkillTreeNodeDefinition = _tree.get_node_by_id(_selected_node_id)
	if node == null:
		return
	var state_info: Dictionary = SkillTreeService.get_node_state(_character, node)
	if not bool(state_info["can_unlock"]):
		return

	if bool(state_info["is_specialization_entry"]):
		var dialogs_svc: DialogService = _resolve_dialogs()
		if dialogs_svc != null:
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
			if not confirmed or not is_instance_valid(self):
				return

	var res: DomainResult = SkillTreeService.try_unlock_node(_character, node.id)
	if res.is_failure():
		_show_warning_toast(res.error_message)
		return
	var toasts_svc: ToastService = _resolve_toasts()
	if toasts_svc != null:
		toasts_svc.show_success(tr("TOAST_SKILLTREE_UNLOCKED_FMT") % node.get_localized_title())
	_schedule_refresh()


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
