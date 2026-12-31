class_name MemberCardFrame
extends Control

## Procedural pixel-snapped metallic beveled frame and inner octagonal chamber trim for MemberView.

enum DrawLayer {
	OUTER_FRAME = 0,
	INNER_TRIM = 1,
}

@export var draw_layer: DrawLayer = DrawLayer.OUTER_FRAME

var _palette: MemberCardPalette = MemberCardPalette.for_rarity_type(ItemEnums.RarityType.COMMON, true)


func set_palette(palette: MemberCardPalette) -> void:
	if palette == null:
		return
	_palette = palette
	queue_redraw()


func get_palette() -> MemberCardPalette:
	return _palette


func _ready() -> void:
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
	if w < 24.0 or h < 24.0 or _palette == null:
		return
	if draw_layer == DrawLayer.OUTER_FRAME:
		_draw_outer_frame(w, h)
	else:
		_draw_inner_trim(w, h)


func _draw_outer_frame(w: float, h: float) -> void:
	# 1. Outer chamfered dark outline
	var outer_pts: PackedVector2Array = _chamfer_rect_pts(Rect2(0.0, 0.0, w, h), 6.0, 6.0, 6.0, 6.0)
	draw_colored_polygon(outer_pts, _palette.outline)

	# 2. Thick metallic beveled rim base
	var rim_pts: PackedVector2Array = _chamfer_rect_pts(Rect2(2.0, 2.0, w - 4.0, h - 4.0), 4.0, 4.0, 4.0, 4.0)
	draw_colored_polygon(rim_pts, _palette.frame_mid)

	# 3. Top & left bright bevel highlight
	var light_pts: PackedVector2Array = PackedVector2Array([
		Vector2(2.0, h - 6.0),
		Vector2(2.0, 6.0),
		Vector2(6.0, 2.0),
		Vector2(w - 6.0, 2.0),
		Vector2(w - 4.0, 4.0),
		Vector2(6.0, 4.0),
		Vector2(4.0, 6.0),
		Vector2(4.0, h - 4.0),
	])
	draw_colored_polygon(light_pts, _palette.frame_light)

	# 4. Bottom & right deep bevel shadow
	var dark_pts: PackedVector2Array = PackedVector2Array([
		Vector2(w - 2.0, 6.0),
		Vector2(w - 2.0, h - 6.0),
		Vector2(w - 6.0, h - 2.0),
		Vector2(6.0, h - 2.0),
		Vector2(4.0, h - 4.0),
		Vector2(w - 6.0, h - 4.0),
		Vector2(w - 4.0, h - 6.0),
		Vector2(w - 4.0, 4.0),
	])
	draw_colored_polygon(dark_pts, _palette.frame_dark)

	# 5. Recessed double-ridge metallic groove channel (inset 6px)
	var groove_pts: PackedVector2Array = _chamfer_rect_closed(Rect2(6.0, 6.0, w - 12.0, h - 12.0), 4.0, 4.0, 4.0, 4.0)
	draw_polyline(groove_pts, _palette.frame_dark, 2.0, false)

	# Inner lip highlight along groove edge (top/left bright, bottom/right mid)
	var inner_lip_light: PackedVector2Array = PackedVector2Array([
		Vector2(8.0, h - 10.0),
		Vector2(8.0, 10.0),
		Vector2(10.0, 8.0),
		Vector2(w - 10.0, 8.0),
	])
	draw_polyline(inner_lip_light, _palette.frame_light, 2.0, false)

	var inner_lip_shadow: PackedVector2Array = PackedVector2Array([
		Vector2(w - 8.0, 10.0),
		Vector2(w - 8.0, h - 10.0),
		Vector2(w - 10.0, h - 8.0),
		Vector2(10.0, h - 8.0),
	])
	draw_polyline(inner_lip_shadow, _palette.frame_mid, 2.0, false)

	# 6. Four pixel-art corner filigree accents (notched seam + bright 2x2 studs)
	_draw_corner_studs(w, h)

	# 7. Crisp dark inner recess frame & chamber fallback fill
	var recess_pts: PackedVector2Array = _chamfer_rect_pts(Rect2(10.0, 10.0, w - 20.0, h - 20.0), 4.0, 4.0, 4.0, 4.0)
	draw_colored_polygon(recess_pts, _palette.outline)
	draw_rect(Rect2(12.0, 12.0, w - 24.0, h - 24.0), _palette.bg_edge, true)


func _draw_corner_studs(w: float, h: float) -> void:
	# Corner seam notches
	draw_rect(Rect2(4.0, 14.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(14.0, 4.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(w - 6.0, 14.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(w - 16.0, 4.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(4.0, h - 16.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(14.0, h - 6.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(w - 6.0, h - 16.0, 2.0, 2.0), _palette.outline, true)
	draw_rect(Rect2(w - 16.0, h - 6.0, 2.0, 2.0), _palette.outline, true)

	# Bright 2x2 corner studs
	draw_rect(Rect2(4.0, 4.0, 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(w - 6.0, 4.0, 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(4.0, h - 6.0, 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(w - 6.0, h - 6.0, 2.0, 2.0), _palette.frame_light, true)

	# Secondary edge rivet highlights
	draw_rect(Rect2(2.0, 16.0, 2.0, 4.0), _palette.frame_light, true)
	draw_rect(Rect2(w - 4.0, 16.0, 2.0, 4.0), _palette.frame_light, true)
	draw_rect(Rect2(2.0, h - 20.0, 2.0, 4.0), _palette.frame_light, true)
	draw_rect(Rect2(w - 4.0, h - 20.0, 2.0, 4.0), _palette.frame_light, true)


func _draw_inner_trim(w: float, h: float) -> void:
	var inset_rect: Rect2 = Rect2(4.0, 4.0, w - 8.0, h - 8.0)
	if inset_rect.size.x < 40.0 or inset_rect.size.y < 40.0:
		return
	var c_top: float = 12.0
	var c_bot: float = 18.0
	var poly: PackedVector2Array = _chamfer_rect_closed(inset_rect, c_top, c_top, c_bot, c_bot)

	var shadow_col: Color = _palette.outline
	shadow_col.a = 0.55
	draw_polyline(poly, shadow_col, 4.0, false)
	draw_polyline(poly, _palette.inner_trim, 2.0, false)

	# Bright 2x2 corner pips at each 45-degree chamfer midpoint
	var l: float = inset_rect.position.x
	var t: float = inset_rect.position.y
	var r: float = inset_rect.end.x
	var b: float = inset_rect.end.y
	draw_rect(Rect2(_snap(l + c_top * 0.5 - 1.0), _snap(t + c_top * 0.5 - 1.0), 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(_snap(r - c_top * 0.5 - 1.0), _snap(t + c_top * 0.5 - 1.0), 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(_snap(l + c_bot * 0.5 - 1.0), _snap(b - c_bot * 0.5 - 1.0), 2.0, 2.0), _palette.frame_light, true)
	draw_rect(Rect2(_snap(r - c_bot * 0.5 - 1.0), _snap(b - c_bot * 0.5 - 1.0), 2.0, 2.0), _palette.frame_light, true)

	# Small corner bracket ticks along top/bottom straight runs
	draw_rect(Rect2(l + c_top + 4.0, t + 2.0, 4.0, 2.0), _palette.inner_trim, true)
	draw_rect(Rect2(r - c_top - 8.0, t + 2.0, 4.0, 2.0), _palette.inner_trim, true)
	draw_rect(Rect2(l + c_bot + 4.0, b - 4.0, 4.0, 2.0), _palette.inner_trim, true)
	draw_rect(Rect2(r - c_bot - 8.0, b - 4.0, 4.0, 2.0), _palette.inner_trim, true)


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


func _chamfer_rect_closed(rect: Rect2, c_tl: float, c_tr: float, c_br: float, c_bl: float) -> PackedVector2Array:
	var pts: PackedVector2Array = _chamfer_rect_pts(rect, c_tl, c_tr, c_br, c_bl)
	pts.append(pts[0])
	return pts


func _snap(val: float) -> float:
	return floorf(val * 0.5) * 2.0
