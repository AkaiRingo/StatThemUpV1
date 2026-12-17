class_name Character
extends RefCounted

## Hero domain entity holding identity, appearance, job/class stats, equipment, and progression.

signal visuals_changed()
signal changed()

const DEFAULT_SPRITE_PATH: String = "res://assets/sprites/hero_knight.png"

var id: String = ""
var display_name: String = ""
var sprite_path: String = DEFAULT_SPRITE_PATH
var base_class_id: String = ClassVisualProfile.DEFAULT_CLASS_ID
var job: Job = null
var base_stats: StatGroup = null
var appearance: CharacterAppearance = null
var equipment_group: EquipmentGroup = null
var progression: ProgressionComponent = null

var _total_stats: StatGroup = null
var _spent_stats: Dictionary = {}


func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_experience: int = 0,
	p_sprite_path: String = DEFAULT_SPRITE_PATH,
	p_available_stat_points: int = -1,
	p_base_class_id: String = "",
	p_appearance: CharacterAppearance = null,
	p_equipment_group: EquipmentGroup = null,
	p_spent_stats: Dictionary = {}
) -> void:
	id = p_id if not p_id.is_empty() else GameConfig.generate_id()
	display_name = p_display_name
	sprite_path = p_sprite_path if not p_sprite_path.is_empty() else DEFAULT_SPRITE_PATH
	if not p_base_class_id.is_empty():
		base_class_id = ClassVisualProfile.normalize_class_id(p_base_class_id)
	else:
		base_class_id = ClassVisualProfile.infer_class_from_legacy_sprite(sprite_path)
	job = Job.new(JobDefinition.get_for_class_id(base_class_id))
	base_stats = _create_default_base_stats()
	appearance = p_appearance if p_appearance != null else CharacterAppearance.new()
	equipment_group = p_equipment_group if p_equipment_group != null else EquipmentGroup.new()
	progression = ProgressionComponent.new(p_experience, p_available_stat_points)

	for raw_key: Variant in p_spent_stats.keys():
		var s_type: StatEnums.Type = int(raw_key) as StatEnums.Type
		var amt: int = maxi(0, int(p_spent_stats[raw_key]))
		if amt > 0 and StatEnums.get_category(s_type) == StatEnums.Category.PRIMARY:
			_spent_stats[s_type] = amt
			var stat_obj: Stat = base_stats.get_by_type(s_type)
			if stat_obj != null:
				stat_obj.add(amt, StatEnums.ModifierCategory.STAT_SPENDING)

	_connect_visual_signals()
	_connect_progression_signals()


func set_appearance(new_appearance: CharacterAppearance) -> void:
	_disconnect_appearance_signal()
	appearance = new_appearance if new_appearance != null else CharacterAppearance.new()
	_connect_appearance_signal()
	visuals_changed.emit()
	changed.emit()


func set_equipment_group(new_group: EquipmentGroup) -> void:
	_disconnect_equipment_signal()
	equipment_group = new_group if new_group != null else EquipmentGroup.new()
	_connect_equipment_signal()
	if _total_stats != null:
		_initialize_total_stats()
	visuals_changed.emit()
	changed.emit()


func get_total_stats() -> StatGroup:
	if _total_stats != null:
		return _total_stats
	_total_stats = StatGroup.new(StatEnums.ModifierCategory.GENERIC)
	_initialize_total_stats()
	return _total_stats


func get_skills() -> Array[SkillDefinition]:
	if job != null:
		return job.get_skills()
	return SkillDefinition.get_skills_for_class(base_class_id)


func spend_stat_point(stat_type: StatEnums.Type, amount: int = 1) -> bool:
	if amount <= 0 or StatEnums.get_category(stat_type) != StatEnums.Category.PRIMARY:
		return false
	var target_stat: Stat = base_stats.get_by_type(stat_type)
	if target_stat == null:
		return false
	if not progression.try_spend_stat_point(amount):
		return false
	target_stat.add(amount, StatEnums.ModifierCategory.STAT_SPENDING)
	_spent_stats[stat_type] = int(_spent_stats.get(stat_type, 0)) + amount
	changed.emit()
	return true


func get_spent_stats() -> Dictionary:
	return _spent_stats.duplicate()


func get_sprite_texture() -> Texture2D:
	if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
		return ResourceLoader.load(sprite_path) as Texture2D
	if ResourceLoader.exists(DEFAULT_SPRITE_PATH):
		return ResourceLoader.load(DEFAULT_SPRITE_PATH) as Texture2D
	return null


func _create_default_base_stats() -> StatGroup:
	return StatGroup.new(StatEnums.ModifierCategory.BASE, {
		StatEnums.Type.MAX_HEALTH: 50,
		StatEnums.Type.MAX_MANA: 20,
		StatEnums.Type.P_DAMAGE: 5,
		StatEnums.Type.P_DEFENSE: 3,
		StatEnums.Type.M_DEFENSE: 3,
		StatEnums.Type.STRENGTH: 5,
		StatEnums.Type.ENDURANCE: 5,
		StatEnums.Type.INTELLIGENCE: 5,
		StatEnums.Type.WISDOM: 5,
		StatEnums.Type.DEXTERITY: 5,
		StatEnums.Type.CRIT_CHANCE: 5,
		StatEnums.Type.CRIT_DAMAGE: 150,
		StatEnums.Type.ATTACK_SPEED: 10,
		StatEnums.Type.INITIATIVE: 10,
	})


func _initialize_total_stats() -> void:
	if _total_stats == null:
		return
	_total_stats.reset()
	if job != null and job.definition != null and job.definition.scaling != null:
		job.definition.scaling.register_bindings(_total_stats)
	_total_stats.add_stat_group(base_stats, StatEnums.ModifierCategory.BASE)
	if job != null:
		_total_stats.add_stat_group(job.get_total_stats(), StatEnums.ModifierCategory.JOB)
	if equipment_group != null:
		_total_stats.add_stat_group(equipment_group.get_total_stats(), StatEnums.ModifierCategory.EQUIPMENT)


func _connect_visual_signals() -> void:
	_connect_appearance_signal()
	_connect_equipment_signal()


func _connect_appearance_signal() -> void:
	if appearance != null and not appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.connect(_on_visuals_source_changed)


func _disconnect_appearance_signal() -> void:
	if appearance != null and appearance.changed.is_connected(_on_visuals_source_changed):
		appearance.changed.disconnect(_on_visuals_source_changed)


func _connect_equipment_signal() -> void:
	if equipment_group != null and not equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.connect(_on_visuals_source_changed)


func _disconnect_equipment_signal() -> void:
	if equipment_group != null and equipment_group.changed.is_connected(_on_visuals_source_changed):
		equipment_group.changed.disconnect(_on_visuals_source_changed)


func _connect_progression_signals() -> void:
	if progression != null:
		if not progression.exp_changed.is_connected(_on_progression_changed):
			progression.exp_changed.connect(_on_progression_changed)
		if not progression.stat_points_changed.is_connected(_on_progression_changed):
			progression.stat_points_changed.connect(_on_progression_changed)


func _on_visuals_source_changed() -> void:
	visuals_changed.emit()
	changed.emit()


func _on_progression_changed() -> void:
	changed.emit()
