class_name TreeUnlockFx
extends Control

## Reusable pixel-RPG unlock celebration overlay for vertical tree canvases
## (SkillTreeDialogView and LibraryView). Renders incoming edge comets,
## golden impact shockwave, diagonal sheen, radiant rays, pixel spark motes,
## corner glints, PixelFX spark_burst, outgoing cyan awakening pulses,
## crystalline bell chime, and handheld haptics without adding any Labels.

const OVERLAY_NODE_NAME: String = "TreeUnlockFxOverlay"
const GOLD_PRIMARY: Color = Color(1.0, 0.86, 0.36, 1.0)
const GOLD_HOT: Color = Color(1.0, 0.98, 0.84, 1.0)
const CYAN_AWAKE: Color = Color(0.42, 0.88, 1.0, 1.0)
const IMPACT_DELAY_WITH_INCOMING: float = 0.06
const IMPACT_DELAY_ROOT: float = 0.04
const EDGE_CASCADE_START_OFFSET: float = 0.10
const EDGE_CASCADE_DURATION: float = 0.18
const EDGE_CASCADE_STAGGER: float = 0.04
const PIXEL_SNAP_GRID: float = 2.0
const CHIME_SAMPLE_RATE: int = 22050
const CHIME_ATTACK_SEC: float = 0.004

static var _chime_standard: AudioStreamWAV = null
static var _chime_milestone: AudioStreamWAV = null

var _bursts: Array[Dictionary] = []
var _edge_pulses: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _glints: Array[Dictionary] = []
var _active_vfx_players: Array[VfxPlayer] = []
var _control_tweens: Array[Dictionary] = []
var _fx_tweens: Array[Tween] = []
var _ring_stylebox: StyleBoxFlat = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _play_count: int = 0
var _last_unlocked_center: Vector2 = Vector2.ZERO
var _last_milestone: bool = false


static func ensure_on_canvas(canvas: Control) -> TreeUnlockFx:
	if canvas == null or not is_instance_valid(canvas):
		return null
	var existing: TreeUnlockFx = canvas.get_node_or_null(OVERLAY_NODE_NAME) as TreeUnlockFx
	if existing != null and is_instance_valid(existing):
		existing.mouse_filter = Control.MOUSE_FILTER_IGNORE
		existing.z_index = 2
		existing.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		canvas.move_child(existing, canvas.get_child_count() - 1)
		return existing

	var overlay: TreeUnlockFx = TreeUnlockFx.new()
	overlay.name = OVERLAY_NODE_NAME
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	overlay.z_index = 2
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.add_child(overlay)
	canvas.move_child(overlay, canvas.get_child_count() - 1)
	return overlay


func _ready() -> void:
	_rng.randomize()
	_ensure_ring_stylebox()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _exit_tree() -> void:
	clear()


func play_unlock(
	unlocked_button: Control,
	node_rect: Rect2,
	incoming_from_points: Array[Vector2],
	outgoing_targets: Array[Dictionary],
	milestone: bool = false,
	accent_color: Color = GOLD_PRIMARY,
	highlight_controls: Array[Control] = []
) -> void:
	_ensure_ring_stylebox()
	var center: Vector2 = node_rect.get_center()
	_play_count += 1
	_last_unlocked_center = center
	_last_milestone = milestone

	var has_incoming: bool = not incoming_from_points.is_empty()
	var impact_delay: float = IMPACT_DELAY_WITH_INCOMING if has_incoming else IMPACT_DELAY_ROOT

	# Immediate charge feedback so frame 0 feels responsive and active.
	for src_pt: Vector2 in incoming_from_points:
		_edge_pulses.append({
			"from": src_pt,
			"to": center,
			"elapsed": 0.0,
			"duration": impact_delay,
			"color": accent_color,
			"hot_color": GOLD_HOT,
			"width": 10.0 if milestone else 8.0,
		})

	_bursts.append({
		"kind": "charge",
		"rect": node_rect,
		"center": center,
		"elapsed": 0.0,
		"duration": impact_delay,
		"color": accent_color,
		"milestone": milestone,
	})

	set_process(true)
	queue_redraw()

	if not is_inside_tree():
		_spawn_impact_procedural(node_rect, center, milestone, accent_color)
		_spawn_outgoing_procedural(center, outgoing_targets)
		return

	if unlocked_button != null and is_instance_valid(unlocked_button):
		unlocked_button.pivot_offset = unlocked_button.size * 0.5
		unlocked_button.scale = Vector2.ONE
		unlocked_button.rotation_degrees = 0.0
		unlocked_button.modulate = Color.WHITE
		var ant_tween: Tween = create_tween()
		ant_tween.set_parallel(true)
		ant_tween.tween_property(unlocked_button, ^"scale", Vector2(0.88, 0.88), impact_delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ant_tween.tween_property(unlocked_button, ^"modulate", Color(1.22, 1.12, 0.88, 1.0), impact_delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_track_control_tween(ant_tween, unlocked_button)

	var self_ref: WeakRef = weakref(self)
	var btn_ref: WeakRef = weakref(unlocked_button) if unlocked_button != null else null
	var outgoing_copy: Array[Dictionary] = outgoing_targets.duplicate(true)
	var highlight_refs: Array[WeakRef] = []
	for ctrl: Control in highlight_controls:
		if ctrl != null and is_instance_valid(ctrl):
			highlight_refs.append(weakref(ctrl))

	var impact_seq: Tween = create_tween()
	impact_seq.tween_interval(impact_delay)
	impact_seq.tween_callback(
		func() -> void:
			var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			var live_btn: Control = (btn_ref.get_ref() as Control) if btn_ref != null else null
			live_self._trigger_impact(live_btn, node_rect, center, milestone, accent_color)
	)
	_fx_tweens.append(impact_seq)

	if milestone:
		var haptic_seq: Tween = create_tween()
		haptic_seq.tween_interval(impact_delay + 0.14)
		haptic_seq.tween_callback(
			func() -> void:
				var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
				if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
					return
				var haptics_svc: HapticsService = live_self.get_node_or_null("/root/Haptics") as HapticsService
				if haptics_svc != null:
					haptics_svc.trigger(HapticsService.Preset.CONFIRM, true)
		)
		_fx_tweens.append(haptic_seq)

	if not highlight_refs.is_empty():
		var hl_seq: Tween = create_tween()
		hl_seq.tween_interval(impact_delay)
		hl_seq.tween_callback(
			func() -> void:
				var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
				if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
					return
				live_self._trigger_highlight_controls(highlight_refs, accent_color, milestone)
		)
		_fx_tweens.append(hl_seq)

	if not outgoing_copy.is_empty():
		var cascade_start: float = impact_delay + EDGE_CASCADE_START_OFFSET
		for idx: int in range(outgoing_copy.size()):
			var tgt: Dictionary = outgoing_copy[idx]
			var delay_s: float = cascade_start + float(idx) * EDGE_CASCADE_STAGGER
			var tgt_btn_obj: Variant = tgt.get("button", null)
			var tgt_btn_ref: WeakRef = weakref(tgt_btn_obj as Control) if (tgt_btn_obj is Control and is_instance_valid(tgt_btn_obj)) else null
			var tgt_rect: Rect2 = tgt.get("rect", Rect2()) as Rect2
			var pulse_seq: Tween = create_tween()
			pulse_seq.tween_interval(delay_s)
			pulse_seq.tween_callback(
				func() -> void:
					var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
					if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
						return
					live_self._start_outgoing_pulse(center, tgt_rect, tgt_btn_ref)
			)
			_fx_tweens.append(pulse_seq)


func stop_control_tweens(restore_final: bool = true) -> void:
	for entry: Dictionary in _control_tweens:
		var tw: Tween = entry.get("tween", null) as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		if restore_final:
			var ctrl_ref: WeakRef = entry.get("control", null) as WeakRef
			var ctrl: Control = (ctrl_ref.get_ref() as Control) if ctrl_ref != null else null
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.scale = Vector2.ONE
				ctrl.rotation_degrees = 0.0
				ctrl.modulate = Color.WHITE
	_control_tweens.clear()


func clear() -> void:
	stop_control_tweens(true)
	for tw: Tween in _fx_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_fx_tweens.clear()

	for player: VfxPlayer in _active_vfx_players:
		if player != null and is_instance_valid(player):
			player.stop_effect()
			player.queue_free()
	_active_vfx_players.clear()

	_bursts.clear()
	_edge_pulses.clear()
	_particles.clear()
	_glints.clear()
	set_process(false)
	if is_inside_tree():
		queue_redraw()


func is_playing() -> bool:
	_prune_finished_tweens()
	_prune_vfx_players()
	return (
		not _bursts.is_empty()
		or not _edge_pulses.is_empty()
		or not _particles.is_empty()
		or not _glints.is_empty()
		or not _active_vfx_players.is_empty()
		or not _control_tweens.is_empty()
		or not _fx_tweens.is_empty()
	)


func get_active_burst_count() -> int:
	return _bursts.size()


func get_play_count() -> int:
	return _play_count


func get_last_unlocked_center() -> Vector2:
	return _last_unlocked_center


func was_last_milestone() -> bool:
	return _last_milestone


func _process(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	_advance_array(_bursts, dt)
	_advance_array(_edge_pulses, dt)
	_advance_particles(dt)
	_advance_array(_glints, dt)
	_prune_finished_tweens()
	_prune_vfx_players()

	queue_redraw()
	if _bursts.is_empty() and _edge_pulses.is_empty() and _particles.is_empty() and _glints.is_empty():
		set_process(false)


func _draw() -> void:
	_ensure_ring_stylebox()
	_draw_edge_pulses()
	_draw_bursts()
	_draw_particles()
	_draw_glints()


func _trigger_impact(
	unlocked_button: Control,
	node_rect: Rect2,
	center: Vector2,
	milestone: bool,
	accent_color: Color
) -> void:
	if unlocked_button != null and is_instance_valid(unlocked_button):
		unlocked_button.pivot_offset = unlocked_button.size * 0.5
		var pop_scale: float = 1.28 if milestone else 1.22
		var pop_tw: Tween = create_tween()
		pop_tw.set_parallel(true)
		pop_tw.tween_property(unlocked_button, ^"scale", Vector2(pop_scale, pop_scale), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pop_tw.tween_property(unlocked_button, ^"scale", Vector2(0.96, 0.96), 0.09).set_delay(0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pop_tw.tween_property(unlocked_button, ^"scale", Vector2.ONE, 0.11).set_delay(0.23).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		unlocked_button.modulate = Color(1.70, 1.50, 1.00, 1.0)
		pop_tw.tween_property(unlocked_button, ^"modulate", Color.WHITE, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		if milestone:
			pop_tw.tween_property(unlocked_button, ^"rotation_degrees", -3.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			pop_tw.tween_property(unlocked_button, ^"rotation_degrees", 2.2, 0.08).set_delay(0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			pop_tw.tween_property(unlocked_button, ^"rotation_degrees", 0.0, 0.12).set_delay(0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_track_control_tween(pop_tw, unlocked_button)

	# Spawn PixelFX spark_burst centered on the 128x128 tile (compensating for pivot (32, 36)).
	var vfx_scale_val: float = 3.2 if milestone else 2.6
	var vfx_scale: Vector2 = Vector2(vfx_scale_val, vfx_scale_val)
	var vfx_pos: Vector2 = center + Vector2(0.0, 4.0 * vfx_scale.y)
	var vfx_player: VfxPlayer = VfxPlayer.spawn_at(
		self,
		"spark_burst",
		vfx_pos,
		vfx_scale,
		false,
		true,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		1.15,
		Color(1.0, 0.92, 0.56, 0.95)
	)
	if vfx_player != null:
		vfx_player.z_index = 1
		_active_vfx_players.append(vfx_player)
		var self_ref: WeakRef = weakref(self)
		var player_ref: WeakRef = weakref(vfx_player)
		vfx_player.vfx_finished.connect(
			func(_effect_name: String) -> void:
				var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
				var live_player: VfxPlayer = player_ref.get_ref() as VfxPlayer
				if live_self != null and is_instance_valid(live_self) and live_player != null:
					live_self._active_vfx_players.erase(live_player)
		)

	_spawn_impact_procedural(node_rect, center, milestone, accent_color)
	_play_unlock_audio_and_haptics(milestone)
	set_process(true)
	queue_redraw()


func _spawn_impact_procedural(
	node_rect: Rect2,
	center: Vector2,
	milestone: bool,
	accent_color: Color
) -> void:
	_bursts.append({
		"kind": "shockwave",
		"rect": node_rect,
		"center": center,
		"elapsed": 0.0,
		"duration": 0.44 if milestone else 0.36,
		"expand": 60.0 if milestone else 44.0,
		"color": accent_color,
		"hot_color": GOLD_HOT,
		"border_width": 8.0 if milestone else 6.0,
		"halo_max_radius": maxf(node_rect.size.x, node_rect.size.y) * (0.95 if milestone else 0.80),
	})

	_bursts.append({
		"kind": "sheen",
		"rect": node_rect.grow(-4.0),
		"center": center,
		"elapsed": -0.04,
		"duration": 0.30,
		"color": GOLD_HOT,
		"band_width": 44.0 if milestone else 36.0,
	})

	_bursts.append({
		"kind": "rays",
		"rect": node_rect,
		"center": center,
		"elapsed": 0.0,
		"duration": 0.34 if milestone else 0.26,
		"ray_count": 12 if milestone else 8,
		"inner_radius": maxf(node_rect.size.x, node_rect.size.y) * 0.48,
		"outer_radius": maxf(node_rect.size.x, node_rect.size.y) * (0.92 if milestone else 0.76),
		"width": 5.0 if milestone else 3.0,
		"color": accent_color,
		"hot_color": GOLD_HOT,
	})

	var particle_count: int = 24 if milestone else 16
	var base_radius: float = minf(node_rect.size.x, node_rect.size.y) * 0.38
	for i: int in range(particle_count):
		var angle: float = (TAU * float(i) / float(particle_count)) + _rng.randf_range(-0.18, 0.18)
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var speed: float = _rng.randf_range(150.0, 310.0) if milestone else _rng.randf_range(120.0, 240.0)
		var life: float = _rng.randf_range(0.42, 0.68)
		var is_cross: bool = (i % 4 == 0)
		var col: Color = GOLD_HOT if (i % 3 == 0) else accent_color
		_particles.append({
			"pos": center + dir * base_radius,
			"vel": dir * speed,
			"elapsed": 0.0,
			"duration": life,
			"size": 6.0 if (milestone and is_cross) else (4.0 if (i % 2 == 0) else 2.0),
			"is_cross": is_cross,
			"color": col,
			"phase": _rng.randf_range(0.0, TAU),
		})

	var corner_offsets: Array[Vector2] = [
		Vector2(-node_rect.size.x * 0.46, -node_rect.size.y * 0.44),
		Vector2(node_rect.size.x * 0.46, -node_rect.size.y * 0.36),
		Vector2(node_rect.size.x * 0.42, node_rect.size.y * 0.44),
	]
	for g_idx: int in range(corner_offsets.size()):
		_glints.append({
			"pos": center + corner_offsets[g_idx],
			"elapsed": -float(g_idx) * 0.06,
			"duration": 0.28,
			"radius": 18.0 if milestone else 14.0,
			"color": GOLD_HOT,
		})


func _spawn_outgoing_procedural(origin: Vector2, outgoing_targets: Array[Dictionary]) -> void:
	for idx: int in range(outgoing_targets.size()):
		var tgt: Dictionary = outgoing_targets[idx]
		var tgt_rect: Rect2 = tgt.get("rect", Rect2()) as Rect2
		var tgt_center: Vector2 = tgt_rect.get_center()
		_edge_pulses.append({
			"from": origin,
			"to": tgt_center,
			"elapsed": -(EDGE_CASCADE_START_OFFSET + float(idx) * EDGE_CASCADE_STAGGER),
			"duration": EDGE_CASCADE_DURATION,
			"color": CYAN_AWAKE,
			"hot_color": Color(0.86, 0.98, 1.0, 1.0),
			"width": 8.0,
		})


func _start_outgoing_pulse(origin: Vector2, tgt_rect: Rect2, tgt_btn_ref: WeakRef) -> void:
	var tgt_center: Vector2 = tgt_rect.get_center()
	_edge_pulses.append({
		"from": origin,
		"to": tgt_center,
		"elapsed": 0.0,
		"duration": EDGE_CASCADE_DURATION,
		"color": CYAN_AWAKE,
		"hot_color": Color(0.86, 0.98, 1.0, 1.0),
		"width": 8.0,
	})
	set_process(true)
	queue_redraw()

	var self_ref: WeakRef = weakref(self)
	var arrive_seq: Tween = create_tween()
	arrive_seq.tween_interval(EDGE_CASCADE_DURATION)
	arrive_seq.tween_callback(
		func() -> void:
			var live_self: TreeUnlockFx = self_ref.get_ref() as TreeUnlockFx
			if live_self == null or not is_instance_valid(live_self) or not live_self.is_inside_tree():
				return
			var live_btn: Control = (tgt_btn_ref.get_ref() as Control) if tgt_btn_ref != null else null
			live_self._trigger_child_awake(live_btn, tgt_rect, tgt_center)
	)
	_fx_tweens.append(arrive_seq)


func _trigger_child_awake(child_btn: Control, tgt_rect: Rect2, tgt_center: Vector2) -> void:
	if child_btn != null and is_instance_valid(child_btn):
		child_btn.pivot_offset = child_btn.size * 0.5
		child_btn.modulate = Color(1.15, 1.48, 1.65, 1.0)
		var child_tw: Tween = create_tween()
		child_tw.set_parallel(true)
		child_tw.tween_property(child_btn, ^"scale", Vector2(1.12, 1.12), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		child_tw.tween_property(child_btn, ^"scale", Vector2.ONE, 0.16).set_delay(0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		child_tw.tween_property(child_btn, ^"modulate", Color.WHITE, 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_track_control_tween(child_tw, child_btn)

	_bursts.append({
		"kind": "ripple",
		"rect": tgt_rect,
		"center": tgt_center,
		"elapsed": 0.0,
		"duration": 0.30,
		"expand": 24.0,
		"color": CYAN_AWAKE,
		"border_width": 4.0,
	})

	var spark_count: int = 6
	var start_radius: float = minf(tgt_rect.size.x, tgt_rect.size.y) * 0.42
	for i: int in range(spark_count):
		var angle: float = (TAU * float(i) / float(spark_count)) + _rng.randf_range(-0.25, 0.25)
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		_particles.append({
			"pos": tgt_center + dir * start_radius,
			"vel": dir * _rng.randf_range(75.0, 145.0),
			"elapsed": 0.0,
			"duration": _rng.randf_range(0.26, 0.40),
			"size": 4.0 if (i % 2 == 0) else 2.0,
			"is_cross": false,
			"color": Color(0.76, 0.96, 1.0, 1.0) if (i % 2 == 0) else CYAN_AWAKE,
			"phase": _rng.randf_range(0.0, TAU),
		})

	set_process(true)
	queue_redraw()


func _trigger_highlight_controls(highlight_refs: Array[WeakRef], accent_color: Color, milestone: bool) -> void:
	var peak_scale: float = 1.18 if milestone else 1.12
	var flash_col: Color = Color(
		1.0 + accent_color.r * 0.45,
		1.0 + accent_color.g * 0.38,
		1.0 + accent_color.b * 0.14,
		1.0
	)
	for ctrl_ref: WeakRef in highlight_refs:
		var ctrl: Control = ctrl_ref.get_ref() as Control
		if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
			continue
		ctrl.modulate = flash_col
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_method(
			func(s: float) -> void:
				var live_ctrl: Control = ctrl_ref.get_ref() as Control
				if live_ctrl == null or not is_instance_valid(live_ctrl):
					return
				live_ctrl.pivot_offset = live_ctrl.size * 0.5
				live_ctrl.scale = Vector2(s, s),
			1.0,
			peak_scale,
			0.12
		).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_method(
			func(s: float) -> void:
				var live_ctrl: Control = ctrl_ref.get_ref() as Control
				if live_ctrl == null or not is_instance_valid(live_ctrl):
					return
				live_ctrl.pivot_offset = live_ctrl.size * 0.5
				live_ctrl.scale = Vector2(s, s),
			peak_scale,
			1.0,
			0.18
		).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(ctrl, ^"modulate", Color.WHITE, 0.34).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_track_control_tween(tw, ctrl)


func _play_unlock_audio_and_haptics(milestone: bool) -> void:
	var audio_svc: AudioManager = get_node_or_null("/root/Audio") as AudioManager
	if audio_svc != null:
		var chime: AudioStreamWAV = _get_chime_stream(milestone)
		if chime != null:
			audio_svc.play_stream(chime, AudioManager.BUS_UI, 0.02, 0.0)

	var haptics_svc: HapticsService = get_node_or_null("/root/Haptics") as HapticsService
	if haptics_svc != null:
		var preset: HapticsService.Preset = HapticsService.Preset.HEAVY if milestone else HapticsService.Preset.MEDIUM
		haptics_svc.trigger(preset, true)


func _track_control_tween(tw: Tween, ctrl: Control) -> void:
	if tw == null or ctrl == null:
		return
	_control_tweens.append({
		"tween": tw,
		"control": weakref(ctrl),
	})


func _ensure_ring_stylebox() -> void:
	if _ring_stylebox != null:
		return
	_ring_stylebox = StyleBoxFlat.new()
	_ring_stylebox.draw_center = false
	_ring_stylebox.set_corner_radius_all(10)


func _advance_array(items: Array[Dictionary], dt: float) -> void:
	for i: int in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[i]
		var elapsed: float = float(item["elapsed"]) + dt
		item["elapsed"] = elapsed
		if elapsed >= float(item["duration"]):
			items.remove_at(i)


func _advance_particles(dt: float) -> void:
	var drag: float = pow(0.08, dt)
	for i: int in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		var elapsed: float = float(p["elapsed"]) + dt
		p["elapsed"] = elapsed
		if elapsed >= float(p["duration"]):
			_particles.remove_at(i)
			continue
		var vel: Vector2 = p["vel"] as Vector2
		vel *= drag
		vel.y -= 36.0 * dt
		p["vel"] = vel
		p["pos"] = (p["pos"] as Vector2) + vel * dt


func _prune_finished_tweens() -> void:
	for i: int in range(_control_tweens.size() - 1, -1, -1):
		var tw: Tween = _control_tweens[i].get("tween", null) as Tween
		if tw == null or not tw.is_valid():
			_control_tweens.remove_at(i)
	for i: int in range(_fx_tweens.size() - 1, -1, -1):
		var tw: Tween = _fx_tweens[i]
		if tw == null or not tw.is_valid():
			_fx_tweens.remove_at(i)


func _prune_vfx_players() -> void:
	for i: int in range(_active_vfx_players.size() - 1, -1, -1):
		var player: VfxPlayer = _active_vfx_players[i]
		if player == null or not is_instance_valid(player):
			_active_vfx_players.remove_at(i)


func _draw_edge_pulses() -> void:
	for pulse: Dictionary in _edge_pulses:
		var elapsed: float = float(pulse["elapsed"])
		var duration: float = maxf(0.001, float(pulse["duration"]))
		if elapsed < 0.0:
			continue
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var eased_t: float = 1.0 - pow(1.0 - t, 2.0)
		var from_pt: Vector2 = pulse["from"] as Vector2
		var to_pt: Vector2 = pulse["to"] as Vector2
		var head_pt: Vector2 = from_pt.lerp(to_pt, eased_t)
		var tail_t: float = maxf(0.0, eased_t - 0.34)
		var tail_pt: Vector2 = from_pt.lerp(to_pt, tail_t)
		var base_col: Color = pulse["color"] as Color
		var hot_col: Color = pulse["hot_color"] as Color
		var width: float = float(pulse["width"])
		var alpha: float = sin(t * PI) * 0.95 + 0.05
		draw_line(tail_pt, head_pt, Color(base_col.r, base_col.g, base_col.b, alpha * 0.85), width, true)
		draw_circle(_snap_vec(head_pt), width * 0.9, Color(hot_col.r, hot_col.g, hot_col.b, alpha))


func _draw_bursts() -> void:
	for burst: Dictionary in _bursts:
		var elapsed: float = float(burst["elapsed"])
		var duration: float = maxf(0.001, float(burst["duration"]))
		if elapsed < 0.0:
			continue
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var kind: String = str(burst["kind"])
		if kind == "charge":
			_draw_charge_burst(burst, t)
		elif kind == "shockwave":
			_draw_shockwave_burst(burst, t)
		elif kind == "ripple":
			_draw_ripple_burst(burst, t)
		elif kind == "sheen":
			_draw_sheen_burst(burst, t)
		elif kind == "rays":
			_draw_rays_burst(burst, t)


func _draw_charge_burst(burst: Dictionary, t: float) -> void:
	var rect: Rect2 = burst["rect"] as Rect2
	var col: Color = burst["color"] as Color
	var expand: float = lerpf(16.0, 0.0, t)
	var ring_rect: Rect2 = rect.grow(expand)
	var border_w: int = maxi(2, int(round(lerpf(2.0, 5.0, t))))
	_ring_stylebox.border_color = Color(col.r, col.g, col.b, t * 0.72)
	_ring_stylebox.set_border_width_all(border_w)
	_ring_stylebox.set_corner_radius_all(10)
	draw_style_box(_ring_stylebox, ring_rect)


func _draw_shockwave_burst(burst: Dictionary, t: float) -> void:
	var rect: Rect2 = burst["rect"] as Rect2
	var center: Vector2 = burst["center"] as Vector2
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
	draw_arc(center, halo_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, fade * 0.55), halo_w, true)


func _draw_ripple_burst(burst: Dictionary, t: float) -> void:
	var rect: Rect2 = burst["rect"] as Rect2
	var expand_max: float = float(burst["expand"])
	var ease_out: float = 1.0 - pow(1.0 - t, 2.5)
	var col: Color = burst["color"] as Color
	var fade: float = 1.0 - t
	var border_w: int = maxi(1, int(round(float(burst["border_width"]) * (1.0 - t * 0.65))))
	_ring_stylebox.border_color = Color(col.r, col.g, col.b, fade * 0.92)
	_ring_stylebox.set_border_width_all(border_w)
	_ring_stylebox.set_corner_radius_all(10 + int(round(expand_max * ease_out * 0.2)))
	draw_style_box(_ring_stylebox, rect.grow(expand_max * ease_out))


func _draw_sheen_burst(burst: Dictionary, t: float) -> void:
	var alpha: float = sin(t * PI) * 0.62
	if alpha <= 0.01:
		return
	var clip_rect: Rect2 = burst["rect"] as Rect2
	var band_w: float = float(burst["band_width"])
	var col: Color = burst["color"] as Color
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


func _draw_rays_burst(burst: Dictionary, t: float) -> void:
	var center: Vector2 = burst["center"] as Vector2
	var ray_count: int = int(burst["ray_count"])
	var inner_base: float = float(burst["inner_radius"])
	var outer_base: float = float(burst["outer_radius"])
	var col: Color = burst["color"] as Color
	var hot_col: Color = burst["hot_color"] as Color
	var width: float = maxf(1.5, float(burst["width"]) * (1.0 - t * 0.6))
	var ease_out: float = 1.0 - pow(1.0 - t, 2.5)
	var fade: float = pow(1.0 - t, 1.4)
	var draw_col: Color = hot_col.lerp(col, t)
	draw_col.a = fade * 0.85

	for i: int in range(ray_count):
		var angle: float = TAU * float(i) / float(ray_count) + PI * 0.25
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var length_mult: float = 1.0 if (i % 2 == 0) else 0.72
		var r0: float = lerpf(inner_base * 0.88, outer_base * 0.86, ease_out)
		var r1: float = lerpf(inner_base * 1.04, outer_base * length_mult, ease_out)
		if r1 > r0 + 1.0:
			draw_line(_snap_vec(center + dir * r0), _snap_vec(center + dir * r1), draw_col, width, false)


func _draw_particles() -> void:
	for p: Dictionary in _particles:
		var t: float = clampf(float(p["elapsed"]) / maxf(0.001, float(p["duration"])), 0.0, 1.0)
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
		var duration: float = maxf(0.001, float(g["duration"]))
		if elapsed < 0.0:
			continue
		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var pulse: float = sin(t * PI)
		var r: float = float(g["radius"]) * pulse
		if r < 1.5:
			continue
		var pos: Vector2 = _snap_vec(g["pos"] as Vector2)
		var col: Color = g["color"] as Color
		col.a = pulse
		var w: float = maxf(2.0, roundf(r * 0.22))
		draw_rect(Rect2(pos.x - w * 0.5, pos.y - r, w, r * 2.0), col, true)
		draw_rect(Rect2(pos.x - r, pos.y - w * 0.5, r * 2.0, w), col, true)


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


static func _get_chime_stream(milestone: bool) -> AudioStreamWAV:
	if milestone:
		if _chime_milestone == null:
			var milestone_notes: Array[float] = [659.25, 830.61, 987.77, 1318.51]
			_chime_milestone = _synthesize_chime(milestone_notes, 0.055, 0.62)
		return _chime_milestone
	if _chime_standard == null:
		var standard_notes: Array[float] = [659.25, 987.77, 1318.51]
		_chime_standard = _synthesize_chime(standard_notes, 0.055, 0.48)
	return _chime_standard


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
