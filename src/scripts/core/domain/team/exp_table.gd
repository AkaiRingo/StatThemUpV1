class_name ExpTable
extends RefCounted

## Experience-to-level curve lookup mirroring the C# reference formula.

const BASE_XP: int = 100
const EXPONENT: float = 1.9
const MAX_LEVEL: int = 999


static func get_xp_for_level(level: int) -> int:
	if level <= 1:
		return 0
	var clamped_level: int = mini(level, MAX_LEVEL)
	return int(BASE_XP * pow(float(clamped_level - 1), EXPONENT))


static func get_level(exp: int) -> int:
	if exp <= 0:
		return 1
	var lvl: int = 1
	while lvl < MAX_LEVEL and get_xp_for_level(lvl + 1) <= exp:
		lvl += 1
	return lvl
