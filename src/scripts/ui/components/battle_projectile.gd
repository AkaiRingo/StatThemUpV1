class_name BattleProjectile
extends Node2D

## Deterministic parabolic/linear projectile rendering a pixelfx sheet (or bolt fallback)
## oriented along its velocity vector and firing its impact callback upon arrival.

const TRAIL_SPAN: float = 0.24
const TRAIL_SEGMENTS: int = 6
const REFERENCE_DISTANCE_PX: float = 440.0
const MIN_FLIGHT_DURATION_SEC: float = 0.14
const MAX_FLIGHT_DURATION_SEC: float = 0.90


static func compute_travel_duration(
	start_pos: Vector2,
	end_pos: Vector2,
	reference_duration: float,
	pace_scale: float = 1.0
) -> float:
	var dist: float = start_pos.distance_to(end_pos)
	var base_dur: float = maxf(0.04, reference_duration) / maxf(0.1, pace_scale)
	return clampf(base_dur * (dist / REFERENCE_DISTANCE_PX), MIN_FLIGHT_DURATION_SEC, MAX_FLIGHT_DURATION_SEC)


static func compute_scaled_arc(start_pos: Vector2, end_pos: Vector2, base_arc: float) -> float:
	if is_zero_approx(base_arc):
		return 0.0
	var dist: float = start_pos.distance_to(end_pos)
	return base_arc * clampf(dist / REFERENCE_DISTANCE_PX, 0.45, 1.35)

var _start: Vector2 = Vector2.ZERO
var _end: Vector2 = Vector2.ZERO
var _duration: float = 0.25
var _arc_height: float = 0.0
var _vfx_name: String = ""
var _scale_mag: float = 1.0
var _tint: Color = Color.WHITE
var _additive: bool = false
var _trail_color: Color = Color(1.0, 0.95, 0.80, 1.0)
var _trail_width: float = 14.0
var _delay_remaining: float = 0.0
var _elapsed: float = 0.0
var _speed_scale: float = 1.0
var _base_speed_mult: float = 1.0
var _target_uid: String = ""
var _on_impact: Callable = Callable()
var _on_launch: Callable = Callable()
var _completed: bool = false
var _started_visual: bool = false
var _vfx_player: VfxPlayer = null
var _fallback_poly: Polygon2D = null
var _trail_glow: Line2D = null
var _trail_core: Line2D = null


func launch(
	p_start: Vector2,
	p_end: Vector2,
	p_duration: float,
	p_arc_height: float,
	p_vfx_name: String,
	p_scale: float,
	p_tint: Color,
	p_additive: bool,
	p_delay: float,
	p_speed_scale: float,
	p_target_uid: String,
	p_on_impact: Callable = Callable(),
	p_base_speed_mult: float = 1.0,
	p_trail_color: Color = Color(1.0, 0.95, 0.80, 1.0),
	p_trail_width: float = 14.0,
	p_on_launch: Callable = Callable()
) -> void:
	_clear_visual()
	_start = p_start
	_end = p_end
	_duration = maxf(0.02, p_duration)
	_arc_height = p_arc_height
	_vfx_name = p_vfx_name
	_scale_mag = maxf(0.1, p_scale)
	_tint = p_tint
	_additive = p_additive
	_trail_color = p_trail_color
	_trail_width = maxf(2.0, p_trail_width)
	_delay_remaining = maxf(0.0, p_delay)
	_elapsed = 0.0
	_base_speed_mult = maxf(0.1, p_base_speed_mult)
	_speed_scale = maxf(0.1, p_speed_scale)
	_target_uid = p_target_uid
	_on_impact = p_on_impact
	_on_launch = p_on_launch
	_completed = false
	_started_visual = false

	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = _start
	rotation = _compute_tangent_angle(0.0)
	if _delay_remaining <= 0.0:
		_begin_flight()
	else:
		visible = false


func tick(delta: float) -> bool:
	if _completed:
		return true

	var base_dt: float = maxf(0.0, delta) * _speed_scale
	if _delay_remaining > 0.0:
		_delay_remaining -= base_dt
		if _delay_remaining > 0.0:
			return false
		var overflow: float = -_delay_remaining
		_delay_remaining = 0.0
		_begin_flight()
		_elapsed += overflow * _base_speed_mult
	else:
		_elapsed += base_dt * _base_speed_mult

	var u: float = clampf(_elapsed / _duration, 0.0, 1.0)
	position = _compute_position_at(u)
	rotation = _compute_tangent_angle(u)
	_update_trail(u)

	if u >= 1.0:
		_completed = true
		position = _end
		if _vfx_player != null and is_instance_valid(_vfx_player):
			_vfx_player.stop_effect()
		var cb: Callable = _on_impact
		_on_impact = Callable()
		if cb.is_valid():
			cb.call()
		return true
	return false


func set_playback_speed(p_speed_scale: float) -> void:
	_speed_scale = maxf(0.1, p_speed_scale)
	if _vfx_player != null and is_instance_valid(_vfx_player):
		_vfx_player.set_playback_speed(_speed_scale * _base_speed_mult)


func cancel_and_free() -> void:
	_completed = true
	_on_impact = Callable()
	_on_launch = Callable()
	_clear_visual()
	if is_inside_tree():
		queue_free()


func get_target_uid() -> String:
	return _target_uid


func get_vfx_name() -> String:
	return _vfx_name


func get_scale_magnitude() -> float:
	return _scale_mag


func get_duration() -> float:
	return _duration


func has_trail() -> bool:
	return _trail_glow != null and is_instance_valid(_trail_glow) and _trail_core != null and is_instance_valid(_trail_core)


func get_trail_point_count() -> int:
	if _trail_glow != null and is_instance_valid(_trail_glow):
		return _trail_glow.points.size()
	return 0


func get_progress() -> float:
	if _duration <= 0.0:
		return 1.0 if _completed else 0.0
	return clampf(_elapsed / _duration, 0.0, 1.0)


func is_completed() -> bool:
	return _completed


func _begin_flight() -> void:
	if _started_visual:
		return
	_started_visual = true
	visible = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = _start
	rotation = _compute_tangent_angle(0.0)
	_spawn_visual()
	_update_trail(0.0)
	var launch_cb: Callable = _on_launch
	_on_launch = Callable()
	if launch_cb.is_valid():
		launch_cb.call()


func _spawn_visual() -> void:
	_clear_visual()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var taper: Curve = Curve.new()
	taper.add_point(Vector2(0.0, 0.0))
	taper.add_point(Vector2(1.0, 1.0))

	var glow_grad: Gradient = Gradient.new()
	glow_grad.set_color(0, Color(_trail_color.r, _trail_color.g, _trail_color.b, 0.0))
	glow_grad.set_color(1, Color(_trail_color.r, _trail_color.g, _trail_color.b, 0.38))

	_trail_glow = Line2D.new()
	_trail_glow.width = _trail_width
	_trail_glow.width_curve = taper
	_trail_glow.gradient = glow_grad
	_trail_glow.joint_mode = Line2D.LINE_JOINT_SHARP
	_trail_glow.begin_cap_mode = Line2D.LINE_CAP_BOX
	_trail_glow.end_cap_mode = Line2D.LINE_CAP_BOX
	_trail_glow.antialiased = false
	add_child(_trail_glow)

	var core_mid: Color = _trail_color.lerp(Color.WHITE, 0.55)
	var core_grad: Gradient = Gradient.new()
	core_grad.set_color(0, Color(core_mid.r, core_mid.g, core_mid.b, 0.0))
	core_grad.set_color(1, Color(1.0, 1.0, 1.0, 0.72))

	_trail_core = Line2D.new()
	_trail_core.width = maxf(2.0, _trail_width * 0.42)
	_trail_core.width_curve = taper
	_trail_core.gradient = core_grad
	_trail_core.joint_mode = Line2D.LINE_JOINT_SHARP
	_trail_core.begin_cap_mode = Line2D.LINE_CAP_BOX
	_trail_core.end_cap_mode = Line2D.LINE_CAP_BOX
	_trail_core.antialiased = false
	add_child(_trail_core)

	var effective_speed: float = _speed_scale * _base_speed_mult
	if not _vfx_name.is_empty():
		var player: VfxPlayer = VfxPlayer.new()
		player.scale = Vector2(_scale_mag, _scale_mag)
		add_child(player)
		if player.play_effect(_vfx_name, false, false, _additive, VfxSheetLoader.DEFAULT_VFX_DIR, effective_speed, _tint):
			_vfx_player = player
			return
		player.queue_free()

	var bolt: Polygon2D = Polygon2D.new()
	bolt.polygon = PackedVector2Array([
		Vector2(-6.0, -2.0),
		Vector2(6.0, 0.0),
		Vector2(-6.0, 2.0),
	])
	bolt.color = _tint
	add_child(bolt)
	_fallback_poly = bolt


func _update_trail(u: float) -> void:
	if _trail_glow == null or _trail_core == null:
		return
	var u_start: float = maxf(0.0, u - TRAIL_SPAN)
	if u - u_start < 0.005:
		var empty_pts: PackedVector2Array = PackedVector2Array()
		_trail_glow.points = empty_pts
		_trail_core.points = empty_pts
		return
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(TRAIL_SEGMENTS + 1)
	for i: int in range(TRAIL_SEGMENTS + 1):
		var t: float = float(i) / float(TRAIL_SEGMENTS)
		var s: float = lerpf(u_start, u, t)
		var world_pt: Vector2 = _compute_position_at(s)
		pts[i] = (world_pt - position).rotated(-rotation)
	_trail_glow.points = pts
	_trail_core.points = pts


func _clear_visual() -> void:
	if _vfx_player != null and is_instance_valid(_vfx_player):
		_vfx_player.stop_effect()
		_vfx_player.queue_free()
	_vfx_player = null
	if _fallback_poly != null and is_instance_valid(_fallback_poly):
		_fallback_poly.queue_free()
	_fallback_poly = null
	if _trail_glow != null and is_instance_valid(_trail_glow):
		_trail_glow.queue_free()
	_trail_glow = null
	if _trail_core != null and is_instance_valid(_trail_core):
		_trail_core.queue_free()
	_trail_core = null


func _compute_position_at(u: float) -> Vector2:
	var base: Vector2 = _start.lerp(_end, u)
	var arc_y: float = -_arc_height * 4.0 * u * (1.0 - u)
	return base + Vector2(0.0, arc_y)


func _compute_tangent_angle(u: float) -> float:
	var u0: float = clampf(u, 0.0, 0.98)
	var u1: float = minf(1.0, u0 + 0.02)
	var delta_vec: Vector2 = _compute_position_at(u1) - _compute_position_at(u0)
	if delta_vec.length_squared() > 0.0001:
		return delta_vec.angle()
	var fallback_vec: Vector2 = _end - _start
	if fallback_vec.length_squared() > 0.0001:
		return fallback_vec.angle()
	return 0.0


func _exit_tree() -> void:
	_on_impact = Callable()
	_on_launch = Callable()
	_clear_visual()
