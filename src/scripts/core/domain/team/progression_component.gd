class_name ProgressionComponent
extends RefCounted

## Tracks character experience, level progression, and allocatable stat points.

signal exp_changed()
signal level_up()
signal stat_points_changed()

var _experience: int = 0
var available_stat_points: int = 0

var level: int:
	get:
		return ExpTable.get_level(_experience)

var experience: int:
	get:
		return _experience
	set(value):
		var old_level: int = level
		_experience = maxi(0, value)
		var new_level: int = level
		if new_level > old_level:
			var levels_gained: int = new_level - old_level
			available_stat_points += levels_gained * GameConfig.CHARACTER_STATS_PER_LEVEL
			level_up.emit()
			stat_points_changed.emit()
		exp_changed.emit()

var current_level_min_xp: int:
	get:
		return ExpTable.get_xp_for_level(level)

var next_level_max_xp: int:
	get:
		return ExpTable.get_xp_for_level(level + 1)

var level_progress_percentage: float:
	get:
		var min_xp: int = current_level_min_xp
		var span: int = next_level_max_xp - min_xp
		if span <= 0:
			return 1.0
		return float(_experience - min_xp) / float(span)


func _init(p_experience: int = 0, p_available_stat_points: int = -1) -> void:
	_experience = maxi(0, p_experience)
	if p_available_stat_points >= 0:
		available_stat_points = p_available_stat_points
	else:
		available_stat_points = maxi(0, (ExpTable.get_level(_experience) - 1) * GameConfig.CHARACTER_STATS_PER_LEVEL)


func add_experience(amount: int) -> void:
	if amount <= 0:
		return
	experience = _experience + amount


func try_spend_stat_point(amount: int = 1) -> bool:
	if amount <= 0 or available_stat_points < amount:
		return false
	available_stat_points -= amount
	stat_points_changed.emit()
	return true
