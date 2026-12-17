class_name CharacterDetailView
extends PanelContainer

## Empty placeholder dialog view for character details opened from TeamView.

@onready var _title_label: Label = %TitleLabel

var _character: Character = null


func init(character: Character) -> void:
	_character = character
	_apply_data()


func init_data(data: Variant) -> void:
	init(data as Character if data is Character else null)


func get_character() -> Character:
	return _character


func _ready() -> void:
	_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return
	if _character != null and not _character.display_name.is_empty():
		_title_label.text = _character.display_name
	else:
		_title_label.text = "CHARACTER_DETAIL_TITLE"
