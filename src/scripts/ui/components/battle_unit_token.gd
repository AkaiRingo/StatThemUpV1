class_name BattleUnitToken
extends Control

## On-field animated pixel-art fighter token displaying HP bar, Action Gauge, status pips,
## sprite-only melee leap / ranged cast motions, and looping status VFX overlays.

const GROUND_SHADOW_SHADER: Shader = preload("res://assets/shaders/arena_ground_shadow.gdshader")
const HERO_HP_COLOR: Color = Color(0.11, 0.51, 0.23, 1)
const ENEMY_HP_COLOR: Color = Color(0.88, 0.24, 0.26, 1)
const BOSS_HP_COLOR: Color = Color(0.96, 0.42, 0.20, 1)
const BUFF_PIP_COLOR: Color = Color(0.32, 0.88, 0.48, 1)
const DEBUFF_PIP_COLOR: Color = Color(0.94, 0.32, 0.34, 1)
const BASE_VISUAL_PIVOT_POS: Vector2 = Vector2(0.0, 12.0)
const BASE_SHADOW_POS: Vector2 = Vector2(40.0, 145.0)
const BOSS_SHADOW_Y_OFFSET: float = 15.0
const FOOT_OFFSET: Vector2 = Vector2(80.0, 157.0)
const MELEE_STOP_OFFSET_X: float = 72.0
const MELEE_WINDUP_DURATION: float = 0.10
const MELEE_PULLBACK_PX: float = 14.0
const MELEE_LEAP_IN_DURATION: float = 0.18
const MELEE_LEAP_BACK_DURATION: float = 0.17
const RANGED_WINDUP_DURATION: float = 0.10
const RANGED_RELEASE_DURATION: float = 0.14
const RANGED_RECOVER_DURATION: float = 0.16
const RANGED_PULLBACK_PX: float = 14.0
const RANGED_STEP_IN_PX: float = 26.0
const RANGED_HOP_HEIGHT_PX: float = 18.0
const CAST_RING_SEGMENTS: int = 12

enum MotionState {
	NONE = 0,
	LEAP_IN = 1,
	STRIKE = 2,
	LEAP_BACK = 3,
	RANGED_WINDUP = 4,
	RANGED_RELEASE = 5,
	RANGED_RECOVER = 6,
	MELEE_WINDUP = 7,
}

@onready var _status_dots_row: HBoxContainer = %StatusDotsRow
@onready var _hp_bar: DeltaProgressBar = %HpBar
@onready var _gauge_bar: ProgressBar = %GaugeBar
@onready var _ground_shadow: ColorRect = %GroundShadow
@onready var _visual_pivot: Control = %VisualPivot
@onready var _status_back_vfx_layer: Node2D = %StatusBackVfxLayer
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _status_front_vfx_layer: Node2D = %StatusFrontVfxLayer
@onready var _name_label: Label = %NameLabel

var _unit: CombatUnit = null
var _enemy_proxy_character: Character = null
var _hit_tween: Tween = null
var _hp_fill_style: StyleBoxFlat = null
var _shadow_material: ShaderMaterial = null
var _cast_ring: Line2D = null
var _base_shadow_pos: Vector2 = BASE_SHADOW_POS
var _base_shadow_scale: Vector2 = Vector2.ONE
var _base_visual_scale: Vector2 = Vector2.ONE
var _arena_lighting_cfg: Dictionary = {}
var _arena_depth_mist: float = 0.0
var _base_visual_modulate: Color = Color.WHITE
var _cast_accent_color: Color = Color(1.0, 0.94, 0.72, 1.0)
var _vfx_speed_scale: float = 1.0
var _status_vfx_players: Dictionary = {}

var _motion_state: MotionState = MotionState.NONE
var _motion_elapsed: float = 0.0
var _motion_duration: float = 0.0
var _motion_speed_mult: float = 1.0
var _leap_start_pivot_pos: Vector2 = BASE_VISUAL_PIVOT_POS
var _leap_end_pivot_pos: Vector2 = BASE_VISUAL_PIVOT_POS
var _leap_arc_height: float = 30.0
var _strike_hits_remaining: int = 0
var _strike_sub_elapsed: float = 0.0
var _strike_sub_interval: float = 0.09
var _strike_lunge_dir: float = 1.0
var _on_leap_impact: Callable = Callable()
var _on_leap_strike_extra: Callable = Callable()
var _on_leap_finished: Callable = Callable()
var _on_melee_launch: Callable = Callable()
var _on_ranged_release: Callable = Callable()


func bind_unit(unit: CombatUnit) -> void:
	_clear_status_vfx_overlays()
	reset_motion_immediate()
	_unit = unit
	_enemy_proxy_character = null
	_apply_binding()
	sync_from_unit(true)


func get_unit() -> CombatUnit:
	return _unit


func get_hp_bar() -> DeltaProgressBar:
	return _hp_bar


func sync_from_unit(immediate: bool = false) -> void:
	if not is_node_ready() or _unit == null:
		return

	var max_hp_f: float = float(maxi(1, _unit.max_hp))
	var cur_hp_f: float = float(maxi(0, _unit.current_hp))
	if immediate:
		_hp_bar.set_value_immediate(cur_hp_f, max_hp_f)
	else:
		_hp_bar.set_combat_value(cur_hp_f, max_hp_f)
	_hp_bar.set_shield_value(float(_unit.get_total_shield()))
	_gauge_bar.max_value = CombatEngine.ACTION_GAUGE_THRESHOLD
	_gauge_bar.value = clampf(_unit.action_gauge, 0.0, CombatEngine.ACTION_GAUGE_THRESHOLD)

	if _unit.is_alive():
		modulate.a = 1.0
		_character_visuals.auto_play = true
		if not is_motion_active():
			_update_ground_shadow(Vector2.ZERO, 0.0)
	else:
		modulate.a = 0.32
		_character_visuals.auto_play = false
		reset_motion_immediate()

	_rebuild_status_pips()
	_sync_status_vfx_overlays()


func start_melee_leap(
	target_landing_center: Vector2,
	hit_count: int,
	speed_mult: float,
	on_impact: Callable = Callable(),
	on_strike_extra: Callable = Callable(),
	on_finished: Callable = Callable(),
	cast_accent_color: Color = Color(1.0, 0.90, 0.58, 1.0),
	on_windup_release: Callable = Callable()
) -> void:
	if not is_node_ready() or _unit == null:
		return
	reset_motion_immediate()

	var resting_center: Vector2 = get_impact_center()
	var travel_delta: Vector2 = target_landing_center - resting_center
	_motion_speed_mult = maxf(0.1, speed_mult)
	_strike_lunge_dir = 1.0 if _unit.battle_side == CombatUnit.BattleSide.LEFT else -1.0
	_leap_start_pivot_pos = BASE_VISUAL_PIVOT_POS + Vector2(-MELEE_PULLBACK_PX * _strike_lunge_dir, 0.0)
	_leap_end_pivot_pos = BASE_VISUAL_PIVOT_POS + travel_delta
	_leap_arc_height = clampf(travel_delta.length() * 0.14, 24.0, 56.0)
	_strike_hits_remaining = maxi(1, hit_count) - 1
	_strike_sub_elapsed = 0.0
	_strike_sub_interval = 0.09
	_cast_accent_color = cast_accent_color
	_on_leap_impact = on_impact
	_on_leap_strike_extra = on_strike_extra
	_on_leap_finished = on_finished
	_on_melee_launch = on_windup_release

	_motion_state = MotionState.MELEE_WINDUP
	_motion_elapsed = 0.0
	_motion_duration = MELEE_WINDUP_DURATION
	_visual_pivot.position = BASE_VISUAL_PIVOT_POS
	_visual_pivot.scale = _base_visual_scale
	_visual_pivot.rotation = 0.0
	_visual_pivot.z_as_relative = true
	_visual_pivot.z_index = 10
	_character_visuals.play_animation(CharacterRigData.AnimState.ATTACK, true)
	_update_cast_ring(0.0, 32.0, 11.0, 0.25)


func start_ranged_cast(
	speed_mult: float = 1.0,
	cast_accent_color: Color = Color(1.0, 0.94, 0.72, 1.0),
	on_release: Callable = Callable()
) -> void:
	if not is_node_ready() or _unit == null:
		return
	if is_leaping():
		return
	_motion_speed_mult = maxf(0.1, speed_mult)
	_strike_lunge_dir = 1.0 if _unit.battle_side == CombatUnit.BattleSide.LEFT else -1.0
	_cast_accent_color = cast_accent_color
	_on_ranged_release = on_release
	_motion_state = MotionState.RANGED_WINDUP
	_motion_elapsed = 0.0
	_motion_duration = RANGED_WINDUP_DURATION
	_visual_pivot.position = BASE_VISUAL_PIVOT_POS
	_visual_pivot.scale = _base_visual_scale
	_visual_pivot.rotation = 0.0
	_visual_pivot.z_as_relative = true
	_visual_pivot.z_index = 10
	_character_visuals.play_animation(CharacterRigData.AnimState.ATTACK, true)
	_update_cast_ring(0.0, 32.0, 11.0, 0.25)


func tick_motion(delta: float) -> void:
	if _motion_state == MotionState.NONE or not is_node_ready():
		return

	var dt: float = maxf(0.0, delta) * _motion_speed_mult
	match _motion_state:
		MotionState.MELEE_WINDUP:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
			var pos_offset: Vector2 = Vector2(-MELEE_PULLBACK_PX * ease_u * _strike_lunge_dir, 4.0 * ease_u)
			_visual_pivot.position = BASE_VISUAL_PIVOT_POS + pos_offset
			_visual_pivot.scale = _base_visual_scale * Vector2(lerpf(1.0, 1.08, ease_u), lerpf(1.0, 0.90, ease_u))
			_visual_pivot.rotation = -0.10 * ease_u * _strike_lunge_dir
			_update_ground_shadow(Vector2(pos_offset.x, 0.0), 0.0)
			_apply_cast_highlight(0.45 * ease_u)
			_update_cast_ring(pos_offset.x, lerpf(32.0, 48.0, ease_u), lerpf(11.0, 16.0, ease_u), lerpf(0.25, 0.75, ease_u))
			if u >= 1.0:
				var launch_cb: Callable = _on_melee_launch
				_on_melee_launch = Callable()
				_motion_state = MotionState.LEAP_IN
				_motion_elapsed = 0.0
				_motion_duration = MELEE_LEAP_IN_DURATION
				_character_visuals.play_animation(CharacterRigData.AnimState.WALK, true)
				if launch_cb.is_valid():
					launch_cb.call()
		MotionState.LEAP_IN:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
			var base_pos: Vector2 = _leap_start_pivot_pos.lerp(_leap_end_pivot_pos, ease_u)
			var arc_y: float = -_leap_arc_height * 4.0 * u * (1.0 - u)
			_visual_pivot.position = base_pos + Vector2(0.0, arc_y)
			if u >= 1.0:
				_visual_pivot.position = _leap_end_pivot_pos
				_visual_pivot.scale = _base_visual_scale
				_visual_pivot.rotation = 0.0
				_hide_cast_ring()
				_update_ground_shadow(_leap_end_pivot_pos - BASE_VISUAL_PIVOT_POS, 0.0)
				_character_visuals.play_animation(CharacterRigData.AnimState.ATTACK, true)
				_character_visuals.set_animation_frame(1)
				var impact_cb: Callable = _on_leap_impact
				_on_leap_impact = Callable()
				if impact_cb.is_valid():
					impact_cb.call()
				_motion_state = MotionState.STRIKE
				_motion_elapsed = 0.0
				_strike_sub_elapsed = 0.0
				_motion_duration = (0.08 + float(_strike_hits_remaining) * _strike_sub_interval) if _strike_hits_remaining > 0 else 0.11
			else:
				var stretch: float = sin(u * PI) * 0.65
				_visual_pivot.scale = _base_visual_scale * Vector2(1.0 - 0.06 * stretch, 1.0 + 0.08 * stretch)
				_visual_pivot.rotation = lerpf(-0.10, 0.12, minf(1.0, u * 1.4)) * (1.0 - u * 0.6) * _strike_lunge_dir
				if u < 0.45:
					var ring_u: float = clampf(u / 0.45, 0.0, 1.0)
					_update_cast_ring(-MELEE_PULLBACK_PX * _strike_lunge_dir, lerpf(48.0, 64.0, ring_u), lerpf(16.0, 22.0, ring_u), lerpf(0.75, 0.0, ring_u))
				else:
					_hide_cast_ring()
				_apply_cast_highlight(lerpf(0.50, 0.20, u))
				_update_ground_shadow(base_pos - BASE_VISUAL_PIVOT_POS, -arc_y)
		MotionState.STRIKE:
			_motion_elapsed += dt
			if _strike_hits_remaining > 0:
				_strike_sub_elapsed += dt
				while _strike_hits_remaining > 0 and _strike_sub_elapsed >= _strike_sub_interval:
					_strike_sub_elapsed -= _strike_sub_interval
					_strike_hits_remaining -= 1
					_character_visuals.play_animation(CharacterRigData.AnimState.ATTACK, true)
					if _on_leap_strike_extra.is_valid():
						_on_leap_strike_extra.call()
			var su: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var lunge_x: float = sin(su * PI) * 8.0 * _strike_lunge_dir
			_visual_pivot.position = _leap_end_pivot_pos + Vector2(lunge_x, 0.0)
			_update_ground_shadow((_leap_end_pivot_pos - BASE_VISUAL_PIVOT_POS) + Vector2(lunge_x, 0.0), 0.0)
			_apply_cast_highlight(lerpf(0.25, 0.0, su))
			if _motion_elapsed >= _motion_duration:
				_motion_state = MotionState.LEAP_BACK
				_motion_elapsed = 0.0
				_motion_duration = MELEE_LEAP_BACK_DURATION
				if _hit_tween == null or not _hit_tween.is_valid():
					_character_visuals.modulate = _base_visual_modulate
				_character_visuals.play_animation(CharacterRigData.AnimState.WALK, true)
		MotionState.LEAP_BACK:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 1.8)
			var base_pos: Vector2 = _leap_end_pivot_pos.lerp(BASE_VISUAL_PIVOT_POS, ease_u)
			var arc_y: float = -(_leap_arc_height * 0.65) * 4.0 * u * (1.0 - u)
			_visual_pivot.position = base_pos + Vector2(0.0, arc_y)
			if u >= 1.0:
				_finish_leap_motion()
			else:
				_update_ground_shadow(base_pos - BASE_VISUAL_PIVOT_POS, -arc_y)
		MotionState.RANGED_WINDUP:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
			var pos_offset: Vector2 = Vector2(-RANGED_PULLBACK_PX * ease_u * _strike_lunge_dir, 4.0 * ease_u)
			_visual_pivot.position = BASE_VISUAL_PIVOT_POS + pos_offset
			_visual_pivot.scale = _base_visual_scale * Vector2(lerpf(1.0, 1.07, ease_u), lerpf(1.0, 0.92, ease_u))
			_visual_pivot.rotation = -0.09 * ease_u * _strike_lunge_dir
			_update_ground_shadow(Vector2(pos_offset.x, 0.0), 0.0)
			_apply_cast_highlight(0.42 * ease_u)
			_update_cast_ring(pos_offset.x, lerpf(32.0, 48.0, ease_u), lerpf(11.0, 16.0, ease_u), lerpf(0.25, 0.75, ease_u))
			if u >= 1.0:
				var release_cb: Callable = _on_ranged_release
				_on_ranged_release = Callable()
				_motion_state = MotionState.RANGED_RELEASE
				_motion_elapsed = 0.0
				_motion_duration = RANGED_RELEASE_DURATION
				_character_visuals.set_animation_frame(1)
				if release_cb.is_valid():
					release_cb.call()
		MotionState.RANGED_RELEASE:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var snap_u: float = 1.0 - pow(1.0 - u, 3.0)
			var x_off: float = lerpf(-RANGED_PULLBACK_PX, RANGED_STEP_IN_PX, snap_u) * _strike_lunge_dir
			var hop_y: float = -RANGED_HOP_HEIGHT_PX * sin(u * PI)
			var stretch: float = sin(u * PI)
			_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(x_off, hop_y)
			_visual_pivot.scale = _base_visual_scale * Vector2(1.0 - 0.07 * stretch, 1.0 + 0.09 * stretch)
			_visual_pivot.rotation = lerpf(-0.09, 0.11, snap_u) * _strike_lunge_dir
			_update_ground_shadow(Vector2(x_off, 0.0), -hop_y)
			_apply_cast_highlight(lerpf(0.55, 0.22, u))
			_update_cast_ring(x_off, lerpf(48.0, 64.0, u), lerpf(16.0, 22.0, u), lerpf(0.75, 0.0, u))
			if u >= 1.0:
				_motion_state = MotionState.RANGED_RECOVER
				_motion_elapsed = 0.0
				_motion_duration = RANGED_RECOVER_DURATION
				_hide_cast_ring()
				_character_visuals.set_animation_frame(2)
		MotionState.RANGED_RECOVER:
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
			var x_off: float = lerpf(RANGED_STEP_IN_PX, 0.0, ease_u) * _strike_lunge_dir
			var settle_y: float = -4.0 * sin(u * PI)
			_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(x_off, settle_y)
			_visual_pivot.scale = _base_visual_scale
			_visual_pivot.rotation = lerpf(0.11, 0.0, ease_u) * _strike_lunge_dir
			_update_ground_shadow(Vector2(x_off, 0.0), -settle_y)
			_apply_cast_highlight(lerpf(0.22, 0.0, ease_u))
			if u >= 1.0:
				_finish_ranged_motion()


func reset_motion_immediate() -> void:
	_motion_state = MotionState.NONE
	_motion_elapsed = 0.0
	_motion_duration = 0.0
	_strike_hits_remaining = 0
	_strike_sub_elapsed = 0.0
	_on_leap_impact = Callable()
	_on_leap_strike_extra = Callable()
	_on_leap_finished = Callable()
	_on_melee_launch = Callable()
	_on_ranged_release = Callable()
	_kill_hit_tween()
	_hide_cast_ring()
	if is_node_ready():
		_visual_pivot.position = BASE_VISUAL_PIVOT_POS
		_visual_pivot.scale = _base_visual_scale
		_visual_pivot.rotation = 0.0
		_visual_pivot.z_as_relative = true
		_visual_pivot.z_index = 0
		_update_ground_shadow(Vector2.ZERO, 0.0)
		_character_visuals.position = Vector2.ZERO
		_character_visuals.modulate = _base_visual_modulate
		_character_visuals.play_animation(CharacterRigData.AnimState.IDLE, false)


func play_attack_anim() -> void:
	start_ranged_cast(1.0)


func play_hit_anim(knockback_dir: float = 0.0) -> void:
	if not is_node_ready() or _unit == null or not is_inside_tree():
		return
	_kill_hit_tween()
	var dir: float = knockback_dir
	if is_zero_approx(dir):
		dir = -1.0 if _unit.battle_side == CombatUnit.BattleSide.LEFT else 1.0
	_character_visuals.position = Vector2.ZERO
	_character_visuals.modulate = _base_visual_modulate
	var tw: Tween = create_tween()
	_hit_tween = tw
	tw.set_parallel(true)
	tw.tween_property(_character_visuals, "modulate", Color(1.0, 0.45, 0.45, 1.0), 0.05)
	tw.tween_property(_character_visuals, "position:x", dir * 6.0, 0.05)
	tw.chain().set_parallel(true)
	tw.tween_property(_character_visuals, "modulate", _base_visual_modulate, 0.12)
	tw.tween_property(_character_visuals, "position:x", 0.0, 0.12)


func set_vfx_speed_scale(mult: float) -> void:
	_vfx_speed_scale = maxf(0.1, mult)
	if is_leaping() or is_ranged_casting():
		_motion_speed_mult = _vfx_speed_scale
	for vfx_name: Variant in _status_vfx_players.keys():
		var player: VfxPlayer = _status_vfx_players[vfx_name] as VfxPlayer
		if player != null and is_instance_valid(player):
			player.set_playback_speed(_vfx_speed_scale)


func get_floating_number_anchor() -> Vector2:
	return position + Vector2(size.x * 0.5, 25.0)


func get_impact_center() -> Vector2:
	return position + Vector2(80.0, 101.0)


func get_feet_anchor() -> Vector2:
	return position + FOOT_OFFSET


func get_projectile_origin() -> Vector2:
	if _unit == null or _unit.battle_side == CombatUnit.BattleSide.LEFT:
		return position + Vector2(126.0, 93.0)
	return position + Vector2(34.0, 93.0)


func get_melee_landing_center(attacker_is_hero: bool) -> Vector2:
	var offset_x: float = -MELEE_STOP_OFFSET_X if attacker_is_hero else MELEE_STOP_OFFSET_X
	return get_impact_center() + Vector2(offset_x, 0.0)


func is_leaping() -> bool:
	return (
		_motion_state == MotionState.MELEE_WINDUP
		or _motion_state == MotionState.LEAP_IN
		or _motion_state == MotionState.STRIKE
		or _motion_state == MotionState.LEAP_BACK
	)


func is_ranged_casting() -> bool:
	return (
		_motion_state == MotionState.RANGED_WINDUP
		or _motion_state == MotionState.RANGED_RELEASE
		or _motion_state == MotionState.RANGED_RECOVER
	)


func is_cast_ring_visible() -> bool:
	return _cast_ring != null and is_instance_valid(_cast_ring) and _cast_ring.visible


func is_motion_active() -> bool:
	return _motion_state != MotionState.NONE


func get_visual_pivot_position() -> Vector2:
	return _visual_pivot.position if _visual_pivot != null else BASE_VISUAL_PIVOT_POS


func get_visual_scale_magnitude() -> float:
	return absf(_base_visual_scale.x)


func get_ground_shadow() -> ColorRect:
	return _ground_shadow


func apply_arena_lighting(config: Dictionary, depth_mist_amount: float = 0.0) -> void:
	_arena_lighting_cfg = config.duplicate()
	_arena_depth_mist = clampf(depth_mist_amount, 0.0, 0.5)
	if _shadow_material != null:
		var shadow_col: Color = _arena_lighting_cfg.get("ground_shadow_color", Color(0.04, 0.05, 0.08, 1.0)) as Color
		_shadow_material.set_shader_parameter(&"shadow_color", shadow_col)
	if is_node_ready() and _character_visuals != null:
		_character_visuals.set_arena_lighting(
			bool(_arena_lighting_cfg.get("enabled", false)),
			_arena_lighting_cfg,
			_arena_depth_mist
		)


func get_active_status_vfx_names() -> Array[String]:
	var names: Array[String] = []
	for key: Variant in _status_vfx_players.keys():
		var player: VfxPlayer = _status_vfx_players[key] as VfxPlayer
		if player != null and is_instance_valid(player):
			names.append(str(key))
	names.sort()
	return names


func _ready() -> void:
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = GROUND_SHADOW_SHADER
	_ground_shadow.material = _shadow_material
	_cast_ring = _create_cast_ring()
	add_child(_cast_ring)
	move_child(_cast_ring, _ground_shadow.get_index() + 1)
	_apply_binding()
	if not _arena_lighting_cfg.is_empty():
		apply_arena_lighting(_arena_lighting_cfg, _arena_depth_mist)
	sync_from_unit(true)


func _exit_tree() -> void:
	_kill_hit_tween()
	_clear_status_vfx_overlays()
	_hide_cast_ring()
	_motion_state = MotionState.NONE
	_on_leap_impact = Callable()
	_on_leap_strike_extra = Callable()
	_on_leap_finished = Callable()
	_on_melee_launch = Callable()
	_on_ranged_release = Callable()


func _finish_leap_motion() -> void:
	_motion_state = MotionState.NONE
	_motion_elapsed = 0.0
	_motion_duration = 0.0
	_strike_hits_remaining = 0
	_hide_cast_ring()
	if is_node_ready():
		_visual_pivot.position = BASE_VISUAL_PIVOT_POS
		_visual_pivot.scale = _base_visual_scale
		_visual_pivot.rotation = 0.0
		_visual_pivot.z_as_relative = true
		_visual_pivot.z_index = 0
		_update_ground_shadow(Vector2.ZERO, 0.0)
		if _hit_tween == null or not _hit_tween.is_valid():
			_character_visuals.modulate = _base_visual_modulate
		_character_visuals.play_animation(CharacterRigData.AnimState.IDLE, false)
	var fin_cb: Callable = _on_leap_finished
	_on_leap_impact = Callable()
	_on_leap_strike_extra = Callable()
	_on_leap_finished = Callable()
	_on_melee_launch = Callable()
	if fin_cb.is_valid():
		fin_cb.call()


func _finish_ranged_motion() -> void:
	_motion_state = MotionState.NONE
	_motion_elapsed = 0.0
	_motion_duration = 0.0
	_on_ranged_release = Callable()
	_hide_cast_ring()
	if is_node_ready():
		_visual_pivot.position = BASE_VISUAL_PIVOT_POS
		_visual_pivot.scale = _base_visual_scale
		_visual_pivot.rotation = 0.0
		_visual_pivot.z_as_relative = true
		_visual_pivot.z_index = 0
		_update_ground_shadow(Vector2.ZERO, 0.0)
		if _hit_tween == null or not _hit_tween.is_valid():
			_character_visuals.modulate = _base_visual_modulate
		_character_visuals.play_animation(CharacterRigData.AnimState.IDLE, false)


func _create_cast_ring() -> Line2D:
	var ring: Line2D = Line2D.new()
	ring.closed = true
	ring.width = 3.0
	ring.joint_mode = Line2D.LINE_JOINT_SHARP
	ring.antialiased = false
	ring.visible = false
	return ring


func _update_cast_ring(ground_offset_x: float, rx: float, ry: float, alpha: float) -> void:
	if _cast_ring == null or not is_instance_valid(_cast_ring):
		return
	var eff_rx: float = rx * _base_shadow_scale.x
	var eff_ry: float = ry * _base_shadow_scale.y
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(CAST_RING_SEGMENTS)
	for i: int in range(CAST_RING_SEGMENTS):
		var angle: float = (float(i) / float(CAST_RING_SEGMENTS)) * TAU
		pts[i] = Vector2(cos(angle) * eff_rx, sin(angle) * eff_ry)
	_cast_ring.points = pts
	_cast_ring.position = _base_shadow_pos + Vector2(40.0, 12.0) + Vector2(ground_offset_x, 0.0)
	_cast_ring.default_color = Color(_cast_accent_color.r, _cast_accent_color.g, _cast_accent_color.b, clampf(alpha, 0.0, 1.0))
	_cast_ring.visible = alpha > 0.01


func _hide_cast_ring() -> void:
	if _cast_ring != null and is_instance_valid(_cast_ring):
		_cast_ring.visible = false


func _apply_cast_highlight(amount: float) -> void:
	if not is_node_ready() or _character_visuals == null:
		return
	if _hit_tween != null and _hit_tween.is_valid():
		return
	var flash_col: Color = Color(
		minf(1.5, _base_visual_modulate.r + _cast_accent_color.r * 0.45),
		minf(1.5, _base_visual_modulate.g + _cast_accent_color.g * 0.45),
		minf(1.5, _base_visual_modulate.b + _cast_accent_color.b * 0.45),
		_base_visual_modulate.a
	)
	_character_visuals.modulate = _base_visual_modulate.lerp(flash_col, clampf(amount, 0.0, 1.0))


func _kill_hit_tween() -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_hit_tween = null


func _apply_binding() -> void:
	if not is_node_ready() or _unit == null:
		return

	_name_label.text = _unit.get_battlefield_label()
	var is_left_side: bool = (_unit.battle_side == CombatUnit.BattleSide.LEFT)
	if _hp_fill_style != null:
		if is_left_side:
			_hp_fill_style.bg_color = HERO_HP_COLOR
		elif _unit.is_boss:
			_hp_fill_style.bg_color = BOSS_HP_COLOR
		else:
			_hp_fill_style.bg_color = ENEMY_HP_COLOR

	var scale_mag: float = 1.24 if _unit.is_boss else 1.0
	_base_visual_scale = Vector2(scale_mag if is_left_side else -scale_mag, scale_mag)
	_visual_pivot.scale = _base_visual_scale
	_visual_pivot.rotation = 0.0
	if _unit.is_boss:
		_base_shadow_pos = BASE_SHADOW_POS + Vector2(0.0, BOSS_SHADOW_Y_OFFSET)
		_base_shadow_scale = Vector2(1.26, 1.24)
	else:
		_base_shadow_pos = BASE_SHADOW_POS
		_base_shadow_scale = Vector2.ONE

	if _unit.character != null:
		_base_visual_modulate = Color(1, 1, 1, 1)
		_character_visuals.modulate = _base_visual_modulate
		_character_visuals.init(_unit.character)
	else:
		var arch_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
		var tint_color: Color = Color.WHITE
		if _unit.enemy_def != null and _unit.enemy_def.sprite_texture != null:
			_base_visual_modulate = _unit.enemy_def.visual_tint
			_character_visuals.modulate = _base_visual_modulate
			_character_visuals.init_static_sprite(_unit.enemy_def.sprite_texture)
		else:
			if _unit.enemy_def != null:
				arch_class_id = _unit.enemy_def.archetype_class_id
				tint_color = _unit.enemy_def.visual_tint
			else:
				if not _unit.fallback_archetype_class_id.is_empty():
					arch_class_id = _unit.fallback_archetype_class_id
				tint_color = _unit.fallback_visual_tint
			_base_visual_modulate = tint_color
			_character_visuals.modulate = _base_visual_modulate
			if _enemy_proxy_character == null:
				_enemy_proxy_character = Character.new(
					_unit.uid,
					_unit.display_name,
					0,
					"",
					0,
					arch_class_id
				)
			_character_visuals.init(_enemy_proxy_character)
	_update_ground_shadow(Vector2.ZERO, 0.0)


func _update_ground_shadow(ground_offset: Vector2, jump_height_px: float) -> void:
	if not is_node_ready() or _ground_shadow == null:
		return
	var h_ratio: float = clampf(maxf(0.0, jump_height_px) / 56.0, 0.0, 1.0)
	_ground_shadow.position = _base_shadow_pos + ground_offset
	_ground_shadow.scale = _base_shadow_scale * (1.0 - h_ratio * 0.34)
	if _shadow_material != null:
		var alive_mult: float = 1.0 if (_unit == null or _unit.is_alive()) else 0.45
		_shadow_material.set_shader_parameter(&"opacity", (1.0 - h_ratio * 0.48) * alive_mult)


func _rebuild_status_pips() -> void:
	for child: Node in _status_dots_row.get_children():
		_status_dots_row.remove_child(child)
		child.queue_free()

	if _unit == null:
		return
	var shown: int = 0
	for entry: Dictionary in _unit.get_status_ui_dicts():
		if shown >= 5:
			break
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = Vector2(8, 8)
		pip.color = DEBUFF_PIP_COLOR if bool(entry.get("is_debuff", false)) else BUFF_PIP_COLOR
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_dots_row.add_child(pip)
		shown += 1


func _sync_status_vfx_overlays() -> void:
	if not is_node_ready() or _unit == null or not _unit.is_alive():
		_clear_status_vfx_overlays()
		return

	var candidates: Array[Dictionary] = []
	for inst: StatusEffectInstance in _unit.status_effects:
		if inst == null or inst.is_expired() or inst.definition == null:
			continue
		var spec: Dictionary = CombatVisualProfile.get_status_loop_spec(inst.definition.kind)
		var vfx_name: String = str(spec.get("vfx_name", ""))
		if vfx_name.is_empty():
			continue
		candidates.append({
			"vfx_name": vfx_name,
			"priority": int(spec.get("priority", 0)),
			"spec": spec,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a["priority"])
		var pb: int = int(b["priority"])
		if pa != pb:
			return pa > pb
		return str(a["vfx_name"]) < str(b["vfx_name"])
	)

	var desired_specs: Dictionary = {}
	for cand: Dictionary in candidates:
		var vfx_name: String = str(cand["vfx_name"])
		if desired_specs.has(vfx_name):
			continue
		desired_specs[vfx_name] = cand["spec"]
		if desired_specs.size() >= CombatVisualProfile.MAX_STATUS_OVERLAYS_PER_UNIT:
			break

	var existing_keys: Array = _status_vfx_players.keys()
	for raw_key: Variant in existing_keys:
		var key_str: String = str(raw_key)
		if not desired_specs.has(key_str):
			var old_player: VfxPlayer = _status_vfx_players[key_str] as VfxPlayer
			_status_vfx_players.erase(key_str)
			if old_player != null and is_instance_valid(old_player):
				old_player.stop_effect()
				old_player.queue_free()

	for vfx_name: Variant in desired_specs.keys():
		var key_str: String = str(vfx_name)
		var spec: Dictionary = desired_specs[key_str] as Dictionary
		var target_layer: Node2D = _status_back_vfx_layer if bool(spec.get("behind", false)) else _status_front_vfx_layer
		var existing: VfxPlayer = _status_vfx_players.get(key_str, null) as VfxPlayer
		if existing != null and is_instance_valid(existing) and existing.get_parent() == target_layer:
			existing.set_playback_speed(_vfx_speed_scale)
			continue
		if existing != null and is_instance_valid(existing):
			existing.stop_effect()
			existing.queue_free()
		var scale_mag: float = float(spec.get("scale", 1.0))
		var offset_pos: Vector2 = spec.get("offset", Vector2.ZERO) as Vector2
		var additive: bool = bool(spec.get("additive", false))
		var spawned: VfxPlayer = VfxPlayer.spawn_at(
			target_layer,
			key_str,
			offset_pos,
			Vector2(scale_mag, scale_mag),
			false,
			additive,
			VfxSheetLoader.DEFAULT_VFX_DIR,
			_vfx_speed_scale,
			Color.WHITE
		)
		if spawned != null:
			_status_vfx_players[key_str] = spawned


func _clear_status_vfx_overlays() -> void:
	for key: Variant in _status_vfx_players.keys():
		var player: VfxPlayer = _status_vfx_players[key] as VfxPlayer
		if player != null and is_instance_valid(player):
			player.stop_effect()
			player.queue_free()
	_status_vfx_players.clear()
