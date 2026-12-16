class_name DemoTransitionView
extends Control

## Starter target screen demonstrating SceneRouter transitions and SafeAreaContainer.

@onready var _back_to_main_button: Button = %BackToMainButton


func _ready() -> void:
	ButtonFeedback.attach(_back_to_main_button, "ui_click", HapticsService.Preset.TAP)
	if not _back_to_main_button.pressed.is_connected(_on_back_to_main_pressed):
		_back_to_main_button.pressed.connect(_on_back_to_main_pressed)


func _exit_tree() -> void:
	if _back_to_main_button != null and _back_to_main_button.pressed.is_connected(_on_back_to_main_pressed):
		_back_to_main_button.pressed.disconnect(_on_back_to_main_pressed)


func _on_back_to_main_pressed() -> void:
	var router: SceneRouterService = get_node_or_null("/root/SceneRouter") as SceneRouterService
	if router == null:
		router = SceneRouterService.instance
	if router != null:
		router.change_scene("res://scenes/main.tscn")
