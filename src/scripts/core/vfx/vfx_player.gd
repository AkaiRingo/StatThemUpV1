class_name VfxPlayer
extends AnimatedSprite2D

## Signal-driven AnimatedSprite2D player for pixelfx sprite sheets.
## Handles pivot alignment, horizontal flip, optional additive glow material,
## act hit-timing signals, and one-shot auto-cleanup without _process polling.

signal vfx_finished(effect_name: String)
signal hit_triggered(hit_index: int, freeze_seconds: float)

var auto_free: bool = true
var definition: VfxDefinition = null
var _hit_timers: Array[SceneTreeTimer] = []
var _play_generation: int = 0


func _ready() -> void:
	centered = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not animation_finished.is_connected(_on_animation_finished):
		animation_finished.connect(_on_animation_finished)


func _exit_tree() -> void:
	_play_generation += 1
	_hit_timers.clear()
	if animation_finished.is_connected(_on_animation_finished):
		animation_finished.disconnect(_on_animation_finished)


func play_definition(
	def: VfxDefinition,
	p_auto_free: bool = true,
	p_flip_h: bool = false,
	additive: bool = false,
	p_speed_scale: float = 1.0,
	p_modulate: Color = Color.WHITE
) -> bool:
	if def == null or def.sprite_frames == null:
		return false

	_play_generation += 1
	_hit_timers.clear()

	definition = def
	auto_free = p_auto_free and not def.loop
	sprite_frames = def.sprite_frames
	centered = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	flip_h = p_flip_h
	offset = def.get_sprite_offset(p_flip_h)
	speed_scale = maxf(0.1, p_speed_scale)
	modulate = p_modulate

	if additive:
		var mat: CanvasItemMaterial = CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat
	else:
		material = null

	play(def.animation_name)
	_schedule_hit_timers(def, _play_generation)
	return true


func play_effect(
	effect_name: String,
	p_auto_free: bool = true,
	p_flip_h: bool = false,
	additive: bool = false,
	base_dir: String = VfxSheetLoader.DEFAULT_VFX_DIR,
	p_speed_scale: float = 1.0,
	p_modulate: Color = Color.WHITE
) -> bool:
	var def: VfxDefinition = VfxSheetLoader.load_by_name(effect_name, base_dir)
	if def == null:
		return false
	return play_definition(def, p_auto_free, p_flip_h, additive, p_speed_scale, p_modulate)


func set_playback_speed(p_speed_scale: float) -> void:
	speed_scale = maxf(0.1, p_speed_scale)


func stop_effect() -> void:
	_play_generation += 1
	_hit_timers.clear()
	stop()


static func spawn_at(
	parent: Node,
	effect_name: String,
	world_pos: Vector2,
	p_scale: Vector2 = Vector2.ONE,
	p_flip_h: bool = false,
	additive: bool = false,
	base_dir: String = VfxSheetLoader.DEFAULT_VFX_DIR,
	p_speed_scale: float = 1.0,
	p_modulate: Color = Color.WHITE,
	p_rotation: float = 0.0
) -> VfxPlayer:
	if parent == null or not is_instance_valid(parent):
		return null
	var player: VfxPlayer = VfxPlayer.new()
	player.position = world_pos
	player.scale = p_scale
	player.rotation = p_rotation
	parent.add_child(player)
	if not player.play_effect(effect_name, true, p_flip_h, additive, base_dir, p_speed_scale, p_modulate):
		player.queue_free()
		return null
	return player


func _schedule_hit_timers(def: VfxDefinition, gen: int) -> void:
	if def.hit_times.is_empty() or not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var self_ref: WeakRef = weakref(self)
	var effective_speed: float = maxf(0.1, speed_scale)
	for idx: int in range(def.hit_times.size()):
		var hit_idx: int = idx
		var hit_time: float = maxf(0.0, def.hit_times[hit_idx] / effective_speed)
		var freeze_sec: float = def.freeze_times[hit_idx] if hit_idx < def.freeze_times.size() else 0.0
		var timer: SceneTreeTimer = tree.create_timer(hit_time, false)
		_hit_timers.append(timer)
		timer.timeout.connect(
			func() -> void:
				var live_self: VfxPlayer = self_ref.get_ref() as VfxPlayer
				if live_self == null or not is_instance_valid(live_self):
					return
				if live_self._play_generation != gen or not live_self.is_playing():
					return
				live_self.hit_triggered.emit(hit_idx, freeze_sec)
		)


func _on_animation_finished() -> void:
	var effect_name: String = definition.effect_name if definition != null else ""
	var is_loop: bool = definition.loop if definition != null else false
	vfx_finished.emit(effect_name)
	if auto_free and not is_loop:
		queue_free()
