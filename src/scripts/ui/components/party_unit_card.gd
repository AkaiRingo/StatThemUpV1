class_name PartyUnitCard
extends Control

## Compact horizontal party unit card with overhanging character portrait, class crest,
## clickable status-effect strip, Mana-above-HP bars, and 3 square cooldown/reserved skill slots.

signal card_pressed(character: Character)
signal skill_slot_pressed(character: Character, slot_index: int)
signal skill_slot_info_requested(character: Character, slot_index: int)
signal status_effects_pressed(character: Character)

const SKILL_SLOT_COUNT: int = 3
const MAX_VISIBLE_STATUS_ICONS: int = 3
const LONG_PRESS_DRAG_CANCEL_PX: float = 24.0
const CONTENT_PADDING_PX: float = 8.0
const ACTIVE_TURN_BORDER_WIDTH: int = 3
const ACTIVE_TURN_CORNER_RADIUS: int = 12

@export var long_press_duration_sec: float = 0.4
const BUFF_SLOT_BG: Color = Color(0.11, 0.22, 0.15, 0.95)
const BUFF_SLOT_BORDER: Color = Color(0.28, 0.78, 0.44, 0.95)
const DEBUFF_SLOT_BG: Color = Color(0.24, 0.11, 0.13, 0.95)
const DEBUFF_SLOT_BORDER: Color = Color(0.86, 0.30, 0.34, 0.95)

@onready var _card_frame: PanelContainer = %CardFrame
@onready var _card_click_button: Button = %CardClickButton
@onready var _portrait_bg: Panel = %PortraitBg
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _portrait_button: Button = %PortraitButton
@onready var _class_crest_icon: TextureRect = %ClassCrestIcon
@onready var _name_label: Label = %NameLabel
@onready var _status_overflow_label: Label = %StatusOverflowLabel
@onready var _status_click_button: Button = %StatusClickButton
@onready var _mana_bar: ProgressBar = %ManaBar
@onready var _mana_label: Label = %ManaLabel
@onready var _hp_bar: DeltaProgressBar = %HpBar
@onready var _hp_label: Label = %HpLabel
@onready var _action_gauge_bar: ProgressBar = %ActionGaugeBar

@onready var _status_slots: Array[PanelContainer] = [
	%StatusSlot0,
	%StatusSlot1,
	%StatusSlot2,
]

@onready var _skill_slots_nodes: Array[PanelContainer] = [
	%Skill0,
	%Skill1,
	%Skill2,
]

var _character: Character = null
var _has_hp_override: bool = false
var _hp_current: int = 0
var _hp_max: int = 1
var _has_mana_override: bool = false
var _mana_current: int = 0
var _mana_max: int = 1
var _shield_current: int = 0
var _action_gauge_current: float = 0.0
var _action_gauge_max: float = CombatEngine.ACTION_GAUGE_THRESHOLD
var _status_effects: Array[Dictionary] = []
var _skill_slots_data: Array[Dictionary] = [{}, {}, {}]
var _skill_callbacks: Array[Callable] = []
var _skill_down_callbacks: Array[Callable] = []
var _skill_up_callbacks: Array[Callable] = []
var _skill_gui_input_callbacks: Array[Callable] = []
var _long_press_timer: Timer = null
var _long_press_slot: int = -1
var _long_press_origin: Vector2 = Vector2.ZERO
var _suppressed_press_slot: int = -1
var _active_turn_highlighted: bool = false
var _default_card_frame_style: StyleBox = null


func init(character: Character) -> void:
	var character_changed: bool = (character != _character)
	_disconnect_character_signals()
	_character = character
	if character_changed:
		_cancel_long_press()
		_suppressed_press_slot = -1
		_active_turn_highlighted = false
		_has_hp_override = false
		_has_mana_override = false
		_shield_current = 0
		_action_gauge_current = 0.0
		_action_gauge_max = CombatEngine.ACTION_GAUGE_THRESHOLD
		_status_effects.clear()
		_skill_slots_data = _build_default_skill_slots(character)
	_connect_character_signals()
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func get_character() -> Character:
	return _character


func set_hp(current_hp: int, max_hp: int, immediate: bool = false) -> void:
	_has_hp_override = true
	_hp_max = maxi(1, max_hp)
	_hp_current = clampi(current_hp, 0, _hp_max)
	_update_vitals_ui(immediate)


func set_mana(current_mana: int, max_mana: int) -> void:
	_has_mana_override = true
	_mana_max = maxi(1, max_mana)
	_mana_current = clampi(current_mana, 0, _mana_max)
	_update_vitals_ui(false)


func set_combat_vitals(current_hp: int, max_hp: int, current_mana: int, max_mana: int, immediate: bool = false, shield: int = 0) -> void:
	_has_hp_override = true
	_hp_max = maxi(1, max_hp)
	_hp_current = clampi(current_hp, 0, _hp_max)
	_has_mana_override = true
	_mana_max = maxi(1, max_mana)
	_mana_current = clampi(current_mana, 0, _mana_max)
	_shield_current = maxi(0, shield)
	_update_vitals_ui(immediate)


func set_shield(shield_amount: int) -> void:
	_shield_current = maxi(0, shield_amount)
	if is_node_ready():
		_hp_bar.set_shield_value(float(_shield_current))
		if _character != null:
			var disp_hp: int = _hp_current if _has_hp_override else int(round(_hp_bar.get_target_value()))
			var disp_max: int = _hp_max if _has_hp_override else int(round(_hp_bar.max_value))
			_hp_label.text = ("%d/%d (+%d)" % [disp_hp, disp_max, _shield_current]) if _shield_current > 0 else ("%d/%d" % [disp_hp, disp_max])


func set_action_gauge(current_gauge: float, max_gauge: float = CombatEngine.ACTION_GAUGE_THRESHOLD) -> void:
	_action_gauge_max = maxf(1.0, max_gauge)
	_action_gauge_current = clampf(current_gauge, 0.0, _action_gauge_max)
	_update_action_gauge_ui()


func clear_combat_vitals() -> void:
	_has_hp_override = false
	_has_mana_override = false
	_shield_current = 0
	_action_gauge_current = 0.0
	_action_gauge_max = CombatEngine.ACTION_GAUGE_THRESHOLD
	_update_vitals_ui(true)
	_update_action_gauge_ui()


func refresh_vitals(immediate: bool = true) -> void:
	_update_vitals_ui(immediate)


func set_status_effects(effects: Array[Dictionary]) -> void:
	_status_effects.clear()
	for entry: Dictionary in effects:
		_status_effects.append(entry.duplicate())
	_update_status_ui()


func get_status_effects() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _status_effects:
		copy.append(entry.duplicate())
	return copy


func set_skill_slots(slots: Array[Dictionary]) -> void:
	for i: int in range(SKILL_SLOT_COUNT):
		if i < slots.size():
			_skill_slots_data[i] = slots[i].duplicate()
		else:
			_skill_slots_data[i] = {}
	_update_skills_ui()


func set_skill_slot(slot_index: int, slot_data: Dictionary) -> void:
	if slot_index < 0 or slot_index >= SKILL_SLOT_COUNT:
		return
	_skill_slots_data[slot_index] = slot_data.duplicate()
	_update_skills_ui()


func get_skill_slot(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= SKILL_SLOT_COUNT:
		return {}
	return _skill_slots_data[slot_index].duplicate()


func get_visible_status_slot_count() -> int:
	var count: int = 0
	for slot: PanelContainer in _status_slots:
		if slot != null and slot.visible:
			count += 1
	return count


func get_status_overflow_text() -> String:
	return _status_overflow_label.text if _status_overflow_label != null and _status_overflow_label.visible else ""


func get_hp_bar() -> ProgressBar:
	return _hp_bar


func get_hp_delta_bar() -> DeltaProgressBar:
	return _hp_bar


func get_mana_bar() -> ProgressBar:
	return _mana_bar


func get_action_gauge_bar() -> ProgressBar:
	return _action_gauge_bar


func get_card_frame() -> PanelContainer:
	return _card_frame


func set_active_turn_highlight(active: bool) -> void:
	_active_turn_highlighted = active
	_update_active_turn_highlight_ui()


func is_active_turn_highlighted() -> bool:
	return _active_turn_highlighted


func get_character_visuals() -> CharacterVisuals:
	return _character_visuals


func get_portrait_button() -> Button:
	return _portrait_button


func get_status_button() -> Button:
	return _status_click_button


func get_skill_button(slot_index: int) -> Button:
	if slot_index < 0 or slot_index >= _skill_slots_nodes.size():
		return null
	return _skill_slots_nodes[slot_index].get_node_or_null("SlotContent/ClickButton") as Button


func get_skill_slot_node(slot_index: int) -> PanelContainer:
	if slot_index < 0 or slot_index >= _skill_slots_nodes.size():
		return null
	return _skill_slots_nodes[slot_index]


func _ready() -> void:
	clip_contents = false
	if _card_frame != null:
		_default_card_frame_style = _card_frame.get_theme_stylebox(&"panel")
	_character_visuals.auto_play = false
	ButtonFeedback.attach(_portrait_button, "ui_click", HapticsService.Preset.TAP)
	ButtonFeedback.attach(_status_click_button, "ui_click", HapticsService.Preset.TAP)

	if not _portrait_button.pressed.is_connected(_on_card_button_pressed):
		_portrait_button.pressed.connect(_on_card_button_pressed)
	if not _card_click_button.pressed.is_connected(_on_card_button_pressed):
		_card_click_button.pressed.connect(_on_card_button_pressed)
	if not _status_click_button.pressed.is_connected(_on_status_button_pressed):
		_status_click_button.pressed.connect(_on_status_button_pressed)

	if _long_press_timer == null:
		_long_press_timer = Timer.new()
		_long_press_timer.one_shot = true
		_long_press_timer.process_callback = Timer.TIMER_PROCESS_IDLE
		add_child(_long_press_timer)
	if not _long_press_timer.timeout.is_connected(_on_long_press_timeout):
		_long_press_timer.timeout.connect(_on_long_press_timeout)

	_skill_callbacks.clear()
	_skill_down_callbacks.clear()
	_skill_up_callbacks.clear()
	_skill_gui_input_callbacks.clear()
	for i: int in range(_skill_slots_nodes.size()):
		var btn: Button = get_skill_button(i)
		var cb: Callable = _on_skill_button_pressed.bind(i)
		var down_cb: Callable = _on_skill_button_down.bind(i)
		var up_cb: Callable = _on_skill_button_up.bind(i)
		var gui_cb: Callable = _on_skill_button_gui_input.bind(i)
		_skill_callbacks.append(cb)
		_skill_down_callbacks.append(down_cb)
		_skill_up_callbacks.append(up_cb)
		_skill_gui_input_callbacks.append(gui_cb)
		if btn != null:
			ButtonFeedback.attach(btn, "ui_click", HapticsService.Preset.TAP)
			if not btn.pressed.is_connected(cb):
				btn.pressed.connect(cb)
			if not btn.button_down.is_connected(down_cb):
				btn.button_down.connect(down_cb)
			if not btn.button_up.is_connected(up_cb):
				btn.button_up.connect(up_cb)
			if not btn.gui_input.is_connected(gui_cb):
				btn.gui_input.connect(gui_cb)

	_apply_data()


func _exit_tree() -> void:
	_cancel_long_press()
	_disconnect_character_signals()
	if _long_press_timer != null and is_instance_valid(_long_press_timer) and _long_press_timer.timeout.is_connected(_on_long_press_timeout):
		_long_press_timer.timeout.disconnect(_on_long_press_timeout)
	if _portrait_button != null and is_instance_valid(_portrait_button) and _portrait_button.pressed.is_connected(_on_card_button_pressed):
		_portrait_button.pressed.disconnect(_on_card_button_pressed)
	if _card_click_button != null and is_instance_valid(_card_click_button) and _card_click_button.pressed.is_connected(_on_card_button_pressed):
		_card_click_button.pressed.disconnect(_on_card_button_pressed)
	if _status_click_button != null and is_instance_valid(_status_click_button) and _status_click_button.pressed.is_connected(_on_status_button_pressed):
		_status_click_button.pressed.disconnect(_on_status_button_pressed)
	for i: int in range(_skill_slots_nodes.size()):
		var btn: Button = get_skill_button(i)
		if btn == null or not is_instance_valid(btn):
			continue
		if i < _skill_callbacks.size() and btn.pressed.is_connected(_skill_callbacks[i]):
			btn.pressed.disconnect(_skill_callbacks[i])
		if i < _skill_down_callbacks.size() and btn.button_down.is_connected(_skill_down_callbacks[i]):
			btn.button_down.disconnect(_skill_down_callbacks[i])
		if i < _skill_up_callbacks.size() and btn.button_up.is_connected(_skill_up_callbacks[i]):
			btn.button_up.disconnect(_skill_up_callbacks[i])
		if i < _skill_gui_input_callbacks.size() and btn.gui_input.is_connected(_skill_gui_input_callbacks[i]):
			btn.gui_input.disconnect(_skill_gui_input_callbacks[i])
	_skill_callbacks.clear()
	_skill_down_callbacks.clear()
	_skill_up_callbacks.clear()
	_skill_gui_input_callbacks.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _connect_character_signals() -> void:
	if _character != null and not _character.changed.is_connected(_on_character_changed):
		_character.changed.connect(_on_character_changed)


func _disconnect_character_signals() -> void:
	if _character != null and _character.changed.is_connected(_on_character_changed):
		_character.changed.disconnect(_on_character_changed)


func _on_character_changed() -> void:
	if _character != null and not _has_hp_override and not _has_mana_override:
		_skill_slots_data = _build_default_skill_slots(_character)
	_apply_data()


func _on_card_button_pressed() -> void:
	if _character != null:
		card_pressed.emit(_character)


func _on_status_button_pressed() -> void:
	if _character != null:
		status_effects_pressed.emit(_character)


func resolve_skill_definition(slot_index: int) -> SkillDefinition:
	if _character == null or slot_index < 0 or slot_index >= SKILL_SLOT_COUNT:
		return null
	var slot_data: Dictionary = _skill_slots_data[slot_index]
	var skill_id: String = str(slot_data.get("id", ""))
	if not skill_id.is_empty():
		var by_id: SkillDefinition = SkillDefinition.get_by_id(skill_id)
		if by_id != null:
			return by_id
	var skills: Array[SkillDefinition] = _character.get_skills()
	if slot_index < skills.size():
		return skills[slot_index]
	return null


func trigger_skill_long_press(slot_index: int) -> bool:
	_cancel_long_press()
	if _character == null or resolve_skill_definition(slot_index) == null:
		return false
	_suppressed_press_slot = slot_index
	_play_long_press_feedback()
	skill_slot_info_requested.emit(_character, slot_index)
	return true


func _on_skill_button_pressed(slot_index: int) -> void:
	_cancel_long_press()
	if _suppressed_press_slot == slot_index:
		_suppressed_press_slot = -1
		return
	_suppressed_press_slot = -1
	if _character != null:
		skill_slot_pressed.emit(_character, slot_index)


func _on_skill_button_down(slot_index: int) -> void:
	_suppressed_press_slot = -1
	_cancel_long_press()
	if _character == null or resolve_skill_definition(slot_index) == null:
		return
	var btn: Button = get_skill_button(slot_index)
	_long_press_slot = slot_index
	_long_press_origin = btn.get_local_mouse_position() if btn != null else Vector2.ZERO
	if _long_press_timer != null:
		_long_press_timer.start(maxf(0.01, long_press_duration_sec))


func _on_skill_button_up(slot_index: int) -> void:
	if _long_press_slot == slot_index:
		_cancel_long_press()


func _on_skill_button_gui_input(event: InputEvent, slot_index: int) -> void:
	if _long_press_slot != slot_index or _long_press_timer == null or _long_press_timer.is_stopped():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			_long_press_origin = mb.position
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			_long_press_origin = touch.position
		return
	var pos: Vector2 = Vector2.ZERO
	var has_pos: bool = false
	if event is InputEventMouseMotion:
		pos = (event as InputEventMouseMotion).position
		has_pos = true
	elif event is InputEventScreenDrag:
		pos = (event as InputEventScreenDrag).position
		has_pos = true
	if has_pos and pos.distance_to(_long_press_origin) > LONG_PRESS_DRAG_CANCEL_PX:
		_cancel_long_press()


func _on_long_press_timeout() -> void:
	var slot_index: int = _long_press_slot
	_long_press_slot = -1
	if slot_index >= 0:
		trigger_skill_long_press(slot_index)


func _cancel_long_press() -> void:
	_long_press_slot = -1
	if _long_press_timer != null and not _long_press_timer.is_stopped():
		_long_press_timer.stop()


func _play_long_press_feedback() -> void:
	if is_inside_tree():
		var audio: AudioManager = get_node_or_null("/root/Audio") as AudioManager
		if audio != null:
			audio.play_ui("ui_click")
	var haptics: HapticsService = (get_node_or_null("/root/Haptics") as HapticsService) if is_inside_tree() else null
	if haptics == null:
		haptics = HapticsService.instance
	if haptics != null:
		haptics.trigger(HapticsService.Preset.MEDIUM)


func _apply_data() -> void:
	if not is_node_ready():
		return

	var has_char: bool = _character != null
	modulate = Color.WHITE if has_char else Color(0.85, 0.88, 0.95, 0.50)
	_portrait_button.disabled = not has_char
	_card_click_button.disabled = not has_char
	_status_click_button.disabled = not has_char
	_character_visuals.auto_play = false

	if has_char:
		_character_visuals.visible = true
		_character_visuals.init(_character)
		_character_visuals.set_animation_frame(0)
		_name_label.text = _character.display_name
		_class_crest_icon.texture = _resolve_crest_texture(_character)
		_class_crest_icon.visible = (_class_crest_icon.texture != null)
		var r_color: Color = RarityColorMapper.map(_character.rarity, 1.0)
		var p_style: StyleBoxFlat = StyleBoxFlat.new()
		p_style.bg_color = Color(0.10, 0.11, 0.16, 1.0).lerp(r_color, 0.14)
		p_style.border_color = r_color
		p_style.border_width_left = 2
		p_style.border_width_top = 2
		p_style.border_width_right = 2
		p_style.border_width_bottom = 2
		p_style.set_corner_radius_all(8)
		_portrait_bg.add_theme_stylebox_override(&"panel", p_style)
	else:
		_character_visuals.init(null)
		_character_visuals.visible = false
		_name_label.text = ""
		_class_crest_icon.texture = null
		_class_crest_icon.visible = false
		var empty_style: StyleBoxFlat = StyleBoxFlat.new()
		empty_style.bg_color = Color(0.10, 0.11, 0.16, 1.0)
		empty_style.border_color = Color(0.45, 0.48, 0.62, 1.0)
		empty_style.border_width_left = 2
		empty_style.border_width_top = 2
		empty_style.border_width_right = 2
		empty_style.border_width_bottom = 2
		empty_style.set_corner_radius_all(8)
		_portrait_bg.add_theme_stylebox_override(&"panel", empty_style)

	_update_vitals_ui(true)
	_update_action_gauge_ui()
	_update_status_ui()
	_update_skills_ui()
	_update_active_turn_highlight_ui()


func _update_active_turn_highlight_ui() -> void:
	if not is_node_ready() or _card_frame == null:
		return
	if _active_turn_highlighted and _character != null:
		var highlight_style: StyleBoxFlat = StyleBoxFlat.new()
		highlight_style.bg_color = Color(0.18, 0.16, 0.12, 0.98)
		highlight_style.border_color = Color(0.98, 0.84, 0.36, 1.0)
		highlight_style.set_border_width_all(ACTIVE_TURN_BORDER_WIDTH)
		highlight_style.set_corner_radius_all(ACTIVE_TURN_CORNER_RADIUS)
		_card_frame.add_theme_stylebox_override(&"panel", highlight_style)
	elif _default_card_frame_style != null:
		_card_frame.add_theme_stylebox_override(&"panel", _default_card_frame_style)
	elif _card_frame.has_theme_stylebox_override(&"panel"):
		_card_frame.remove_theme_stylebox_override(&"panel")


func _resolve_crest_texture(character: Character) -> Texture2D:
	if character == null:
		return null
	if character.job != null:
		var tex: Texture2D = character.job.get_crest_icon_texture()
		if tex != null:
			return tex
	var crest_path: String = JobDefinition.get_crest_icon_path(character.base_class_id)
	if not crest_path.is_empty() and ResourceLoader.exists(crest_path):
		return ResourceLoader.load(crest_path) as Texture2D
	return null


func _update_vitals_ui(immediate_hp: bool = false) -> void:
	if not is_node_ready():
		return

	var cur_hp: int = 0
	var max_hp: int = 1
	var cur_mana: int = 0
	var max_mana: int = 1

	if _character != null:
		var total_stats: StatGroup = _character.get_total_stats()
		var hp_stat: Stat = total_stats.get_by_type(StatEnums.Type.MAX_HEALTH) if total_stats != null else null
		var mana_stat: Stat = total_stats.get_by_type(StatEnums.Type.MAX_MANA) if total_stats != null else null
		var stat_hp: int = maxi(1, hp_stat.get_value() if hp_stat != null else 100)
		var stat_mana: int = maxi(1, mana_stat.get_value() if mana_stat != null else 50)
		max_hp = _hp_max if _has_hp_override else stat_hp
		cur_hp = _hp_current if _has_hp_override else max_hp
		max_mana = _mana_max if _has_mana_override else stat_mana
		cur_mana = _mana_current if _has_mana_override else max_mana

	_mana_bar.max_value = float(max_mana)
	_mana_bar.value = float(cur_mana)
	_mana_label.text = "%d/%d" % [cur_mana, max_mana] if _character != null else ""

	if immediate_hp:
		_hp_bar.set_value_immediate(float(cur_hp), float(max_hp))
	else:
		_hp_bar.set_combat_value(float(cur_hp), float(max_hp))
	_hp_bar.set_shield_value(float(_shield_current))
	if _character != null:
		_hp_label.text = ("%d/%d (+%d)" % [cur_hp, max_hp, _shield_current]) if _shield_current > 0 else ("%d/%d" % [cur_hp, max_hp])
	else:
		_hp_label.text = ""


func _update_action_gauge_ui() -> void:
	if not is_node_ready() or _action_gauge_bar == null:
		return
	_action_gauge_bar.max_value = _action_gauge_max
	_action_gauge_bar.value = _action_gauge_current if _character != null else 0.0


func _update_status_ui() -> void:
	if not is_node_ready():
		return

	var total_effects: int = _status_effects.size()
	for i: int in range(_status_slots.size()):
		var slot: PanelContainer = _status_slots[i]
		if i >= total_effects:
			slot.visible = false
			continue

		var effect: Dictionary = _status_effects[i]
		var is_debuff: bool = _is_effect_debuff(effect)
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = DEBUFF_SLOT_BG if is_debuff else BUFF_SLOT_BG
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = DEBUFF_SLOT_BORDER if is_debuff else BUFF_SLOT_BORDER
		style.content_margin_left = 2
		style.content_margin_top = 2
		style.content_margin_right = 2
		style.content_margin_bottom = 2
		style.set_corner_radius_all(3)
		slot.add_theme_stylebox_override("panel", style)

		var icon_rect: TextureRect = slot.get_node_or_null("Icon") as TextureRect
		var fallback_dot: ColorRect = slot.get_node_or_null("FallbackDot") as ColorRect
		var tex: Texture2D = _resolve_texture(effect.get("icon", null), str(effect.get("icon_path", "")))
		if icon_rect != null:
			icon_rect.texture = tex
			icon_rect.visible = (tex != null)
		if fallback_dot != null:
			fallback_dot.color = DEBUFF_SLOT_BORDER if is_debuff else BUFF_SLOT_BORDER
			fallback_dot.visible = (tex == null)

		slot.visible = true

	var overflow: int = total_effects - MAX_VISIBLE_STATUS_ICONS
	if overflow > 0:
		_status_overflow_label.text = "+%d" % overflow
		_status_overflow_label.visible = true
	else:
		_status_overflow_label.text = ""
		_status_overflow_label.visible = false


func _update_skills_ui() -> void:
	if not is_node_ready():
		return

	var has_char: bool = _character != null
	for i: int in range(_skill_slots_nodes.size()):
		var slot_node: PanelContainer = _skill_slots_nodes[i]
		var slot_data: Dictionary = _skill_slots_data[i] if i < _skill_slots_data.size() else {}

		var icon_rect: TextureRect = slot_node.get_node_or_null("SlotContent/SkillIcon") as TextureRect
		var empty_label: Label = slot_node.get_node_or_null("SlotContent/EmptyLabel") as Label
		var cd_overlay: ColorRect = slot_node.get_node_or_null("SlotContent/CooldownOverlay") as ColorRect
		var cd_label: Label = slot_node.get_node_or_null("SlotContent/CooldownLabel") as Label
		var reserved_highlight: Panel = slot_node.get_node_or_null("SlotContent/ReservedHighlight") as Panel
		var reserved_banner: PanelContainer = slot_node.get_node_or_null("SlotContent/ReservedBanner") as PanelContainer
		var reserved_label: Label = slot_node.get_node_or_null("SlotContent/ReservedBanner/ReservedLabel") as Label
		var click_button: Button = slot_node.get_node_or_null("SlotContent/ClickButton") as Button

		var tex: Texture2D = _resolve_texture(slot_data.get("icon", null), str(slot_data.get("icon_path", "")))
		var cooldown: int = maxi(0, int(slot_data.get("cooldown", 0)))
		var is_reserved: bool = bool(slot_data.get("reserved", false))
		var has_content: bool = has_char and (tex != null or not slot_data.is_empty())

		if icon_rect != null:
			icon_rect.texture = tex
			icon_rect.visible = has_char and (tex != null)
		if empty_label != null:
			empty_label.visible = not (has_char and tex != null)

		var show_cd: bool = has_char and cooldown > 0
		if cd_overlay != null:
			cd_overlay.visible = show_cd
		if cd_label != null:
			cd_label.text = str(cooldown) if show_cd else ""
			cd_label.visible = show_cd

		var show_reserved: bool = has_char and is_reserved
		if reserved_highlight != null:
			reserved_highlight.visible = show_reserved
		if reserved_banner != null:
			reserved_banner.visible = show_reserved
		if reserved_label != null:
			reserved_label.text = tr("SKILL_RESERVED")

		if click_button != null:
			var explicitly_disabled: bool = bool(slot_data.get("disabled", false))
			click_button.disabled = (not has_char) or explicitly_disabled or slot_data.is_empty()
			var name_key: String = str(slot_data.get("name_key", ""))
			click_button.tooltip_text = tr(name_key) if not name_key.is_empty() else str(slot_data.get("name", ""))
			if has_content and click_button.tooltip_text.is_empty():
				click_button.tooltip_text = ""


func _is_effect_debuff(effect: Dictionary) -> bool:
	if effect.has("is_debuff"):
		return bool(effect.get("is_debuff", false))
	return str(effect.get("type", "buff")).to_lower() == "debuff"


func _resolve_texture(raw_tex: Variant, path: String) -> Texture2D:
	if raw_tex is Texture2D:
		return raw_tex as Texture2D
	if not path.is_empty() and ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null


func _build_default_skill_slots(character: Character) -> Array[Dictionary]:
	var slots: Array[Dictionary] = [{}, {}, {}]
	if character == null:
		return slots
	var skills: Array[SkillDefinition] = character.get_skills()
	for i: int in range(mini(SKILL_SLOT_COUNT, skills.size())):
		var skill: SkillDefinition = skills[i]
		if skill != null:
			slots[i] = skill.to_card_slot_dict()
	return slots
