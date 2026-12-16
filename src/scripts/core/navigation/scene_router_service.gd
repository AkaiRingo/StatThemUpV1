class_name SceneRouterService
extends Node

## Scene transition router on UiLayers.LOADING_SCREEN supporting fade curtains,
## synchronous or threaded async loading, dialog cleanup, and injectable test hosts.

signal transition_started(scene_path: String)
signal scene_loaded(scene_path: String, scene_instance: Node)
signal transition_finished(scene_path: String)
signal load_progress_changed(progress: float)
signal transition_failed(scene_path: String, reason: String)

const DEFAULT_FADE_DURATION: float = 0.18

static var instance: SceneRouterService = null

var _scene_host: Node = null
var _dialogs: DialogService = null
var _layer: CanvasLayer = null
var _curtain: ColorRect = null
var _progress_box: VBoxContainer = null
var _progress_label: Label = null
var _progress_bar: ProgressBar = null
var _fade_tween: Tween = null

var _is_transitioning: bool = false
var _current_scene_path: String = ""


func _init(p_scene_host: Node = null, p_dialogs: DialogService = null) -> void:
	_scene_host = p_scene_host
	_dialogs = p_dialogs


func _ready() -> void:
	if instance == null or self == get_node_or_null("/root/SceneRouter"):
		instance = self
	if _dialogs == null:
		_dialogs = get_node_or_null("/root/Dialogs") as DialogService
	_build_ui()
	if _current_scene_path.is_empty() and get_tree() != null and get_tree().current_scene != null:
		_current_scene_path = get_tree().current_scene.scene_file_path


func _exit_tree() -> void:
	_kill_fade_tween()
	if instance == self:
		instance = null


func set_scene_host(host: Node) -> void:
	_scene_host = host


func get_scene_host() -> Node:
	return _scene_host


func is_transitioning() -> bool:
	return _is_transitioning


func get_current_scene_path() -> String:
	return _current_scene_path


func get_canvas_layer() -> CanvasLayer:
	return _layer


func change_scene(
	scene_path: String,
	fade_duration: float = DEFAULT_FADE_DURATION,
	use_threaded: bool = false,
	close_dialogs: bool = true
) -> bool:
	if _is_transitioning:
		return false
	var clean_path: String = scene_path.strip_edges()
	if clean_path.is_empty() or not ResourceLoader.exists(clean_path):
		var reason: String = "Scene resource not found: '%s'." % clean_path
		transition_failed.emit(clean_path, reason)
		return false

	_is_transitioning = true
	transition_started.emit(clean_path)

	if close_dialogs and _dialogs != null and is_instance_valid(_dialogs) and _dialogs.is_open():
		_dialogs.close_all()

	var clamped_fade: float = maxf(0.0, fade_duration)
	if _curtain != null and is_instance_valid(_curtain):
		_curtain.visible = true
		_curtain.color = Color(0.04, 0.04, 0.06, 0.0)
	if _progress_box != null and is_instance_valid(_progress_box):
		_progress_box.visible = use_threaded
	_update_progress_ui(0.0)

	await _fade_curtain(1.0, clamped_fade)

	var packed: PackedScene = await _load_scene_resource(clean_path, use_threaded)
	if packed == null:
		await _abort_transition(clean_path, "Failed to load PackedScene '%s'." % clean_path, clamped_fade)
		return false

	var new_scene: Node = await _apply_packed_scene(packed)
	if new_scene == null:
		await _abort_transition(clean_path, "Failed to instantiate/apply scene '%s'." % clean_path, clamped_fade)
		return false

	_current_scene_path = clean_path
	scene_loaded.emit(clean_path, new_scene)

	if _progress_box != null and is_instance_valid(_progress_box):
		_progress_box.visible = false
	await _fade_curtain(0.0, clamped_fade)

	if _curtain != null and is_instance_valid(_curtain):
		_curtain.visible = false
	_is_transitioning = false
	transition_finished.emit(clean_path)
	return true


func reload_current_scene(fade_duration: float = DEFAULT_FADE_DURATION) -> bool:
	var target_path: String = _current_scene_path
	if target_path.is_empty() and get_tree() != null and get_tree().current_scene != null:
		target_path = get_tree().current_scene.scene_file_path
	if target_path.is_empty():
		transition_failed.emit("", "No current scene path available to reload.")
		return false
	return await change_scene(target_path, fade_duration, false, true)


func _abort_transition(scene_path: String, reason: String, fade_duration: float) -> void:
	if _progress_box != null and is_instance_valid(_progress_box):
		_progress_box.visible = false
	await _fade_curtain(0.0, fade_duration)
	if _curtain != null and is_instance_valid(_curtain):
		_curtain.visible = false
	_is_transitioning = false
	transition_failed.emit(scene_path, reason)


func _load_scene_resource(scene_path: String, use_threaded: bool) -> PackedScene:
	if not use_threaded:
		var loaded: Resource = ResourceLoader.load(scene_path)
		return loaded as PackedScene

	var err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene")
	if err != OK:
		return null

	var progress_arr: Array = []
	while is_inside_tree():
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(scene_path, progress_arr)
		var pct: float = float(progress_arr[0]) if not progress_arr.is_empty() else 0.0
		_update_progress_ui(pct)
		load_progress_changed.emit(pct)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var loaded_res: Resource = ResourceLoader.load_threaded_get(scene_path)
			_update_progress_ui(1.0)
			load_progress_changed.emit(1.0)
			return loaded_res as PackedScene
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			return null
		await get_tree().process_frame
	return null


func _apply_packed_scene(packed: PackedScene) -> Node:
	if _scene_host != null and is_instance_valid(_scene_host):
		for child: Node in _scene_host.get_children():
			_scene_host.remove_child(child)
			child.queue_free()
		var inst: Node = packed.instantiate()
		if inst == null:
			return null
		_scene_host.add_child(inst)
		if is_inside_tree() and get_tree() != null:
			await get_tree().process_frame
		return inst

	if get_tree() == null:
		return null
	var err: Error = get_tree().change_scene_to_packed(packed)
	if err != OK:
		return null
	await get_tree().process_frame
	return get_tree().current_scene


func _fade_curtain(target_alpha: float, duration: float) -> void:
	if _curtain == null or not is_instance_valid(_curtain):
		return
	_kill_fade_tween()
	if duration <= 0.0 or not is_inside_tree():
		var c: Color = _curtain.color
		c.a = target_alpha
		_curtain.color = c
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_curtain, "color:a", target_alpha, duration)
	await _fade_tween.finished


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _update_progress_ui(progress: float) -> void:
	var clamped: float = clampf(progress, 0.0, 1.0)
	if _progress_bar != null and is_instance_valid(_progress_bar):
		_progress_bar.value = clamped * 100.0
	if _progress_label != null and is_instance_valid(_progress_label):
		_progress_label.text = "%d%%" % int(round(clamped * 100.0))


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "SceneRouterLayer"
	_layer.layer = UiLayers.LOADING_SCREEN
	add_child(_layer)

	_curtain = ColorRect.new()
	_curtain.name = "TransitionCurtain"
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain.color = Color(0.04, 0.04, 0.06, 0.0)
	_curtain.visible = false
	_layer.add_child(_curtain)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.add_child(center)

	_progress_box = VBoxContainer.new()
	_progress_box.custom_minimum_size = Vector2(420.0, 0.0)
	_progress_box.add_theme_constant_override(&"separation", 16)
	_progress_box.visible = false
	center.add_child(_progress_box)

	_progress_label = Label.new()
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_label.text = "0%"
	_progress_box.add_child(_progress_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(420.0, 32.0)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	_progress_box.add_child(_progress_bar)
