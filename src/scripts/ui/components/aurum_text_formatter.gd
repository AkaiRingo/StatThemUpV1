class_name AurumTextFormatter
extends RefCounted

## Utility for rendering inline Aurum coin icons next to "Aurum" mentions inside RichTextLabel BBCode.

const AURUM_ICON_PATH: String = "res://assets/icons/icon_reward_aurum.png"
const AURUM_ICON_TEXTURE: Texture2D = preload("res://assets/icons/icon_reward_aurum.png")
const AURUM_COLOR: Color = Color(0.98, 0.84, 0.38, 1.0)
const DEFAULT_ICON_SIZE: int = 32

static var _aurum_regex: RegEx = null


static func _get_aurum_regex() -> RegEx:
	if _aurum_regex == null:
		_aurum_regex = RegEx.create_from_string("\\b(Aurums?)\\b")
	return _aurum_regex


static func contains_aurum(plain_text: String) -> bool:
	if plain_text.is_empty():
		return false
	var regex: RegEx = _get_aurum_regex()
	return regex != null and regex.search(plain_text) != null


static func format_bbcode(plain_text: String, icon_size: int = DEFAULT_ICON_SIZE) -> String:
	if plain_text.is_empty():
		return ""
	var escaped: String = plain_text.replace("[", "[lb]")
	var regex: RegEx = _get_aurum_regex()
	if regex == null:
		return escaped
	var matches: Array[RegExMatch] = regex.search_all(escaped)
	if matches.is_empty():
		return escaped
	var safe_size: int = maxi(8, icon_size)
	var icon_bbcode: String = "[img width=%d height=%d valign=center]%s[/img]" % [
		safe_size,
		safe_size,
		AURUM_ICON_PATH,
	]
	var out: String = ""
	var last_end: int = 0
	for m: RegExMatch in matches:
		var start_pos: int = m.get_start()
		var end_pos: int = m.get_end()
		if start_pos > last_end:
			out += escaped.substr(last_end, start_pos - last_end)
		out += "%s %s" % [icon_bbcode, m.get_string(1)]
		last_end = end_pos
	if last_end < escaped.length():
		out += escaped.substr(last_end)
	return out


static func create_rich_text_label(
	node_name: String,
	font_color: Color = Color.WHITE,
	font_size: int = 48,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> RichTextLabel:
	var rtl: RichTextLabel = RichTextLabel.new()
	rtl.name = node_name
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.horizontal_alignment = alignment
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.add_theme_font_size_override(&"normal_font_size", font_size)
	rtl.add_theme_color_override(&"default_color", font_color)
	return rtl


static func apply_to_rich_text(
	rtl: RichTextLabel,
	plain_text: String,
	icon_size: int = DEFAULT_ICON_SIZE
) -> void:
	if rtl == null:
		return
	rtl.bbcode_enabled = true
	rtl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rtl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	rtl.text = format_bbcode(plain_text, icon_size)
