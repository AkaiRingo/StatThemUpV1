class_name ItemStackActionButtonView
extends Button

## Action button used inside ItemStackDetailView with standardized haptic/audio feedback.


func _ready() -> void:
	ButtonFeedback.attach(self, "ui_click", HapticsService.Preset.CONFIRM)
