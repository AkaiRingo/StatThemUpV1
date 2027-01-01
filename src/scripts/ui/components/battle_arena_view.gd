class_name BattleArenaView
extends PanelContainer

## Reusable pixel-art combat arena renderer shared by BattleStageView (live) and BattleReplayDialogView (replay).
## Manages backdrops, atmosphere shaders, Y-sorted BattleUnitTokens, melee/projectile/VFX choreography,
## and pooled FloatingNumbers.

const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const ICON_COMBAT_DAMAGE: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const ICON_COMBAT_CRIT: Texture2D = preload("res://assets/icons/icon_combat_crit.png")
const ICON_COMBAT_BLOCK: Texture2D = preload("res://assets/icons/icon_combat_block.png")
const ICON_COMBAT_HEAL: Texture2D = preload("res://assets/icons/icon_combat_heal.png")
const ICON_STATUS_BURN: Texture2D = preload("res://assets/icons/icon_status_burn.png")
const ICON_STATUS_POISON: Texture2D = preload("res://assets/icons/icon_status_poison.png")
const ARENA_BACKDROP_ATMOSPHERE_SHADER: Shader = preload("res://assets/shaders/arena_backdrop_atmosphere.gdshader")
const ARENA_FOREGROUND_ATMOSPHERE_SHADER: Shader = preload("res://assets/shaders/arena_foreground_atmosphere.gdshader")

const FLOATING_NUMBER_POOL_PREWARM: int = 16
const FLOATING_X_OFFSETS: Array[float] = [-24.0, 24.0, -12.0, 12.0, 0.0]
const ARENA_SKY_RATIO: float = 0.45
const WALKABLE_TOP_INSET_PX: float = 10.0
const WALKABLE_BOTTOM_INSET_PX: float = 48.0
const HERO_WALKABLE_MIN_X_RATIO: float = 0.08
const HERO_WALKABLE_MAX_X_RATIO: float = 0.44
const ENEMY_WALKABLE_MIN_X_RATIO: float = 0.56
const ENEMY_WALKABLE_MAX_X_RATIO: float = 0.92
const ENTRY_OFFSCREEN_MARGIN_PX: float = 180.0
const ENTRY_HERO_STAGGER_SEC: float = 0.05
const ENTRY_ENEMY_STAGGER_SEC: float = 0.06

enum EntryMode {
	NONE = 0,
	BOTH_SIDES = 1,
	ENEMIES_ONLY = 2,
}

var _backdrop_texture: TextureRect = null
var _backdrop_light_overlay: ColorRect = null
var _arena_canvas: Control = null
var _foreground_atmosphere: ColorRect = null
var _vfx_layer: Node2D = null
var _floating_numbers_layer: Control = null

var _hero_tokens: Array[BattleUnitToken] = []
var _enemy_tokens: Array[BattleUnitToken] = []
var _tokens_by_uid: Dictionary = {}

var _floating_pool: Array[FloatingNumber] = []
var _active_floating_numbers: Array[FloatingNumber] = []
var _floating_jitter_idx: int = 0
var _active_projectiles: Array[BattleProjectile] = []
var _active_oneshot_vfx: Array[VfxPlayer] = []
var _delayed_callbacks: Array[Dictionary] = []
var _action_in_progress: bool = false
var _entry_in_progress: bool = false
var _defer_state_sync_for_impact: bool = false
var _current_speed_mult: float = 1.0
var _active_actor_uid: String = ""
var _backdrop_atmo_material: ShaderMaterial = null
var _foreground_atmo_material: ShaderMaterial = null
var _current_lighting_cfg: Dictionary = {}
var _audio_override: AudioManager = null
var _audio_enabled: bool = true


func set_audio_manager(audio_svc: AudioManager) -> void:
	_audio_override = audio_svc


func set_audio_enabled(enabled: bool) -> void:
	_audio_enabled = enabled


func is_audio_enabled() -> bool:
	return _audio_enabled


func _resolve_audio() -> AudioManager:
	if not _audio_enabled:
		return null
	if _audio_override != null:
		return _audio_override
	if is_inside_tree():
		return get_node_or_null("/root/Audio") as AudioManager
	return null


func _ready() -> void:
	_resolve_nodes()
	if _arena_canvas != null and not _arena_canvas.resized.is_connected(layout_tokens):
		_arena_canvas.resized.connect(layout_tokens)

	_backdrop_atmo_material = ShaderMaterial.new()
	_backdrop_atmo_material.shader = ARENA_BACKDROP_ATMOSPHERE_SHADER
	if _backdrop_light_overlay != null:
		_backdrop_light_overlay.material = _backdrop_atmo_material

	_foreground_atmo_material = ShaderMaterial.new()
	_foreground_atmo_material.shader = ARENA_FOREGROUND_ATMOSPHERE_SHADER
	if _foreground_atmosphere != null:
		_foreground_atmosphere.material = _foreground_atmo_material

	_prewarm_floating_pool()


func _exit_tree() -> void:
	clear_combat_visuals()
	_active_floating_numbers.clear()
	_floating_pool.clear()
	_hero_tokens.clear()
	_enemy_tokens.clear()
	_tokens_by_uid.clear()
	if _arena_canvas != null and is_instance_valid(_arena_canvas) and _arena_canvas.resized.is_connected(layout_tokens):
		_arena_canvas.resized.disconnect(layout_tokens)


func _resolve_nodes() -> void:
	if _backdrop_texture == null:
		_backdrop_texture = get_node_or_null("ArenaBackdrop/BackdropTexture") as TextureRect
	if _backdrop_light_overlay == null:
		_backdrop_light_overlay = get_node_or_null("ArenaBackdrop/BackdropLightOverlay") as ColorRect
	if _arena_canvas == null:
		_arena_canvas = get_node_or_null("ArenaCanvas") as Control
	if _foreground_atmosphere == null:
		_foreground_atmosphere = get_node_or_null("ForegroundAtmosphere") as ColorRect
	if _vfx_layer == null:
		_vfx_layer = get_node_or_null("VfxLayer") as Node2D
	if _floating_numbers_layer == null:
		_floating_numbers_layer = get_node_or_null("FloatingNumbersLayer") as Control


func sync_backdrop(map_def: MapDefinition) -> void:
	_resolve_nodes()
	if _backdrop_texture == null:
		return
	var bg_tex: Texture2D = map_def.battle_background if map_def != null else null
	_backdrop_texture.texture = bg_tex
	_backdrop_texture.visible = (bg_tex != null)

	_current_lighting_cfg = map_def.get_arena_lighting_config() if map_def != null else {}
	var atmo_active: bool = bool(_current_lighting_cfg.get("enabled", false))
	var light_col: Color = _current_lighting_cfg.get("atmosphere_light_color", Color(0.52, 0.80, 0.88, 1.0)) as Color
	var mote_col: Color = _current_lighting_cfg.get("atmosphere_mote_color", Color(0.76, 0.96, 0.56, 1.0)) as Color
	if _backdrop_light_overlay != null:
		_backdrop_light_overlay.visible = atmo_active
	if _foreground_atmosphere != null:
		_foreground_atmosphere.visible = atmo_active
	if _backdrop_atmo_material != null:
		_backdrop_atmo_material.set_shader_parameter(&"light_color", light_col)
	if _foreground_atmo_material != null:
		_foreground_atmo_material.set_shader_parameter(&"ray_color", light_col)
		_foreground_atmo_material.set_shader_parameter(&"mote_color", mote_col)
		if bg_tex != null:
			_foreground_atmo_material.set_shader_parameter(&"pixel_grid", bg_tex.get_size())
	_apply_arena_lighting_to_tokens()


func rebuild_tokens(
	left_units: Array[CombatUnit],
	right_units: Array[CombatUnit],
	entry_mode: EntryMode = EntryMode.NONE,
	speed_mult: float = 1.0
) -> void:
	clear_tokens()
	if not is_node_ready():
		return
	_resolve_nodes()
	if _arena_canvas == null:
		return

	for l_unit: CombatUnit in left_units:
		if l_unit == null:
			continue
		var token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(token)
		token.bind_unit(l_unit)
		token.hud_visibility_changed.connect(resolve_hud_overlaps)
		_hero_tokens.append(token)
		_tokens_by_uid[l_unit.uid] = token

	for r_unit: CombatUnit in right_units:
		if r_unit == null:
			continue
		var token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(token)
		token.bind_unit(r_unit)
		token.hud_visibility_changed.connect(resolve_hud_overlaps)
		_enemy_tokens.append(token)
		_tokens_by_uid[r_unit.uid] = token

	layout_tokens()
	if entry_mode != EntryMode.NONE:
		_start_entry_choreography(entry_mode, speed_mult)


func _start_entry_choreography(entry_mode: EntryMode, speed_mult: float) -> void:
	var eff_speed: float = maxf(0.1, speed_mult)
	var canvas_size: Vector2 = _get_arena_canvas_size()
	var hero_dur: float = GameConfiguration.get_entry_hero_run_duration_sec()
	var enemy_dur: float = GameConfiguration.get_entry_enemy_leap_duration_sec()
	var arc_min: float = GameConfiguration.get_entry_enemy_leap_arc_min_px()
	var arc_max: float = GameConfiguration.get_entry_enemy_leap_arc_max_px()
	var started_any: bool = false

	if entry_mode == EntryMode.BOTH_SIDES:
		for h_idx: int in range(_hero_tokens.size()):
			var h_tok: BattleUnitToken = _hero_tokens[h_idx]
			if h_tok == null or not is_instance_valid(h_tok):
				continue
			var off_x: float = -(h_tok.position.x + ENTRY_OFFSCREEN_MARGIN_PX)
			h_tok.start_entry_run(off_x, float(h_idx) * ENTRY_HERO_STAGGER_SEC, hero_dur, eff_speed)
			started_any = true

	if entry_mode == EntryMode.BOTH_SIDES or entry_mode == EntryMode.ENEMIES_ONLY:
		for e_idx: int in range(_enemy_tokens.size()):
			var e_tok: BattleUnitToken = _enemy_tokens[e_idx]
			if e_tok == null or not is_instance_valid(e_tok):
				continue
			var e_unit: CombatUnit = e_tok.get_unit()
			var is_boss: bool = (e_unit != null and e_unit.is_boss)
			var off_x: float = (canvas_size.x - e_tok.position.x) + ENTRY_OFFSCREEN_MARGIN_PX
			var dist: float = absf(off_x)
			var base_arc: float = clampf(dist * 0.16, arc_min, arc_max)
			var eff_arc: float = base_arc * (1.15 if is_boss else 1.0)
			var eff_dur: float = enemy_dur * (1.18 if is_boss else 1.0)
			e_tok.start_entry_leap(off_x, eff_arc, float(e_idx) * ENTRY_ENEMY_STAGGER_SEC, eff_dur, eff_speed)
			started_any = true

	_entry_in_progress = started_any


func is_entry_in_progress() -> bool:
	if not _entry_in_progress:
		return false
	for h_tok: BattleUnitToken in _hero_tokens:
		if h_tok != null and is_instance_valid(h_tok) and h_tok.is_entering():
			return true
	for e_tok: BattleUnitToken in _enemy_tokens:
		if e_tok != null and is_instance_valid(e_tok) and e_tok.is_entering():
			return true
	_entry_in_progress = false
	return false


func finish_entry_immediate() -> void:
	for h_tok: BattleUnitToken in _hero_tokens:
		if h_tok != null and is_instance_valid(h_tok):
			h_tok.finish_entry_immediate()
	for e_tok: BattleUnitToken in _enemy_tokens:
		if e_tok != null and is_instance_valid(e_tok):
			e_tok.finish_entry_immediate()
	if _entry_in_progress:
		_entry_in_progress = false
		resolve_hud_overlaps()


func clear_tokens() -> void:
	set_active_actor_uid("")
	_entry_in_progress = false
	_hero_tokens.clear()
	_enemy_tokens.clear()
	_tokens_by_uid.clear()
	if _arena_canvas != null and is_instance_valid(_arena_canvas):
		for child: Node in _arena_canvas.get_children():
			_arena_canvas.remove_child(child)
			child.queue_free()


func layout_tokens() -> void:
	if not is_node_ready():
		return
	_resolve_nodes()
	if _arena_canvas == null:
		return
	var hero_rect: Rect2 = get_walkable_ground_rect(true)
	var enemy_rect: Rect2 = get_walkable_ground_rect(false)
	var all_tokens: Array[BattleUnitToken] = []

	for token: BattleUnitToken in _hero_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
		var foot_pos: Vector2 = Vector2(
			hero_rect.position.x + norm.x * hero_rect.size.x,
			hero_rect.position.y + norm.y * hero_rect.size.y
		)
		token.position = Vector2(
			roundf(foot_pos.x - BattleUnitToken.FOOT_OFFSET.x),
			roundf(foot_pos.y - BattleUnitToken.FOOT_OFFSET.y)
		)
		all_tokens.append(token)

	for token: BattleUnitToken in _enemy_tokens:
		var unit: CombatUnit = token.get_unit()
		if unit == null:
			continue
		var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
		var foot_pos: Vector2 = Vector2(
			enemy_rect.position.x + norm.x * enemy_rect.size.x,
			enemy_rect.position.y + norm.y * enemy_rect.size.y
		)
		token.position = Vector2(
			roundf(foot_pos.x - BattleUnitToken.FOOT_OFFSET.x),
			roundf(foot_pos.y - BattleUnitToken.FOOT_OFFSET.y)
		)
		all_tokens.append(token)

	all_tokens.sort_custom(func(a: BattleUnitToken, b: BattleUnitToken) -> bool:
		var fa: Vector2 = a.get_feet_anchor()
		var fb: Vector2 = b.get_feet_anchor()
		if not is_equal_approx(fa.y, fb.y):
			return fa.y < fb.y
		return fa.x < fb.x
	)
	for idx: int in range(all_tokens.size()):
		var tok: BattleUnitToken = all_tokens[idx]
		if tok != null and is_instance_valid(tok) and tok.get_parent() == _arena_canvas:
			_arena_canvas.move_child(tok, idx)
	_apply_arena_lighting_to_tokens()
	resolve_hud_overlaps()


func sync_tokens(speed_mult: float, immediate_bars: bool = false) -> void:
	_current_speed_mult = maxf(0.1, speed_mult)
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(_current_speed_mult)
			token.sync_from_unit(immediate_bars)
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(_current_speed_mult)
			token.sync_from_unit(immediate_bars)
	resolve_hud_overlaps()


func resolve_hud_overlaps() -> void:
	_resolve_side_hud_overlaps(_hero_tokens)
	_resolve_side_hud_overlaps(_enemy_tokens)


func _resolve_side_hud_overlaps(tokens: Array[BattleUnitToken]) -> void:
	var visible_toks: Array[BattleUnitToken] = []
	for tok: BattleUnitToken in tokens:
		if tok == null or not is_instance_valid(tok):
			continue
		tok.set_hud_vertical_offset(0.0)
		if tok.has_visible_hud():
			visible_toks.append(tok)
	var canvas_size: Vector2 = _get_arena_canvas_size()
	for tok: BattleUnitToken in visible_toks:
		var r: Rect2 = tok.get_hud_arena_rect()
		if r.position.y < 4.0:
			tok.set_hud_vertical_offset(tok.get_hud_vertical_offset() + (4.0 - r.position.y))
		elif r.end.y > canvas_size.y - 4.0:
			tok.set_hud_vertical_offset(tok.get_hud_vertical_offset() - (r.end.y - (canvas_size.y - 4.0)))
	if visible_toks.size() < 2:
		return

	visible_toks.sort_custom(func(a: BattleUnitToken, b: BattleUnitToken) -> bool:
		var ra: Rect2 = a.get_hud_arena_rect()
		var rb: Rect2 = b.get_hud_arena_rect()
		if not is_equal_approx(ra.position.y, rb.position.y):
			return ra.position.y < rb.position.y
		return a.position.x < b.position.x
	)
	for _pass_idx: int in range(2):
		for i: int in range(visible_toks.size()):
			for j: int in range(i + 1, visible_toks.size()):
				var ta: BattleUnitToken = visible_toks[i]
				var tb: BattleUnitToken = visible_toks[j]
				var ra: Rect2 = ta.get_hud_arena_rect()
				var rb: Rect2 = tb.get_hud_arena_rect()
				var horiz_overlap: bool = (ra.position.x - 4.0 < rb.end.x + 4.0) and (rb.position.x - 4.0 < ra.end.x + 4.0)
				if not horiz_overlap:
					continue
				var overlap_y: float = (ra.end.y + 3.0) - rb.position.y
				if overlap_y <= 0.0:
					continue
				var max_up: float = maxf(0.0, ra.position.y - 4.0)
				var max_down: float = maxf(0.0, canvas_size.y - 4.0 - rb.end.y)
				var up_push: float = minf(overlap_y * 0.5, max_up)
				var down_push: float = minf(overlap_y - up_push, max_down)
				var deficit: float = overlap_y - up_push - down_push
				if deficit > 0.0:
					up_push = minf(up_push + deficit, max_up)
				ta.set_hud_vertical_offset(ta.get_hud_vertical_offset() - up_push)
				tb.set_hud_vertical_offset(tb.get_hud_vertical_offset() + down_push)


func set_active_actor_uid(uid: String) -> void:
	_active_actor_uid = uid
	for tok: BattleUnitToken in _hero_tokens:
		if tok != null and is_instance_valid(tok):
			var u: CombatUnit = tok.get_unit()
			tok.set_active_turn_highlight(u != null and not uid.is_empty() and u.uid == uid)
	for tok: BattleUnitToken in _enemy_tokens:
		if tok != null and is_instance_valid(tok):
			var u: CombatUnit = tok.get_unit()
			tok.set_active_turn_highlight(u != null and not uid.is_empty() and u.uid == uid)


func get_active_actor_uid() -> String:
	return _active_actor_uid


func play_action_event(
	event: CombatActionEvent,
	speed_mult: float,
	is_choreographed: bool,
	on_impact_sync: Callable = Callable(),
	on_cast_sync: Callable = Callable()
) -> void:
	if event == null or not is_node_ready():
		return
	_resolve_nodes()
	_current_speed_mult = maxf(0.1, speed_mult)

	if event.kind == CombatActionEvent.Kind.PASSIVE_TRIGGER:
		_apply_all_targets_impact(event, {"impact_vfx": "vfx_holy_heal", "impact_scale": 2.2, "impact_additive": false}, _vfx_layer != null)
		return

	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	if not is_attack_or_skill:
		_apply_all_targets_impact(event, {}, false)
		return

	var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
	var actor_unit: CombatUnit = actor_token.get_unit() if actor_token != null else null
	var spec: Dictionary = (
		CombatVisualProfile.get_basic_attack_spec(actor_unit)
		if event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		else CombatVisualProfile.get_skill_spec(event.skill_id, actor_unit)
	)
	var choreograph: bool = is_choreographed and actor_token != null and _vfx_layer != null

	if actor_token == null:
		CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, event.kind == CombatActionEvent.Kind.SKILL_CAST)
		_apply_all_targets_impact(event, spec, true)
		return

	if choreograph:
		_action_in_progress = true
		_defer_state_sync_for_impact = true
		if on_cast_sync.is_valid():
			on_cast_sync.call()

	var delivery: CombatVisualProfile.DeliveryMode = int(spec.get("delivery", CombatVisualProfile.DeliveryMode.TARGET_VFX)) as CombatVisualProfile.DeliveryMode
	match delivery:
		CombatVisualProfile.DeliveryMode.MELEE_LEAP, CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE:
			_dispatch_melee_action(event, actor_token, actor_unit, spec, delivery, choreograph, on_impact_sync)
		CombatVisualProfile.DeliveryMode.PROJECTILE:
			_dispatch_projectile_action(event, actor_token, spec, false, choreograph, on_impact_sync)
		CombatVisualProfile.DeliveryMode.PROJECTILE_VOLLEY:
			_dispatch_projectile_action(event, actor_token, spec, true, choreograph, on_impact_sync)
		_:
			_dispatch_vfx_cast_action(event, actor_token, spec, delivery, choreograph, on_impact_sync)


func tick(delta: float, speed_mult: float) -> bool:
	_current_speed_mult = maxf(0.1, speed_mult)
	var was_entering: bool = _entry_in_progress
	_tick_floating_numbers(delta)
	_tick_token_motions(delta)
	_tick_projectiles(delta)
	_tick_delayed_callbacks(delta, _current_speed_mult)

	if was_entering and not is_entry_in_progress():
		resolve_hud_overlaps()

	if _action_in_progress and not has_pending_choreography():
		_action_in_progress = false
		_defer_state_sync_for_impact = false
		return true
	return false


func schedule_delayed_callback(
	unscaled_sec: float,
	is_action_blocking: bool,
	scale_with_speed: bool,
	cb: Callable
) -> void:
	_delayed_callbacks.append({
		"remaining": maxf(0.0, unscaled_sec),
		"is_action_blocking": is_action_blocking,
		"scale_with_speed": scale_with_speed,
		"callback": cb,
	})


func has_pending_choreography() -> bool:
	if not _active_projectiles.is_empty():
		return true
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token) and token.is_leaping():
			return true
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token) and token.is_leaping():
			return true
	for entry: Dictionary in _delayed_callbacks:
		if bool(entry.get("is_action_blocking", false)):
			return true
	return false


func propagate_speed_multiplier(mult: float) -> void:
	_current_speed_mult = maxf(0.1, mult)
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(_current_speed_mult)
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.set_vfx_speed_scale(_current_speed_mult)
	for proj: BattleProjectile in _active_projectiles:
		if proj != null and is_instance_valid(proj):
			proj.set_playback_speed(_current_speed_mult)
	for i: int in range(_active_oneshot_vfx.size() - 1, -1, -1):
		var player: VfxPlayer = _active_oneshot_vfx[i]
		if player == null or not is_instance_valid(player):
			_active_oneshot_vfx.remove_at(i)
			continue
		var base_spd: float = float(player.get_meta(&"base_vfx_speed", 1.0))
		player.set_playback_speed(base_spd * _current_speed_mult)


func clear_combat_visuals() -> void:
	set_active_actor_uid("")
	_action_in_progress = false
	_entry_in_progress = false
	_defer_state_sync_for_impact = false
	_delayed_callbacks.clear()
	for proj: BattleProjectile in _active_projectiles:
		if proj != null and is_instance_valid(proj):
			proj.cancel_and_free()
	_active_projectiles.clear()
	for player: VfxPlayer in _active_oneshot_vfx:
		if player != null and is_instance_valid(player):
			player.stop_effect()
			player.queue_free()
	_active_oneshot_vfx.clear()
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.reset_motion_immediate()
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.reset_motion_immediate()


func release_all_floating_numbers() -> void:
	for fn: FloatingNumber in _active_floating_numbers:
		_release_floating_number(fn)
	_active_floating_numbers.clear()


func reset_floating_jitter() -> void:
	_floating_jitter_idx = 0


func is_action_in_progress() -> bool:
	return _action_in_progress


func is_state_sync_deferred() -> bool:
	return _defer_state_sync_for_impact


func get_hero_tokens() -> Array[BattleUnitToken]:
	return _hero_tokens.duplicate()


func get_enemy_tokens() -> Array[BattleUnitToken]:
	return _enemy_tokens.duplicate()


func get_active_floating_numbers() -> Array[FloatingNumber]:
	return _active_floating_numbers.duplicate()


func get_active_projectiles() -> Array[BattleProjectile]:
	return _active_projectiles.duplicate()


func get_active_oneshot_vfx_count() -> int:
	var count: int = 0
	for player: VfxPlayer in _active_oneshot_vfx:
		if player != null and is_instance_valid(player):
			count += 1
	return count


func get_arena_sky_height() -> float:
	return _get_arena_canvas_size().y * ARENA_SKY_RATIO


func get_walkable_ground_rect(for_heroes: bool = true) -> Rect2:
	var canvas_size: Vector2 = _get_arena_canvas_size()
	var horizon_y: float = canvas_size.y * ARENA_SKY_RATIO
	var top_y: float = minf(horizon_y + WALKABLE_TOP_INSET_PX, canvas_size.y - 4.0)
	var bottom_y: float = maxf(top_y + 16.0, canvas_size.y - WALKABLE_BOTTOM_INSET_PX)
	var min_x_ratio: float = HERO_WALKABLE_MIN_X_RATIO if for_heroes else ENEMY_WALKABLE_MIN_X_RATIO
	var max_x_ratio: float = HERO_WALKABLE_MAX_X_RATIO if for_heroes else ENEMY_WALKABLE_MAX_X_RATIO
	var left_x: float = canvas_size.x * min_x_ratio
	var right_x: float = canvas_size.x * max_x_ratio
	return Rect2(left_x, top_y, maxf(16.0, right_x - left_x), maxf(16.0, bottom_y - top_y))


func _get_arena_canvas_size() -> Vector2:
	_resolve_nodes()
	if is_node_ready() and _arena_canvas != null:
		var s: Vector2 = _arena_canvas.size
		if s.x > 1.0 and s.y > 1.0:
			return s
	return Vector2(1036.0, 556.0)


func _apply_arena_lighting_to_tokens() -> void:
	var enabled: bool = bool(_current_lighting_cfg.get("enabled", false))
	var max_mist: float = clampf(float(_current_lighting_cfg.get("depth_mist_strength", 0.0)), 0.0, 0.4) if enabled else 0.0
	for token: BattleUnitToken in _hero_tokens:
		if token == null or not is_instance_valid(token):
			continue
		var unit: CombatUnit = token.get_unit()
		var depth_mist: float = 0.0
		if enabled and unit != null:
			var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
			depth_mist = (1.0 - norm.y) * max_mist
		token.apply_arena_lighting(_current_lighting_cfg, depth_mist)
	for token: BattleUnitToken in _enemy_tokens:
		if token == null or not is_instance_valid(token):
			continue
		var unit: CombatUnit = token.get_unit()
		var depth_mist: float = 0.0
		if enabled and unit != null:
			var norm: Vector2 = Team.clamp_formation_position(unit.formation_position)
			depth_mist = (1.0 - norm.y) * max_mist
		token.apply_arena_lighting(_current_lighting_cfg, depth_mist)


func _prewarm_floating_pool() -> void:
	if not _floating_pool.is_empty() or _floating_numbers_layer == null:
		return
	for _i: int in range(FLOATING_NUMBER_POOL_PREWARM):
		var fn: FloatingNumber = FloatingNumber.new()
		fn.visible = false
		_floating_numbers_layer.add_child(fn)
		_floating_pool.append(fn)


func _acquire_floating_number() -> FloatingNumber:
	while not _floating_pool.is_empty():
		var pooled: FloatingNumber = _floating_pool.pop_back() as FloatingNumber
		if pooled != null and is_instance_valid(pooled):
			return pooled
	var fn: FloatingNumber = FloatingNumber.new()
	if _floating_numbers_layer != null:
		_floating_numbers_layer.add_child(fn)
	return fn


func _release_floating_number(fn: FloatingNumber) -> void:
	if fn == null or not is_instance_valid(fn):
		return
	fn.reset_for_pool()
	_floating_pool.append(fn)


func _tick_floating_numbers(delta: float) -> void:
	for i: int in range(_active_floating_numbers.size() - 1, -1, -1):
		var fn: FloatingNumber = _active_floating_numbers[i]
		if fn == null or not is_instance_valid(fn):
			_active_floating_numbers.remove_at(i)
			continue
		if fn.tick(delta):
			_active_floating_numbers.remove_at(i)
			_release_floating_number(fn)


func _spawn_floating_number(
	center_pos: Vector2,
	text_str: String,
	color: Color,
	is_crit: bool,
	icon: Texture2D,
	icon_tint: Color
) -> void:
	if not is_node_ready() or _floating_numbers_layer == null or text_str.is_empty():
		return
	var layer_size: Vector2 = _floating_numbers_layer.size
	if layer_size.x <= 1.0 or layer_size.y <= 1.0:
		layer_size = Vector2(1036.0, 560.0)
	var jitter_x: float = FLOATING_X_OFFSETS[_floating_jitter_idx % FLOATING_X_OFFSETS.size()]
	_floating_jitter_idx += 1
	var clamped_x: float = clampf(center_pos.x + jitter_x, 110.0, maxf(110.0, layer_size.x - 110.0))
	var clamped_y: float = clampf(center_pos.y, 36.0, maxf(36.0, layer_size.y - 36.0))
	var duration: float = clampf(0.85 / sqrt(_current_speed_mult), 0.55, 1.25)
	var fn: FloatingNumber = _acquire_floating_number()
	fn.launch(Vector2(clamped_x, clamped_y), text_str, color, is_crit, duration, icon, icon_tint)
	_active_floating_numbers.append(fn)


func _color_for_damage_type(dmg_type: CombatEnums.DamageType) -> Color:
	match dmg_type:
		CombatEnums.DamageType.MAGICAL, CombatEnums.DamageType.FIRE, CombatEnums.DamageType.ICE, CombatEnums.DamageType.LIGHTNING:
			return Color(SkillDescriptionFormatter.VALUE_MAGIC_DAMAGE_HEX)
	return Color(1.0, 0.94, 0.86, 1.0)


func _collect_target_tokens(event: CombatActionEvent) -> Array[BattleUnitToken]:
	var out: Array[BattleUnitToken] = []
	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var tok: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if tok != null:
			out.append(tok)
	return out


func _compute_centroid_feet(tokens: Array[BattleUnitToken], fallback_token: BattleUnitToken) -> Vector2:
	if tokens.is_empty():
		return fallback_token.get_feet_anchor() if fallback_token != null else Vector2(490.0, 210.0)
	var sum: Vector2 = Vector2.ZERO
	for tok: BattleUnitToken in tokens:
		sum += tok.get_feet_anchor()
	return sum / float(tokens.size())


func _dispatch_melee_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	actor_unit: CombatUnit,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode,
	is_choreographed: bool,
	on_impact_sync: Callable
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var primary_target: BattleUnitToken = target_tokens[0] if not target_tokens.is_empty() else null
	var actor_is_left: bool = (actor_unit == null or actor_unit.battle_side == CombatUnit.BattleSide.LEFT)
	var landing_center: Vector2 = actor_token.get_impact_center()
	var slash_pos: Vector2 = actor_token.get_feet_anchor()

	if delivery == CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE and not target_tokens.is_empty():
		var sum_center: Vector2 = Vector2.ZERO
		for tok: BattleUnitToken in target_tokens:
			sum_center += tok.get_impact_center()
		var center_avg: Vector2 = sum_center / float(target_tokens.size())
		var stop_off: float = -BattleUnitToken.MELEE_STOP_OFFSET_X if actor_is_left else BattleUnitToken.MELEE_STOP_OFFSET_X
		landing_center = center_avg + Vector2(stop_off, 0.0)
		slash_pos = _compute_centroid_feet(target_tokens, actor_token)
	elif primary_target != null:
		landing_center = primary_target.get_melee_landing_center(actor_is_left)
		slash_pos = Vector2(
			lerpf(landing_center.x, primary_target.get_impact_center().x, 0.45),
			primary_target.get_feet_anchor().y
		)

	var is_skill: bool = (event.kind == CombatActionEvent.Kind.SKILL_CAST)
	var pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
	var cast_vfx: String = str(spec.get("cast_vfx", ""))
	var cast_scale: float = float(spec.get("cast_scale", 1.5))
	var cast_speed: float = float(spec.get("cast_speed_scale", 1.0)) * pace
	var cast_tint: Color = spec.get("cast_tint", Color.WHITE) as Color
	var cast_add: bool = bool(spec.get("cast_additive", false))
	var cast_accent: Color = spec.get("cast_accent_color", Color(1.0, 0.90, 0.58, 1.0)) as Color
	var launch_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var launch_scale: float = float(spec.get("muzzle_scale", 1.15))
	var launch_pos: Vector2 = actor_token.get_impact_center()
	var flip_slash: bool = not actor_is_left

	var launch_cb: Callable = func() -> void:
		if not launch_vfx.is_empty():
			_spawn_oneshot_vfx(launch_vfx, launch_pos, launch_scale, flip_slash, true, cast_accent, 2.2)

	var impact_cb: Callable = func() -> void:
		CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
		if not cast_vfx.is_empty():
			_spawn_oneshot_vfx(cast_vfx, slash_pos, cast_scale, flip_slash, cast_add, cast_tint, cast_speed)
		_apply_all_targets_impact(event, spec, true)
		_defer_state_sync_for_impact = false
		if on_impact_sync.is_valid():
			on_impact_sync.call()

	var extra_cb: Callable = func() -> void:
		if primary_target != null and is_instance_valid(primary_target):
			var kb_dir: float = 1.0 if actor_is_left else -1.0
			primary_target.play_hit_anim(kb_dir)
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, false, false, false, true)
			_spawn_oneshot_vfx("vfx_impact_hit", _resolve_vfx_anchor(primary_target, "vfx_impact_hit"), 2.2 * primary_target.get_visual_scale_magnitude(), not actor_is_left, false, Color.WHITE, pace)

	if is_choreographed:
		actor_token.start_melee_leap(landing_center, maxi(1, event.hit_count), _current_speed_mult, impact_cb, extra_cb, Callable(), cast_accent, launch_cb, pace)
	else:
		actor_token.start_melee_leap(landing_center, maxi(1, event.hit_count), _current_speed_mult, Callable(), Callable(), Callable(), cast_accent, Callable(), pace)
		CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
		if not cast_vfx.is_empty():
			_spawn_oneshot_vfx(cast_vfx, slash_pos, cast_scale, flip_slash, cast_add, cast_tint, cast_speed)
		_apply_all_targets_impact(event, spec, true)


func _dispatch_projectile_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	is_volley: bool,
	is_choreographed: bool,
	on_impact_sync: Callable
) -> void:
	var is_skill: bool = (event.kind == CombatActionEvent.Kind.SKILL_CAST)
	var cast_pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
	var proj_vfx: String = str(spec.get("projectile_vfx", "vfx_proj_arrow"))
	var proj_scale: float = float(spec.get("projectile_scale", 1.35))
	var proj_arc: float = float(spec.get("projectile_arc", 0.0))
	var proj_duration: float = float(spec.get("projectile_duration", 0.34))
	var proj_tint: Color = spec.get("projectile_tint", Color.WHITE) as Color
	var proj_add: bool = bool(spec.get("projectile_additive", false))
	var proj_speed_mult: float = float(spec.get("projectile_speed_mult", 1.0))
	var trail_color: Color = spec.get("trail_color", Color(1.0, 0.95, 0.80, 1.0)) as Color
	var trail_width: float = float(spec.get("trail_width", 14.0))
	var cast_accent: Color = spec.get("cast_accent_color", trail_color) as Color
	var muzzle_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var muzzle_scale: float = float(spec.get("muzzle_scale", 1.3))
	var impact_vfx: String = str(spec.get("impact_vfx", "vfx_impact_hit"))
	var impact_scale: float = float(spec.get("impact_scale", 1.3))
	var impact_speed: float = float(spec.get("impact_speed_scale", 1.0)) * cast_pace
	var impact_tint: Color = spec.get("impact_tint", Color.WHITE) as Color
	var impact_add: bool = bool(spec.get("impact_additive", false))
	var actor_is_left: bool = (actor_token.get_unit() == null or actor_token.get_unit().battle_side == CombatUnit.BattleSide.LEFT)

	actor_token.start_ranged_cast(_current_speed_mult, cast_accent, Callable(), cast_pace)

	var valid_entries: Array[Dictionary] = []
	for t_info: Dictionary in event.targets:
		var t_uid: String = str(t_info.get("uid", ""))
		var tok: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if tok != null:
			valid_entries.append({"info": t_info, "token": tok})

	if valid_entries.is_empty():
		if is_choreographed:
			_defer_state_sync_for_impact = false
			if on_impact_sync.is_valid():
				on_impact_sync.call()
		return

	var remaining_primary: Array[int] = [valid_entries.size()]
	var multi_bolts: int = 1 if (is_volley or valid_entries.size() > 1) else clampi(event.hit_count, 1, 3)
	var windup_sec: float = (BattleUnitToken.RANGED_WINDUP_DURATION / cast_pace) if is_choreographed else 0.0

	for idx: int in range(valid_entries.size()):
		var entry: Dictionary = valid_entries[idx]
		var t_info: Dictionary = entry["info"] as Dictionary
		var t_token: BattleUnitToken = entry["token"] as BattleUnitToken
		var t_uid: String = str(t_info.get("uid", ""))
		var start_pos: Vector2 = actor_token.get_projectile_origin()
		var end_pos: Vector2 = t_token.get_impact_center()
		var travel_duration: float = BattleProjectile.compute_travel_duration(start_pos, end_pos, proj_duration, CombatVisualProfile.PROJECTILE_PACE_SCALE)
		var scaled_arc: float = BattleProjectile.compute_scaled_arc(start_pos, end_pos, proj_arc)
		var kb_dir: float = 1.0 if actor_is_left else -1.0

		for b_idx: int in range(multi_bolts):
			var stagger_sec: float = (float(idx) * (0.05 / cast_pace)) if is_volley else (float(b_idx) * 0.075)
			var delay_sec: float = windup_sec + stagger_sec
			var flash_scale: float = muzzle_scale if (b_idx == 0 and (not is_volley or idx == 0)) else (muzzle_scale * 0.78)
			var play_launch_audio: bool = (not is_volley) or (idx == 0 and b_idx == 0)
			var launch_cb: Callable = func() -> void:
				if play_launch_audio:
					CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
				if not muzzle_vfx.is_empty():
					_spawn_oneshot_vfx(muzzle_vfx, start_pos, flash_scale, not actor_is_left, true, cast_accent, 2.0)

			var cb: Callable = Callable()
			if is_choreographed:
				if b_idx == 0:
					cb = func() -> void:
						_apply_single_target_impact(event, t_info, spec, true)
						remaining_primary[0] -= 1
						if remaining_primary[0] <= 0:
							_defer_state_sync_for_impact = false
						if on_impact_sync.is_valid():
							on_impact_sync.call()
				else:
					cb = func() -> void:
						if is_instance_valid(t_token):
							t_token.play_hit_anim(kb_dir)
							CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, false, false, false, true)
							_spawn_oneshot_vfx(impact_vfx, _resolve_vfx_anchor(t_token, impact_vfx), impact_scale, not actor_is_left, impact_add, impact_tint, impact_speed)

			var proj: BattleProjectile = BattleProjectile.new()
			_vfx_layer.add_child(proj)
			proj.launch(
				start_pos,
				end_pos,
				travel_duration,
				scaled_arc,
				proj_vfx,
				proj_scale,
				proj_tint,
				proj_add,
				delay_sec,
				_current_speed_mult,
				t_uid,
				cb,
				proj_speed_mult,
				trail_color,
				trail_width,
				launch_cb
			)
			_active_projectiles.append(proj)

	if not is_choreographed:
		_apply_all_targets_impact(event, spec, true)


func _dispatch_vfx_cast_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode,
	is_choreographed: bool,
	on_impact_sync: Callable
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var aoe_vfx: String = str(spec.get("aoe_vfx", ""))
	var cast_accent: Color = spec.get("cast_accent_color", Color(1.0, 0.94, 0.72, 1.0)) as Color
	var muzzle_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var muzzle_scale: float = float(spec.get("muzzle_scale", 1.4))
	var actor_is_left: bool = (actor_token.get_unit() == null or actor_token.get_unit().battle_side == CombatUnit.BattleSide.LEFT)
	var muzzle_pos: Vector2 = (
		actor_token.get_impact_center()
		if delivery == CombatVisualProfile.DeliveryMode.SELF_VFX
		else actor_token.get_projectile_origin()
	)
	var center_pos: Vector2 = (
		actor_token.get_feet_anchor()
		if delivery == CombatVisualProfile.DeliveryMode.SELF_VFX
		else _compute_centroid_feet(target_tokens, actor_token)
	)
	var is_skill: bool = (event.kind == CombatActionEvent.Kind.SKILL_CAST)
	var pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
	var spawn_release_vfx: Callable = func() -> void:
		CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
		if not muzzle_vfx.is_empty():
			_spawn_oneshot_vfx(muzzle_vfx, muzzle_pos, muzzle_scale, not actor_is_left, true, cast_accent, 1.8)
		if not aoe_vfx.is_empty():
			_spawn_oneshot_vfx(
				aoe_vfx,
				center_pos,
				float(spec.get("aoe_scale", 1.5)),
				false,
				bool(spec.get("aoe_additive", false)),
				spec.get("aoe_tint", Color.WHITE) as Color,
				float(spec.get("aoe_speed_scale", 1.0)) * pace
			)

	if is_choreographed:
		actor_token.start_ranged_cast(_current_speed_mult, cast_accent, spawn_release_vfx, pace)
		schedule_delayed_callback((BattleUnitToken.RANGED_WINDUP_DURATION + 0.14) / pace, true, true, func() -> void:
			_apply_all_targets_impact(event, spec, true)
			_defer_state_sync_for_impact = false
			if on_impact_sync.is_valid():
				on_impact_sync.call()
		)
		schedule_delayed_callback((BattleUnitToken.RANGED_WINDUP_DURATION + 0.30) / pace, true, true, func() -> void:
			pass
		)
	else:
		actor_token.start_ranged_cast(_current_speed_mult, cast_accent, Callable(), pace)
		spawn_release_vfx.call()
		_apply_all_targets_impact(event, spec, true)


func _apply_all_targets_impact(event: CombatActionEvent, spec: Dictionary, play_vfx: bool) -> void:
	for t_info: Dictionary in event.targets:
		_apply_single_target_impact(event, t_info, spec, play_vfx)


func _apply_single_target_impact(event: CombatActionEvent, t_info: Dictionary, spec: Dictionary, play_vfx: bool) -> void:
	var t_uid: String = str(t_info.get("uid", ""))
	var t_token: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
	if t_token == null:
		return
	var anchor: Vector2 = t_token.get_floating_number_anchor()
	var t_unit: CombatUnit = t_token.get_unit()
	var is_left_target: bool = (t_unit != null and t_unit.battle_side == CombatUnit.BattleSide.LEFT)
	var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
	var actor_is_left: bool = (actor_token == null or actor_token.get_unit() == null or actor_token.get_unit().battle_side == CombatUnit.BattleSide.LEFT)
	var kb_dir: float = 1.0 if actor_is_left else -1.0

	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	var is_skill: bool = (event.kind == CombatActionEvent.Kind.SKILL_CAST)
	var play_audio: bool = play_vfx and is_attack_or_skill

	if bool(t_info.get("is_dodged", false)):
		_spawn_floating_number(anchor, tr("BATTLE_DODGE"), Color("#d8dee9"), false, null, Color.WHITE)
		if play_audio:
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, false, false, true)
		return

	var dmg_hp: int = int(t_info.get("damage", 0))
	var shield_abs: int = int(t_info.get("shield_absorbed", 0))
	var total_dmg: int = dmg_hp + shield_abs
	if total_dmg > 0:
		t_token.play_hit_anim(kb_dir)
		var is_crit: bool = bool(t_info.get("is_crit", false))
		var is_blocked: bool = bool(t_info.get("is_blocked", false)) or (dmg_hp == 0 and shield_abs > 0)
		var dmg_type: CombatEnums.DamageType = int(t_info.get("damage_type", CombatEnums.DamageType.PHYSICAL)) as CombatEnums.DamageType
		var txt: String = ("-%d!" % total_dmg) if is_crit else ("-%d" % total_dmg)

		var num_color: Color = Color("#ff5a5a")
		var icon_tex: Texture2D = null
		var icon_tint: Color = Color.WHITE

		if is_crit:
			num_color = Color("#ff3838") if is_left_target else Color("#ffdb38")
			icon_tex = ICON_COMBAT_CRIT
		elif is_blocked:
			num_color = Color("#78c6ff")
			icon_tex = ICON_COMBAT_BLOCK
		elif event.kind == CombatActionEvent.Kind.DOT_TICK and (dmg_type == CombatEnums.DamageType.FIRE or dmg_type == CombatEnums.DamageType.POISON):
			num_color = Color("#ff8a3d") if dmg_type == CombatEnums.DamageType.FIRE else Color("#b4d94c")
			icon_tex = ICON_STATUS_BURN if dmg_type == CombatEnums.DamageType.FIRE else ICON_STATUS_POISON
		else:
			num_color = Color("#ff5a5a") if is_left_target else _color_for_damage_type(dmg_type)
			icon_tex = null

		_spawn_floating_number(anchor, txt, num_color, is_crit, icon_tex, icon_tint)

		if play_audio:
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, is_crit, is_blocked, false)

		if play_vfx:
			var dmg_pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
			_spawn_damage_impact_vfx(t_token, spec, is_crit, is_blocked, is_left_target, actor_is_left, dmg_pace)

	var heal_amt: int = int(t_info.get("heal", 0))
	if heal_amt > 0:
		var heal_anchor: Vector2 = anchor - Vector2(0.0, 28.0) if total_dmg > 0 else anchor
		_spawn_floating_number(
			heal_anchor,
			"+%d" % heal_amt,
			Color(0.32, 0.98, 0.50, 1.0),
			false,
			ICON_COMBAT_HEAL,
			Color.WHITE
		)
		if play_audio:
			CombatVisualProfile.play_non_damage_impact_sfx(_resolve_audio(), spec, is_skill)
		if play_vfx:
			var impact_pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
			var heal_vfx: String = str(spec.get("impact_vfx", "vfx_holy_heal"))
			if not heal_vfx.is_empty():
				_spawn_oneshot_vfx(
					heal_vfx,
					_resolve_vfx_anchor(t_token, heal_vfx),
					float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
					false,
					bool(spec.get("impact_additive", false)),
					spec.get("impact_tint", Color.WHITE) as Color,
					float(spec.get("impact_speed_scale", 1.0)) * impact_pace
				)
	elif total_dmg == 0 and play_vfx:
		if play_audio:
			CombatVisualProfile.play_non_damage_impact_sfx(_resolve_audio(), spec, is_skill)
		var buff_pace: float = CombatVisualProfile.ABILITY_PACE_SCALE if is_skill else 1.0
		var buff_vfx: String = str(spec.get("impact_vfx", ""))
		if not buff_vfx.is_empty():
			_spawn_oneshot_vfx(
				buff_vfx,
				_resolve_vfx_anchor(t_token, buff_vfx),
				float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
				false,
				bool(spec.get("impact_additive", false)),
				spec.get("impact_tint", Color.WHITE) as Color,
				float(spec.get("impact_speed_scale", 1.0)) * buff_pace
			)


func _spawn_damage_impact_vfx(
	t_token: BattleUnitToken,
	spec: Dictionary,
	is_crit: bool,
	is_blocked: bool,
	is_left_target: bool,
	actor_is_left: bool,
	pace: float = 1.0
) -> void:
	if bool(spec.get("suppress_impact_vfx", false)):
		return
	var unit_scale: float = t_token.get_visual_scale_magnitude()
	if is_blocked:
		_spawn_oneshot_vfx("vfx_impact_block", _resolve_vfx_anchor(t_token, "vfx_impact_block"), 2.5 * unit_scale, not is_left_target, false, Color.WHITE, 1.0)
		return
	var vfx_name: String = "vfx_impact_crit" if is_crit else str(spec.get("impact_vfx", "vfx_impact_hit"))
	if vfx_name.is_empty():
		return
	var p_scale: float = (2.5 if is_crit else float(spec.get("impact_scale", 2.5))) * unit_scale
	var p_add: bool = false if is_crit else bool(spec.get("impact_additive", false))
	var p_tint: Color = Color.WHITE if is_crit else (spec.get("impact_tint", Color.WHITE) as Color)
	var p_spd: float = (1.0 if is_crit else float(spec.get("impact_speed_scale", 1.0))) * pace
	_spawn_oneshot_vfx(vfx_name, _resolve_vfx_anchor(t_token, vfx_name), p_scale, not actor_is_left, p_add, p_tint, p_spd)


func _resolve_vfx_anchor(token: BattleUnitToken, vfx_name: String) -> Vector2:
	if CombatVisualProfile.uses_impact_center_anchor(vfx_name):
		return token.get_impact_center()
	return token.get_feet_anchor()


func _spawn_oneshot_vfx(
	vfx_name: String,
	world_pos: Vector2,
	p_scale: float = 1.0,
	p_flip_h: bool = false,
	additive: bool = false,
	p_tint: Color = Color.WHITE,
	p_base_speed_scale: float = 1.0
) -> VfxPlayer:
	if vfx_name.is_empty() or _vfx_layer == null or not is_instance_valid(_vfx_layer):
		return null
	var base_spd: float = maxf(0.1, p_base_speed_scale)
	var eff_spd: float = base_spd * _current_speed_mult
	var player: VfxPlayer = VfxPlayer.spawn_at(
		_vfx_layer,
		vfx_name,
		world_pos,
		Vector2(p_scale, p_scale),
		p_flip_h,
		additive,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		eff_spd,
		p_tint,
		0.0
	)
	if player == null:
		return null
	player.set_meta(&"base_vfx_speed", base_spd)
	_active_oneshot_vfx.append(player)
	if not player.vfx_finished.is_connected(_on_oneshot_vfx_finished):
		player.vfx_finished.connect(_on_oneshot_vfx_finished.bind(player))
	if player.definition != null and player.definition.loop:
		schedule_delayed_callback(0.85, false, true, func() -> void:
			if is_instance_valid(player):
				player.stop_effect()
				_active_oneshot_vfx.erase(player)
				player.queue_free()
		)
	return player


func _on_oneshot_vfx_finished(_effect_name: String, player: VfxPlayer) -> void:
	_active_oneshot_vfx.erase(player)


func _tick_token_motions(delta: float) -> void:
	for token: BattleUnitToken in _hero_tokens:
		if token != null and is_instance_valid(token):
			token.tick_motion(delta)
	for token: BattleUnitToken in _enemy_tokens:
		if token != null and is_instance_valid(token):
			token.tick_motion(delta)


func _tick_projectiles(delta: float) -> void:
	for i: int in range(_active_projectiles.size() - 1, -1, -1):
		var proj: BattleProjectile = _active_projectiles[i]
		if proj == null or not is_instance_valid(proj):
			_active_projectiles.remove_at(i)
			continue
		if proj.tick(delta):
			_active_projectiles.remove_at(i)
			proj.queue_free()


func _tick_delayed_callbacks(delta: float, speed_mult: float) -> void:
	for i: int in range(_delayed_callbacks.size() - 1, -1, -1):
		var entry: Dictionary = _delayed_callbacks[i]
		var dt: float = delta * speed_mult if bool(entry.get("scale_with_speed", true)) else delta
		var rem: float = float(entry.get("remaining", 0.0)) - dt
		entry["remaining"] = rem
		if rem <= 0.0:
			_delayed_callbacks.remove_at(i)
			var cb: Callable = entry.get("callback", Callable()) as Callable
			if cb.is_valid():
				cb.call()
