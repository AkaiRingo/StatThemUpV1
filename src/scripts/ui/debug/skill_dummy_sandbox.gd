class_name SkillDummySandbox
extends Control

## Debug sandbox scene for freely casting hero/enemy skills and applying status effects
## on training dummies to verify animations, projectiles, pixelfx VFX, and floating numbers.

const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const TOKEN_SCENE: PackedScene = preload("res://scenes/ui/components/battle_unit_token.tscn")
const ICON_COMBAT_DAMAGE: Texture2D = preload("res://assets/icons/icon_combat_damage.png")
const ICON_COMBAT_CRIT: Texture2D = preload("res://assets/icons/icon_combat_crit.png")
const ICON_COMBAT_BLOCK: Texture2D = preload("res://assets/icons/icon_combat_block.png")
const ICON_COMBAT_HEAL: Texture2D = preload("res://assets/icons/icon_combat_heal.png")
const ICON_STATUS_BURN: Texture2D = preload("res://assets/icons/icon_status_burn.png")
const ICON_STATUS_POISON: Texture2D = preload("res://assets/icons/icon_status_poison.png")
const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 1.5, 2.0]
const FLOATING_NUMBER_POOL_PREWARM: int = 12
const FLOATING_X_OFFSETS: Array[float] = [-24.0, 24.0, -12.0, 12.0, 0.0]

@onready var _back_button: Button = %BackButton
@onready var _speed_button: Button = %SpeedButton
@onready var _reset_button: Button = %ResetButton
@onready var _arena_canvas: Control = %ArenaCanvas
@onready var _vfx_layer: Node2D = %VfxLayer
@onready var _floating_numbers_layer: Control = %FloatingNumbersLayer
@onready var _status_readout_label: Label = %StatusReadoutLabel

@onready var _class_knight_button: Button = %ClassKnightButton
@onready var _class_mage_button: Button = %ClassMageButton
@onready var _class_ranger_button: Button = %ClassRangerButton
@onready var _class_cleric_button: Button = %ClassClericButton

@onready var _dummy_count_button: Button = %DummyCountButton
@onready var _auto_refill_button: CheckButton = %AutoRefillButton
@onready var _hurt_ally_button: Button = %HurtAllyButton

@onready var _basic_attack_button: Button = %BasicAttackButton
@onready var _class_skill_buttons: Array[Button] = [
	%ClassSkill0,
	%ClassSkill1,
	%ClassSkill2,
]

@onready var _any_skill_option: OptionButton = %AnySkillOption
@onready var _cast_any_skill_button: Button = %CastAnySkillButton

@onready var _status_target_button: Button = %StatusTargetButton
@onready var _tick_turn_button: Button = %TickTurnButton
@onready var _clear_statuses_button: Button = %ClearStatusesButton
@onready var _status_buttons_grid: GridContainer = %StatusButtonsGrid

var _engine: CombatEngine = null
var _hero_class_id: String = "knight"
var _dummy_count: int = 1
var _status_target_hero: bool = false
var _speed_index: int = 1
var _last_summary: String = "Ready."

var _hero_tokens: Array[BattleUnitToken] = []
var _dummy_tokens: Array[BattleUnitToken] = []
var _tokens_by_uid: Dictionary = {}

var _floating_pool: Array[FloatingNumber] = []
var _active_floating_numbers: Array[FloatingNumber] = []
var _floating_jitter_idx: int = 0
var _active_projectiles: Array[BattleProjectile] = []
var _active_oneshot_vfx: Array[VfxPlayer] = []
var _delayed_callbacks: Array[Dictionary] = []
var _status_button_connections: Array[Dictionary] = []
var _all_skill_ids: Array[String] = []


func get_engine() -> CombatEngine:
	return _engine


func get_hero_token() -> BattleUnitToken:
	return _hero_tokens[0] if not _hero_tokens.is_empty() else null


func get_dummy_tokens() -> Array[BattleUnitToken]:
	return _dummy_tokens.duplicate()


func get_speed_multiplier() -> float:
	return SPEED_OPTIONS[_speed_index]


func select_hero_class(class_id: String) -> void:
	_hero_class_id = ClassVisualProfile.normalize_class_id(class_id)
	_rebuild_sandbox()


func set_dummy_count(count: int) -> void:
	_dummy_count = 3 if count >= 3 else 1
	_rebuild_sandbox()


func cast_basic_attack() -> CombatActionEvent:
	if _engine == null or _engine.heroes.is_empty():
		return null
	return _engine.execute_debug_basic_attack(_engine.heroes[0])


func cast_skill_by_id(skill_id: String) -> CombatActionEvent:
	if _engine == null or _engine.heroes.is_empty():
		return null
	var skill: SkillDefinition = SkillDefinition.get_by_id(skill_id)
	if skill == null:
		return null
	return _engine.execute_debug_skill(_engine.heroes[0], skill, true)


func apply_debug_status(status_id: String, to_hero: bool = false) -> StatusEffectInstance:
	if _engine == null:
		return null
	var target: CombatUnit = null
	if to_hero and not _engine.heroes.is_empty():
		target = _engine.heroes[0]
	elif not _engine.enemies.is_empty():
		target = _engine.enemies[0]
	var st_def: StatusEffectDefinition = StatusEffectDefinition.get_by_id(status_id)
	if target == null or st_def == null:
		return null
	var potency: int = 0
	match st_def.kind:
		CombatEnums.StatusKind.SHIELD:
			potency = 250
		CombatEnums.StatusKind.BURN, CombatEnums.StatusKind.POISON:
			potency = 35
		CombatEnums.StatusKind.SPORE_POISON:
			potency = 65
		CombatEnums.StatusKind.REGEN:
			potency = 40
	var source_uid: String = _engine.heroes[0].uid if not _engine.heroes.is_empty() else target.uid
	var inst: StatusEffectInstance = target.apply_status(st_def, st_def.default_duration, potency, source_uid)
	_last_summary = "Applied %s to %s" % [st_def.get_localized_name(), target.display_name]
	_sync_tokens_and_readout(false)
	return inst


func tick_debug_turn() -> void:
	if _engine == null:
		return
	for unit: CombatUnit in _engine.enemies:
		if unit != null and unit.is_alive():
			_engine.tick_debug_statuses(unit)
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit != null and h_unit.is_alive():
			_engine.tick_debug_statuses(h_unit)
	_maybe_refill_dummies()
	_last_summary = "Ticked status turn."
	_sync_tokens_and_readout(false)


func reset_sandbox() -> void:
	_last_summary = "Sandbox reset."
	_rebuild_sandbox()


func _ready() -> void:
	ButtonFeedback.attach(_back_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_speed_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_reset_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_dummy_count_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_hurt_ally_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_basic_attack_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_cast_any_skill_button, "ui_click", HapticsService.Preset.CONFIRM)
	ButtonFeedback.attach(_status_target_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_tick_turn_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_clear_statuses_button, "ui_click", HapticsService.Preset.TAP)

	_back_button.pressed.connect(_on_back_pressed)
	_speed_button.pressed.connect(_on_speed_pressed)
	_reset_button.pressed.connect(reset_sandbox)
	_class_knight_button.pressed.connect(_on_class_knight_pressed)
	_class_mage_button.pressed.connect(_on_class_mage_pressed)
	_class_ranger_button.pressed.connect(_on_class_ranger_pressed)
	_class_cleric_button.pressed.connect(_on_class_cleric_pressed)
	_dummy_count_button.pressed.connect(_on_dummy_count_pressed)
	_hurt_ally_button.pressed.connect(_on_hurt_ally_pressed)
	_basic_attack_button.pressed.connect(_on_basic_attack_pressed)
	_cast_any_skill_button.pressed.connect(_on_cast_any_skill_pressed)
	_status_target_button.pressed.connect(_on_status_target_pressed)
	_tick_turn_button.pressed.connect(tick_debug_turn)
	_clear_statuses_button.pressed.connect(_on_clear_statuses_pressed)
	_arena_canvas.resized.connect(_layout_tokens)

	for i: int in range(_class_skill_buttons.size()):
		var btn: Button = _class_skill_buttons[i]
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		btn.pressed.connect(_on_class_skill_button_pressed.bind(i))

	_prewarm_floating_pool()
	_populate_any_skill_option()
	_populate_status_buttons()
	_update_speed_button_text()
	_rebuild_sandbox()


func _exit_tree() -> void:
	_clear_combat_visuals()
	_disconnect_engine_signals()
	_disconnect_status_buttons()
	_active_floating_numbers.clear()
	_floating_pool.clear()
	_hero_tokens.clear()
	_dummy_tokens.clear()
	_tokens_by_uid.clear()
	if _back_button != null and is_instance_valid(_back_button) and _back_button.pressed.is_connected(_on_back_pressed):
		_back_button.pressed.disconnect(_on_back_pressed)
	if _speed_button != null and is_instance_valid(_speed_button) and _speed_button.pressed.is_connected(_on_speed_pressed):
		_speed_button.pressed.disconnect(_on_speed_pressed)
	if _reset_button != null and is_instance_valid(_reset_button) and _reset_button.pressed.is_connected(reset_sandbox):
		_reset_button.pressed.disconnect(reset_sandbox)
	if _arena_canvas != null and is_instance_valid(_arena_canvas) and _arena_canvas.resized.is_connected(_layout_tokens):
		_arena_canvas.resized.disconnect(_layout_tokens)


func _process(delta: float) -> void:
	var speed_mult: float = get_speed_multiplier()
	_tick_floating_numbers(delta)
	_tick_token_motions(delta)
	_tick_projectiles(delta)
	_tick_delayed_callbacks(delta, speed_mult)


func _rebuild_sandbox() -> void:
	_clear_combat_visuals()
	_release_all_floating_numbers()
	_disconnect_engine_signals()

	var caster_char: Character = Character.new("sandbox_hero", _hero_class_id.capitalize(), 3333, "", 0, _hero_class_id)
	var ally_char: Character = Character.new("sandbox_ally", "Ally", 3333, "", 0, "knight")
	var members: Array[Member] = [
		Member.new(caster_char, true, 0, Vector2(0.28, 0.45)),
		Member.new(ally_char, true, 1, Vector2(0.14, 0.72)),
	]

	var dummy_def: EnemyDefinition = EnemyDefinition.new({
		"id": "debug_training_dummy",
		"name_key": "Training Dummy",
		"archetype_class_id": "knight",
		"visual_tint": Color(0.84, 0.78, 0.66, 1.0),
		"is_boss": false,
		"target_preference": CombatEnums.TargetPreference.FRONT_FIRST,
		"formation_role": "front",
		"base_exp_reward": 1,
		"base_aurum_reward": 1,
		"skill_ids": [],
		"base_stats": {
			StatEnums.Type.MAX_HEALTH: 99999,
			StatEnums.Type.MAX_MANA: 999,
			StatEnums.Type.P_DEFENSE: 10,
			StatEnums.Type.M_DEFENSE: 10,
			StatEnums.Type.INITIATIVE: 10,
			StatEnums.Type.STRENGTH: 1,
			StatEnums.Type.ENDURANCE: 1,
			StatEnums.Type.INTELLIGENCE: 1,
			StatEnums.Type.WISDOM: 1,
			StatEnums.Type.DEXTERITY: 1,
		},
	})
	var dummy_list: Array[EnemyDefinition] = []
	for _i: int in range(_dummy_count):
		dummy_list.append(dummy_def)

	var encounter: StageEncounter = StageEncounter.new({
		"map_id": "debug_sandbox",
		"map_tier": 1,
		"stage_number": 1,
		"is_boss_stage": false,
		"enemies": dummy_list,
		"recommended_level": 10,
		"exp_reward": 0,
		"aurum_reward": 0,
	})

	_engine = CombatEngine.new()
	_engine.setup(members, encounter)
	_engine.action_resolved.connect(_on_engine_action_resolved)
	_engine.state_changed.connect(_on_engine_state_changed)

	_rebuild_tokens()
	_update_class_buttons_and_skills()
	_sync_tokens_and_readout(true)


func _disconnect_engine_signals() -> void:
	if _engine == null:
		return
	if _engine.action_resolved.is_connected(_on_engine_action_resolved):
		_engine.action_resolved.disconnect(_on_engine_action_resolved)
	if _engine.state_changed.is_connected(_on_engine_state_changed):
		_engine.state_changed.disconnect(_on_engine_state_changed)


func _rebuild_tokens() -> void:
	_hero_tokens.clear()
	_dummy_tokens.clear()
	_tokens_by_uid.clear()
	if _arena_canvas != null and is_instance_valid(_arena_canvas):
		for child: Node in _arena_canvas.get_children():
			_arena_canvas.remove_child(child)
			child.queue_free()
	if _engine == null or not is_node_ready():
		return

	for h_unit: CombatUnit in _engine.heroes:
		var token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(token)
		token.bind_unit(h_unit)
		token.set_vfx_speed_scale(get_speed_multiplier())
		_hero_tokens.append(token)
		_tokens_by_uid[h_unit.uid] = token

	for d_unit: CombatUnit in _engine.enemies:
		var d_token: BattleUnitToken = TOKEN_SCENE.instantiate() as BattleUnitToken
		_arena_canvas.add_child(d_token)
		d_token.bind_unit(d_unit)
		d_token.set_vfx_speed_scale(get_speed_multiplier())
		_dummy_tokens.append(d_token)
		_tokens_by_uid[d_unit.uid] = d_token

	_layout_tokens()


func _layout_tokens() -> void:
	if not is_node_ready():
		return
	var canvas_size: Vector2 = _arena_canvas.size
	if canvas_size.x <= 1.0 or canvas_size.y <= 1.0:
		canvas_size = Vector2(980.0, 440.0)

	var hero_coords: Array[Vector2] = [Vector2(0.28, 0.45), Vector2(0.14, 0.72)]
	for i: int in range(_hero_tokens.size()):
		var tok: BattleUnitToken = _hero_tokens[i]
		var norm: Vector2 = hero_coords[mini(i, hero_coords.size() - 1)]
		tok.position = Vector2(norm.x * canvas_size.x - tok.size.x * 0.5, norm.y * canvas_size.y - tok.size.y * 0.5)

	var dummy_coords_1: Array[Vector2] = [Vector2(0.72, 0.48)]
	var dummy_coords_3: Array[Vector2] = [Vector2(0.66, 0.30), Vector2(0.80, 0.50), Vector2(0.66, 0.72)]
	var coords: Array[Vector2] = dummy_coords_3 if _dummy_tokens.size() >= 3 else dummy_coords_1
	for j: int in range(_dummy_tokens.size()):
		var d_tok: BattleUnitToken = _dummy_tokens[j]
		var d_norm: Vector2 = coords[j % coords.size()]
		d_tok.position = Vector2(d_norm.x * canvas_size.x - d_tok.size.x * 0.5, d_norm.y * canvas_size.y - d_tok.size.y * 0.5)


func _populate_any_skill_option() -> void:
	_any_skill_option.clear()
	_all_skill_ids.clear()
	for sk: SkillDefinition in SkillDefinition.all_hero_skills():
		_any_skill_option.add_item("[%s] %s" % [sk.class_id.capitalize(), sk.get_localized_name()])
		_all_skill_ids.append(sk.id)
	for esk: SkillDefinition in SkillDefinition.all_enemy_skills():
		_any_skill_option.add_item("[Enemy] %s" % esk.get_localized_name())
		_all_skill_ids.append(esk.id)


func _populate_status_buttons() -> void:
	_disconnect_status_buttons()
	for child: Node in _status_buttons_grid.get_children():
		_status_buttons_grid.remove_child(child)
		child.queue_free()

	for st_def: StatusEffectDefinition in StatusEffectDefinition.all_definitions():
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(0, 68)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text = st_def.get_localized_name()
		btn.icon = st_def.get_icon_texture()
		btn.expand_icon = true
		btn.add_theme_font_size_override(&"font_size", 32)
		ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
		var cb: Callable = _on_status_button_pressed.bind(st_def.id)
		btn.pressed.connect(cb)
		_status_buttons_grid.add_child(btn)
		_status_button_connections.append({"btn": btn, "cb": cb})


func _disconnect_status_buttons() -> void:
	for conn: Dictionary in _status_button_connections:
		var btn: Button = conn.get("btn", null) as Button
		var cb: Callable = conn.get("cb", Callable()) as Callable
		if btn != null and is_instance_valid(btn) and cb.is_valid() and btn.pressed.is_connected(cb):
			btn.pressed.disconnect(cb)
	_status_button_connections.clear()


func _update_class_buttons_and_skills() -> void:
	_class_knight_button.theme_type_variation = &"AccentButton" if _hero_class_id == "knight" else &""
	_class_mage_button.theme_type_variation = &"AccentButton" if _hero_class_id == "mage" else &""
	_class_ranger_button.theme_type_variation = &"AccentButton" if _hero_class_id == "ranger" else &""
	_class_cleric_button.theme_type_variation = &"AccentButton" if _hero_class_id == "cleric" else &""
	_dummy_count_button.text = "Dummies: %d" % _dummy_count
	_status_target_button.text = "Target: Hero" if _status_target_hero else "Target: Dummy"

	var skills: Array[SkillDefinition] = SkillDefinition.get_skills_for_class(_hero_class_id)
	for i: int in range(_class_skill_buttons.size()):
		var btn: Button = _class_skill_buttons[i]
		if i < skills.size() and skills[i] != null:
			btn.visible = true
			btn.text = skills[i].get_localized_name()
			btn.icon = skills[i].get_icon_texture()
			btn.expand_icon = true
		else:
			btn.visible = false


func _update_speed_button_text() -> void:
	var mult: float = get_speed_multiplier()
	var label_num: String = str(int(round(mult))) if is_equal_approx(mult, round(mult)) else ("%.1f" % mult)
	_speed_button.text = tr("BATTLE_SPEED_FMT") % label_num


func _sync_tokens_and_readout(immediate: bool) -> void:
	for tok: BattleUnitToken in _hero_tokens:
		tok.set_vfx_speed_scale(get_speed_multiplier())
		tok.sync_from_unit(immediate)
	for d_tok: BattleUnitToken in _dummy_tokens:
		d_tok.set_vfx_speed_scale(get_speed_multiplier())
		d_tok.sync_from_unit(immediate)

	if not is_node_ready():
		return
	var dummy_hp_text: String = "-"
	var status_count: int = 0
	var vfx_names: PackedStringArray = PackedStringArray()
	if not _dummy_tokens.is_empty():
		var d_unit: CombatUnit = _dummy_tokens[0].get_unit()
		if d_unit != null:
			dummy_hp_text = "%d/%d (Shield %d)" % [d_unit.current_hp, d_unit.max_hp, d_unit.get_total_shield()]
			status_count = d_unit.status_effects.size()
		for n: String in _dummy_tokens[0].get_active_status_vfx_names():
			vfx_names.append(n)
	var vfx_str: String = ", ".join(vfx_names) if not vfx_names.is_empty() else "none"
	_status_readout_label.text = "%s | Dummy: %s | FX: %d [%s]" % [_last_summary, dummy_hp_text, status_count, vfx_str]


func _maybe_refill_dummies() -> void:
	if not is_node_ready() or not _auto_refill_button.button_pressed or _engine == null:
		return
	for d_unit: CombatUnit in _engine.enemies:
		if d_unit != null and d_unit.current_hp < int(float(d_unit.max_hp) * 0.25):
			d_unit.current_hp = d_unit.max_hp


func _on_engine_state_changed() -> void:
	_maybe_refill_dummies()
	_sync_tokens_and_readout(false)


func _on_engine_action_resolved(event: CombatActionEvent) -> void:
	if event == null or not is_node_ready():
		return
	if not event.summary.is_empty():
		_last_summary = event.summary

	var actor_token: BattleUnitToken = _tokens_by_uid.get(event.actor_uid, null) as BattleUnitToken
	var actor_unit: CombatUnit = actor_token.get_unit() if actor_token != null else null
	var spec: Dictionary = (
		CombatVisualProfile.get_basic_attack_spec(actor_unit)
		if event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		else CombatVisualProfile.get_skill_spec(event.skill_id, actor_unit)
	)
	if actor_token == null or _vfx_layer == null:
		_apply_all_targets_impact(event, spec)
		_sync_tokens_and_readout(false)
		return

	var delivery: CombatVisualProfile.DeliveryMode = int(spec.get("delivery", CombatVisualProfile.DeliveryMode.TARGET_VFX)) as CombatVisualProfile.DeliveryMode
	match delivery:
		CombatVisualProfile.DeliveryMode.MELEE_LEAP, CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE:
			_dispatch_melee_action(event, actor_token, spec, delivery)
		CombatVisualProfile.DeliveryMode.PROJECTILE:
			_dispatch_projectile_action(event, actor_token, spec, false)
		CombatVisualProfile.DeliveryMode.PROJECTILE_VOLLEY:
			_dispatch_projectile_action(event, actor_token, spec, true)
		_:
			_dispatch_vfx_cast_action(event, actor_token, spec, delivery)


func _collect_target_tokens(event: CombatActionEvent) -> Array[BattleUnitToken]:
	var out: Array[BattleUnitToken] = []
	for t_info: Dictionary in event.targets:
		var tok: BattleUnitToken = _tokens_by_uid.get(str(t_info.get("uid", "")), null) as BattleUnitToken
		if tok != null:
			out.append(tok)
	return out


func _compute_centroid_feet(tokens: Array[BattleUnitToken], fallback_token: BattleUnitToken) -> Vector2:
	if tokens.is_empty():
		return fallback_token.get_feet_anchor() if fallback_token != null else Vector2(490.0, 220.0)
	var sum: Vector2 = Vector2.ZERO
	for tok: BattleUnitToken in tokens:
		sum += tok.get_feet_anchor()
	return sum / float(tokens.size())


func _resolve_audio() -> AudioManager:
	if is_inside_tree():
		return get_node_or_null("/root/Audio") as AudioManager
	return null


func _dispatch_melee_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var primary_target: BattleUnitToken = target_tokens[0] if not target_tokens.is_empty() else null
	var landing_center: Vector2 = actor_token.get_impact_center()
	var slash_pos: Vector2 = actor_token.get_feet_anchor()

	if delivery == CombatVisualProfile.DeliveryMode.MELEE_CENTER_CLEAVE and not target_tokens.is_empty():
		var sum_center: Vector2 = Vector2.ZERO
		for tok: BattleUnitToken in target_tokens:
			sum_center += tok.get_impact_center()
		landing_center = (sum_center / float(target_tokens.size())) + Vector2(-BattleUnitToken.MELEE_STOP_OFFSET_X, 0.0)
		slash_pos = _compute_centroid_feet(target_tokens, actor_token)
	elif primary_target != null:
		landing_center = primary_target.get_melee_landing_center(true)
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

	var launch_cb: Callable = func() -> void:
		if not launch_vfx.is_empty():
			_spawn_oneshot_vfx(launch_vfx, launch_pos, launch_scale, false, true, cast_accent, 2.2)

	var impact_cb: Callable = func() -> void:
		CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
		if not cast_vfx.is_empty():
			_spawn_oneshot_vfx(cast_vfx, slash_pos, cast_scale, false, cast_add, cast_tint, cast_speed)
		_apply_all_targets_impact(event, spec)
		_maybe_refill_dummies()
		_sync_tokens_and_readout(false)

	var extra_cb: Callable = func() -> void:
		if primary_target != null and is_instance_valid(primary_target):
			primary_target.play_hit_anim(1.0)
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, false, false, false, true)
			_spawn_oneshot_vfx("vfx_impact_hit", _resolve_vfx_anchor(primary_target, "vfx_impact_hit"), 2.2 * primary_target.get_visual_scale_magnitude(), false, false, Color.WHITE, pace)

	actor_token.start_melee_leap(landing_center, maxi(1, event.hit_count), get_speed_multiplier(), impact_cb, extra_cb, Callable(), cast_accent, launch_cb, pace)


func _dispatch_projectile_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	is_volley: bool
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
	var windup_sec: float = BattleUnitToken.RANGED_WINDUP_DURATION / cast_pace

	actor_token.start_ranged_cast(get_speed_multiplier(), cast_accent, Callable(), cast_pace)

	for idx: int in range(event.targets.size()):
		var t_info: Dictionary = event.targets[idx]
		var t_uid: String = str(t_info.get("uid", ""))
		var t_token: BattleUnitToken = _tokens_by_uid.get(t_uid, null) as BattleUnitToken
		if t_token == null:
			continue
		var start_pos: Vector2 = actor_token.get_projectile_origin()
		var end_pos: Vector2 = t_token.get_impact_center()
		var travel_duration: float = BattleProjectile.compute_travel_duration(start_pos, end_pos, proj_duration, CombatVisualProfile.PROJECTILE_PACE_SCALE)
		var scaled_arc: float = BattleProjectile.compute_scaled_arc(start_pos, end_pos, proj_arc)
		var stagger_sec: float = (float(idx) * (0.05 / cast_pace)) if is_volley else 0.0
		var delay_sec: float = windup_sec + stagger_sec
		var flash_scale: float = muzzle_scale if (not is_volley or idx == 0) else (muzzle_scale * 0.78)
		var play_launch_audio: bool = (not is_volley) or (idx == 0)
		var launch_cb: Callable = func() -> void:
			if play_launch_audio:
				CombatVisualProfile.play_cast_sfx(_resolve_audio(), spec, is_skill)
			if not muzzle_vfx.is_empty():
				_spawn_oneshot_vfx(muzzle_vfx, start_pos, flash_scale, false, true, cast_accent, 2.0)
		var cb: Callable = func() -> void:
			_apply_single_target_impact(event, t_info, spec)
			_maybe_refill_dummies()
			_sync_tokens_and_readout(false)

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
			get_speed_multiplier(),
			t_uid,
			cb,
			proj_speed_mult,
			trail_color,
			trail_width,
			launch_cb
		)
		_active_projectiles.append(proj)


func _dispatch_vfx_cast_action(
	event: CombatActionEvent,
	actor_token: BattleUnitToken,
	spec: Dictionary,
	delivery: CombatVisualProfile.DeliveryMode
) -> void:
	var target_tokens: Array[BattleUnitToken] = _collect_target_tokens(event)
	var aoe_vfx: String = str(spec.get("aoe_vfx", ""))
	var cast_accent: Color = spec.get("cast_accent_color", Color(1.0, 0.94, 0.72, 1.0)) as Color
	var muzzle_vfx: String = str(spec.get("muzzle_vfx", "spark_burst"))
	var muzzle_scale: float = float(spec.get("muzzle_scale", 1.4))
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
			_spawn_oneshot_vfx(muzzle_vfx, muzzle_pos, muzzle_scale, false, true, cast_accent, 1.8)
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

	actor_token.start_ranged_cast(get_speed_multiplier(), cast_accent, spawn_release_vfx, pace)
	_schedule_delayed_callback((BattleUnitToken.RANGED_WINDUP_DURATION + 0.14) / pace, true, func() -> void:
		_apply_all_targets_impact(event, spec)
		_maybe_refill_dummies()
		_sync_tokens_and_readout(false)
	)


func _apply_all_targets_impact(event: CombatActionEvent, spec: Dictionary) -> void:
	for t_info: Dictionary in event.targets:
		_apply_single_target_impact(event, t_info, spec)


func _apply_single_target_impact(event: CombatActionEvent, t_info: Dictionary, spec: Dictionary) -> void:
	var t_token: BattleUnitToken = _tokens_by_uid.get(str(t_info.get("uid", "")), null) as BattleUnitToken
	if t_token == null:
		return
	var is_attack_or_skill: bool = (
		event.kind == CombatActionEvent.Kind.BASIC_ATTACK
		or event.kind == CombatActionEvent.Kind.SKILL_CAST
	)
	var is_skill: bool = (event.kind == CombatActionEvent.Kind.SKILL_CAST)
	var anchor: Vector2 = t_token.get_floating_number_anchor()
	if bool(t_info.get("is_dodged", false)):
		_spawn_floating_number(anchor, tr("BATTLE_DODGE"), Color("#d8dee9"), false, null, Color.WHITE)
		if is_attack_or_skill:
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, false, false, true)
		return

	var dmg_hp: int = int(t_info.get("damage", 0))
	var shield_abs: int = int(t_info.get("shield_absorbed", 0))
	var total_dmg: int = dmg_hp + shield_abs
	if total_dmg > 0:
		t_token.play_hit_anim(1.0)
		var is_crit: bool = bool(t_info.get("is_crit", false))
		var is_blocked: bool = bool(t_info.get("is_blocked", false)) or (dmg_hp == 0 and shield_abs > 0)
		var dt: CombatEnums.DamageType = int(t_info.get("damage_type", CombatEnums.DamageType.PHYSICAL)) as CombatEnums.DamageType
		var txt: String = ("-%d!" % total_dmg) if is_crit else ("-%d" % total_dmg)
		var icon_tex: Texture2D = null
		var col: Color = Color(1.0, 0.94, 0.86, 1.0)
		if is_crit:
			col = Color("#ffdb38")
			icon_tex = ICON_COMBAT_CRIT
		elif is_blocked:
			col = Color("#78c6ff")
			icon_tex = ICON_COMBAT_BLOCK
		elif event.kind == CombatActionEvent.Kind.DOT_TICK and (dt == CombatEnums.DamageType.FIRE or dt == CombatEnums.DamageType.POISON):
			col = Color("#ff8a3d") if dt == CombatEnums.DamageType.FIRE else Color("#b4d94c")
			icon_tex = ICON_STATUS_BURN if dt == CombatEnums.DamageType.FIRE else ICON_STATUS_POISON
		elif dt == CombatEnums.DamageType.MAGICAL or dt == CombatEnums.DamageType.FIRE or dt == CombatEnums.DamageType.ICE or dt == CombatEnums.DamageType.LIGHTNING:
			col = Color(SkillDescriptionFormatter.VALUE_MAGIC_DAMAGE_HEX)
		_spawn_floating_number(anchor, txt, col, is_crit, icon_tex, Color.WHITE)
		if is_attack_or_skill:
			CombatVisualProfile.play_impact_sfx(_resolve_audio(), spec, is_skill, is_crit, is_blocked, false)
		var unit_scale: float = t_token.get_visual_scale_magnitude()
		var impact_vfx: String = "vfx_impact_block" if is_blocked else ("vfx_impact_crit" if is_crit else str(spec.get("impact_vfx", "vfx_impact_hit")))
		if not impact_vfx.is_empty():
			_spawn_oneshot_vfx(
				impact_vfx,
				_resolve_vfx_anchor(t_token, impact_vfx),
				(2.5 if is_crit else float(spec.get("impact_scale", 2.5))) * unit_scale,
				false,
				false if is_crit else bool(spec.get("impact_additive", false)),
				Color.WHITE if is_crit else (spec.get("impact_tint", Color.WHITE) as Color),
				1.0 if is_crit else float(spec.get("impact_speed_scale", 1.0))
			)

	var heal_amt: int = int(t_info.get("heal", 0))
	if heal_amt > 0:
		var heal_anchor: Vector2 = anchor - Vector2(0.0, 28.0) if total_dmg > 0 else anchor
		_spawn_floating_number(heal_anchor, "+%d" % heal_amt, Color(0.32, 0.98, 0.50, 1.0), false, ICON_COMBAT_HEAL, Color.WHITE)
		if is_attack_or_skill:
			CombatVisualProfile.play_non_damage_impact_sfx(_resolve_audio(), spec, is_skill)
		var heal_vfx: String = str(spec.get("impact_vfx", "vfx_holy_heal"))
		if not heal_vfx.is_empty():
			_spawn_oneshot_vfx(
				heal_vfx,
				_resolve_vfx_anchor(t_token, heal_vfx),
				float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
				false,
				bool(spec.get("impact_additive", false)),
				spec.get("impact_tint", Color.WHITE) as Color,
				float(spec.get("impact_speed_scale", 1.0))
			)
	elif total_dmg == 0:
		if is_attack_or_skill:
			CombatVisualProfile.play_non_damage_impact_sfx(_resolve_audio(), spec, is_skill)
		var buff_vfx: String = str(spec.get("impact_vfx", ""))
		if not buff_vfx.is_empty():
			_spawn_oneshot_vfx(
				buff_vfx,
				_resolve_vfx_anchor(t_token, buff_vfx),
				float(spec.get("impact_scale", 2.5)) * t_token.get_visual_scale_magnitude(),
				false,
				bool(spec.get("impact_additive", false)),
				spec.get("impact_tint", Color.WHITE) as Color,
				float(spec.get("impact_speed_scale", 1.0))
			)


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
	var player: VfxPlayer = VfxPlayer.spawn_at(
		_vfx_layer,
		vfx_name,
		world_pos,
		Vector2(p_scale, p_scale),
		p_flip_h,
		additive,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		base_spd * get_speed_multiplier(),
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
		_schedule_delayed_callback(0.85, true, func() -> void:
			if is_instance_valid(player):
				player.stop_effect()
				_active_oneshot_vfx.erase(player)
				player.queue_free()
		)
	return player


func _on_oneshot_vfx_finished(_effect_name: String, player: VfxPlayer) -> void:
	_active_oneshot_vfx.erase(player)


func _schedule_delayed_callback(unscaled_sec: float, scale_with_speed: bool, cb: Callable) -> void:
	_delayed_callbacks.append({
		"remaining": maxf(0.0, unscaled_sec),
		"scale_with_speed": scale_with_speed,
		"callback": cb,
	})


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


func _release_all_floating_numbers() -> void:
	for fn: FloatingNumber in _active_floating_numbers:
		_release_floating_number(fn)
	_active_floating_numbers.clear()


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
		layer_size = Vector2(980.0, 440.0)
	var jitter_x: float = FLOATING_X_OFFSETS[_floating_jitter_idx % FLOATING_X_OFFSETS.size()]
	_floating_jitter_idx += 1
	var clamped_x: float = clampf(center_pos.x + jitter_x, 110.0, maxf(110.0, layer_size.x - 110.0))
	var clamped_y: float = clampf(center_pos.y, 36.0, maxf(36.0, layer_size.y - 36.0))
	var duration: float = clampf(0.85 / sqrt(get_speed_multiplier()), 0.55, 1.25)
	var fn: FloatingNumber = _acquire_floating_number()
	fn.launch(Vector2(clamped_x, clamped_y), text_str, color, is_crit, duration, icon, icon_tint)
	_active_floating_numbers.append(fn)


func _tick_floating_numbers(delta: float) -> void:
	for i: int in range(_active_floating_numbers.size() - 1, -1, -1):
		var fn: FloatingNumber = _active_floating_numbers[i]
		if fn == null or not is_instance_valid(fn):
			_active_floating_numbers.remove_at(i)
			continue
		if fn.tick(delta):
			_active_floating_numbers.remove_at(i)
			_release_floating_number(fn)


func _tick_token_motions(delta: float) -> void:
	for tok: BattleUnitToken in _hero_tokens:
		if tok != null and is_instance_valid(tok):
			tok.tick_motion(delta)
	for d_tok: BattleUnitToken in _dummy_tokens:
		if d_tok != null and is_instance_valid(d_tok):
			d_tok.tick_motion(delta)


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


func _clear_combat_visuals() -> void:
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
	for tok: BattleUnitToken in _hero_tokens:
		if tok != null and is_instance_valid(tok):
			tok.reset_motion_immediate()
	for d_tok: BattleUnitToken in _dummy_tokens:
		if d_tok != null and is_instance_valid(d_tok):
			d_tok.reset_motion_immediate()


func _on_back_pressed() -> void:
	var router: SceneRouterService = get_node_or_null("/root/SceneRouter") as SceneRouterService
	if router == null:
		router = SceneRouterService.instance
	if router != null:
		router.change_scene(MAIN_SCENE_PATH)


func _on_speed_pressed() -> void:
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	_update_speed_button_text()
	var mult: float = get_speed_multiplier()
	for tok: BattleUnitToken in _hero_tokens:
		tok.set_vfx_speed_scale(mult)
	for d_tok: BattleUnitToken in _dummy_tokens:
		d_tok.set_vfx_speed_scale(mult)
	for proj: BattleProjectile in _active_projectiles:
		if proj != null and is_instance_valid(proj):
			proj.set_playback_speed(mult)
	for player: VfxPlayer in _active_oneshot_vfx:
		if player != null and is_instance_valid(player):
			var base_spd: float = float(player.get_meta(&"base_vfx_speed", 1.0))
			player.set_playback_speed(base_spd * mult)


func _on_class_knight_pressed() -> void:
	select_hero_class("knight")


func _on_class_mage_pressed() -> void:
	select_hero_class("mage")


func _on_class_ranger_pressed() -> void:
	select_hero_class("ranger")


func _on_class_cleric_pressed() -> void:
	select_hero_class("cleric")


func _on_dummy_count_pressed() -> void:
	set_dummy_count(3 if _dummy_count == 1 else 1)


func _on_hurt_ally_pressed() -> void:
	if _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit != null:
			h_unit.current_hp = maxi(1, int(float(h_unit.max_hp) * 0.5))
	_last_summary = "Set heroes to 50% HP."
	_sync_tokens_and_readout(false)


func _on_basic_attack_pressed() -> void:
	cast_basic_attack()


func _on_class_skill_button_pressed(slot_idx: int) -> void:
	var skills: Array[SkillDefinition] = SkillDefinition.get_skills_for_class(_hero_class_id)
	if slot_idx >= 0 and slot_idx < skills.size() and skills[slot_idx] != null:
		cast_skill_by_id(skills[slot_idx].id)


func _on_cast_any_skill_pressed() -> void:
	var sel: int = _any_skill_option.selected
	if sel >= 0 and sel < _all_skill_ids.size():
		cast_skill_by_id(_all_skill_ids[sel])


func _on_status_target_pressed() -> void:
	_status_target_hero = not _status_target_hero
	_status_target_button.text = "Target: Hero" if _status_target_hero else "Target: Dummy"


func _on_status_button_pressed(status_id: String) -> void:
	apply_debug_status(status_id, _status_target_hero)


func _on_clear_statuses_pressed() -> void:
	if _engine == null:
		return
	for h_unit: CombatUnit in _engine.heroes:
		if h_unit != null:
			h_unit.status_effects.clear()
	for d_unit: CombatUnit in _engine.enemies:
		if d_unit != null:
			d_unit.status_effects.clear()
	_last_summary = "Cleared all statuses."
	_sync_tokens_and_readout(false)
