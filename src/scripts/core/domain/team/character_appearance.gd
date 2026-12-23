class_name CharacterAppearance
extends Resource

## Stores customizable character appearance (skin tone, hairstyle, hair color) with curated 3-color ramps.
## Inherits Resource.changed signal for live updates.

enum SkinTone {
	FAIR = 0,
	WARM = 1,
	TAN = 2,
	BRONZE = 3,
	DEEP = 4,
}

enum HairStyle {
	NONE = 0,
	SHORT = 1,
	LONG = 2,
	SPIKY = 3,
	BOB = 4,
}

enum HairColor {
	BLONDE = 0,
	BROWN = 1,
	BLACK = 2,
}

const _SKIN_RAMPS: Dictionary = {
	SkinTone.FAIR: {
		"highlight": Color("#fce5c5"),
		"light": Color("#fad5a8"),
		"mid": Color("#eaae8a"),
		"dark": Color("#c78263"),
	},
	SkinTone.WARM: {
		"highlight": Color("#fae0be"),
		"light": Color("#f6c596"),
		"mid": Color("#d99364"),
		"dark": Color("#a8623d"),
	},
	SkinTone.TAN: {
		"highlight": Color("#ecc094"),
		"light": Color("#e0a675"),
		"mid": Color("#bd7b4d"),
		"dark": Color("#8f532f"),
	},
	SkinTone.BRONZE: {
		"highlight": Color("#d1996e"),
		"light": Color("#be7e52"),
		"mid": Color("#965b36"),
		"dark": Color("#6e3c22"),
	},
	SkinTone.DEEP: {
		"highlight": Color("#a36d4b"),
		"light": Color("#8a5436"),
		"mid": Color("#683a22"),
		"dark": Color("#482414"),
	},
}

const _HAIR_RAMPS: Dictionary = {
	HairColor.BLONDE: {
		"highlight": Color("#f9e5b3"),
		"light": Color("#f0c26d"),
		"mid": Color("#d6964e"),
		"dark": Color("#bf8344"),
		"outline": Color("#a46a2b"),
	},
	HairColor.BROWN: {
		"highlight": Color("#d6a276"),
		"light": Color("#b5794d"),
		"mid": Color("#7d4930"),
		"dark": Color("#573021"),
		"outline": Color("#3b2016"),
	},
	HairColor.BLACK: {
		"highlight": Color("#6e7288"),
		"light": Color("#4b4d5e"),
		"mid": Color("#2d2e3b"),
		"dark": Color("#1b1b26"),
		"outline": Color("#12121a"),
	},
}

const HAIR_EQUIPMENT_TEXTURE_PATH: String = "res://assets/sprites/characters/chibi/hair_equipment.png"

const _HAIR_TEXTURE_PATHS: Dictionary = {
	HairStyle.SHORT: "res://assets/sprites/characters/chibi/hair_01.png",
	HairStyle.LONG: "res://assets/sprites/characters/chibi/hair_01.png",
	HairStyle.SPIKY: "res://assets/sprites/characters/chibi/hair_01.png",
	HairStyle.BOB: "res://assets/sprites/characters/chibi/hair_01.png",
}

var _skin_tone: SkinTone = SkinTone.FAIR
var _hair_style: HairStyle = HairStyle.SHORT
var _hair_color: HairColor = HairColor.BLONDE

@export var skin_tone: SkinTone:
	get:
		return _skin_tone
	set(value):
		if _skin_tone == value:
			return
		_skin_tone = value
		changed.emit()

@export var hair_style: HairStyle:
	get:
		return _hair_style
	set(value):
		if _hair_style == value:
			return
		_hair_style = value
		changed.emit()

@export var hair_color: HairColor:
	get:
		return _hair_color
	set(value):
		if _hair_color == value:
			return
		_hair_color = value
		changed.emit()


func _init(
	p_skin_tone: SkinTone = SkinTone.FAIR,
	p_hair_style: HairStyle = HairStyle.SHORT,
	p_hair_color: HairColor = HairColor.BLONDE
) -> void:
	_skin_tone = p_skin_tone
	_hair_style = p_hair_style
	_hair_color = p_hair_color


static func get_base_skin_ramp() -> Dictionary:
	return _SKIN_RAMPS[SkinTone.FAIR] as Dictionary


static func get_base_hair_ramp() -> Dictionary:
	return _HAIR_RAMPS[HairColor.BLONDE] as Dictionary


static func get_skin_ramp(tone: SkinTone) -> Dictionary:
	return _SKIN_RAMPS.get(tone, _SKIN_RAMPS[SkinTone.FAIR]) as Dictionary


static func get_hair_ramp(color: HairColor) -> Dictionary:
	return _HAIR_RAMPS.get(color, _HAIR_RAMPS[HairColor.BLONDE]) as Dictionary


static func get_hair_texture_path(style: HairStyle) -> String:
	return str(_HAIR_TEXTURE_PATHS.get(style, ""))


static func get_equipment_hair_texture_path(style: HairStyle) -> String:
	if style == HairStyle.NONE:
		return ""
	return HAIR_EQUIPMENT_TEXTURE_PATH


func to_dict() -> Dictionary:
	return {
		"skin_tone": int(_skin_tone),
		"hair_style": int(_hair_style),
		"hair_color": int(_hair_color),
	}


static func from_dict(dict: Dictionary) -> CharacterAppearance:
	if dict.is_empty():
		return CharacterAppearance.new()
	var s_tone: SkinTone = clampi(int(dict.get("skin_tone", int(SkinTone.FAIR))), 0, int(SkinTone.DEEP)) as SkinTone
	var h_style: HairStyle = clampi(int(dict.get("hair_style", int(HairStyle.SHORT))), 0, int(HairStyle.BOB)) as HairStyle
	var h_color: HairColor = clampi(int(dict.get("hair_color", int(HairColor.BLONDE))), 0, int(HairColor.BLACK)) as HairColor
	return CharacterAppearance.new(s_tone, h_style, h_color)


func clone_appearance() -> CharacterAppearance:
	return CharacterAppearance.new(_skin_tone, _hair_style, _hair_color)
