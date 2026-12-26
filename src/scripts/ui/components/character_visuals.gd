class_name CharacterVisuals
extends Control

## Modular hybrid pixel-art paper-doll renderer stacking base body, appearance, class outfit, and equipment layers.

const PALETTE_SWAP_SHADER: Shader = preload("res://assets/shaders/pixel_palette_swap.gdshader")
const UNIT_ARENA_LIGHTING_SHADER: Shader = preload("res://assets/shaders/unit_arena_lighting.gdshader")

@export var animation_state: CharacterRigData.AnimState = CharacterRigData.AnimState.IDLE
@export var auto_play: bool = true

@onready var _main_hand_layer: TextureRect = %MainHandLayer
@onready var _body_outline_layer: TextureRect = %BodyOutlineLayer
@onready var _body_layer: TextureRect = %BodyLayer
@onready var _body_eyes_layer: TextureRect = %BodyEyesLayer
@onready var _body_cloth_layer: TextureRect = %BodyClothLayer
@onready var _hair_layer: TextureRect = %HairLayer
@onready var _legs_layer: TextureRect = %LegsLayer
@onready var _hands_layer: TextureRect = %HandsLayer
@onready var _chest_layer: TextureRect = %ChestLayer
@onready var _head_layer: TextureRect = %HeadLayer
@onready var _off_hand_layer: TextureRect = %OffHandLayer

var _character: Character = null
var _static_sprite_texture: Texture2D = null
var _layer_map: Dictionary = {}
var _body_material: ShaderMaterial = null
var _hair_material: ShaderMaterial = null
var _arena_layer_material: ShaderMaterial = null
var _arena_lighting_enabled: bool = false
var _arena_lighting_cfg: Dictionary = {}
var _arena_depth_mist_amount: float = 0.0
var _frames: Array[Dictionary] = []
var _frame_index: int = 0
var _elapsed: float = 0.0


func init(character: Character) -> void:
	_disconnect_character_signals()
	_static_sprite_texture = null
	_character = character
	_connect_character_signals()
	_apply_data()


func init_static_sprite(texture: Texture2D) -> void:
	_disconnect_character_signals()
	_character = null
	_static_sprite_texture = texture
	_apply_data()


func get_static_sprite_texture() -> Texture2D:
	return _static_sprite_texture


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func get_character() -> Character:
	return _character


func play_animation(anim: CharacterRigData.AnimState, reset_frame: bool = true) -> void:
	animation_state = anim
	_frames = CharacterRigData.get_animation_frames(anim)
	if reset_frame:
		_frame_index = 0
		_elapsed = 0.0
	elif not _frames.is_empty():
		_frame_index = posmod(_frame_index, _frames.size())
	_apply_current_frame()


func set_animation_frame(idx: int) -> void:
	if _frames.is_empty():
		_frames = CharacterRigData.get_animation_frames(animation_state)
	if _frames.is_empty():
		return
	_frame_index = posmod(idx, _frames.size())
	_elapsed = 0.0
	_apply_current_frame()


func set_phase_offset(seconds: float) -> void:
	if _frames.is_empty():
		_frames = CharacterRigData.get_animation_frames(animation_state)
	var total_duration: float = 0.0
	for frame: Dictionary in _frames:
		total_duration += maxf(0.01, float(frame.get("duration", 0.5)))
	if total_duration <= 0.0 or _frames.is_empty():
		return
	var wrapped: float = fposmod(maxf(0.0, seconds), total_duration)
	var resolved_idx: int = 0
	var remaining: float = wrapped
	for i: int in range(_frames.size()):
		var dur: float = maxf(0.01, float(_frames[i].get("duration", 0.5)))
		if remaining < dur:
			resolved_idx = i
			break
		remaining -= dur
	_frame_index = resolved_idx
	_elapsed = remaining
	_apply_current_frame()


func get_layer_texture(layer_id: String) -> Texture2D:
	var rect: TextureRect = _layer_map.get(layer_id, null) as TextureRect
	return rect.texture if rect != null else null


func get_layer_offset(layer_id: String) -> Vector2:
	var rect: TextureRect = _layer_map.get(layer_id, null) as TextureRect
	return rect.offset_transform_position if rect != null else Vector2.ZERO


func set_arena_lighting(enabled: bool, config: Dictionary = {}, depth_mist_amount: float = 0.0) -> void:
	_arena_lighting_enabled = enabled
	_arena_lighting_cfg = config.duplicate()
	_arena_depth_mist_amount = clampf(depth_mist_amount, 0.0, 0.5)
	_apply_arena_lighting()


func set_arena_depth_mist(depth_mist_amount: float) -> void:
	_arena_depth_mist_amount = clampf(depth_mist_amount, 0.0, 0.5)
	_apply_arena_lighting()


func is_arena_lighting_enabled() -> bool:
	return _arena_lighting_enabled


func _ready() -> void:
	_layer_map = {
		"main_hand": _main_hand_layer,
		"body_outline": _body_outline_layer,
		"body": _body_layer,
		"body_eyes": _body_eyes_layer,
		"body_cloth": _body_cloth_layer,
		"hair": _hair_layer,
		"legs": _legs_layer,
		"hands": _hands_layer,
		"chest": _chest_layer,
		"head": _head_layer,
		"off_hand": _off_hand_layer,
	}

	_body_material = ShaderMaterial.new()
	_body_material.shader = PALETTE_SWAP_SHADER
	_body_layer.material = _body_material

	_hair_material = ShaderMaterial.new()
	_hair_material.shader = PALETTE_SWAP_SHADER
	_hair_layer.material = _hair_material

	_frames = CharacterRigData.get_animation_frames(animation_state)
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_apply_arena_lighting()
	_apply_data()


func _exit_tree() -> void:
	_disconnect_character_signals()
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)


func _process(delta: float) -> void:
	if not auto_play or (_character == null and _static_sprite_texture == null) or _frames.size() <= 1:
		return
	var current_frame: Dictionary = _frames[_frame_index]
	var dur: float = maxf(0.01, float(current_frame.get("duration", 0.5)))
	_elapsed += delta
	if _elapsed < dur:
		return
	while _elapsed >= dur:
		_elapsed -= dur
		_frame_index = (_frame_index + 1) % _frames.size()
		dur = maxf(0.01, float(_frames[_frame_index].get("duration", 0.5)))
	_apply_current_frame()


func _apply_data() -> void:
	if not is_node_ready():
		return
	_frames = CharacterRigData.get_animation_frames(animation_state)
	if _frames.is_empty():
		_frame_index = 0
	else:
		_frame_index = posmod(_frame_index, _frames.size())
	_apply_current_frame()


func _apply_current_frame() -> void:
	if not is_node_ready():
		return
	var px_step: float = _compute_pixel_step()
	if _static_sprite_texture != null:
		var body_offset: Vector2i = Vector2i.ZERO
		if not _frames.is_empty():
			var frame: Dictionary = _frames[posmod(_frame_index, _frames.size())]
			var anchors: Variant = frame.get("anchors", {})
			if anchors is Dictionary:
				var raw_offset: Variant = (anchors as Dictionary).get("body", Vector2i.ZERO)
				if raw_offset is Vector2i:
					body_offset = raw_offset as Vector2i
		for raw_lid: Variant in _layer_map.keys():
			var lid: String = str(raw_lid)
			var layer_rect: TextureRect = _layer_map.get(lid, null) as TextureRect
			if layer_rect == null:
				continue
			if lid == "body":
				layer_rect.texture = _static_sprite_texture
				layer_rect.visible = true
				layer_rect.offset_transform_enabled = true
				layer_rect.offset_transform_position = Vector2(
					roundf(float(body_offset.x) * px_step),
					roundf(float(body_offset.y) * px_step)
				)
			else:
				layer_rect.texture = null
				layer_rect.visible = false
				layer_rect.offset_transform_position = Vector2.ZERO
		if _body_material != null:
			_body_material.set_shader_parameter(&"enabled", false)
		return
	var layers: Array[Dictionary] = CharacterVisualResolver.resolve_layers(_character, animation_state, _frame_index)

	for layer_spec: Dictionary in layers:
		var layer_id: String = str(layer_spec.get("id", ""))
		var rect: TextureRect = _layer_map.get(layer_id, null) as TextureRect
		if rect == null:
			continue
		var tex: Texture2D = layer_spec.get("texture", null) as Texture2D
		var offset: Vector2i = layer_spec.get("offset", Vector2i.ZERO) as Vector2i
		rect.texture = tex
		rect.visible = (tex != null)
		rect.offset_transform_enabled = true
		rect.offset_transform_position = Vector2(
			roundf(float(offset.x) * px_step),
			roundf(float(offset.y) * px_step)
		)

		if layer_id == "body":
			_apply_palette_material(_body_material, layer_spec)
		elif layer_id == "hair":
			_apply_palette_material(_hair_material, layer_spec)


func _compute_pixel_step() -> float:
	var canvas_min: float = minf(size.x, size.y)
	if canvas_min > 0.0:
		return canvas_min / float(CharacterRigData.CANVAS_NATIVE_SIZE)
	return 128.0 / float(CharacterRigData.CANVAS_NATIVE_SIZE)


func _apply_palette_material(mat: ShaderMaterial, layer_spec: Dictionary) -> void:
	if mat == null:
		return
	var palette_mode: String = str(layer_spec.get("palette_mode", "none"))
	if palette_mode == "none":
		mat.set_shader_parameter(&"enabled", false)
		return
	var src: Dictionary = layer_spec.get("src_ramp", {}) as Dictionary
	var dst: Dictionary = layer_spec.get("dst_ramp", {}) as Dictionary
	if src.is_empty() or dst.is_empty():
		mat.set_shader_parameter(&"enabled", false)
		return

	var has_highlight: bool = src.has("highlight") and dst.has("highlight")
	var has_outline: bool = src.has("outline") and dst.has("outline")

	var src_l: Color = src.get("light", Color.WHITE) as Color
	var src_m: Color = src.get("mid", Color.GRAY) as Color
	var src_d: Color = src.get("dark", Color.BLACK) as Color
	var dst_l: Color = dst.get("light", Color.WHITE) as Color
	var dst_m: Color = dst.get("mid", Color.GRAY) as Color
	var dst_d: Color = dst.get("dark", Color.BLACK) as Color

	var src_h: Color = src.get("highlight", src_l) as Color
	var dst_h: Color = dst.get("highlight", dst_l) as Color
	var src_o: Color = src.get("outline", src_d) as Color
	var dst_o: Color = dst.get("outline", dst_d) as Color

	mat.set_shader_parameter(&"use_luminance_ramp", true)
	mat.set_shader_parameter(&"has_highlight", has_highlight)
	mat.set_shader_parameter(&"has_outline", has_outline)
	mat.set_shader_parameter(&"src_highlight", src_h)
	mat.set_shader_parameter(&"src_light", src_l)
	mat.set_shader_parameter(&"src_mid", src_m)
	mat.set_shader_parameter(&"src_dark", src_d)
	mat.set_shader_parameter(&"src_outline", src_o)
	mat.set_shader_parameter(&"dst_highlight", dst_h)
	mat.set_shader_parameter(&"dst_light", dst_l)
	mat.set_shader_parameter(&"dst_mid", dst_m)
	mat.set_shader_parameter(&"dst_dark", dst_d)
	mat.set_shader_parameter(&"dst_outline", dst_o)

	var matches_base: bool = (
		src_l.is_equal_approx(dst_l)
		and src_m.is_equal_approx(dst_m)
		and src_d.is_equal_approx(dst_d)
		and (not has_highlight or src_h.is_equal_approx(dst_h))
		and (not has_outline or src_o.is_equal_approx(dst_o))
	)
	mat.set_shader_parameter(&"enabled", not matches_base)


func _apply_arena_lighting() -> void:
	if not is_node_ready():
		return
	var non_palette_ids: Array[String] = [
		"main_hand",
		"body_outline",
		"body_eyes",
		"body_cloth",
		"legs",
		"hands",
		"chest",
		"head",
		"off_hand",
	]
	if not _arena_lighting_enabled:
		if _body_material != null:
			_body_material.set_shader_parameter(&"arena_light_enabled", false)
		if _hair_material != null:
			_hair_material.set_shader_parameter(&"arena_light_enabled", false)
		if _arena_layer_material != null:
			_arena_layer_material.set_shader_parameter(&"arena_light_enabled", false)
		for lid: String in non_palette_ids:
			var rect: TextureRect = _layer_map.get(lid, null) as TextureRect
			if rect != null and rect.material != null:
				rect.material = null
		return

	if _arena_layer_material == null:
		_arena_layer_material = ShaderMaterial.new()
		_arena_layer_material.shader = UNIT_ARENA_LIGHTING_SHADER
	for lid: String in non_palette_ids:
		var rect: TextureRect = _layer_map.get(lid, null) as TextureRect
		if rect != null and rect.material != _arena_layer_material:
			rect.material = _arena_layer_material

	var amb_tint: Color = _arena_lighting_cfg.get("ambient_tint", Color(1.0, 1.0, 1.0, 1.0)) as Color
	var gs_tint: Color = _arena_lighting_cfg.get("ground_shadow_tint", Color(0.36, 0.50, 0.38, 1.0)) as Color
	var gs_strength: float = clampf(float(_arena_lighting_cfg.get("ground_shadow_strength", 0.52)), 0.0, 1.0)
	var sky_col: Color = _arena_lighting_cfg.get("sky_fill_color", Color(0.50, 0.78, 0.90, 1.0)) as Color
	var sky_strength: float = clampf(float(_arena_lighting_cfg.get("sky_fill_strength", 0.16)), 0.0, 0.5)
	var mist_col: Color = _arena_lighting_cfg.get("depth_mist_color", Color(0.18, 0.31, 0.34, 1.0)) as Color
	var mats: Array[ShaderMaterial] = [_body_material, _hair_material, _arena_layer_material]
	for mat: ShaderMaterial in mats:
		if mat == null:
			continue
		mat.set_shader_parameter(&"arena_light_enabled", true)
		mat.set_shader_parameter(&"arena_ambient_tint", amb_tint)
		mat.set_shader_parameter(&"arena_ground_shadow_tint", gs_tint)
		mat.set_shader_parameter(&"arena_ground_shadow_strength", gs_strength)
		mat.set_shader_parameter(&"arena_sky_fill_color", sky_col)
		mat.set_shader_parameter(&"arena_sky_fill_strength", sky_strength)
		mat.set_shader_parameter(&"arena_depth_mist_color", mist_col)
		mat.set_shader_parameter(&"arena_depth_mist_amount", _arena_depth_mist_amount)


func _connect_character_signals() -> void:
	if _character != null and not _character.visuals_changed.is_connected(_on_character_visuals_changed):
		_character.visuals_changed.connect(_on_character_visuals_changed)


func _disconnect_character_signals() -> void:
	if _character != null and _character.visuals_changed.is_connected(_on_character_visuals_changed):
		_character.visuals_changed.disconnect(_on_character_visuals_changed)


func _on_character_visuals_changed() -> void:
	_apply_current_frame()


func _on_resized() -> void:
	_apply_current_frame()
