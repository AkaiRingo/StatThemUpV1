class_name VfxSheetLoader
extends RefCounted

## Loads pixelfx PNG + JSON sprite sheets into cached VfxDefinition resources.

const DEFAULT_VFX_DIR: String = "res://assets/vfx"

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func load_by_name(
	effect_name: String,
	base_dir: String = DEFAULT_VFX_DIR,
	use_cache: bool = true
) -> VfxDefinition:
	if effect_name.is_empty():
		push_error("VfxSheetLoader.load_by_name: effect_name must not be empty.")
		return null
	var json_path: String = base_dir.path_join("%s.json" % effect_name)
	return load_from_json(json_path, null, use_cache)


static func load_from_json(
	json_path: String,
	texture_override: Texture2D = null,
	use_cache: bool = true
) -> VfxDefinition:
	if json_path.is_empty() or not FileAccess.file_exists(json_path):
		push_error("VfxSheetLoader: JSON sheet not found at '%s'." % json_path)
		return null

	if use_cache and texture_override == null and _cache.has(json_path):
		return _cache[json_path] as VfxDefinition

	var raw_text: String = FileAccess.get_file_as_string(json_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("VfxSheetLoader: Failed to parse JSON object in '%s'." % json_path)
		return null

	var root: Dictionary = parsed as Dictionary
	var raw_frames_var: Variant = root.get("frames", null)
	if not (raw_frames_var is Array) or (raw_frames_var as Array).is_empty():
		push_error("VfxSheetLoader: Missing or empty 'frames' array in '%s'." % json_path)
		return null
	var raw_frames: Array = raw_frames_var as Array

	var meta_var: Variant = root.get("meta", {})
	var meta: Dictionary = (meta_var as Dictionary) if (meta_var is Dictionary) else {}

	var tex: Texture2D = texture_override
	if tex == null:
		var image_name: String = str(meta.get("image", ""))
		if image_name.is_empty():
			image_name = "%s.png" % json_path.get_file().get_basename()
		var tex_path: String = json_path.get_base_dir().path_join(image_name)
		var loaded_res: Resource = ResourceLoader.load(tex_path)
		if loaded_res is Texture2D:
			tex = loaded_res as Texture2D
		if tex == null:
			push_error("VfxSheetLoader: Failed to load sheet texture '%s'." % tex_path)
			return null

	var pfx_var: Variant = meta.get("pixelfx", {})
	var pfx: Dictionary = (pfx_var as Dictionary) if (pfx_var is Dictionary) else {}

	var fps: float = maxf(1.0, float(pfx.get("fps", 24.0)))
	var loop: bool = bool(pfx.get("loop", false))
	var anim_name: StringName = _resolve_animation_name(meta, json_path)

	var sprite_frames: SpriteFrames = SpriteFrames.new()
	if sprite_frames.has_animation(&"default") and anim_name != &"default":
		sprite_frames.remove_animation(&"default")
	if not sprite_frames.has_animation(anim_name):
		sprite_frames.add_animation(anim_name)
	sprite_frames.set_animation_speed(anim_name, fps)
	sprite_frames.set_animation_loop(anim_name, loop)

	var base_frame_ms: float = 1000.0 / fps
	var inferred_frame_size: Vector2i = Vector2i.ZERO
	for frame_item: Variant in raw_frames:
		if not (frame_item is Dictionary):
			continue
		var frame_dict: Dictionary = frame_item as Dictionary
		var rect_var: Variant = frame_dict.get("frame", null)
		if not (rect_var is Dictionary):
			continue
		var rect_dict: Dictionary = rect_var as Dictionary
		var rx: float = float(rect_dict.get("x", 0.0))
		var ry: float = float(rect_dict.get("y", 0.0))
		var rw: float = float(rect_dict.get("w", 0.0))
		var rh: float = float(rect_dict.get("h", 0.0))
		if rw <= 0.0 or rh <= 0.0:
			continue
		if inferred_frame_size == Vector2i.ZERO:
			inferred_frame_size = Vector2i(int(round(rw)), int(round(rh)))

		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(rx, ry, rw, rh)

		var dur_ms: float = float(frame_dict.get("duration", base_frame_ms))
		var rel_dur: float = maxf(0.01, dur_ms / base_frame_ms)
		sprite_frames.add_frame(anim_name, atlas, rel_dur)

	var frame_count: int = sprite_frames.get_frame_count(anim_name)
	if frame_count == 0:
		push_error("VfxSheetLoader: No valid frames decoded from '%s'." % json_path)
		return null

	var frame_size: Vector2i = _parse_vector2i(pfx.get("frameSize", null), inferred_frame_size)
	var default_pivot: Vector2 = Vector2(frame_size) * 0.5
	var pivot: Vector2 = _parse_vector2(pfx.get("pivot", null), default_pivot)

	var def: VfxDefinition = VfxDefinition.new()
	def.id = str(pfx.get("id", ""))
	def.effect_name = json_path.get_file().get_basename()
	def.animation_name = anim_name
	def.sprite_frames = sprite_frames
	def.fps = fps
	def.loop = loop
	def.frame_count = frame_count
	def.frame_size = frame_size
	def.pivot = pivot
	_populate_act_hits(pfx, def)

	if use_cache and texture_override == null:
		_cache[json_path] = def
	return def


static func _resolve_animation_name(meta: Dictionary, json_path: String) -> StringName:
	var tags_var: Variant = meta.get("frameTags", null)
	if tags_var is Array and not (tags_var as Array).is_empty():
		var first_tag: Variant = (tags_var as Array)[0]
		if first_tag is Dictionary:
			var tag_name: String = str((first_tag as Dictionary).get("name", "")).strip_edges()
			if not tag_name.is_empty():
				return StringName(tag_name)
	var base: String = json_path.get_file().get_basename()
	if not base.is_empty():
		return StringName(base)
	return &"default"


static func _parse_vector2i(raw: Variant, fallback: Vector2i) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		var arr: Array = raw as Array
		return Vector2i(int(arr[0]), int(arr[1]))
	return fallback


static func _parse_vector2(raw: Variant, fallback: Vector2) -> Vector2:
	if raw is Array and (raw as Array).size() >= 2:
		var arr: Array = raw as Array
		return Vector2(float(arr[0]), float(arr[1]))
	return fallback


static func _populate_act_hits(pfx: Dictionary, def: VfxDefinition) -> void:
	var act_var: Variant = pfx.get("act", null)
	if not (act_var is Dictionary):
		return
	var act_dict: Dictionary = act_var as Dictionary
	var hits_var: Variant = act_dict.get("hits", null)
	if not (hits_var is Array):
		return
	for hit_var: Variant in (hits_var as Array):
		if not (hit_var is Dictionary):
			continue
		var hit_dict: Dictionary = hit_var as Dictionary
		def.hit_times.append(maxf(0.0, float(hit_dict.get("t", 0.0))))
		var freeze_val: float = float(hit_dict.get("freeze", hit_dict.get("stop", 0.0)))
		def.freeze_times.append(maxf(0.0, freeze_val))
