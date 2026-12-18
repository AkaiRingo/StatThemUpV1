class_name BattleUnitToken
extends Control

## On-field animated pixel-art fighter token displaying HP bar, Action Gauge, status pips, and floating damage/heal text.

const HERO_HP_COLOR: Color = Color(0.24, 0.80, 0.36, 1)
const ENEMY_HP_COLOR: Color = Color(0.88, 0.24, 0.26, 1)
const BOSS_HP_COLOR: Color = Color(0.96, 0.42, 0.20, 1)
const BUFF_PIP_COLOR: Color = Color(0.32, 0.88, 0.48, 1)
const DEBUFF_PIP_COLOR: Color = Color(0.94, 0.32, 0.34, 1)

@onready var _status_dots_row: HBoxContainer = %StatusDotsRow
@onready var _hp_bar: DeltaProgressBar = %HpBar
@onready var _gauge_bar: ProgressBar = %GaugeBar
@onready var _visual_pivot: Control = %VisualPivot
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _name_label: Label = %NameLabel

var _unit: CombatUnit = null
var _enemy_proxy_character: Character = null
var _active_tweens: Array[Tween] = []
var _hp_fill_style: StyleBoxFlat = null


func bind_unit(unit: CombatUnit) -> void:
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
	_gauge_bar.max_value = CombatEngine.ACTION_GAUGE_THRESHOLD
	_gauge_bar.value = clampf(_unit.action_gauge, 0.0, CombatEngine.ACTION_GAUGE_THRESHOLD)

	if _unit.is_alive():
		modulate.a = 1.0
		_character_visuals.auto_play = true
	else:
		modulate.a = 0.32
		_character_visuals.auto_play = false

	_rebuild_status_pips()


func play_attack_anim() -> void:
	if not is_node_ready() or _unit == null or not is_inside_tree():
		return
	_character_visuals.play_animation(CharacterRigData.AnimState.ATTACK, true)
	var base_x: float = _visual_pivot.position.x
	var lunge_dx: float = 16.0 if _unit.is_hero else -16.0
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	tw.tween_property(_visual_pivot, "position:x", base_x + lunge_dx, 0.08)
	tw.tween_property(_visual_pivot, "position:x", base_x, 0.12)
	tw.finished.connect(func() -> void:
		if is_instance_valid(_character_visuals):
			_character_visuals.play_animation(CharacterRigData.AnimState.IDLE, false)
	)


func play_hit_anim() -> void:
	if not is_node_ready() or _unit == null or not is_inside_tree():
		return
	var orig_mod: Color = _character_visuals.modulate
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	tw.tween_property(_character_visuals, "modulate", Color(1.0, 0.45, 0.45, 1.0), 0.06)
	tw.tween_property(_character_visuals, "modulate", orig_mod, 0.12)


func get_floating_number_anchor() -> Vector2:
	return position + Vector2(size.x * 0.5, 22.0)


func _ready() -> void:
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)
	_apply_binding()
	sync_from_unit(true)


func _exit_tree() -> void:
	for tw: Tween in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()


func _apply_binding() -> void:
	if not is_node_ready() or _unit == null:
		return

	_name_label.text = _unit.display_name
	if _hp_fill_style != null:
		if _unit.is_hero:
			_hp_fill_style.bg_color = HERO_HP_COLOR
		elif _unit.is_boss:
			_hp_fill_style.bg_color = BOSS_HP_COLOR
		else:
			_hp_fill_style.bg_color = ENEMY_HP_COLOR

	if _unit.is_hero and _unit.character != null:
		_visual_pivot.scale = Vector2(1.0, 1.0)
		_character_visuals.modulate = Color(1, 1, 1, 1)
		_character_visuals.init(_unit.character)
	elif _unit.enemy_def != null:
		var scale_mag: float = 1.24 if _unit.is_boss else 1.0
		_visual_pivot.scale = Vector2(-scale_mag, scale_mag)
		_character_visuals.modulate = _unit.enemy_def.visual_tint
		if _enemy_proxy_character == null:
			_enemy_proxy_character = Character.new(
				_unit.uid,
				_unit.display_name,
				0,
				"",
				0,
				_unit.enemy_def.archetype_class_id
			)
		_character_visuals.init(_enemy_proxy_character)


func _rebuild_status_pips() -> void:
	for child: Node in _status_dots_row.get_children():
		_status_dots_row.remove_child(child)
		child.queue_free()

	if _unit == null:
		return
	var shown: int = 0
	for inst: StatusEffectInstance in _unit.status_effects:
		if inst == null or inst.is_expired():
			continue
		if shown >= 5:
			break
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = Vector2(8, 8)
		pip.color = DEBUFF_PIP_COLOR if inst.is_debuff() else BUFF_PIP_COLOR
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status_dots_row.add_child(pip)
		shown += 1
