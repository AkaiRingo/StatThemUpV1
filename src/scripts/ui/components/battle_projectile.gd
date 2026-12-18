class_name BattleProjectile
extends Node2D

## Deterministic parabolic/linear projectile rendering a pixelfx sheet (or bolt fallback)
## oriented along its velocity vector and firing its impact callback upon arrival.

var _start: Vector2 = Vector2.ZERO
var _end: Vector2 = Vector2.ZERO
var _duration: float = 0.25
var _arc_height: float = 0.0
var _vfx_name: String = ""
var _scale_mag: float = 1.0
var _tint: Color = Color.WHITE
var _additive: bool = false
var _delay_remaining: float = 0.0
var _elapsed: float = 0.0
var _speed_scale: float = 1.0
var _base_speed_mult: float = 1.0
var _target_uid: String = ""
var _on_impact: Callable = Callable()
var _completed: bool = false
var _started_visual: bool = false
var _vfx_player: VfxPlayer = null
var _fallback_poly: Polygon2D = null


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
	p_base_speed_mult: float = 1.0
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
	_delay_remaining = maxf(0.0, p_delay)
	_elapsed = 0.0
	_base_speed_mult = maxf(0.1, p_base_speed_mult)
	_speed_scale = maxf(0.1, p_speed_scale)
	_target_uid = p_target_uid
	_on_impact = p_on_impact
	_completed = false
	_started_visual = false

	position = _start
	rotation = _compute_tangent_angle(0.0)
	if _delay_remaining <= 0.0:
		_begin_flight()
	else:
		visible = false


func tick(delta: float) -> bool:
	if _completed:
		return true

	var step_dt: float = maxf(0.0, delta) * _speed_scale * _base_speed_mult
	if _delay_remaining > 0.0:
		_delay_remaining -= step_dt
		if _delay_remaining > 0.0:
			return false
		var overflow: float = -_delay_remaining
		_delay_remaining = 0.0
		_begin_flight()
		_elapsed += overflow
	else:
		_elapsed += step_dt

	var u: float = clampf(_elapsed / _duration, 0.0, 1.0)
	position = _compute_position_at(u)
	rotation = _compute_tangent_angle(u)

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
	_clear_visual()
	if is_inside_tree():
		queue_free()


func get_target_uid() -> String:
	return _target_uid


func get_vfx_name() -> String:
	return _vfx_name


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
	position = _start
	rotation = _compute_tangent_angle(0.0)
	_spawn_visual()


func _spawn_visual() -> void:
	_clear_visual()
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


func _clear_visual() -> void:
	if _vfx_player != null and is_instance_valid(_vfx_player):
		_vfx_player.stop_effect()
		_vfx_player.queue_free()
	_vfx_player = null
	if _fallback_poly != null and is_instance_valid(_fallback_poly):
		_fallback_poly.queue_free()
	_fallback_poly = null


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
	_clear_visual()
