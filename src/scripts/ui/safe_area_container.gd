@tool
class_name SafeAreaContainer
extends MarginContainer

## MarginContainer that applies device safe-area insets (notch, Dynamic Island,
## home indicator) scaled into Godot's viewport coordinate space, with optional
## desktop/editor notch simulation.

signal safe_area_updated(insets: Vector4i)

const GROUP_NAME: StringName = &"safe_area_containers"
const DEFAULT_SIMULATED_INSETS: Vector4i = Vector4i(0, 140, 0, 84)

static var _desktop_simulation_enabled: bool = false
static var _desktop_simulation_insets: Vector4i = DEFAULT_SIMULATED_INSETS

@export var apply_left: bool = true:
	set(value):
		apply_left = value
		if is_inside_tree():
			refresh_safe_area()

@export var apply_top: bool = true:
	set(value):
		apply_top = value
		if is_inside_tree():
			refresh_safe_area()

@export var apply_right: bool = true:
	set(value):
		apply_right = value
		if is_inside_tree():
			refresh_safe_area()

@export var apply_bottom: bool = true:
	set(value):
		apply_bottom = value
		if is_inside_tree():
			refresh_safe_area()

@export var base_margin_left: int = 0:
	set(value):
		base_margin_left = maxi(0, value)
		if is_inside_tree():
			refresh_safe_area()

@export var base_margin_top: int = 0:
	set(value):
		base_margin_top = maxi(0, value)
		if is_inside_tree():
			refresh_safe_area()

@export var base_margin_right: int = 0:
	set(value):
		base_margin_right = maxi(0, value)
		if is_inside_tree():
			refresh_safe_area()

@export var base_margin_bottom: int = 0:
	set(value):
		base_margin_bottom = maxi(0, value)
		if is_inside_tree():
			refresh_safe_area()

@export var preview_in_editor: bool = false:
	set(value):
		preview_in_editor = value
		if is_inside_tree():
			refresh_safe_area()

var _current_insets: Vector4i = Vector4i.ZERO
var _connected_viewport: Viewport = null


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(GROUP_NAME)
	_connected_viewport = get_viewport()
	if _connected_viewport != null and not _connected_viewport.size_changed.is_connected(refresh_safe_area):
		_connected_viewport.size_changed.connect(refresh_safe_area)
	refresh_safe_area()


func _exit_tree() -> void:
	if _connected_viewport != null and is_instance_valid(_connected_viewport):
		if _connected_viewport.size_changed.is_connected(refresh_safe_area):
			_connected_viewport.size_changed.disconnect(refresh_safe_area)
	_connected_viewport = null


func refresh_safe_area() -> void:
	apply_insets(_resolve_target_insets())


func apply_insets(insets: Vector4i) -> void:
	var clamped: Vector4i = Vector4i(
		maxi(0, insets.x),
		maxi(0, insets.y),
		maxi(0, insets.z),
		maxi(0, insets.w)
	)
	_current_insets = clamped
	add_theme_constant_override(&"margin_left", base_margin_left + (clamped.x if apply_left else 0))
	add_theme_constant_override(&"margin_top", base_margin_top + (clamped.y if apply_top else 0))
	add_theme_constant_override(&"margin_right", base_margin_right + (clamped.z if apply_right else 0))
	add_theme_constant_override(&"margin_bottom", base_margin_bottom + (clamped.w if apply_bottom else 0))
	safe_area_updated.emit(clamped)


func get_current_insets() -> Vector4i:
	return _current_insets


func _resolve_target_insets() -> Vector4i:
	if Engine.is_editor_hint():
		return DEFAULT_SIMULATED_INSETS if preview_in_editor else Vector4i.ZERO
	if is_mobile_platform():
		var vp_rect: Rect2 = get_viewport_rect()
		return compute_viewport_insets(
			DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_size(),
			vp_rect.size
		)
	if _desktop_simulation_enabled:
		return _desktop_simulation_insets
	return Vector4i.ZERO


static func is_mobile_platform() -> bool:
	return OS.has_feature("ios") or OS.has_feature("android")


static func set_desktop_simulation(
	enabled: bool,
	insets: Vector4i = DEFAULT_SIMULATED_INSETS,
	tree: SceneTree = null
) -> void:
	_desktop_simulation_enabled = enabled
	_desktop_simulation_insets = Vector4i(
		maxi(0, insets.x),
		maxi(0, insets.y),
		maxi(0, insets.z),
		maxi(0, insets.w)
	)
	if tree != null:
		tree.call_group(GROUP_NAME, &"refresh_safe_area")


static func is_desktop_simulation_enabled() -> bool:
	return _desktop_simulation_enabled


static func get_desktop_simulation_insets() -> Vector4i:
	return _desktop_simulation_insets


static func compute_viewport_insets(
	safe_area: Rect2i,
	window_size: Vector2i,
	viewport_size: Vector2
) -> Vector4i:
	if window_size.x <= 0 or window_size.y <= 0:
		return Vector4i.ZERO
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector4i.ZERO
	if safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return Vector4i.ZERO

	var raw_left: int = clampi(safe_area.position.x, 0, window_size.x)
	var raw_top: int = clampi(safe_area.position.y, 0, window_size.y)
	var raw_right: int = clampi(window_size.x - safe_area.end.x, 0, window_size.x)
	var raw_bottom: int = clampi(window_size.y - safe_area.end.y, 0, window_size.y)

	var scale_x: float = viewport_size.x / float(window_size.x)
	var scale_y: float = viewport_size.y / float(window_size.y)

	var left: int = int(ceil(float(raw_left) * scale_x))
	var top: int = int(ceil(float(raw_top) * scale_y))
	var right: int = int(ceil(float(raw_right) * scale_x))
	var bottom: int = int(ceil(float(raw_bottom) * scale_y))
	return Vector4i(left, top, right, bottom)
