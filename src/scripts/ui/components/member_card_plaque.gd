class_name MemberCardPlaque
extends PanelContainer

## Beveled chamfered/hexagonal pixel plaque backdrop for MemberView level badge and name ribbon.

enum PlaqueStyle {
	LEVEL_BADGE = 0,
	NAME_BANNER = 1,
}

@export var plaque_style: PlaqueStyle = PlaqueStyle.LEVEL_BADGE

var _palette: MemberCardPalette = MemberCardPalette.for_rarity_type(ItemEnums.RarityType.COMMON, true)


func set_palette(palette: MemberCardPalette) -> void:
	if palette == null:
		return
	_palette = palette
	queue_redraw()


func get_palette() -> MemberCardPalette:
	return _palette


func _ready() -> void:
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	queue_redraw()


func _exit_tree() -> void:
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)


func _on_resized() -> void:
	queue_redraw()


func _draw() -> void:
	var w: float = _snap(size.x)
	var h: float = _snap(size.y)
	if w < 16.0 or h < 12.0 or _palette == null:
		return
	if plaque_style == PlaqueStyle.LEVEL_BADGE:
		_draw_level_badge(w, h)
	else:
		_draw_name_banner(w, h)


func _draw_level_badge(w: float, h: float) -> void:
	var body_h: float = maxf(10.0, h - 2.0)
	var c_top: float = 4.0
	var c_bot: float = minf(10.0, floorf(body_h * 0.36))

	# Subtle drop shadow
	var shadow_col: Color = _palette.outline
	shadow_col.a = 0.58
	var shadow_pts: PackedVector2Array = _chamfer_rect_pts(Rect2(0.0, 2.0, w, body_h), c_top, c_top, c_bot, c_bot)
	draw_colored_polygon(shadow_pts, shadow_col)

	# Dark border polygon
	var border_pts: PackedVector2Array = _chamfer_rect_pts(Rect2(0.0, 0.0, w, body_h), c_top, c_top, c_bot, c_bot)
	draw_colored_polygon(border_pts, _palette.plaque_border)

	# Main light rarity-tinted fill
	var inner_rect: Rect2 = Rect2(2.0, 2.0, maxf(4.0, w - 4.0), maxf(4.0, body_h - 4.0))
	var fill_pts: PackedVector2Array = _chamfer_rect_pts(inner_rect, 2.0, 2.0, maxf(4.0, c_bot - 2.0), maxf(4.0, c_bot - 2.0))
	draw_colored_polygon(fill_pts, _palette.plaque_bg)

	# Top bevel highlight (2px)
	var l: float = inner_rect.position.x
	var t: float = inner_rect.position.y
	var r: float = inner_rect.end.x
	var b: float = inner_rect.end.y
	var c_in: float = maxf(4.0, c_bot - 2.0)
	draw_line(Vector2(l + 2.0, t + 1.0), Vector2(r - 2.0, t + 1.0), _palette.plaque_highlight, 2.0, false)
	draw_line(Vector2(l + 1.0, t + 2.0), Vector2(l + 1.0, b - c_in), _palette.plaque_highlight, 2.0, false)

	# Bottom & angled bevel shadow (2px)
	var bot_pts: PackedVector2Array = PackedVector2Array([
		Vector2(l + 1.0, b - c_in),
		Vector2(l + c_in, b - 1.0),
		Vector2(r - c_in, b - 1.0),
		Vector2(r - 1.0, b - c_in),
	])
	draw_polyline(bot_pts, _palette.plaque_shadow, 2.0, false)
	draw_line(Vector2(r - 1.0, t + 2.0), Vector2(r - 1.0, b - c_in), _palette.plaque_shadow, 2.0, false)


func _draw_name_banner(w: float, h: float) -> void:
	var body_h: float = maxf(12.0, h - 2.0)
	var cx: float = minf(12.0, floorf(w * 0.14))
	var cy: float = floorf(body_h * 0.5)

	# Drop shadow (0, 2)
	var shadow_col: Color = _palette.outline
	shadow_col.a = 0.62
	var shadow_pts: PackedVector2Array = _hex_pts(0.0, 2.0, w, body_h, cx, cy)
	draw_colored_polygon(shadow_pts, shadow_col)

	# 2px dark border
	var border_pts: PackedVector2Array = _hex_pts(0.0, 0.0, w, body_h, cx, cy)
	draw_colored_polygon(border_pts, _palette.plaque_border)

	# Main light rarity-tinted fill
	var in_cx: float = maxf(4.0, cx - 2.0)
	var in_h: float = maxf(6.0, body_h - 4.0)
	var in_cy: float = floorf(in_h * 0.5)
	var fill_pts: PackedVector2Array = _hex_pts(2.0, 2.0, maxf(8.0, w - 4.0), in_h, in_cx, in_cy)
	draw_colored_polygon(fill_pts, _palette.plaque_bg)

	# Upper highlight bevel (top edge + upper diagonal facets)
	var l: float = 2.0
	var t: float = 2.0
	var r: float = l + maxf(8.0, w - 4.0)
	var b: float = t + in_h
	var mid_y: float = t + in_cy
	var hi_pts: PackedVector2Array = PackedVector2Array([
		Vector2(l + 1.0, mid_y),
		Vector2(l + in_cx, t + 1.0),
		Vector2(r - in_cx, t + 1.0),
		Vector2(r - 1.0, mid_y),
	])
	draw_polyline(hi_pts, _palette.plaque_highlight, 2.0, false)

	# Lower shadow bevel (bottom edge + lower diagonal facets)
	var sh_pts: PackedVector2Array = PackedVector2Array([
		Vector2(l + 1.0, mid_y),
		Vector2(l + in_cx, b - 1.0),
		Vector2(r - in_cx, b - 1.0),
		Vector2(r - 1.0, mid_y),
	])
	draw_polyline(sh_pts, _palette.plaque_shadow, 2.0, false)

	# Subtle inner accent pips at pointed ribbon ends
	draw_rect(Rect2(l + 4.0, mid_y - 1.0, 2.0, 2.0), _palette.plaque_highlight, true)
	draw_rect(Rect2(r - 6.0, mid_y - 1.0, 2.0, 2.0), _palette.plaque_highlight, true)


func _hex_pts(x: float, y: float, w: float, h: float, cx: float, cy: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x + cx, y),
		Vector2(x + w - cx, y),
		Vector2(x + w, y + cy),
		Vector2(x + w - cx, y + h),
		Vector2(x + cx, y + h),
		Vector2(x, y + cy),
	])


func _chamfer_rect_pts(rect: Rect2, c_tl: float, c_tr: float, c_br: float, c_bl: float) -> PackedVector2Array:
	var l: float = rect.position.x
	var t: float = rect.position.y
	var r: float = rect.end.x
	var b: float = rect.end.y
	return PackedVector2Array([
		Vector2(l + c_tl, t),
		Vector2(r - c_tr, t),
		Vector2(r, t + c_tr),
		Vector2(r, b - c_br),
		Vector2(r - c_br, b),
		Vector2(l + c_bl, b),
		Vector2(l, b - c_bl),
		Vector2(l, t + c_tl),
	])


func _snap(val: float) -> float:
	return floorf(val * 0.5) * 2.0
