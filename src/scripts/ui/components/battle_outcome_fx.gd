class_name BattleOutcomeFx
extends Control

## Two-layer pixel-RPG celebration overlay for BattleOutcomeDialogView.
## Mounts a backdrop layer (index 0, behind MarginContainer) for level-up row flashes,
## plus a foreground overlay (z_index = 2) for sequential top-to-bottom EXP sweeps,
## level-up bursts, followed by staggered loot pop-ins, shockwaves, diagonal sheens,
## PixelFX spark_bursts, persistent jackpot shimmers, procedural bell chimes, and haptics.
## Adds zero Labels and zero minimum-size overhead.

const BACKDROP_NODE_NAME: String = "BattleOutcomeBackdropFx"
const OVERLAY_NODE_NAME: String = "BattleOutcomeFxOverlay"

const GOLD_PRIMARY: Color = Color(1.0, 0.86, 0.36, 1.0)
const GOLD_HOT: Color = Color(1.0, 0.98, 0.84, 1.0)
const EXP_SWEEP_COLOR: Color = Color(0.46, 0.96, 0.60, 1.0)
const CYAN_AWAKE: Color = Color(0.42, 0.88, 1.0, 1.0)
const CYAN_HOT: Color = Color(0.86, 0.98, 1.0, 1.0)

const PIXEL_SNAP_GRID: float = 2.0
const CHIME_SAMPLE_RATE: int = 22050
const CHIME_ATTACK_SEC: float = 0.004
const MAX_AUDIBLE_LOOT_POPS: int = 10
const PERSISTENT_SHIMMER_PERIOD: float = 2.4
const PERSISTENT_SHEEN_WINDOW: float = 0.42

const HERO_START_DELAY_SEC: float = 0.16
const HERO_EXP_SWEEP_SEC: float = 0.36
const HERO_EXP_SETTLE_SEC: float = 0.18
const HERO_ROW_STEP_SEC: float = 0.28
const HERO_ROW_STEP_COMPACT_SEC: float = 0.22
const HERO_LEVEL_UP_PHASE1_SEC: float = 0.30
const HERO_LEVEL_UP_HOLD_SEC: float = 0.10
const HERO_LEVEL_UP_OVERFLOW_SEC: float = 0.26
const HERO_LEVEL_UP_POST_BEAT_SEC: float = 0.44
const SKILL_LV_UP_EXTRA_BEAT_SEC: float = 0.08
const LOOT_PHASE_GAP_SEC: float = 0.22
const LOOT_ONLY_START_SEC: float = 0.18
const LOOT_STEP_DEFAULT_SEC: float = 0.11
const JACKPOT_ANTICIPATION_SEC: float = 0.14
const JACKPOT_POST_BEAT_SEC: float = 0.16
const HERO_HOP_DELTA_Y: float = 14.0

static var _chime_exp_ticks: Array[AudioStreamWAV] = []
static var _chime_level_up: AudioStreamWAV = null
static var _chime_jackpot_epic: AudioStreamWAV = null
static var _chime_jackpot_legendary: AudioStreamWAV = null
static var _chime_loot_pops: Array[AudioStreamWAV] = []

var _backdrop_layer: Control = null
var _anim_time: float = 0.0

var _is_celebrating: bool = false
var _celebration_elapsed: float = 0.0
var _celebration_end_time: float = 0.0
var _exp_phase_end_time: float = 0.0
var _loot_start_time: float = 0.0
var _hero_sweep_start_times: Array[float] = []
var _play_count: int = 0
var _last_tier: String = ""
var _jackpot_slot_count: int = 0
var _level_up_hero_count: int = 0
var _exp_sweep_count: int = 0

var _exp_bar_anims: Array[Dictionary] = []
var _row_flashes: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _glints: Array[Dictionary] = []
var _persistent_shimmers: Array[Dictionary] = []
var _active_vfx_players: Array[VfxPlayer] = []
var _fx_tweens: Array[Tween] = []
var _control_restores: Array[Dictionary] = []
var _offset_restores: Array[Dictionary] = []
var _shader_restores: Array[Dictionary] = []

var _ring_stylebox: StyleBoxFlat = null
var _bar_bg_style: StyleBoxFlat = null
var _bar_gold_style: StyleBoxFlat = null
var _bar_white_style: StyleBoxFlat = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func ensure_on_dialog(dialog: Control) -> BattleOutcomeFx:
	if dialog == null or not is_instance_valid(dialog):
		return null

	var backdrop: Control = dialog.get_node_or_null(BACKDROP_NODE_NAME) as Control
	if backdrop == null or not is_instance_valid(backdrop):
		backdrop = Control.new()
		backdrop.name = BACKDROP_NODE_NAME
		dialog.add_child(backdrop)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.custom_minimum_size = Vector2.ZERO
	backdrop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	backdrop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backdrop.z_index = 0
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dialog.move_child(backdrop, 0)

	var overlay: BattleOutcomeFx = dialog.get_node_or_null(OVERLAY_NODE_NAME) as BattleOutcomeFx
	if overlay == null or not is_instance_valid(overlay):
		overlay = new()
		overlay.name = OVERLAY_NODE_NAME
		dialog.add_child(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.custom_minimum_size = Vector2.ZERO
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.z_index = 2
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dialog.move_child(overlay, dialog.get_child_count() - 1)

	overlay._bind_backdrop_layer(backdrop)
	return overlay


func _ready() -> void:
	_rng.randomize()
	_ensure_ring_stylebox()
	_ensure_bar_styles()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _exit_tree() -> void:
	clear()
	if _backdrop_layer != null and is_instance_valid(_backdrop_layer):
		if _backdrop_layer.draw.is_connected(_on_backdrop_draw):
			_backdrop_layer.draw.disconnect(_on_backdrop_draw)
	_backdrop_layer = null


func _bind_backdrop_layer(backdrop: Control) -> void:
	if _backdrop_layer != null and is_instance_valid(_backdrop_layer) and _backdrop_layer != backdrop:
		if _backdrop_layer.draw.is_connected(_on_backdrop_draw):
			_backdrop_layer.draw.disconnect(_on_backdrop_draw)
	_backdrop_layer = backdrop
	if _backdrop_layer != null and is_instance_valid(_backdrop_layer):
		if not _backdrop_layer.draw.is_connected(_on_backdrop_draw):
			_backdrop_layer.draw.connect(_on_backdrop_draw)


func play_celebration(payload: Dictionary) -> void:
	clear()
	_ensure_ring_stylebox()
	_ensure_bar_styles()

	var is_grand: bool = bool(payload.get("is_grand", false))
	var newly_discovered_runes: Array[String] = _to_string_array(payload.get("newly_discovered_rune_ids", []))
	var hero_entries: Array[Dictionary] = _to_dict_array(payload.get("hero_entries", []))
	var loot_slots: Array[SlotButtonView] = _to_slot_array(payload.get("loot_slots", []))

	_play_count += 1
	_last_tier = "grand" if is_grand else "standard"
	_anim_time = 0.0
	_celebration_elapsed = 0.0
	_is_celebrating = true
	_jackpot_slot_count = 0
	_level_up_hero_count = 0
	_exp_sweep_count = 0
	_hero_sweep_start_times.clear()

	var max_end_time: float = 0.0

	# Phase A: Sequential top-to-bottom Hero EXP bar growth (masked from t = 0.0)
	var row_step_sec: float = HERO_ROW_STEP_COMPACT_SEC if hero_entries.size() > 4 else HERO_ROW_STEP_SEC
	var hero_cursor_t: float = HERO_START_DELAY_SEC
	var exp_phase_end_t: float = 0.0
	var had_any_hero_anim: bool = false
	var exp_sound_idx: int = 0

	for h_idx: int in range(hero_entries.size()):
		var h_entry: Dictionary = hero_entries[h_idx]
		var exp_gained: int = int(h_entry.get("exp_gained", 0))
		var leveled_up: bool = bool(h_entry.get("leveled_up", false))
		var skill_leveled_up: bool = bool(h_entry.get("skill_leveled_up", false))
		var exp_bar: DeltaProgressBar = h_entry.get("exp_bar", null) as DeltaProgressBar
		var exp_gained_label: Label = h_entry.get("exp_gained_label", null) as Label
		var row_ctrl: Control = h_entry.get("row", null) as Control
		var lvl_up_lbl: Label = h_entry.get("level_up_label", null) as Label

		if leveled_up and lvl_up_lbl != null and is_instance_valid(lvl_up_lbl):
			_track_control_restore(lvl_up_lbl)
			lvl_up_lbl.modulate = Color(1.0, 1.0, 1.0, 0.0)

		if exp_gained > 0 and exp_bar != null and is_instance_valid(exp_bar):
			var bar_range: float = maxf(0.001, exp_bar.max_value - exp_bar.min_value)
			var to_ratio: float = clampf((exp_bar.value - exp_bar.min_value) / bar_range, 0.0, 1.0)
			var from_ratio: float = clampf((exp_bar.get_delta_from() - exp_bar.min_value) / bar_range, 0.0, to_ratio)
			var prev_level_ratio: float = clampf(float(h_entry.get("prev_level_ratio", 0.0)), 0.0, 0.94)

			_hero_sweep_start_times.append(hero_cursor_t)
			had_any_hero_anim = true

			if exp_gained_label != null and is_instance_valid(exp_gained_label):
				_schedule_label_pop(exp_gained_label, hero_cursor_t, 1.12, 0.22, Color(1.24, 1.38, 1.16, 1.0))
			_schedule_exp_tick(hero_cursor_t, exp_sound_idx)
			exp_sound_idx += 1

			if leveled_up:
				_exp_bar_anims.append({
					"hero_index": h_idx,
					"bar_ref": weakref(exp_bar),
					"from_ratio": from_ratio,
					"to_ratio": to_ratio,
					"prev_level_ratio": prev_level_ratio,
					"leveled_up": true,
					"start_delay": hero_cursor_t,
					"elapsed": -hero_cursor_t,
					"phase1_dur": HERO_LEVEL_UP_PHASE1_SEC,
					"hold_dur": HERO_LEVEL_UP_HOLD_SEC,
					"phase2_dur": HERO_LEVEL_UP_OVERFLOW_SEC,
					"settle_dur": HERO_EXP_SETTLE_SEC,
					"visual_ratio": prev_level_ratio,
				})
				var impact_t: float = hero_cursor_t + HERO_LEVEL_UP_PHASE1_SEC
				_schedule_level_up_impact(h_entry, impact_t)
				_exp_sweep_count += 2
				_level_up_hero_count += 1
				var lu_total_dur: float = HERO_LEVEL_UP_PHASE1_SEC + HERO_LEVEL_UP_HOLD_SEC + HERO_LEVEL_UP_OVERFLOW_SEC
				var lu_row_finish_t: float = hero_cursor_t + lu_total_dur
				if skill_leveled_up:
					_schedule_skill_level_up_glint(h_entry, impact_t + 0.16)
					lu_row_finish_t = maxf(lu_row_finish_t, impact_t + 0.44)
				exp_phase_end_t = maxf(exp_phase_end_t, lu_row_finish_t)
				hero_cursor_t = impact_t + HERO_LEVEL_UP_POST_BEAT_SEC + (SKILL_LV_UP_EXTRA_BEAT_SEC if skill_leveled_up else 0.0)
				max_end_time = maxf(max_end_time, lu_row_finish_t + HERO_EXP_SETTLE_SEC)
				max_end_time = maxf(max_end_time, impact_t + 0.56)
			else:
				_exp_bar_anims.append({
					"hero_index": h_idx,
					"bar_ref": weakref(exp_bar),
					"from_ratio": from_ratio,
					"to_ratio": to_ratio,
					"prev_level_ratio": 0.0,
					"leveled_up": false,
					"start_delay": hero_cursor_t,
					"elapsed": -hero_cursor_t,
					"phase1_dur": HERO_EXP_SWEEP_SEC,
					"hold_dur": 0.0,
					"phase2_dur": 0.0,
					"settle_dur": HERO_EXP_SETTLE_SEC,
					"visual_ratio": from_ratio,
				})
				if row_ctrl != null and is_instance_valid(row_ctrl):
					_row_flashes.append({
						"ctrl_ref": weakref(row_ctrl),
						"color": EXP_SWEEP_COLOR.lerp(GOLD_PRIMARY, 0.45),
						"elapsed": -hero_cursor_t,
						"duration": HERO_EXP_SWEEP_SEC + 0.12,
						"max_alpha": 0.16,
						"is_focus": true,
					})
				_exp_sweep_count += 1
				var row_finish_t: float = hero_cursor_t + HERO_EXP_SWEEP_SEC
				if skill_leveled_up:
					_schedule_skill_level_up_glint(h_entry, row_finish_t - 0.04)
					row_finish_t = maxf(row_finish_t, row_finish_t + 0.24)
				exp_phase_end_t = maxf(exp_phase_end_t, row_finish_t)
				hero_cursor_t += row_step_sec + (SKILL_LV_UP_EXTRA_BEAT_SEC if skill_leveled_up else 0.0)
				max_end_time = maxf(max_end_time, row_finish_t + HERO_EXP_SETTLE_SEC)
		elif leveled_up:
			had_any_hero_anim = true
			_schedule_level_up_impact(h_entry, hero_cursor_t)
			_level_up_hero_count += 1
			exp_phase_end_t = maxf(exp_phase_end_t, hero_cursor_t + 0.36)
			hero_cursor_t += HERO_LEVEL_UP_POST_BEAT_SEC
			max_end_time = maxf(max_end_time, hero_cursor_t + 0.24)
		elif skill_leveled_up:
			had_any_hero_anim = true
			_schedule_skill_level_up_glint(h_entry, hero_cursor_t)
			exp_phase_end_t = maxf(exp_phase_end_t, hero_cursor_t + 0.28)
			hero_cursor_t += row_step_sec
			max_end_time = maxf(max_end_time, hero_cursor_t + 0.30)

	# Phase B: Staggered Loot Pop-In (strictly after Hero EXP cascade + breathing gap)
	var slot_count: int = loot_slots.size()
	if not had_any_hero_anim and slot_count == 0:
		_is_celebrating = false
		_celebration_end_time = 0.0
		_exp_phase_end_time = 0.0
		_loot_start_time = 0.0
		set_process(false)
		_redraw_all()
		return

	var loot_start_t: float = (exp_phase_end_t + LOOT_PHASE_GAP_SEC) if had_any_hero_anim else LOOT_ONLY_START_SEC
	_exp_phase_end_time = exp_phase_end_t
	_loot_start_time = loot_start_t if slot_count > 0 else 0.0

	var step_sec: float = LOOT_STEP_DEFAULT_SEC
	if slot_count > 10:
		step_sec = clampf(1.10 / float(slot_count), 0.055, LOOT_STEP_DEFAULT_SEC)
	var cursor_t: float = loot_start_t
	var pop_sound_idx: int = 0

	for idx: int in range(slot_count):
		var slot: SlotButtonView = loot_slots[idx]
		if slot == null or not is_instance_valid(slot):
			continue
		var cls: Dictionary = _classify_loot_slot(slot, newly_discovered_runes)
		var is_jackpot: bool = bool(cls["is_jackpot"])
		var is_high_jackpot: bool = bool(cls["is_high_jackpot"])
		var is_milestone_cur: bool = bool(cls["is_milestone_currency"])
		var accent: Color = cls["accent"] as Color

		_track_control_restore(slot)
		slot.pivot_offset = slot.size * 0.5
		if is_jackpot:
			slot.scale = Vector2(0.48, 0.48)
		else:
			slot.scale = Vector2(0.58, 0.58)
		slot.modulate = Color(1.0, 1.0, 1.0, 0.0)

		var start_t: float = cursor_t
		if is_jackpot:
			_jackpot_slot_count += 1
			_schedule_loot_jackpot(slot, start_t, accent, is_high_jackpot, idx)
			_persistent_shimmers.append({
				"ctrl_ref": weakref(slot),
				"color": accent,
				"phase": float(idx) * 0.65,
				"high": is_high_jackpot,
				"revealed": false,
			})
			cursor_t += JACKPOT_ANTICIPATION_SEC + step_sec + JACKPOT_POST_BEAT_SEC
			max_end_time = maxf(max_end_time, start_t + JACKPOT_ANTICIPATION_SEC + 0.46)
		else:
			var play_pop_sfx: bool = pop_sound_idx < MAX_AUDIBLE_LOOT_POPS
			var trigger_tap_haptic: bool = (slot_count <= 6) or (idx % 2 == 0)
			_schedule_loot_pop(slot, start_t, is_milestone_cur, accent, pop_sound_idx, play_pop_sfx, trigger_tap_haptic)
			if play_pop_sfx:
				pop_sound_idx += 1
			cursor_t += step_sec
			max_end_time = maxf(max_end_time, start_t + 0.24)

	_celebration_end_time = max_end_time
	set_process(true)
	_redraw_all()


func finish_immediately() -> void:
	for tw: Tween in _fx_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_fx_tweens.clear()

	for player: VfxPlayer in _active_vfx_players:
		if player != null and is_instance_valid(player):
			player.stop_effect()
			player.queue_free()
	_active_vfx_players.clear()

	for entry: Dictionary in _control_restores:
		var ctrl_ref: WeakRef = entry.get("ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.scale = Vector2.ONE
			ctrl.rotation_degrees = 0.0
			ctrl.modulate = Color.WHITE
	_control_restores.clear()

	for entry: Dictionary in _offset_restores:
		var vis_ref: WeakRef = entry.get("ref", null) as WeakRef
		var vis: Control = (vis_ref.get_ref() as Control) if vis_ref != null else null
		if vis != null and is_instance_valid(vis):
			vis.offset_top = float(entry["offset_top"])
			vis.offset_bottom = float(entry["offset_bottom"])
	_offset_restores.clear()

	for entry: Dictionary in _shader_restores:
		var mat_ref: WeakRef = entry.get("ref", null) as WeakRef
		var mat: ShaderMaterial = (mat_ref.get_ref() as ShaderMaterial) if mat_ref != null else null
		if mat != null and is_instance_valid(mat):
			mat.set_shader_parameter(&"sigil_scale", float(entry["sigil_scale"]))
			mat.set_shader_parameter(&"sigil_intensity", float(entry["sigil_intensity"]))
	_shader_restores.clear()

	_exp_bar_anims.clear()
	_row_flashes.clear()
	_bursts.clear()
	_particles.clear()
	_glints.clear()
	_is_celebrating = false
	for sh: Dictionary in _persistent_shimmers:
		sh["revealed"] = true

	if has_persistent_visuals() and is_inside_tree():
		set_process(true)
	else:
		set_process(false)
	_redraw_all()


func clear() -> void:
	finish_immediately()
	_anim_time = 0.0
	_celebration_elapsed = 0.0
	_celebration_end_time = 0.0
	_exp_phase_end_time = 0.0
	_loot_start_time = 0.0
	_hero_sweep_start_times.clear()
	_last_tier = ""
	_jackpot_slot_count = 0
	_level_up_hero_count = 0
	_exp_sweep_count = 0
	_persistent_shimmers.clear()
	set_process(false)
	_redraw_all()


func is_celebrating() -> bool:
	return _is_celebrating


func has_persistent_visuals() -> bool:
	return not _persistent_shimmers.is_empty()


func get_hero_sweep_start_times() -> Array[float]:
	return _hero_sweep_start_times.duplicate()


func get_exp_phase_end_time() -> float:
	return _exp_phase_end_time


func get_loot_start_time() -> float:
	return _loot_start_time


func get_celebration_duration() -> float:
	return _celebration_end_time


func get_play_count() -> int:
	return _play_count


func get_last_tier() -> String:
	return _last_tier


func get_jackpot_slot_count() -> int:
	return _jackpot_slot_count


func get_level_up_hero_count() -> int:
	return _level_up_hero_count


func get_exp_sweep_count() -> int:
	return _exp_sweep_count


func get_exp_bar_visual_ratio(hero_index: int) -> float:
	for anim: Dictionary in _exp_bar_anims:
		if int(anim["hero_index"]) == hero_index:
			return float(anim["visual_ratio"])
	return -1.0


func get_active_particle_count() -> int:
	return _particles.size()


func get_backdrop_layer() -> Control:
	return _backdrop_layer


func _process(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	_anim_time += dt

	_advance_exp_bar_anims(dt)
	_advance_array(_row_flashes, dt, false)
	_advance_array(_bursts, dt, false)
	_advance_particles(dt)
	_advance_array(_glints, dt, false)
	_prune_finished_tweens()
	_prune_vfx_players()

	if _is_celebrating:
		_celebration_elapsed += dt
		if (
			_celebration_elapsed >= _celebration_end_time
			and _exp_bar_anims.is_empty()
			and _row_flashes.is_empty()
			and _bursts.is_empty()
			and _particles.is_empty()
			and _glints.is_empty()
			and _fx_tweens.is_empty()
			and _active_vfx_players.is_empty()
		):
			_is_celebrating = false
			_restore_tracked_state_only()

	_redraw_all()

	if (
		not _is_celebrating
		and not has_persistent_visuals()
		and _exp_bar_anims.is_empty()
		and _row_flashes.is_empty()
		and _bursts.is_empty()
		and _particles.is_empty()
		and _glints.is_empty()
	):
		set_process(false)


func _restore_tracked_state_only() -> void:
	for entry: Dictionary in _control_restores:
		var ctrl_ref: WeakRef = entry.get("ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.scale = Vector2.ONE
			ctrl.rotation_degrees = 0.0
			ctrl.modulate = Color.WHITE
	_control_restores.clear()
	for entry: Dictionary in _offset_restores:
		var vis_ref: WeakRef = entry.get("ref", null) as WeakRef
		var vis: Control = (vis_ref.get_ref() as Control) if vis_ref != null else null
		if vis != null and is_instance_valid(vis):
			vis.offset_top = float(entry["offset_top"])
			vis.offset_bottom = float(entry["offset_bottom"])
	_offset_restores.clear()
	for entry: Dictionary in _shader_restores:
		var mat_ref: WeakRef = entry.get("ref", null) as WeakRef
		var mat: ShaderMaterial = (mat_ref.get_ref() as ShaderMaterial) if mat_ref != null else null
		if mat != null and is_instance_valid(mat):
			mat.set_shader_parameter(&"sigil_scale", float(entry["sigil_scale"]))
			mat.set_shader_parameter(&"sigil_intensity", float(entry["sigil_intensity"]))
	_shader_restores.clear()


func _schedule_exp_tick(delay_sec: float, idx: int) -> void:
	if not is_inside_tree():
		return
	var self_ref: WeakRef = weakref(self)
	var seq: Tween = create_tween()
	seq.tween_interval(maxf(0.0, delay_sec))
	seq.tween_callback(
		func() -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			live_self._play_exp_tick_audio(idx)
	)
	_fx_tweens.append(seq)


func _schedule_level_up_impact(h_entry: Dictionary, delay_sec: float) -> void:
	var row: Control = h_entry.get("row", null) as Control
	var portrait_clip: Control = h_entry.get("portrait_clip", null) as Control
	var backdrop_rect: ColorRect = h_entry.get("backdrop", null) as ColorRect
	var visuals: Control = h_entry.get("visuals", null) as Control
	var lvl_up_lbl: Label = h_entry.get("level_up_label", null) as Label
	var cur_lvl_lbl: Label = h_entry.get("current_level_label", null) as Label
	var base_intensity: float = float(h_entry.get("base_sigil_intensity", 1.0))

	if backdrop_rect != null and is_instance_valid(backdrop_rect):
		var mat: ShaderMaterial = backdrop_rect.material as ShaderMaterial
		if mat != null:
			_track_shader_restore(mat, 1.0, base_intensity)
	if visuals != null and is_instance_valid(visuals):
		_track_offset_restore(visuals)
	if lvl_up_lbl != null and is_instance_valid(lvl_up_lbl):
		_track_control_restore(lvl_up_lbl)
	if cur_lvl_lbl != null and is_instance_valid(cur_lvl_lbl):
		_track_control_restore(cur_lvl_lbl)

	if not is_inside_tree():
		return

	var self_ref: WeakRef = weakref(self)
	var row_ref: WeakRef = weakref(row) if (row != null and is_instance_valid(row)) else null
	var clip_ref: WeakRef = weakref(portrait_clip) if (portrait_clip != null and is_instance_valid(portrait_clip)) else null
	var bd_ref: WeakRef = weakref(backdrop_rect) if (backdrop_rect != null and is_instance_valid(backdrop_rect)) else null
	var vis_ref: WeakRef = weakref(visuals) if (visuals != null and is_instance_valid(visuals)) else null
	var lu_ref: WeakRef = weakref(lvl_up_lbl) if (lvl_up_lbl != null and is_instance_valid(lvl_up_lbl)) else null
	var cl_ref: WeakRef = weakref(cur_lvl_lbl) if (cur_lvl_lbl != null and is_instance_valid(cur_lvl_lbl)) else null

	var seq: Tween = create_tween()
	seq.tween_interval(maxf(0.0, delay_sec))
	seq.tween_callback(
		func() -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			live_self._trigger_level_up_impact(row_ref, clip_ref, bd_ref, vis_ref, lu_ref, cl_ref, base_intensity)
	)
	_fx_tweens.append(seq)


func _trigger_level_up_impact(
	row_ref: WeakRef,
	clip_ref: WeakRef,
	bd_ref: WeakRef,
	vis_ref: WeakRef,
	lu_ref: WeakRef,
	cl_ref: WeakRef,
	base_intensity: float
) -> void:
	var live_row: Control = (row_ref.get_ref() as Control) if row_ref != null else null
	var live_clip: Control = (clip_ref.get_ref() as Control) if clip_ref != null else null
	var live_bd: ColorRect = (bd_ref.get_ref() as ColorRect) if bd_ref != null else null
	var live_vis: Control = (vis_ref.get_ref() as Control) if vis_ref != null else null
	var live_lu: Label = (lu_ref.get_ref() as Label) if lu_ref != null else null
	var live_cl: Label = (cl_ref.get_ref() as Label) if cl_ref != null else null

	# Golden row flash on backdrop layer
	if live_row != null and is_instance_valid(live_row):
		_row_flashes.append({
			"ctrl_ref": weakref(live_row),
			"color": GOLD_PRIMARY,
			"elapsed": 0.0,
			"duration": 0.44,
			"max_alpha": 0.36,
			"is_focus": false,
		})

	# Portrait sigil shader pulse
	if live_bd != null and is_instance_valid(live_bd):
		var mat: ShaderMaterial = live_bd.material as ShaderMaterial
		if mat != null:
			var mat_ref: WeakRef = weakref(mat)
			var sh_tw: Tween = create_tween()
			sh_tw.set_parallel(true)
			sh_tw.tween_method(
				func(v: float) -> void:
					var m: ShaderMaterial = mat_ref.get_ref() as ShaderMaterial
					if m != null and is_instance_valid(m):
						m.set_shader_parameter(&"sigil_scale", v),
				1.0,
				1.20,
				0.14
			).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			sh_tw.tween_method(
				func(v: float) -> void:
					var m: ShaderMaterial = mat_ref.get_ref() as ShaderMaterial
					if m != null and is_instance_valid(m):
						m.set_shader_parameter(&"sigil_scale", v),
				1.20,
				1.0,
				0.22
			).set_delay(0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			sh_tw.tween_method(
				func(v: float) -> void:
					var m: ShaderMaterial = mat_ref.get_ref() as ShaderMaterial
					if m != null and is_instance_valid(m):
						m.set_shader_parameter(&"sigil_intensity", v),
				base_intensity,
				base_intensity * 1.65,
				0.10
			).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			sh_tw.tween_method(
				func(v: float) -> void:
					var m: ShaderMaterial = mat_ref.get_ref() as ShaderMaterial
					if m != null and is_instance_valid(m):
						m.set_shader_parameter(&"sigil_intensity", v),
				base_intensity * 1.65,
				base_intensity,
				0.26
			).set_delay(0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_fx_tweens.append(sh_tw)

	# HeroVisuals celebration hop (keep auto_play = false)
	if live_vis != null and is_instance_valid(live_vis):
		var orig_top: float = _get_saved_offset_top(live_vis)
		var orig_bot: float = _get_saved_offset_bottom(live_vis)
		var hop_tw: Tween = create_tween()
		hop_tw.set_parallel(true)
		hop_tw.tween_property(live_vis, ^"offset_top", orig_top - HERO_HOP_DELTA_Y, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop_tw.tween_property(live_vis, ^"offset_bottom", orig_bot - HERO_HOP_DELTA_Y, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop_tw.tween_property(live_vis, ^"offset_top", orig_top, 0.16).set_delay(0.11).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		hop_tw.tween_property(live_vis, ^"offset_bottom", orig_bot, 0.16).set_delay(0.11).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_fx_tweens.append(hop_tw)

	# Portrait shockwave + spark_burst VFX + particles + corner glints
	if live_clip != null and is_instance_valid(live_clip):
		var clip_rect: Rect2 = _unscaled_local_rect_of(live_clip)
		var center: Vector2 = clip_rect.get_center()
		_bursts.append({
			"kind": "shockwave",
			"ctrl_ref": weakref(live_clip),
			"elapsed": 0.0,
			"duration": 0.36,
			"expand": 30.0,
			"color": GOLD_PRIMARY,
			"hot_color": GOLD_HOT,
			"border_width": 5.0,
			"halo_max_radius": maxf(clip_rect.size.x, clip_rect.size.y) * 0.78,
		})
		_spawn_vfx_spark_burst(center + Vector2(0.0, 4.0 * 2.1), Vector2(2.1, 2.1), Color(1.0, 0.90, 0.48, 0.95))
		_spawn_radial_particles(center, minf(clip_rect.size.x, clip_rect.size.y) * 0.35, 12, GOLD_PRIMARY, GOLD_HOT, 120.0, 210.0)
		_spawn_corner_glints(live_clip, clip_rect.size, GOLD_HOT, 13.0)

	# LEVEL UP! + CurrentLevelLabel pop
	if live_lu != null and is_instance_valid(live_lu):
		live_lu.modulate = Color(1.55, 1.42, 0.96, 0.0)
		_play_label_pop_now(live_lu, 0.72, 1.24, 0.28, Color(1.55, 1.42, 0.96, 1.0))
		var lu_fade_tw: Tween = create_tween()
		lu_fade_tw.tween_property(live_lu, ^"modulate:a", 1.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_fx_tweens.append(lu_fade_tw)
	if live_cl != null and is_instance_valid(live_cl):
		_play_label_pop_now(live_cl, 1.0, 1.15, 0.22, Color(1.38, 1.32, 0.96, 1.0))

	_play_level_up_audio_and_haptics()
	set_process(true)
	_redraw_all()


func _schedule_skill_level_up_glint(h_entry: Dictionary, delay_sec: float) -> void:
	var skill_row: Control = h_entry.get("skill_row", null) as Control
	var sk_lbl: Label = h_entry.get("skill_level_up_label", null) as Label
	if skill_row != null and is_instance_valid(skill_row):
		_bursts.append({
			"kind": "sheen",
			"ctrl_ref": weakref(skill_row),
			"elapsed": -delay_sec,
			"duration": 0.30,
			"color": CYAN_HOT,
			"band_width": 38.0,
			"alpha_scale": 0.56,
		})
		var sr_rect: Rect2 = _unscaled_local_rect_of(skill_row)
		_glints.append({
			"ctrl_ref": weakref(skill_row),
			"rel_offset": Vector2(sr_rect.size.x * 0.49, -sr_rect.size.y * 0.36),
			"elapsed": -(delay_sec + 0.04),
			"duration": 0.24,
			"radius": 8.0,
			"color": CYAN_AWAKE,
		})
		_glints.append({
			"ctrl_ref": weakref(skill_row),
			"rel_offset": Vector2(-sr_rect.size.x * 0.49, -sr_rect.size.y * 0.32),
			"elapsed": -(delay_sec + 0.10),
			"duration": 0.24,
			"radius": 8.0,
			"color": CYAN_HOT,
		})
	if sk_lbl != null and is_instance_valid(sk_lbl):
		_schedule_label_pop(sk_lbl, delay_sec, 1.12, 0.20, Color(1.18, 1.44, 1.58, 1.0))


func _schedule_loot_pop(
	slot: SlotButtonView,
	delay_sec: float,
	is_milestone_currency: bool,
	accent: Color,
	pop_sound_idx: int,
	play_sfx: bool,
	trigger_haptic: bool
) -> void:
	if not is_inside_tree():
		return
	var self_ref: WeakRef = weakref(self)
	var slot_ref: WeakRef = weakref(slot)
	var seq: Tween = create_tween()
	seq.tween_interval(maxf(0.0, delay_sec))
	seq.tween_callback(
		func() -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			var live_slot: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			if live_slot == null or not is_instance_valid(live_slot):
				return
			live_self._trigger_loot_pop(live_slot, is_milestone_currency, accent, pop_sound_idx, play_sfx, trigger_haptic)
	)
	_fx_tweens.append(seq)


func _trigger_loot_pop(
	slot: SlotButtonView,
	is_milestone_currency: bool,
	accent: Color,
	pop_sound_idx: int,
	play_sfx: bool,
	trigger_haptic: bool
) -> void:
	slot.pivot_offset = slot.size * 0.5
	slot.scale = Vector2(0.58, 0.58)
	slot.modulate = Color(1.22, 1.22, 1.22, 0.0)
	var slot_ref: WeakRef = weakref(slot)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_method(
		func(s: float) -> void:
			var live: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		0.58,
		1.08,
		0.11
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(s: float) -> void:
			var live: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		1.08,
		1.0,
		0.09
	).set_delay(0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot, ^"modulate:a", 1.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot, ^"modulate", Color.WHITE, 0.16).set_delay(0.05).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_fx_tweens.append(tw)

	if is_milestone_currency:
		_bursts.append({
			"kind": "sheen",
			"ctrl_ref": weakref(slot),
			"elapsed": 0.0,
			"duration": 0.28,
			"color": accent.lerp(Color.WHITE, 0.45),
			"band_width": 30.0,
			"alpha_scale": 0.50,
		})

	if play_sfx:
		_play_loot_pop_audio(pop_sound_idx)
	if trigger_haptic:
		var haptics_svc: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
		if haptics_svc != null:
			haptics_svc.trigger(HapticsService.Preset.TAP, false)
	set_process(true)
	_redraw_all()


func _schedule_loot_jackpot(
	slot: SlotButtonView,
	start_sec: float,
	accent: Color,
	is_high_jackpot: bool,
	_idx: int
) -> void:
	if not is_inside_tree():
		return

	_bursts.append({
		"kind": "charge",
		"ctrl_ref": weakref(slot),
		"elapsed": -start_sec,
		"duration": JACKPOT_ANTICIPATION_SEC,
		"color": accent,
	})

	var self_ref: WeakRef = weakref(self)
	var slot_ref: WeakRef = weakref(slot)
	var seq: Tween = create_tween()
	seq.tween_interval(maxf(0.0, start_sec + JACKPOT_ANTICIPATION_SEC))
	seq.tween_callback(
		func() -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			var live_slot: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			if live_slot == null or not is_instance_valid(live_slot):
				return
			live_self._trigger_loot_jackpot(live_slot, accent, is_high_jackpot)
	)
	_fx_tweens.append(seq)


func _trigger_loot_jackpot(slot: SlotButtonView, accent: Color, is_high_jackpot: bool) -> void:
	slot.pivot_offset = slot.size * 0.5
	slot.scale = Vector2(0.48, 0.48)
	var flash_col: Color = Color(
		1.0 + accent.r * 0.55,
		1.0 + accent.g * 0.50,
		1.0 + accent.b * 0.40,
		1.0
	)
	slot.modulate = Color(flash_col.r, flash_col.g, flash_col.b, 0.0)
	var slot_ref: WeakRef = weakref(slot)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_method(
		func(s: float) -> void:
			var live: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		0.48,
		1.15,
		0.14
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(s: float) -> void:
			var live: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		1.15,
		0.97,
		0.07
	).set_delay(0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(
		func(s: float) -> void:
			var live: SlotButtonView = slot_ref.get_ref() as SlotButtonView
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		0.97,
		1.0,
		0.08
	).set_delay(0.21).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot, ^"modulate:a", 1.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(slot, ^"modulate", Color.WHITE, 0.28).set_delay(0.05).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_fx_tweens.append(tw)

	var rect: Rect2 = _unscaled_local_rect_of(slot)
	var center: Vector2 = rect.get_center()
	var hot_col: Color = accent.lerp(GOLD_HOT, 0.55)

	_bursts.append({
		"kind": "shockwave",
		"ctrl_ref": weakref(slot),
		"elapsed": 0.0,
		"duration": 0.40 if is_high_jackpot else 0.34,
		"expand": 34.0 if is_high_jackpot else 26.0,
		"color": accent,
		"hot_color": hot_col,
		"border_width": 6.0 if is_high_jackpot else 4.0,
		"halo_max_radius": maxf(rect.size.x, rect.size.y) * (0.86 if is_high_jackpot else 0.74),
	})
	_bursts.append({
		"kind": "sheen",
		"ctrl_ref": weakref(slot),
		"elapsed": -0.02,
		"duration": 0.32,
		"color": hot_col,
		"band_width": 38.0 if is_high_jackpot else 32.0,
		"alpha_scale": 0.68,
	})

	var vfx_scale_val: float = 2.4 if is_high_jackpot else 2.0
	_spawn_vfx_spark_burst(center + Vector2(0.0, 4.0 * vfx_scale_val), Vector2(vfx_scale_val, vfx_scale_val), hot_col)
	_spawn_radial_particles(center, minf(rect.size.x, rect.size.y) * 0.35, 12, accent, hot_col, 130.0, 230.0)
	_spawn_corner_glints(slot, rect.size, hot_col, 14.0 if is_high_jackpot else 11.0)

	for sh: Dictionary in _persistent_shimmers:
		var sh_ref: WeakRef = sh.get("ctrl_ref", null) as WeakRef
		if sh_ref != null and sh_ref.get_ref() == slot:
			sh["revealed"] = true
			break

	_play_jackpot_audio_and_haptics(is_high_jackpot)
	set_process(true)
	_redraw_all()


func _schedule_label_pop(
	lbl: Label,
	delay_sec: float,
	peak_scale: float,
	duration_sec: float,
	flash_color: Color
) -> void:
	if lbl == null or not is_instance_valid(lbl):
		return
	_track_control_restore(lbl)
	if not is_inside_tree():
		return
	var self_ref: WeakRef = weakref(self)
	var lbl_ref: WeakRef = weakref(lbl)
	var seq: Tween = create_tween()
	seq.tween_interval(maxf(0.0, delay_sec))
	seq.tween_callback(
		func() -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			var live_lbl: Label = lbl_ref.get_ref() as Label
			if live_self == null or not is_instance_valid(live_self) or live_lbl == null or not is_instance_valid(live_lbl):
				return
			live_self._play_label_pop_now(live_lbl, 1.0, peak_scale, duration_sec, flash_color)
	)
	_fx_tweens.append(seq)


func _play_label_pop_now(
	lbl: Label,
	start_scale: float,
	peak_scale: float,
	duration_sec: float,
	flash_color: Color
) -> void:
	var half: float = maxf(0.04, duration_sec * 0.45)
	var tail: float = maxf(0.05, duration_sec - half)
	var lbl_ref: WeakRef = weakref(lbl)
	lbl.pivot_offset = lbl.size * 0.5
	lbl.scale = Vector2(start_scale, start_scale)
	lbl.modulate = flash_color
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_method(
		func(s: float) -> void:
			var live: Label = lbl_ref.get_ref() as Label
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		start_scale,
		peak_scale,
		half
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(s: float) -> void:
			var live: Label = lbl_ref.get_ref() as Label
			if live != null and is_instance_valid(live):
				live.pivot_offset = live.size * 0.5
				live.scale = Vector2(s, s),
		peak_scale,
		1.0,
		tail
	).set_delay(half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, ^"modulate", Color.WHITE, duration_sec).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_fx_tweens.append(tw)


func _spawn_vfx_spark_burst(pos: Vector2, vfx_scale: Vector2, tint: Color) -> void:
	if not is_inside_tree():
		return
	var vfx_player: VfxPlayer = VfxPlayer.spawn_at(
		self,
		"spark_burst",
		pos,
		vfx_scale,
		false,
		true,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		1.15,
		tint
	)
	if vfx_player == null:
		return
	vfx_player.z_index = 1
	_active_vfx_players.append(vfx_player)
	var self_ref: WeakRef = weakref(self)
	var player_ref: WeakRef = weakref(vfx_player)
	vfx_player.vfx_finished.connect(
		func(_effect_name: String) -> void:
			var live_self: BattleOutcomeFx = self_ref.get_ref() as BattleOutcomeFx
			var live_player: VfxPlayer = player_ref.get_ref() as VfxPlayer
			if live_self != null and is_instance_valid(live_self) and live_player != null:
				live_self._active_vfx_players.erase(live_player)
	)


func _spawn_radial_particles(
	center: Vector2,
	base_radius: float,
	count: int,
	accent: Color,
	hot_col: Color,
	min_speed: float,
	max_speed: float
) -> void:
	for i: int in range(count):
		var angle: float = (TAU * float(i) / float(count)) + _rng.randf_range(-0.20, 0.20)
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var speed: float = _rng.randf_range(min_speed, max_speed)
		var is_cross: bool = (i % 4 == 0)
		_particles.append({
			"pos": center + dir * base_radius,
			"vel": dir * speed,
			"elapsed": 0.0,
			"duration": _rng.randf_range(0.36, 0.56),
			"size": 4.0 if (i % 2 == 0) else 2.0,
			"is_cross": is_cross,
			"color": hot_col if (i % 3 == 0) else accent,
			"phase": _rng.randf_range(0.0, TAU),
			"gravity": -36.0,
		})


func _spawn_corner_glints(ctrl: Control, ctrl_size: Vector2, color: Color, radius: float) -> void:
	var offsets: Array[Vector2] = [
		Vector2(-ctrl_size.x * 0.44, -ctrl_size.y * 0.42),
		Vector2(ctrl_size.x * 0.44, -ctrl_size.y * 0.34),
		Vector2(ctrl_size.x * 0.40, ctrl_size.y * 0.42),
	]
	for i: int in range(offsets.size()):
		_glints.append({
			"ctrl_ref": weakref(ctrl),
			"rel_offset": offsets[i],
			"elapsed": -float(i) * 0.05,
			"duration": 0.26,
			"radius": radius,
			"color": color,
		})


func _classify_loot_slot(slot: SlotButtonView, newly_discovered_runes: Array[String]) -> Dictionary:
	var is_jackpot: bool = false
	var is_high_jackpot: bool = false
	var is_milestone_currency: bool = false
	var accent: Color = GOLD_PRIMARY

	var ch: Character = slot.get_character()
	if ch != null:
		is_jackpot = true
		var ch_r_type: int = int(ch.rarity.rarity_type) if ch.rarity != null else int(ItemEnums.RarityType.COMMON)
		is_high_jackpot = ch_r_type >= int(ItemEnums.RarityType.LEGENDARY)
		accent = RarityColorMapper.map(ch.rarity, 1.0)
	else:
		var stack: ItemStack = slot.get_data()
		if stack != null and stack.item != null:
			var r_type: int = int(stack.item.rarity.rarity_type) if stack.item.rarity != null else int(ItemEnums.RarityType.COMMON)
			var is_new_rune: bool = (
				stack.item is RuneItem
				and stack.item.definition != null
				and newly_discovered_runes.has(stack.item.definition.id)
			)
			if is_new_rune:
				is_jackpot = true
				is_high_jackpot = r_type >= int(ItemEnums.RarityType.LEGENDARY)
				accent = RarityColorMapper.map(stack.item.rarity, 1.0) if stack.item.rarity != null else CYAN_AWAKE.lerp(GOLD_PRIMARY, 0.5)
			elif r_type >= int(ItemEnums.RarityType.EPIC):
				is_jackpot = true
				is_high_jackpot = r_type >= int(ItemEnums.RarityType.LEGENDARY)
				accent = RarityColorMapper.map(stack.item.rarity, 1.0)
		else:
			var cur: CurrencyRewardEntry = slot.get_currency_reward()
			if cur != null and cur.is_first_clear and cur.kind == CurrencyRewardEntry.Kind.MASTERY_EXP:
				is_milestone_currency = true
				accent = cur.border_color

	return {
		"is_jackpot": is_jackpot,
		"is_high_jackpot": is_high_jackpot,
		"is_milestone_currency": is_milestone_currency,
		"accent": accent,
	}


func _track_control_restore(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	for entry: Dictionary in _control_restores:
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		if ref != null and ref.get_ref() == ctrl:
			return
	_control_restores.append({"ref": weakref(ctrl)})


func _track_offset_restore(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	for entry: Dictionary in _offset_restores:
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		if ref != null and ref.get_ref() == ctrl:
			return
	_offset_restores.append({
		"ref": weakref(ctrl),
		"offset_top": ctrl.offset_top,
		"offset_bottom": ctrl.offset_bottom,
	})


func _get_saved_offset_top(ctrl: Control) -> float:
	for entry: Dictionary in _offset_restores:
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		if ref != null and ref.get_ref() == ctrl:
			return float(entry["offset_top"])
	return ctrl.offset_top


func _get_saved_offset_bottom(ctrl: Control) -> float:
	for entry: Dictionary in _offset_restores:
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		if ref != null and ref.get_ref() == ctrl:
			return float(entry["offset_bottom"])
	return ctrl.offset_bottom


func _track_shader_restore(mat: ShaderMaterial, base_scale: float, base_intensity: float) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	for entry: Dictionary in _shader_restores:
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		if ref != null and ref.get_ref() == mat:
			return
	_shader_restores.append({
		"ref": weakref(mat),
		"sigil_scale": base_scale,
		"sigil_intensity": base_intensity,
	})


func _unscaled_local_rect_of(ctrl: Control) -> Rect2:
	if ctrl == null or not is_instance_valid(ctrl):
		return Rect2()
	var parent_ctrl: Control = ctrl.get_parent() as Control
	if parent_ctrl != null and is_instance_valid(parent_ctrl):
		var rel: Transform2D = get_global_transform_with_canvas().affine_inverse() * parent_ctrl.get_global_transform_with_canvas()
		var p0: Vector2 = rel * ctrl.position
		var p1: Vector2 = rel * (ctrl.position + ctrl.size)
		return Rect2(p0, p1 - p0)
	var self_rel: Transform2D = get_global_transform_with_canvas().affine_inverse() * ctrl.get_global_transform_with_canvas()
	var s0: Vector2 = self_rel * Vector2.ZERO
	var s1: Vector2 = self_rel * ctrl.size
	return Rect2(s0, s1 - s0)


func _on_backdrop_draw() -> void:
	if _backdrop_layer == null or not is_instance_valid(_backdrop_layer):
		return
	_draw_row_flashes(_backdrop_layer)


func _draw() -> void:
	_ensure_ring_stylebox()
	_ensure_bar_styles()
	_draw_persistent_shimmers()
	_draw_exp_bar_anims()
	_draw_bursts()
	_draw_particles()
	_draw_glints()


func _draw_row_flashes(canvas: Control) -> void:
	for rf: Dictionary in _row_flashes:
		var ctrl_ref: WeakRef = rf.get("ctrl_ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var elapsed: float = float(rf["elapsed"])
		var duration: float = maxf(0.001, float(rf["duration"]))
		if elapsed < 0.0:
			continue
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var max_alpha: float = float(rf.get("max_alpha", 0.36))
		var is_focus: bool = bool(rf.get("is_focus", false))
		var alpha: float = (sin(t * PI) * max_alpha) if is_focus else (pow(1.0 - t, 1.8) * max_alpha)
		if alpha <= 0.01:
			continue
		var rect: Rect2 = _unscaled_local_rect_of(ctrl)
		var col: Color = rf["color"] as Color
		canvas.draw_rect(rect.grow(2.0), Color(col.r, col.g, col.b, alpha), true)


func _draw_persistent_shimmers() -> void:
	for sh: Dictionary in _persistent_shimmers:
		if not bool(sh.get("revealed", false)):
			continue
		var ctrl_ref: WeakRef = sh.get("ctrl_ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl == null or not is_instance_valid(ctrl) or not ctrl.visible:
			continue
		var rect: Rect2 = _unscaled_local_rect_of(ctrl)
		if rect.size.x <= 1.0 or rect.size.y <= 1.0:
			continue
		var col: Color = sh["color"] as Color
		var phase: float = float(sh["phase"])
		var is_high: bool = bool(sh["high"])
		var breath: float = 0.5 + 0.5 * sin(_anim_time * 3.1 + phase)
		var outline_alpha: float = lerpf(0.14, 0.32 if is_high else 0.24, breath)
		_ring_stylebox.border_color = Color(col.r, col.g, col.b, outline_alpha)
		_ring_stylebox.set_border_width_all(3 if is_high else 2)
		_ring_stylebox.set_corner_radius_all(8)
		draw_style_box(_ring_stylebox, rect.grow(2.0))

		var cycle_t: float = fposmod(_anim_time + phase, PERSISTENT_SHIMMER_PERIOD)
		if cycle_t < PERSISTENT_SHEEN_WINDOW:
			var st: float = cycle_t / PERSISTENT_SHEEN_WINDOW
			_draw_clipped_sheen(rect.grow(-4.0), st, col.lerp(GOLD_HOT, 0.5), 26.0, sin(st * PI) * (0.44 if is_high else 0.34))
			var glint_pos: Vector2 = _snap_vec(rect.position + Vector2(rect.size.x * 0.84, rect.size.y * 0.18))
			_draw_glint_shape(glint_pos, 9.0 * sin(st * PI), col.lerp(GOLD_HOT, 0.65), sin(st * PI) * 0.90)
			if is_high:
				var glint_pos2: Vector2 = _snap_vec(rect.position + Vector2(rect.size.x * 0.18, rect.size.y * 0.80))
				_draw_glint_shape(glint_pos2, 7.0 * sin(st * PI), GOLD_HOT, sin(st * PI) * 0.78)


func _advance_exp_bar_anims(dt: float) -> void:
	for i: int in range(_exp_bar_anims.size() - 1, -1, -1):
		var anim: Dictionary = _exp_bar_anims[i]
		var elapsed: float = float(anim["elapsed"]) + dt
		anim["elapsed"] = elapsed
		var p1: float = maxf(0.001, float(anim["phase1_dur"]))
		var hold: float = float(anim["hold_dur"])
		var p2: float = float(anim["phase2_dur"])
		var settle: float = float(anim["settle_dur"])
		var from_r: float = float(anim["from_ratio"])
		var to_r: float = float(anim["to_ratio"])
		var prev_lr: float = float(anim["prev_level_ratio"])
		var is_lu: bool = bool(anim["leveled_up"])

		if elapsed < 0.0:
			anim["visual_ratio"] = prev_lr if is_lu else from_r
		elif not is_lu:
			if elapsed < p1:
				var t_n: float = clampf(elapsed / p1, 0.0, 1.0)
				var e_n: float = 1.0 - pow(1.0 - t_n, 2.4)
				anim["visual_ratio"] = lerpf(from_r, to_r, e_n)
			else:
				anim["visual_ratio"] = to_r
		else:
			if elapsed < p1:
				var t1: float = clampf(elapsed / p1, 0.0, 1.0)
				var e1: float = 1.0 - pow(1.0 - t1, 2.2)
				anim["visual_ratio"] = lerpf(prev_lr, 1.0, e1)
			elif elapsed < p1 + hold:
				anim["visual_ratio"] = 1.0
			elif elapsed < p1 + hold + p2:
				var t2: float = clampf((elapsed - p1 - hold) / maxf(0.001, p2), 0.0, 1.0)
				var e2: float = 1.0 - pow(1.0 - t2, 2.4)
				anim["visual_ratio"] = lerpf(0.0, to_r, e2)
			else:
				anim["visual_ratio"] = to_r

		if elapsed >= p1 + hold + p2 + settle:
			_exp_bar_anims.remove_at(i)


func _draw_exp_bar_anims() -> void:
	for anim: Dictionary in _exp_bar_anims:
		var bar_ref: WeakRef = anim.get("bar_ref", null) as WeakRef
		var bar: DeltaProgressBar = (bar_ref.get_ref() as DeltaProgressBar) if bar_ref != null else null
		if bar == null or not is_instance_valid(bar) or not bar.visible:
			continue
		var rect: Rect2 = _unscaled_local_rect_of(bar)
		if rect.size.x <= 4.0 or rect.size.y <= 4.0:
			continue

		var elapsed: float = float(anim["elapsed"])
		var p1: float = maxf(0.001, float(anim["phase1_dur"]))
		var hold: float = float(anim["hold_dur"])
		var p2: float = float(anim["phase2_dur"])
		var settle: float = maxf(0.001, float(anim["settle_dur"]))
		var from_r: float = float(anim["from_ratio"])
		var to_r: float = float(anim["to_ratio"])
		var prev_lr: float = float(anim["prev_level_ratio"])
		var is_lu: bool = bool(anim["leveled_up"])

		# 1. Opaque track mask hiding DeltaProgressBar's premature full-width white bar
		draw_style_box(_bar_bg_style, rect)
		var inner_rect: Rect2 = Rect2(
			rect.position.x + 2.0,
			rect.position.y + 2.0,
			maxf(0.0, rect.size.x - 4.0),
			maxf(2.0, rect.size.y - 4.0)
		)

		if elapsed < 0.0:
			# Waiting cleanly at pre-battle golden fill (no premature white gain yet)
			var wait_ratio: float = prev_lr if is_lu else from_r
			if wait_ratio > 0.002:
				draw_style_box(_bar_gold_style, Rect2(inner_rect.position, Vector2(inner_rect.size.x * wait_ratio, inner_rect.size.y)))
			continue

		if not is_lu:
			var cur_r: float = to_r
			var is_filling: bool = elapsed < p1
			if is_filling:
				var tn: float = clampf(elapsed / p1, 0.0, 1.0)
				cur_r = lerpf(from_r, to_r, 1.0 - pow(1.0 - tn, 2.4))
			# Golden pre-battle segment
			if from_r > 0.002:
				draw_style_box(_bar_gold_style, Rect2(inner_rect.position, Vector2(inner_rect.size.x * from_r, inner_rect.size.y)))
			# Growing crisp white gain segment
			var gx0: float = inner_rect.position.x + inner_rect.size.x * from_r
			var gx1: float = inner_rect.position.x + inner_rect.size.x * cur_r
			if gx1 > gx0 + 1.0:
				draw_style_box(_bar_white_style, Rect2(gx0, inner_rect.position.y, gx1 - gx0, inner_rect.size.y))
			if is_filling:
				var t_norm: float = clampf(elapsed / p1, 0.0, 1.0)
				# Subtle emerald-gold surge sheen gliding across filled bar
				var surge_col: Color = EXP_SWEEP_COLOR.lerp(GOLD_HOT, 0.45)
				var filled_w: float = maxf(2.0, gx1 - inner_rect.position.x)
				_draw_clipped_sheen(Rect2(inner_rect.position, Vector2(filled_w, inner_rect.size.y)), t_norm, surge_col, 28.0, 0.52)
				_draw_exp_leading_tip(gx1, rect, surge_col, 1.0, true)
			else:
				var fade_t: float = clampf((elapsed - p1) / settle, 0.0, 1.0)
				var fade_a: float = (1.0 - fade_t) * 0.72
				if fade_a > 0.02 and gx1 > gx0 + 1.0:
					draw_rect(Rect2(gx0, inner_rect.position.y, gx1 - gx0, minf(4.0, inner_rect.size.y * 0.35)), Color(GOLD_HOT.r, GOLD_HOT.g, GOLD_HOT.b, fade_a), true)
		else:
			if elapsed < p1:
				var t1: float = clampf(elapsed / p1, 0.0, 1.0)
				var cur_r1: float = lerpf(prev_lr, 1.0, 1.0 - pow(1.0 - t1, 2.2))
				if prev_lr > 0.002:
					draw_style_box(_bar_gold_style, Rect2(inner_rect.position, Vector2(inner_rect.size.x * prev_lr, inner_rect.size.y)))
				var px0: float = inner_rect.position.x + inner_rect.size.x * prev_lr
				var px1: float = inner_rect.position.x + inner_rect.size.x * cur_r1
				if px1 > px0 + 1.0:
					draw_rect(Rect2(px0, inner_rect.position.y, px1 - px0, inner_rect.size.y), GOLD_HOT.lerp(GOLD_PRIMARY, 0.32), true)
				_draw_exp_leading_tip(px1, rect, GOLD_PRIMARY, 1.0, true)
			elif elapsed < p1 + hold:
				# 100% brilliant gold-white impact flash
				draw_rect(inner_rect, GOLD_HOT, true)
				_ring_stylebox.border_color = Color(GOLD_PRIMARY.r, GOLD_PRIMARY.g, GOLD_PRIMARY.b, 0.95)
				_ring_stylebox.set_border_width_all(3)
				_ring_stylebox.set_corner_radius_all(5)
				draw_style_box(_ring_stylebox, rect.grow(2.0))
			elif elapsed < p1 + hold + p2:
				var t2: float = clampf((elapsed - p1 - hold) / maxf(0.001, p2), 0.0, 1.0)
				var cur_r2: float = lerpf(0.0, to_r, 1.0 - pow(1.0 - t2, 2.4))
				var ox1: float = inner_rect.position.x + inner_rect.size.x * cur_r2
				if cur_r2 > 0.002:
					draw_style_box(_bar_white_style, Rect2(inner_rect.position.x, inner_rect.position.y, ox1 - inner_rect.position.x, inner_rect.size.y))
				_draw_exp_leading_tip(ox1, rect, GOLD_PRIMARY, 0.95, true)
			else:
				var fade_t2: float = clampf((elapsed - p1 - hold - p2) / settle, 0.0, 1.0)
				var fx1: float = inner_rect.position.x + inner_rect.size.x * to_r
				if to_r > 0.002:
					draw_style_box(_bar_white_style, Rect2(inner_rect.position.x, inner_rect.position.y, fx1 - inner_rect.position.x, inner_rect.size.y))
				var fade_a2: float = (1.0 - fade_t2) * 0.78
				if fade_a2 > 0.02 and to_r > 0.002:
					draw_rect(Rect2(inner_rect.position.x, inner_rect.position.y, fx1 - inner_rect.position.x, minf(4.0, inner_rect.size.y * 0.35)), Color(GOLD_HOT.r, GOLD_HOT.g, GOLD_HOT.b, fade_a2), true)


func _draw_exp_leading_tip(tip_x: float, bar_rect: Rect2, glow_col: Color, alpha: float, with_sparks: bool) -> void:
	var head_pos: Vector2 = _snap_vec(Vector2(tip_x, bar_rect.position.y + bar_rect.size.y * 0.5))
	var glow_h: float = bar_rect.size.y + 10.0
	var core_h: float = bar_rect.size.y + 6.0
	draw_rect(Rect2(head_pos.x - 6.0, head_pos.y - glow_h * 0.5, 12.0, glow_h), Color(glow_col.r, glow_col.g, glow_col.b, alpha * 0.45), true)
	draw_rect(Rect2(head_pos.x - 3.0, head_pos.y - core_h * 0.5, 6.0, core_h), Color(GOLD_HOT.r, GOLD_HOT.g, GOLD_HOT.b, alpha), true)
	if with_sparks:
		for s_idx: int in range(3):
			var trail_x: float = tip_x - float(s_idx + 1) * 14.0 - sin(_anim_time * 24.0 + float(s_idx)) * 4.0
			if trail_x >= bar_rect.position.x + 2.0:
				var trail_y: float = bar_rect.position.y + bar_rect.size.y * (0.18 + 0.32 * float(s_idx))
				draw_rect(Rect2(_snap_vec(Vector2(trail_x, trail_y)), Vector2(4.0, 4.0)), Color(GOLD_HOT.r, GOLD_HOT.g, GOLD_HOT.b, alpha * 0.85), true)


func _draw_bursts() -> void:
	for burst: Dictionary in _bursts:
		var elapsed: float = float(burst["elapsed"])
		var duration: float = maxf(0.001, float(burst["duration"]))
		if elapsed < 0.0:
			continue
		var ctrl_ref: WeakRef = burst.get("ctrl_ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var rect: Rect2 = _unscaled_local_rect_of(ctrl)
		if rect.size.x <= 1.0 or rect.size.y <= 1.0:
			continue
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var kind: String = str(burst["kind"])
		if kind == "charge":
			_draw_charge_burst(burst, rect, t)
		elif kind == "shockwave":
			_draw_shockwave_burst(burst, rect, t)
		elif kind == "sheen":
			_draw_sheen_burst(burst, rect, t)


func _draw_charge_burst(burst: Dictionary, rect: Rect2, t: float) -> void:
	var col: Color = burst["color"] as Color
	var expand: float = lerpf(16.0, 0.0, t)
	var border_w: int = maxi(2, int(round(lerpf(2.0, 5.0, t))))
	_ring_stylebox.border_color = Color(col.r, col.g, col.b, t * 0.78)
	_ring_stylebox.set_border_width_all(border_w)
	_ring_stylebox.set_corner_radius_all(10)
	draw_style_box(_ring_stylebox, rect.grow(expand))


func _draw_shockwave_burst(burst: Dictionary, rect: Rect2, t: float) -> void:
	var center: Vector2 = rect.get_center()
	var expand_max: float = float(burst["expand"])
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var col: Color = burst["color"] as Color
	var hot_col: Color = burst["hot_color"] as Color
	var fade: float = pow(1.0 - t, 1.45)

	var ring_rect: Rect2 = rect.grow(expand_max * ease_out)
	var border_w: int = maxi(2, int(round(float(burst["border_width"]) * (1.0 - t * 0.72))))
	var blend_col: Color = hot_col.lerp(col, clampf(t * 2.0, 0.0, 1.0))
	_ring_stylebox.border_color = Color(blend_col.r, blend_col.g, blend_col.b, fade)
	_ring_stylebox.set_border_width_all(border_w)
	_ring_stylebox.set_corner_radius_all(10 + int(round(expand_max * ease_out * 0.28)))
	draw_style_box(_ring_stylebox, ring_rect)

	var halo_r: float = lerpf(rect.size.x * 0.36, float(burst["halo_max_radius"]), ease_out)
	var halo_w: float = maxf(1.5, 5.0 * (1.0 - t))
	draw_arc(center, halo_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, fade * 0.52), halo_w, true)


func _draw_sheen_burst(burst: Dictionary, rect: Rect2, t: float) -> void:
	var alpha_scale: float = float(burst.get("alpha_scale", 0.62))
	var alpha: float = sin(t * PI) * alpha_scale
	if alpha <= 0.01:
		return
	var col: Color = burst["color"] as Color
	var band_w: float = float(burst["band_width"])
	_draw_clipped_sheen(rect.grow(-2.0), t, col, band_w, alpha)


func _draw_clipped_sheen(clip_rect: Rect2, t: float, col: Color, band_w: float, alpha: float) -> void:
	var travel: float = clip_rect.size.x + clip_rect.size.y + band_w * 2.0
	var offset: float = -band_w + t * travel
	var p_left: float = clip_rect.position.x + offset
	var top_y: float = clip_rect.position.y - 24.0
	var bot_y: float = clip_rect.end.y + 24.0
	var tilt: float = clip_rect.size.y * 0.72
	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(p_left, top_y),
		Vector2(p_left + band_w, top_y),
		Vector2(p_left + band_w - tilt, bot_y),
		Vector2(p_left - tilt, bot_y),
	])
	var clipped: PackedVector2Array = _dedupe_polygon(_clip_polygon_to_rect(poly, clip_rect))
	if clipped.size() < 3 or absf(_polygon_signed_area(clipped)) < 1.0:
		return
	if Geometry2D.triangulate_polygon(clipped).is_empty():
		return
	draw_colored_polygon(clipped, Color(col.r, col.g, col.b, alpha))


func _draw_particles() -> void:
	for p: Dictionary in _particles:
		var elapsed: float = float(p["elapsed"])
		if elapsed < 0.0:
			continue
		var t: float = clampf(elapsed / maxf(0.001, float(p["duration"])), 0.0, 1.0)
		var twinkle: float = 0.78 + 0.22 * sin(t * 18.0 + float(p["phase"]))
		var alpha: float = (1.0 - pow(t, 1.6)) * twinkle
		if alpha <= 0.02:
			continue
		var col: Color = p["color"] as Color
		col.a = alpha
		var sz: float = maxf(2.0, float(p["size"]))
		var snapped_pos: Vector2 = _snap_vec(p["pos"] as Vector2)
		if bool(p["is_cross"]):
			var arm: float = sz * 1.5
			draw_rect(Rect2(snapped_pos.x - sz * 0.5, snapped_pos.y - arm, sz, arm * 2.0), col, true)
			draw_rect(Rect2(snapped_pos.x - arm, snapped_pos.y - sz * 0.5, arm * 2.0, sz), col, true)
		else:
			draw_rect(Rect2(snapped_pos.x - sz * 0.5, snapped_pos.y - sz * 0.5, sz, sz), col, true)


func _draw_glints() -> void:
	for g: Dictionary in _glints:
		var elapsed: float = float(g["elapsed"])
		if elapsed < 0.0:
			continue
		var ctrl_ref: WeakRef = g.get("ctrl_ref", null) as WeakRef
		var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var rect: Rect2 = _unscaled_local_rect_of(ctrl)
		var t: float = clampf(elapsed / maxf(0.001, float(g["duration"])), 0.0, 1.0)
		var pulse: float = sin(t * PI)
		var r: float = float(g["radius"]) * pulse
		if r < 1.5:
			continue
		var rel_offset: Vector2 = g["rel_offset"] as Vector2
		var pos: Vector2 = _snap_vec(rect.get_center() + rel_offset)
		var col: Color = g["color"] as Color
		_draw_glint_shape(pos, r, col, pulse)


func _draw_glint_shape(pos: Vector2, r: float, col: Color, alpha: float) -> void:
	if r < 1.5 or alpha <= 0.02:
		return
	var draw_col: Color = Color(col.r, col.g, col.b, alpha)
	var w: float = maxf(2.0, roundf(r * 0.22))
	draw_rect(Rect2(pos.x - w * 0.5, pos.y - r, w, r * 2.0), draw_col, true)
	draw_rect(Rect2(pos.x - r, pos.y - w * 0.5, r * 2.0, w), draw_col, true)


func _redraw_all() -> void:
	if is_inside_tree():
		queue_redraw()
		if _backdrop_layer != null and is_instance_valid(_backdrop_layer):
			_backdrop_layer.queue_redraw()


func _advance_array(items: Array[Dictionary], dt: float, include_fade: bool) -> void:
	for i: int in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[i]
		var elapsed: float = float(item["elapsed"]) + dt
		item["elapsed"] = elapsed
		var max_dur: float = float(item["duration"])
		if include_fade:
			max_dur += float(item.get("fade_duration", 0.0))
		if elapsed >= max_dur:
			items.remove_at(i)


func _advance_particles(dt: float) -> void:
	var drag: float = pow(0.08, dt)
	for i: int in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		var elapsed: float = float(p["elapsed"]) + dt
		p["elapsed"] = elapsed
		if elapsed < 0.0:
			continue
		if elapsed >= float(p["duration"]):
			_particles.remove_at(i)
			continue
		var vel: Vector2 = p["vel"] as Vector2
		vel *= drag
		vel.y += float(p.get("gravity", -36.0)) * dt
		p["vel"] = vel
		p["pos"] = (p["pos"] as Vector2) + vel * dt


func _prune_finished_tweens() -> void:
	for i: int in range(_fx_tweens.size() - 1, -1, -1):
		var tw: Tween = _fx_tweens[i]
		if tw == null or not tw.is_valid():
			_fx_tweens.remove_at(i)


func _prune_vfx_players() -> void:
	for i: int in range(_active_vfx_players.size() - 1, -1, -1):
		var player: VfxPlayer = _active_vfx_players[i]
		if player == null or not is_instance_valid(player):
			_active_vfx_players.remove_at(i)


func _ensure_ring_stylebox() -> void:
	if _ring_stylebox == null:
		_ring_stylebox = StyleBoxFlat.new()
		_ring_stylebox.draw_center = false
		_ring_stylebox.set_corner_radius_all(10)


func _ensure_bar_styles() -> void:
	if _bar_bg_style == null:
		_bar_bg_style = StyleBoxFlat.new()
		_bar_bg_style.bg_color = Color(0.11, 0.12, 0.17, 1.0)
		_bar_bg_style.set_border_width_all(2)
		_bar_bg_style.border_color = Color(0.24, 0.27, 0.37, 0.95)
		_bar_bg_style.set_corner_radius_all(4)
	if _bar_gold_style == null:
		_bar_gold_style = StyleBoxFlat.new()
		_bar_gold_style.bg_color = Color(0.898, 0.706, 0.235, 1.0)
		_bar_gold_style.set_corner_radius_all(3)
	if _bar_white_style == null:
		_bar_white_style = StyleBoxFlat.new()
		_bar_white_style.bg_color = Color(0.97, 0.98, 1.0, 0.98)
		_bar_white_style.set_corner_radius_all(3)


func _play_exp_tick_audio(idx: int) -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		audio_svc.play_stream(_get_exp_tick_chime(idx), AudioManager.BUS_UI, 0.01, -8.0)


func _play_level_up_audio_and_haptics() -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		audio_svc.play_stream(_get_level_up_chime(), AudioManager.BUS_UI, 0.02, 0.0)
	var haptics_svc: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
	if haptics_svc != null:
		haptics_svc.trigger(HapticsService.Preset.MEDIUM, true)


func _play_loot_pop_audio(idx: int) -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		audio_svc.play_stream(_get_loot_pop_chime(idx), AudioManager.BUS_UI, 0.01, -4.0)


func _play_jackpot_audio_and_haptics(is_high_jackpot: bool) -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		audio_svc.play_stream(_get_jackpot_chime(is_high_jackpot), AudioManager.BUS_UI, 0.01, 0.0)
	var haptics_svc: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
	if haptics_svc != null:
		haptics_svc.trigger(HapticsService.Preset.HEAVY if is_high_jackpot else HapticsService.Preset.CONFIRM, true)


static func _get_exp_tick_chime(idx: int) -> AudioStreamWAV:
	if _chime_exp_ticks.is_empty():
		var scale_notes: Array[float] = [523.25, 587.33, 659.25, 783.99, 880.00, 987.77]
		for freq: float in scale_notes:
			var single: Array[float] = [freq]
			_chime_exp_ticks.append(_synthesize_chime(single, 0.0, 0.10))
	var clamped_idx: int = clampi(idx, 0, _chime_exp_ticks.size() - 1)
	return _chime_exp_ticks[clamped_idx]


static func _get_level_up_chime() -> AudioStreamWAV:
	if _chime_level_up == null:
		var notes: Array[float] = [587.33, 739.99, 880.00, 1174.66]
		_chime_level_up = _synthesize_chime(notes, 0.048, 0.54)
	return _chime_level_up


static func _get_loot_pop_chime(idx: int) -> AudioStreamWAV:
	if _chime_loot_pops.is_empty():
		var scale_notes: Array[float] = [523.25, 587.33, 659.25, 783.99, 880.00, 1046.50, 1174.66, 1318.51]
		for freq: float in scale_notes:
			var single: Array[float] = [freq]
			_chime_loot_pops.append(_synthesize_chime(single, 0.0, 0.14))
	var clamped_idx: int = clampi(idx, 0, _chime_loot_pops.size() - 1)
	return _chime_loot_pops[clamped_idx]


static func _get_jackpot_chime(is_high_jackpot: bool) -> AudioStreamWAV:
	if is_high_jackpot:
		if _chime_jackpot_legendary == null:
			var hi_notes: Array[float] = [659.25, 830.61, 987.77, 1318.51, 1567.98]
			_chime_jackpot_legendary = _synthesize_chime(hi_notes, 0.045, 0.68)
		return _chime_jackpot_legendary
	if _chime_jackpot_epic == null:
		var ep_notes: Array[float] = [659.25, 987.77, 1318.51]
		_chime_jackpot_epic = _synthesize_chime(ep_notes, 0.048, 0.50)
	return _chime_jackpot_epic


static func _synthesize_chime(
	notes_hz: Array[float],
	note_step_sec: float,
	total_duration_sec: float
) -> AudioStreamWAV:
	var sample_count: int = maxi(1, int(round(total_duration_sec * float(CHIME_SAMPLE_RATE))))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(sample_count * 2)
	var note_count: int = maxi(1, notes_hz.size())
	var peak_scale: float = 0.42
	var max_raw: float = 0.0001

	var raw_samples: PackedFloat32Array = PackedFloat32Array()
	raw_samples.resize(sample_count)
	for i: int in range(sample_count):
		var t: float = float(i) / float(CHIME_SAMPLE_RATE)
		var mix: float = 0.0
		for n_idx: int in range(notes_hz.size()):
			var local_t: float = t - float(n_idx) * note_step_sec
			if local_t < 0.0:
				continue
			var freq: float = notes_hz[n_idx]
			var env: float = minf(1.0, local_t / CHIME_ATTACK_SEC) * exp(-local_t * 6.8)
			var bell: float = (
				sin(TAU * freq * local_t)
				+ 0.22 * sin(TAU * freq * 2.0 * local_t)
				+ 0.08 * sin(TAU * freq * 3.0 * local_t)
			)
			mix += bell * env / float(note_count)
		raw_samples[i] = mix
		var abs_val: float = absf(mix)
		if abs_val > max_raw:
			max_raw = abs_val

	var norm: float = peak_scale / max_raw if max_raw > peak_scale else 1.0
	for i: int in range(sample_count):
		var clamped: float = clampf(raw_samples[i] * norm, -1.0, 1.0)
		var sample_i16: int = int(round(clamped * 32767.0))
		pcm.encode_s16(i * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = CHIME_SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


static func _snap_vec(v: Vector2) -> Vector2:
	return Vector2(
		roundf(v.x / PIXEL_SNAP_GRID) * PIXEL_SNAP_GRID,
		roundf(v.y / PIXEL_SNAP_GRID) * PIXEL_SNAP_GRID
	)


static func _clip_polygon_to_rect(poly: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var out: PackedVector2Array = _clip_poly_edge(poly, 0, rect.position.x)
	out = _clip_poly_edge(out, 1, rect.end.x)
	out = _clip_poly_edge(out, 2, rect.position.y)
	out = _clip_poly_edge(out, 3, rect.end.y)
	return out


static func _dedupe_polygon(poly: PackedVector2Array) -> PackedVector2Array:
	var clean: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in poly:
		if clean.is_empty() or clean[clean.size() - 1].distance_squared_to(pt) > 0.25:
			clean.append(pt)
	if clean.size() >= 2 and clean[0].distance_squared_to(clean[clean.size() - 1]) <= 0.25:
		clean.remove_at(clean.size() - 1)
	return clean


static func _polygon_signed_area(poly: PackedVector2Array) -> float:
	var area_2: float = 0.0
	var count: int = poly.size()
	for i: int in range(count):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % count]
		area_2 += a.x * b.y - b.x * a.y
	return area_2 * 0.5


static func _clip_poly_edge(poly: PackedVector2Array, edge_kind: int, bound: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var count: int = poly.size()
	if count == 0:
		return result
	for i: int in range(count):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % count]
		var a_in: bool = _is_inside_clip_edge(a, edge_kind, bound)
		var b_in: bool = _is_inside_clip_edge(b, edge_kind, bound)
		if a_in and b_in:
			result.append(b)
		elif a_in and not b_in:
			result.append(_intersect_clip_edge(a, b, edge_kind, bound))
		elif not a_in and b_in:
			result.append(_intersect_clip_edge(a, b, edge_kind, bound))
			result.append(b)
	return result


static func _is_inside_clip_edge(pt: Vector2, edge_kind: int, bound: float) -> bool:
	match edge_kind:
		0:
			return pt.x >= bound
		1:
			return pt.x <= bound
		2:
			return pt.y >= bound
		_:
			return pt.y <= bound


static func _intersect_clip_edge(a: Vector2, b: Vector2, edge_kind: int, bound: float) -> Vector2:
	if edge_kind == 0 or edge_kind == 1:
		var dx: float = b.x - a.x
		var ratio_x: float = ((bound - a.x) / dx) if absf(dx) > 0.0001 else 0.0
		return Vector2(bound, lerpf(a.y, b.y, ratio_x))
	var dy: float = b.y - a.y
	var ratio_y: float = ((bound - a.y) / dy) if absf(dy) > 0.0001 else 0.0
	return Vector2(lerpf(a.x, b.x, ratio_y), bound)


static func _to_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			var s: String = str(entry).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


static func _to_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Dictionary:
				out.append(entry as Dictionary)
	return out


static func _to_slot_array(raw: Variant) -> Array[SlotButtonView]:
	var out: Array[SlotButtonView] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is SlotButtonView:
				out.append(entry as SlotButtonView)
	return out
