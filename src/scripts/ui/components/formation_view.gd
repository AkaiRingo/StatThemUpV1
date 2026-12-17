class_name FormationView
extends Control

## Interactive free-positioning 2D battlefield canvas displaying active Team characters with drag & tap movement.

signal member_selected(member: Member)
signal member_formation_moved(member: Member, new_position: Vector2)

const CHARACTER_VISUALS_SCENE: PackedScene = preload("res://scenes/ui/components/character_visuals.tscn")

const TOKEN_SPRITE_SIZE: Vector2 = Vector2(120.0, 120.0)
const TOKEN_SIZE: Vector2 = Vector2(120.0, 148.0)
const TOKEN_FOOT_OFFSET: Vector2 = Vector2(60.0, 114.0)
const PADDING_LEFT: float = 64.0
const PADDING_RIGHT: float = 68.0
const PADDING_TOP: float = 128.0
const PADDING_BOTTOM: float = 46.0
const DRAG_LIFT_PX: float = 8.0
const HIT_RECT_HALF_WIDTH: float = 48.0
const HIT_RECT_ABOVE_FEET: float = 108.0
const HIT_RECT_BELOW_FEET: float = 22.0

@onready var _tokens_layer: Control = %TokensLayer

var _members: Array[Member] = []
var _tokens_by_id: Dictionary = {} # character_id -> Control
var _visuals_by_id: Dictionary = {} # character_id -> CharacterVisuals
var _ground_by_id: Dictionary = {} # character_id -> PanelContainer
var _hosts_by_id: Dictionary = {} # character_id -> Control
var _preview_positions: Dictionary = {} # character_id -> Vector2 (normalized [0..1])
var _spawn_tweens: Dictionary = {} # character_id -> Tween

var _selected_id: String = ""
var _dragging_id: String = ""
var _drag_source: String = ""
var _active_touch_index: int = -1
var _drag_grab_offset: Vector2 = Vector2.ZERO


func init(members: Array[Member]) -> void:
	_disconnect_member_signals()
	_members.clear()
	for member: Member in members:
		if member != null and member.character != null and member.is_active:
			_members.append(member)
	_connect_member_signals()

	_drag_source = ""
	_active_touch_index = -1
	_dragging_id = ""
	_drag_grab_offset = Vector2.ZERO

	if _find_active_member(_selected_id) == null:
		_selected_id = _members[0].character.id if not _members.is_empty() else ""

	_rebuild_tokens()


func init_data(data: Variant) -> void:
	if data is Array:
		var typed_members: Array[Member] = []
		for item: Variant in (data as Array):
			if item is Member:
				typed_members.append(item as Member)
		init(typed_members)
		return
	init([])


func set_selected_character(character_id: String) -> void:
	_selected_id = character_id
	_refresh_selection_highlights()
	queue_redraw()


func get_selected_character_id() -> String:
	return _selected_id


func get_dragging_character_id() -> String:
	return _dragging_id


func get_member_token(character_id: String) -> Control:
	return _tokens_by_id.get(character_id, null) as Control


func get_member_token_count() -> int:
	return _tokens_by_id.size()


func get_member_visuals(character_id: String) -> CharacterVisuals:
	return _visuals_by_id.get(character_id, null) as CharacterVisuals


func world_to_local(norm_pos: Vector2) -> Vector2:
	var playable: Rect2 = _get_playable_rect()
	var nx: float = clampf(norm_pos.x, 0.0, 1.0)
	var ny: float = clampf(norm_pos.y, 0.0, 1.0)
	return Vector2(
		playable.position.x + nx * playable.size.x,
		playable.position.y + ny * playable.size.y
	)


func local_to_world(local_pos: Vector2) -> Vector2:
	var playable: Rect2 = _get_playable_rect()
	var nx: float = clampf((local_pos.x - playable.position.x) / maxf(1.0, playable.size.x), 0.0, 1.0)
	var ny: float = clampf((local_pos.y - playable.position.y) / maxf(1.0, playable.size.y), 0.0, 1.0)
	return Vector2(nx, ny)


func get_member_foot_center(character_id: String) -> Vector2:
	var norm_pos: Vector2 = _get_effective_norm_pos(character_id)
	if norm_pos.x < 0.0 or norm_pos.y < 0.0:
		return Vector2.ZERO
	return world_to_local(norm_pos)


func play_spawn_tween(character_id: String) -> void:
	if character_id.is_empty():
		return
	var host: Control = _hosts_by_id.get(character_id, null) as Control
	if host == null or not is_instance_valid(host):
		return

	_kill_spawn_tween(character_id)

	host.modulate.a = 1.0
	host.scale = Vector2.ONE
	host.pivot_offset = TOKEN_FOOT_OFFSET
	host.offset_transform_enabled = true
	host.offset_transform_position = Vector2.ZERO

	var ft: FluentTween = FluentTween.new(self).transition(Tween.TRANS_BACK)
	var anim: Tween = ft.parallel([
		ft.fade(host, true, 0.0, 0.16),
		ft.scale(host, true, Vector2(0.2, 0.2), Vector2.ONE, 0.22),
		ft.translate(host, true, Vector2(0.0, 8.0), Vector2.ZERO, 0.18),
	]).play()
	if anim != null:
		_spawn_tweens[character_id] = anim
		anim.finished.connect(
			func() -> void: _spawn_tweens.erase(character_id),
			CONNECT_ONE_SHOT
		)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_rebuild_tokens()


func _exit_tree() -> void:
	_disconnect_member_signals()
	_kill_all_spawn_tweens()
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)


func _draw() -> void:
	var bounds: Vector2 = _get_canvas_size()
	var rect: Rect2 = Rect2(Vector2.ZERO, bounds)
	draw_rect(rect, Color(0.085, 0.098, 0.145, 0.98), true)
	draw_rect(rect.grow(-1.0), Color(0.24, 0.29, 0.41, 1.0), false, 2.0)

	var playable: Rect2 = _get_playable_rect()
	var grid_col: Color = Color(0.18, 0.22, 0.32, 0.65)
	for i: int in range(1, 4):
		var gx: float = playable.position.x + playable.size.x * (float(i) / 4.0)
		draw_line(
			Vector2(gx, playable.position.y),
			Vector2(gx, playable.end.y),
			grid_col,
			2.0
		)
	for j: int in range(1, 3):
		var gy: float = playable.position.y + playable.size.y * (float(j) / 3.0)
		draw_line(
			Vector2(playable.position.x, gy),
			Vector2(playable.end.x, gy),
			grid_col,
			2.0
		)

	var front_x: float = bounds.x - PADDING_RIGHT + 26.0
	draw_line(
		Vector2(front_x, playable.position.y - 24.0),
		Vector2(front_x, playable.end.y + 8.0),
		Color(0.85, 0.36, 0.34, 0.85),
		4.0
	)

	if not _dragging_id.is_empty():
		var target_foot: Vector2 = get_member_foot_center(_dragging_id)
		var ring_col: Color = Color(0.95, 0.79, 0.30, 0.45)
		draw_arc(target_foot, 22.0, 0.0, TAU, 24, ring_col, 2.0)
		draw_line(target_foot - Vector2(10.0, 0.0), target_foot + Vector2(10.0, 0.0), ring_col, 2.0)
		draw_line(target_foot - Vector2(0.0, 10.0), target_foot + Vector2(0.0, 10.0), ring_col, 2.0)


func _gui_input(event: InputEvent) -> void:
	if event == null or event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _handle_pointer_press(mb.position, "mouse", -1):
					accept_event()
			elif _drag_source == "mouse" and not _dragging_id.is_empty():
				_finish_drag(mb.position)
				accept_event()

	elif event is InputEventMouseMotion:
		if _drag_source == "mouse" and not _dragging_id.is_empty():
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_update_drag(mm.position)
			accept_event()

	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if _drag_source.is_empty() and _active_touch_index < 0:
				if _handle_pointer_press(st.position, "touch", st.index):
					accept_event()
		elif _drag_source == "touch" and st.index == _active_touch_index:
			if not _dragging_id.is_empty():
				_finish_drag(st.position)
			else:
				_drag_source = ""
				_active_touch_index = -1
			accept_event()

	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if _drag_source == "touch" and sd.index == _active_touch_index and not _dragging_id.is_empty():
			_update_drag(sd.position)
			accept_event()


func _handle_pointer_press(local_pos: Vector2, source: String, touch_index: int) -> bool:
	var hit_id: String = _pick_member_at(local_pos)
	if not hit_id.is_empty():
		var hit_member: Member = _find_active_member(hit_id)
		if hit_member == null:
			return false
		_selected_id = hit_id
		_dragging_id = hit_id
		_drag_source = source
		_active_touch_index = touch_index
		var foot: Vector2 = get_member_foot_center(hit_id)
		var raw_offset: Vector2 = foot - local_pos
		_drag_grab_offset = Vector2(
			clampf(raw_offset.x, -HIT_RECT_HALF_WIDTH, HIT_RECT_HALF_WIDTH),
			clampf(raw_offset.y, -HIT_RECT_BELOW_FEET, HIT_RECT_ABOVE_FEET)
		)
		_refresh_selection_highlights()
		_sort_tokens_by_y()
		queue_redraw()
		member_selected.emit(hit_member)
		return true

	var selected_member: Member = _find_active_member(_selected_id)
	if selected_member != null:
		var target_norm: Vector2 = local_to_world(local_pos)
		_preview_positions[_selected_id] = target_norm
		_update_token_position(_selected_id)
		_sort_tokens_by_y()
		queue_redraw()
		member_formation_moved.emit(selected_member, target_norm)
		return true

	return false


func _update_drag(local_pos: Vector2) -> void:
	var dragged_member: Member = _find_active_member(_dragging_id)
	if dragged_member == null:
		return
	var preview_norm: Vector2 = local_to_world(local_pos + _drag_grab_offset)
	_preview_positions[_dragging_id] = preview_norm
	_update_token_position(_dragging_id)
	_sort_tokens_by_y()
	queue_redraw()


func _finish_drag(local_pos: Vector2) -> void:
	var finished_id: String = _dragging_id
	var grab_offset: Vector2 = _drag_grab_offset
	var finished_member: Member = _find_active_member(finished_id)

	_dragging_id = ""
	_drag_source = ""
	_active_touch_index = -1
	_drag_grab_offset = Vector2.ZERO

	var drop_norm: Vector2 = local_to_world(local_pos + grab_offset)
	if not finished_id.is_empty():
		_preview_positions[finished_id] = drop_norm
		_update_token_position(finished_id)

	_refresh_selection_highlights()
	_sort_tokens_by_y()
	queue_redraw()

	if finished_member != null:
		member_formation_moved.emit(finished_member, drop_norm)


func _pick_member_at(local_pos: Vector2) -> String:
	if _tokens_layer == null:
		return ""
	var children: Array[Node] = _tokens_layer.get_children()
	var best_id: String = ""
	var best_dist: float = INF
	for idx: int in range(children.size() - 1, -1, -1):
		var token: Control = children[idx] as Control
		if token == null:
			continue
		var cid: String = str(token.get_meta(&"character_id", ""))
		if cid.is_empty():
			continue
		var foot: Vector2 = get_member_foot_center(cid)
		var hit_rect: Rect2 = Rect2(
			foot.x - HIT_RECT_HALF_WIDTH,
			foot.y - HIT_RECT_ABOVE_FEET,
			HIT_RECT_HALF_WIDTH * 2.0,
			HIT_RECT_ABOVE_FEET + HIT_RECT_BELOW_FEET
		)
		if not hit_rect.has_point(local_pos):
			continue
		var body_center: Vector2 = foot - Vector2(0.0, 44.0)
		var dist: float = body_center.distance_to(local_pos)
		if dist < best_dist:
			best_dist = dist
			best_id = cid
	return best_id


func _rebuild_tokens() -> void:
	if not is_node_ready() or _tokens_layer == null:
		return
	_clear_tokens()

	for idx: int in range(_members.size()):
		var member: Member = _members[idx]
		if member == null or member.character == null:
			continue
		var cid: String = member.character.id
		if cid.is_empty():
			continue

		var init_norm: Vector2 = (
			member.formation_position
			if member.has_formation_position()
			else Team.get_default_formation_position(member.position if member.position >= 0 else idx)
		)
		_preview_positions[cid] = init_norm

		var token: Control = Control.new()
		token.name = "%sToken" % member.character.display_name
		token.mouse_filter = Control.MOUSE_FILTER_IGNORE
		token.size = TOKEN_SIZE
		token.custom_minimum_size = TOKEN_SIZE
		token.set_meta(&"character_id", cid)

		var ground: PanelContainer = PanelContainer.new()
		ground.name = "Ground"
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ground.position = Vector2(22.0, 106.0)
		ground.size = Vector2(76.0, 20.0)
		token.add_child(ground)

		var visuals_host: Control = Control.new()
		visuals_host.name = "VisualsHost"
		visuals_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		visuals_host.position = Vector2.ZERO
		visuals_host.size = TOKEN_SPRITE_SIZE
		visuals_host.custom_minimum_size = TOKEN_SPRITE_SIZE
		visuals_host.pivot_offset = TOKEN_FOOT_OFFSET
		visuals_host.offset_transform_enabled = true
		token.add_child(visuals_host)

		var visuals: CharacterVisuals = CHARACTER_VISUALS_SCENE.instantiate() as CharacterVisuals
		visuals.name = "%sVisuals" % member.character.display_name
		visuals.auto_play = true
		visuals.init(member.character)
		visuals_host.add_child(visuals)
		visuals.set_phase_offset(float(idx) * 0.17)

		var name_label: Label = Label.new()
		name_label.name = "NameLabel"
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.position = Vector2(0.0, 124.0)
		name_label.size = Vector2(120.0, 24.0)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.clip_text = true
		name_label.text = member.character.display_name
		name_label.add_theme_font_size_override(&"font_size", 26)
		name_label.add_theme_color_override(&"font_color", Color(0.95, 0.94, 0.97, 1.0))
		name_label.add_theme_color_override(&"font_outline_color", Color(0.03, 0.04, 0.07, 0.95))
		name_label.add_theme_constant_override(&"outline_size", 4)
		token.add_child(name_label)

		_tokens_layer.add_child(token)
		_tokens_by_id[cid] = token
		_visuals_by_id[cid] = visuals
		_ground_by_id[cid] = ground
		_hosts_by_id[cid] = visuals_host

		_update_token_position(cid)

	_refresh_selection_highlights()
	_sort_tokens_by_y()
	queue_redraw()


func _clear_tokens() -> void:
	_kill_all_spawn_tweens()
	_tokens_by_id.clear()
	_visuals_by_id.clear()
	_ground_by_id.clear()
	_hosts_by_id.clear()
	_preview_positions.clear()
	if _tokens_layer == null:
		return
	for child: Node in _tokens_layer.get_children():
		_tokens_layer.remove_child(child)
		child.queue_free()


func _update_token_position(character_id: String) -> void:
	var token: Control = _tokens_by_id.get(character_id, null) as Control
	if token == null:
		return
	var foot: Vector2 = get_member_foot_center(character_id)
	token.position = Vector2(
		roundf(foot.x - TOKEN_FOOT_OFFSET.x),
		roundf(foot.y - TOKEN_FOOT_OFFSET.y)
	)


func _refresh_selection_highlights() -> void:
	for cid_var: Variant in _ground_by_id.keys():
		var cid: String = str(cid_var)
		var ground: PanelContainer = _ground_by_id.get(cid, null) as PanelContainer
		if ground != null:
			var highlighted: bool = (cid == _selected_id) or (cid == _dragging_id)
			_apply_ground_highlight(ground, highlighted)


func _sort_tokens_by_y() -> void:
	if _tokens_layer == null or _tokens_by_id.is_empty():
		return
	var ids: Array[String] = []
	for cid_var: Variant in _tokens_by_id.keys():
		ids.append(str(cid_var))

	ids.sort_custom(
		func(a: String, b: String) -> bool:
			if a == _dragging_id:
				return false
			if b == _dragging_id:
				return true
			var fa: Vector2 = get_member_foot_center(a)
			var fb: Vector2 = get_member_foot_center(b)
			if not is_equal_approx(fa.y, fb.y):
				return fa.y < fb.y
			return fa.x < fb.x
	)

	for order_idx: int in range(ids.size()):
		var cid: String = ids[order_idx]
		var token: Control = _tokens_by_id.get(cid, null) as Control
		if token != null:
			_tokens_layer.move_child(token, order_idx)
		var host: Control = _hosts_by_id.get(cid, null) as Control
		if host != null and not _spawn_tweens.has(cid):
			host.offset_transform_enabled = true
			host.offset_transform_position = (
				Vector2(0.0, -DRAG_LIFT_PX) if cid == _dragging_id else Vector2.ZERO
			)


func _apply_ground_highlight(ground: PanelContainer, highlighted: bool) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	if highlighted:
		style.bg_color = Color(0.28, 0.24, 0.34, 0.96)
		style.border_color = Color(0.949, 0.788, 0.298, 1.0)
	else:
		style.bg_color = Color(0.14, 0.16, 0.24, 0.9)
		style.border_color = Color(0.275, 0.306, 0.412, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	ground.add_theme_stylebox_override(&"panel", style)


func _get_canvas_size() -> Vector2:
	var bounds: Vector2 = size
	if bounds.x < PADDING_LEFT + PADDING_RIGHT + 40.0:
		bounds.x = 1016.0
	if bounds.y < PADDING_TOP + PADDING_BOTTOM + 40.0:
		bounds.y = 420.0
	return bounds


func _get_playable_rect() -> Rect2:
	var bounds: Vector2 = _get_canvas_size()
	return Rect2(
		PADDING_LEFT,
		PADDING_TOP,
		maxf(40.0, bounds.x - PADDING_LEFT - PADDING_RIGHT),
		maxf(40.0, bounds.y - PADDING_TOP - PADDING_BOTTOM)
	)


func _get_effective_norm_pos(character_id: String) -> Vector2:
	if _preview_positions.has(character_id):
		return _preview_positions[character_id] as Vector2
	var member: Member = _find_active_member(character_id)
	if member != null:
		if member.has_formation_position():
			return member.formation_position
		return Team.get_default_formation_position(member.position)
	return Member.UNSET_FORMATION_POSITION


func _find_active_member(character_id: String) -> Member:
	if character_id.is_empty():
		return null
	for member: Member in _members:
		if member != null and member.character != null and member.character.id == character_id:
			return member
	return null


func _connect_member_signals() -> void:
	for member: Member in _members:
		if member == null:
			continue
		var cb: Callable = Callable(self, "_on_member_formation_position_changed").bind(member)
		if not member.formation_position_changed.is_connected(cb):
			member.formation_position_changed.connect(cb)


func _disconnect_member_signals() -> void:
	for member: Member in _members:
		if member == null:
			continue
		var cb: Callable = Callable(self, "_on_member_formation_position_changed").bind(member)
		if member.formation_position_changed.is_connected(cb):
			member.formation_position_changed.disconnect(cb)


func _on_member_formation_position_changed(new_position: Vector2, member: Member) -> void:
	if member == null or member.character == null:
		return
	var cid: String = member.character.id
	if cid.is_empty() or cid == _dragging_id:
		return
	_preview_positions[cid] = new_position
	_update_token_position(cid)
	_sort_tokens_by_y()
	queue_redraw()


func _on_resized() -> void:
	for cid_var: Variant in _tokens_by_id.keys():
		_update_token_position(str(cid_var))
	_sort_tokens_by_y()
	queue_redraw()


func _kill_spawn_tween(character_id: String) -> void:
	if _spawn_tweens.has(character_id):
		var prev_val: Variant = _spawn_tweens[character_id]
		if prev_val is Tween and (prev_val as Tween).is_valid():
			(prev_val as Tween).kill()
		_spawn_tweens.erase(character_id)


func _kill_all_spawn_tweens() -> void:
	for tween_val: Variant in _spawn_tweens.values():
		if tween_val is Tween and (tween_val as Tween).is_valid():
			(tween_val as Tween).kill()
	_spawn_tweens.clear()
