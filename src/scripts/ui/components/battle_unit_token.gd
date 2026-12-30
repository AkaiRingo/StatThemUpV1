class_name BattleUnitToken
extends Control

## On-field animated pixel-art fighter token displaying HP bar, Action Gauge, status pips,
## sprite-only melee leap / ranged cast motions, and looping status VFX overlays.

signal hud_visibility_changed()

const GROUND_SHADOW_SHADER: Shader = preload("res://assets/shaders/arena_ground_shadow.gdshader")
const HERO_HP_COLOR: Color = Color(0.11, 0.51, 0.23, 1)
const ENEMY_HP_COLOR: Color = Color(0.88, 0.24, 0.26, 1)
const BOSS_HP_COLOR: Color = Color(0.96, 0.42, 0.20, 1)
const OVERFLOW_HP_COLOR: Color = Color(0.72, 0.34, 0.96, 1.0)
const OVERFLOW_SCALE_MAG: float = 1.10
const OVERFLOW_AURA_COLOR: Color = Color(0.78, 0.46, 1.0, 0.82)
const OVERFLOW_NAME_COLOR: Color = Color(0.96, 0.82, 1.0, 1.0)
const OVERFLOW_TINT_MIX: Color = Color(0.92, 0.72, 1.0, 1.0)
const HUD_HEAD_GAP_PX: float = 6.0
const DEFAULT_CHIBI_TOP_RATIO: float = 0.22
const ENEMY_HUD_BADGE_HEIGHT: float = 36.0
const ENEMY_HUD_BADGE_WIDTH: float = 40.0
const HERO_HUD_HEIGHT: float = 14.0
const HERO_BAR_SIZE: Vector2 = Vector2(72.0, 8.0)
const BOSS_BAR_SIZE: Vector2 = Vector2(84.0, 9.0)
const ENEMY_GAUGE_HEIGHT: float = 4.0
const TURN_RING_HERO_COLOR: Color = Color(0.98, 0.84, 0.36, 0.90)
const TURN_RING_ENEMY_COLOR: Color = Color(1.0, 0.50, 0.32, 0.90)
const BASE_VISUAL_PIVOT_POS: Vector2 = Vector2(0.0, 12.0)
const BASE_SHADOW_POS: Vector2 = Vector2(40.0, 145.0)
const BOSS_SHADOW_Y_OFFSET: float = 15.0
const FOOT_OFFSET: Vector2 = Vector2(80.0, 157.0)
const MELEE_STOP_OFFSET_X: float = 72.0
const MELEE_WINDUP_DURATION: float = 0.10
const MELEE_PULLBACK_PX: float = 14.0
const MELEE_LEAP_IN_DURATION: float = 0.18
const MELEE_LEAP_BACK_DURATION: float = 0.17
const MELEE_LEAP_IN_SPEED_PX_PER_SEC: float = 1350.0
const MELEE_LEAP_BACK_SPEED_PX_PER_SEC: float = 1600.0
const MELEE_LEAP_IN_MIN_DURATION: float = 0.14
const MELEE_LEAP_IN_MAX_DURATION: float = 0.32
const MELEE_LEAP_BACK_MIN_DURATION: float = 0.13
const MELEE_LEAP_BACK_MAX_DURATION: float = 0.28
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
	ENTRY_RUN = 8,
	ENTRY_LEAP = 9,
}

@onready var _top_hud_container: HBoxContainer = %TopHudContainer
@onready var _bars_vbox: VBoxContainer = %BarsVBox
@onready var _hp_bar: DeltaProgressBar = %HpBar
@onready var _gauge_bar: ProgressBar = %GaugeBar
@onready var _ground_shadow: ColorRect = %GroundShadow
@onready var _visual_pivot: Control = %VisualPivot
@onready var _status_back_vfx_layer: Node2D = %StatusBackVfxLayer
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _status_front_vfx_layer: Node2D = %StatusFrontVfxLayer
@onready var _name_label: Label = %NameLabel

static var _sprite_top_ratio_cache: Dictionary = {}

var _unit: CombatUnit = null
var _enemy_proxy_character: Character = null
var _hit_tween: Tween = null
var _hp_fill_style: StyleBoxFlat = null
var _shadow_material: ShaderMaterial = null
var _cast_ring: Line2D = null
var _turn_ring: Line2D = null
var _overflow_ring: Line2D = null
var _active_turn_highlighted: bool = false
var _base_hud_y: float = 24.0
var _hud_vertical_offset: float = 0.0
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
var _motion_pace_scale: float = 1.0
var _leap_start_pivot_pos: Vector2 = BASE_VISUAL_PIVOT_POS
var _leap_end_pivot_pos: Vector2 = BASE_VISUAL_PIVOT_POS
var _leap_arc_height: float = 30.0
var _leap_in_duration: float = MELEE_LEAP_IN_DURATION
var _leap_back_duration: float = MELEE_LEAP_BACK_DURATION
var _strike_hits_remaining: int = 0
var _strike_sub_elapsed: float = 0.0
var _strike_sub_interval: float = 0.09
var _strike_lunge_dir: float = 1.0
var _on_leap_impact: Callable = Callable()
var _on_leap_strike_extra: Callable = Callable()
var _on_leap_finished: Callable = Callable()
var _on_melee_launch: Callable = Callable()
var _on_ranged_release: Callable = Callable()
var _entry_delay_remaining: float = 0.0
var _entry_start_offset_x: float = 0.0
var _entry_arc_height: float = 85.0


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

	_sync_status_vfx_overlays()
	_update_hud_visibility(true)
	_update_overflow_ring_visual()
	_update_turn_ring_visual()


func start_melee_leap(
	target_landing_center: Vector2,
	hit_count: int,
	speed_mult: float,
	on_impact: Callable = Callable(),
	on_strike_extra: Callable = Callable(),
	on_finished: Callable = Callable(),
	cast_accent_color: Color = Color(1.0, 0.90, 0.58, 1.0),
	on_windup_release: Callable = Callable(),
	pace_scale: float = 1.0
) -> void:
	if not is_node_ready() or _unit == null:
		return
	reset_motion_immediate()

	var resting_center: Vector2 = get_impact_center()
	var travel_delta: Vector2 = target_landing_center - resting_center
	var travel_dist: float = travel_delta.length()
	_leap_in_duration = compute_melee_leap_duration(travel_dist, false)
	_leap_back_duration = compute_melee_leap_duration(travel_dist, true)
	_motion_pace_scale = maxf(0.1, pace_scale)
	_motion_speed_mult = maxf(0.1, speed_mult) * _motion_pace_scale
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
	on_release: Callable = Callable(),
	pace_scale: float = 1.0
) -> void:
	if not is_node_ready() or _unit == null:
		return
	if is_leaping():
		return
	_motion_pace_scale = maxf(0.1, pace_scale)
	_motion_speed_mult = maxf(0.1, speed_mult) * _motion_pace_scale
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


func start_entry_run(
	offscreen_offset_x: float,
	delay_sec: float,
	duration_sec: float,
	speed_mult: float = 1.0
) -> void:
	if not is_node_ready() or _unit == null:
		return
	reset_motion_immediate()
	_motion_state = MotionState.ENTRY_RUN
	_motion_elapsed = 0.0
	_motion_duration = maxf(0.1, duration_sec)
	_motion_speed_mult = maxf(0.1, speed_mult)
	_entry_delay_remaining = maxf(0.0, delay_sec)
	_entry_start_offset_x = offscreen_offset_x
	_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(_entry_start_offset_x, 0.0)
	_visual_pivot.scale = _base_visual_scale
	_visual_pivot.rotation = 0.0
	_update_ground_shadow(Vector2(_entry_start_offset_x, 0.0), 0.0)
	_character_visuals.play_animation(CharacterRigData.AnimState.WALK, false)
	_update_hud_visibility(true)


func start_entry_leap(
	offscreen_offset_x: float,
	arc_height: float,
	delay_sec: float,
	duration_sec: float,
	speed_mult: float = 1.0
) -> void:
	if not is_node_ready() or _unit == null:
		return
	reset_motion_immediate()
	_motion_state = MotionState.ENTRY_LEAP
	_motion_elapsed = 0.0
	_motion_duration = maxf(0.1, duration_sec)
	_motion_speed_mult = maxf(0.1, speed_mult)
	_entry_delay_remaining = maxf(0.0, delay_sec)
	_entry_start_offset_x = offscreen_offset_x
	_entry_arc_height = maxf(10.0, arc_height)
	_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(_entry_start_offset_x, 0.0)
	_visual_pivot.scale = _base_visual_scale
	_visual_pivot.rotation = 0.0
	_update_ground_shadow(Vector2(_entry_start_offset_x, 0.0), 0.0)
	_character_visuals.play_animation(CharacterRigData.AnimState.WALK, false)
	_update_hud_visibility(true)


func finish_entry_immediate() -> void:
	if not is_entering():
		return
	reset_motion_immediate()
	_update_hud_visibility(true)


func is_entering() -> bool:
	return _motion_state == MotionState.ENTRY_RUN or _motion_state == MotionState.ENTRY_LEAP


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
				_motion_duration = _leap_in_duration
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
				_motion_duration = _leap_back_duration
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
		MotionState.ENTRY_RUN:
			if _entry_delay_remaining > 0.0:
				_entry_delay_remaining = maxf(0.0, _entry_delay_remaining - dt)
				_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(_entry_start_offset_x, 0.0)
				_update_ground_shadow(Vector2(_entry_start_offset_x, 0.0), 0.0)
				return
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.2)
			var x_off: float = lerpf(_entry_start_offset_x, 0.0, ease_u)
			var bob_y: float = -absf(sin(u * PI * 3.0)) * 5.0 * (1.0 - u)
			_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(x_off, bob_y)
			_visual_pivot.scale = _base_visual_scale * Vector2(1.0, 1.0 + 0.02 * (1.0 - u))
			_visual_pivot.rotation = 0.04 * (1.0 - ease_u) * (1.0 if _unit == null or _unit.battle_side == CombatUnit.BattleSide.LEFT else -1.0)
			_update_ground_shadow(Vector2(x_off, 0.0), -bob_y)
			if u >= 1.0:
				reset_motion_immediate()
				_update_hud_visibility(true)
		MotionState.ENTRY_LEAP:
			if _entry_delay_remaining > 0.0:
				_entry_delay_remaining = maxf(0.0, _entry_delay_remaining - dt)
				_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(_entry_start_offset_x, 0.0)
				_update_ground_shadow(Vector2(_entry_start_offset_x, 0.0), 0.0)
				return
			_motion_elapsed += dt
			var u: float = clampf(_motion_elapsed / _motion_duration, 0.0, 1.0)
			var air_end: float = 0.88
			if u < air_end:
				var air_u: float = clampf(u / air_end, 0.0, 1.0)
				var ease_air: float = 1.0 - pow(1.0 - air_u, 1.8)
				var x_off: float = lerpf(_entry_start_offset_x, 0.0, ease_air)
				var arc_y: float = -_entry_arc_height * 4.0 * air_u * (1.0 - air_u)
				var stretch: float = sin(air_u * PI) * 0.65
				_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(x_off, arc_y)
				_visual_pivot.scale = _base_visual_scale * Vector2(1.0 - 0.06 * stretch, 1.0 + 0.08 * stretch)
				_visual_pivot.rotation = lerpf(-0.10, 0.06, air_u)
				_update_ground_shadow(Vector2(x_off, 0.0), -arc_y)
			else:
				var land_u: float = clampf((u - air_end) / (1.0 - air_end), 0.0, 1.0)
				var squash_amp: float = 0.16 if (_unit != null and _unit.is_boss) else 0.10
				var squash: float = sin(land_u * PI) * squash_amp
				_visual_pivot.position = BASE_VISUAL_PIVOT_POS + Vector2(0.0, 4.0 * sin(land_u * PI))
				_visual_pivot.scale = _base_visual_scale * Vector2(1.0 + squash, 1.0 - squash * 0.9)
				_visual_pivot.rotation = 0.0
				_update_ground_shadow(Vector2.ZERO, 0.0)
			if u >= 1.0:
				reset_motion_immediate()
				_update_hud_visibility(true)


func reset_motion_immediate() -> void:
	_motion_state = MotionState.NONE
	_motion_elapsed = 0.0
	_motion_duration = 0.0
	_motion_pace_scale = 1.0
	_entry_delay_remaining = 0.0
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
		_motion_speed_mult = _vfx_speed_scale * _motion_pace_scale
	elif is_entering():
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


func has_visible_hud() -> bool:
	return is_node_ready() and _top_hud_container != null and _top_hud_container.visible


func set_hud_vertical_offset(dy: float) -> void:
	_hud_vertical_offset = dy
	if is_node_ready() and _top_hud_container != null:
		_top_hud_container.position.y = _base_hud_y + _hud_vertical_offset


func get_hud_vertical_offset() -> float:
	return _hud_vertical_offset


func get_hud_arena_rect() -> Rect2:
	var bar_w: float = (BOSS_BAR_SIZE.x if (_unit != null and _unit.is_boss) else HERO_BAR_SIZE.x) if (is_node_ready() and _bars_vbox.visible) else 0.0
	var badge_w: float = ENEMY_HUD_BADGE_WIDTH if (is_node_ready() and _name_label.visible) else 0.0
	var gap: float = 6.0 if (badge_w > 0.0 and bar_w > 0.0) else 0.0
	var w: float = maxf(28.0, badge_w + gap + bar_w)
	var hp_h: float = (BOSS_BAR_SIZE.y if (_unit != null and _unit.is_boss) else HERO_BAR_SIZE.y) if (is_node_ready() and _hp_bar.visible) else 0.0
	var gauge_h: float = 0.0
	if is_node_ready() and _gauge_bar.visible:
		gauge_h = (ENEMY_GAUGE_HEIGHT + 2.0) if _hp_bar.visible else ENEMY_GAUGE_HEIGHT
	var bar_h: float = hp_h + gauge_h
	var h: float = maxf(bar_h, ENEMY_HUD_BADGE_HEIGHT if (is_node_ready() and _name_label.visible) else HERO_HUD_HEIGHT)
	return Rect2(position.x + 80.0 - w * 0.5, position.y + _base_hud_y + _hud_vertical_offset, w, h)


func set_active_turn_highlight(active: bool) -> void:
	_active_turn_highlighted = active
	_update_turn_ring_visual()


func is_active_turn_highlighted() -> bool:
	return _active_turn_highlighted


func is_overflow_highlighted() -> bool:
	return _unit != null and not _unit.is_hero and _unit.has_overflow_boost()


func is_overflow_ring_visible() -> bool:
	return _overflow_ring != null and is_instance_valid(_overflow_ring) and _overflow_ring.visible


func _ready() -> void:
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	if not _hp_bar.delta_finished.is_connected(_on_hp_bar_delta_finished):
		_hp_bar.delta_finished.connect(_on_hp_bar_delta_finished)
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = GROUND_SHADOW_SHADER
	_ground_shadow.material = _shadow_material
	_overflow_ring = _create_overflow_ring()
	add_child(_overflow_ring)
	move_child(_overflow_ring, _ground_shadow.get_index() + 1)
	_turn_ring = _create_turn_ring()
	add_child(_turn_ring)
	move_child(_turn_ring, _overflow_ring.get_index() + 1)
	_cast_ring = _create_cast_ring()
	add_child(_cast_ring)
	move_child(_cast_ring, _turn_ring.get_index() + 1)
	_apply_binding()
	if not _arena_lighting_cfg.is_empty():
		apply_arena_lighting(_arena_lighting_cfg, _arena_depth_mist)
	sync_from_unit(true)


func _exit_tree() -> void:
	if _hp_bar != null and is_instance_valid(_hp_bar) and _hp_bar.delta_finished.is_connected(_on_hp_bar_delta_finished):
		_hp_bar.delta_finished.disconnect(_on_hp_bar_delta_finished)
	_kill_hit_tween()
	_clear_status_vfx_overlays()
	_hide_cast_ring()
	if _overflow_ring != null and is_instance_valid(_overflow_ring):
		_overflow_ring.visible = false
	if _turn_ring != null and is_instance_valid(_turn_ring):
		_turn_ring.visible = false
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
	_motion_pace_scale = 1.0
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
	_motion_pace_scale = 1.0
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


func _create_overflow_ring() -> Line2D:
	var ring: Line2D = Line2D.new()
	ring.name = "OverflowRing"
	ring.closed = true
	ring.width = 3.0
	ring.joint_mode = Line2D.LINE_JOINT_SHARP
	ring.antialiased = false
	ring.visible = false
	return ring


func _update_overflow_ring_visual() -> void:
	if _overflow_ring == null or not is_instance_valid(_overflow_ring):
		return
	var should_show: bool = _unit != null and not _unit.is_hero and _unit.has_overflow_boost() and _unit.is_alive()
	if not should_show:
		_overflow_ring.visible = false
		return
	var eff_rx: float = 30.0 * _base_shadow_scale.x
	var eff_ry: float = 10.0 * _base_shadow_scale.y
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(CAST_RING_SEGMENTS)
	for i: int in range(CAST_RING_SEGMENTS):
		var angle: float = (float(i) / float(CAST_RING_SEGMENTS)) * TAU
		pts[i] = Vector2(cos(angle) * eff_rx, sin(angle) * eff_ry)
	_overflow_ring.points = pts
	_overflow_ring.position = _base_shadow_pos + Vector2(40.0, 12.0)
	_overflow_ring.default_color = OVERFLOW_AURA_COLOR
	_overflow_ring.visible = true


func _create_turn_ring() -> Line2D:
	var ring: Line2D = Line2D.new()
	ring.closed = true
	ring.width = 3.0
	ring.joint_mode = Line2D.LINE_JOINT_SHARP
	ring.antialiased = false
	ring.visible = false
	return ring


func _update_turn_ring_visual() -> void:
	if _turn_ring == null or not is_instance_valid(_turn_ring):
		return
	var should_show: bool = _active_turn_highlighted and _unit != null and _unit.is_alive()
	if not should_show:
		_turn_ring.visible = false
		return
	var eff_rx: float = 34.0 * _base_shadow_scale.x
	var eff_ry: float = 11.0 * _base_shadow_scale.y
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(CAST_RING_SEGMENTS)
	for i: int in range(CAST_RING_SEGMENTS):
		var angle: float = (float(i) / float(CAST_RING_SEGMENTS)) * TAU
		pts[i] = Vector2(cos(angle) * eff_rx, sin(angle) * eff_ry)
	_turn_ring.points = pts
	_turn_ring.position = _base_shadow_pos + Vector2(40.0, 12.0)
	_turn_ring.default_color = TURN_RING_HERO_COLOR if _unit.battle_side == CombatUnit.BattleSide.LEFT else TURN_RING_ENEMY_COLOR
	_turn_ring.visible = true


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


static func compute_melee_leap_duration(travel_distance_px: float, is_return: bool = false) -> float:
	var dist: float = maxf(0.0, travel_distance_px)
	if is_return:
		return clampf(dist / MELEE_LEAP_BACK_SPEED_PX_PER_SEC, MELEE_LEAP_BACK_MIN_DURATION, MELEE_LEAP_BACK_MAX_DURATION)
	return clampf(dist / MELEE_LEAP_IN_SPEED_PX_PER_SEC, MELEE_LEAP_IN_MIN_DURATION, MELEE_LEAP_IN_MAX_DURATION)


static func _get_sprite_top_ratio(tex: Texture2D, fallback: float = DEFAULT_CHIBI_TOP_RATIO) -> float:
	if tex == null:
		return fallback
	var cache_key: String = tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_instance_id())
	if _sprite_top_ratio_cache.has(cache_key):
		return float(_sprite_top_ratio_cache[cache_key])
	var ratio: float = fallback
	var img: Image = tex.get_image()
	if img != null and img.get_height() > 0:
		var used: Rect2i = img.get_used_rect()
		if used.size.y > 0:
			ratio = clampf(float(used.position.y) / float(img.get_height()), 0.0, 0.75)
	_sprite_top_ratio_cache[cache_key] = ratio
	return ratio


func _kill_hit_tween() -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_hit_tween = null


func _apply_binding() -> void:
	if not is_node_ready() or _unit == null:
		return

	var is_overflow: bool = (not _unit.is_hero and _unit.has_overflow_boost())
	var base_label: String = _unit.get_battlefield_label()
	_name_label.text = ("%s+" % base_label) if is_overflow else base_label
	var name_col: Color = Color(0.97, 0.98, 1.0, 1.0)
	if _unit.is_boss:
		name_col = Color(1.0, 0.96, 0.84, 1.0)
	elif is_overflow:
		name_col = OVERFLOW_NAME_COLOR
	_name_label.add_theme_color_override(&"font_color", name_col)
	var bar_sz: Vector2 = BOSS_BAR_SIZE if _unit.is_boss else HERO_BAR_SIZE
	_hp_bar.custom_minimum_size = bar_sz
	_gauge_bar.custom_minimum_size = Vector2(bar_sz.x, ENEMY_GAUGE_HEIGHT)
	var is_left_side: bool = (_unit.battle_side == CombatUnit.BattleSide.LEFT)
	if _hp_fill_style != null:
		if is_left_side:
			_hp_fill_style.bg_color = HERO_HP_COLOR
		elif _unit.is_boss:
			_hp_fill_style.bg_color = BOSS_HP_COLOR
		elif is_overflow:
			_hp_fill_style.bg_color = OVERFLOW_HP_COLOR
		else:
			_hp_fill_style.bg_color = ENEMY_HP_COLOR

	var scale_mag: float = 1.24 if _unit.is_boss else (OVERFLOW_SCALE_MAG if is_overflow else 1.0)
	var top_ratio: float = DEFAULT_CHIBI_TOP_RATIO
	if _unit.enemy_def != null and _unit.enemy_def.sprite_texture != null:
		top_ratio = _get_sprite_top_ratio(_unit.enemy_def.sprite_texture, 0.06 if _unit.is_boss else DEFAULT_CHIBI_TOP_RATIO)
	var sprite_top_y: float = (BASE_VISUAL_PIVOT_POS.y + 80.0) + (160.0 * top_ratio - 80.0) * scale_mag
	var hud_h: float = HERO_HUD_HEIGHT if _unit.is_hero else ENEMY_HUD_BADGE_HEIGHT
	_base_hud_y = roundf(sprite_top_y - hud_h - HUD_HEAD_GAP_PX)
	_hud_vertical_offset = 0.0
	_top_hud_container.position.y = _base_hud_y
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
			_base_visual_modulate = _unit.enemy_def.visual_tint.lerp(OVERFLOW_TINT_MIX, 0.22) if is_overflow else _unit.enemy_def.visual_tint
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
			_base_visual_modulate = tint_color.lerp(OVERFLOW_TINT_MIX, 0.22) if is_overflow else tint_color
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
	_update_overflow_ring_visual()
	_update_turn_ring_visual()
	_update_hud_visibility(false)


func _update_ground_shadow(ground_offset: Vector2, jump_height_px: float) -> void:
	if not is_node_ready() or _ground_shadow == null:
		return
	var h_ratio: float = clampf(maxf(0.0, jump_height_px) / 56.0, 0.0, 1.0)
	_ground_shadow.position = _base_shadow_pos + ground_offset
	_ground_shadow.scale = _base_shadow_scale * (1.0 - h_ratio * 0.34)
	if _shadow_material != null:
		var alive_mult: float = 1.0 if (_unit == null or _unit.is_alive()) else 0.45
		_shadow_material.set_shader_parameter(&"opacity", (1.0 - h_ratio * 0.48) * alive_mult)


func _on_hp_bar_delta_finished() -> void:
	_update_hud_visibility(true)


func _update_hud_visibility(emit_signal: bool = true) -> void:
	if not is_node_ready() or _top_hud_container == null:
		return
	var was_visible: bool = _top_hud_container.visible
	var prev_hp_vis: bool = _hp_bar.visible
	var prev_gauge_vis: bool = _gauge_bar.visible

	if _unit == null or not _unit.is_alive() or is_entering():
		_name_label.visible = false
		_hp_bar.visible = false
		_gauge_bar.visible = false
		_bars_vbox.visible = false
		_top_hud_container.visible = false
	else:
		var show_hp: bool = (_unit.current_hp < _unit.max_hp) or (_unit.get_total_shield() > 0) or _hp_bar.is_delta_visible()
		var show_gauge: bool = _unit.action_gauge > 0.0
		var show_badge: bool = not _unit.is_hero
		_hp_bar.visible = show_hp
		_gauge_bar.visible = show_gauge
		_bars_vbox.visible = show_hp or show_gauge
		_name_label.visible = show_badge
		_top_hud_container.visible = show_badge or show_hp or show_gauge

	if emit_signal and (was_visible != _top_hud_container.visible or prev_hp_vis != _hp_bar.visible or prev_gauge_vis != _gauge_bar.visible):
		hud_visibility_changed.emit()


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
		if inst.definition.kind == CombatEnums.StatusKind.SHIELD:
			var sh_vis: Dictionary = CombatVisualProfile.get_shield_source_visual(inst.source_skill_id)
			spec["tint"] = sh_vis.get("tint", Color.WHITE) as Color
			spec["scale_vec"] = sh_vis.get("scale", Vector2(2.5, 2.5)) as Vector2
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
		var scale_mag: float = float(spec.get("scale", 1.0))
		var scale_vec: Vector2 = spec.get("scale_vec", Vector2(scale_mag, scale_mag)) as Vector2
		var tint_col: Color = spec.get("tint", Color.WHITE) as Color
		var offset_pos: Vector2 = spec.get("offset", Vector2.ZERO) as Vector2
		var additive: bool = bool(spec.get("additive", false))
		var existing: VfxPlayer = _status_vfx_players.get(key_str, null) as VfxPlayer
		if existing != null and is_instance_valid(existing) and existing.get_parent() == target_layer:
			existing.set_playback_speed(_vfx_speed_scale)
			existing.modulate = tint_col
			existing.scale = scale_vec
			continue
		if existing != null and is_instance_valid(existing):
			existing.stop_effect()
			existing.queue_free()
		var spawned: VfxPlayer = VfxPlayer.spawn_at(
			target_layer,
			key_str,
			offset_pos,
			scale_vec,
			false,
			additive,
			VfxSheetLoader.DEFAULT_VFX_DIR,
			_vfx_speed_scale,
			tint_col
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
