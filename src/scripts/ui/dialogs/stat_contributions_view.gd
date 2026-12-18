class_name StatContributionsView
extends PanelContainer

## Dialog content breaking down a Stat's contributions by ModifierCategory and total value.

const KEY_VALUE_PAIR_SCENE: PackedScene = preload("res://scenes/ui/components/key_value_pair_view.tscn")

@onready var _stat_title_label: Label = %StatTitleLabel
@onready var _description_label: Label = %DescriptionLabel
@onready var _description_separator: HSeparator = %DescriptionSeparator
@onready var _contributions: VBoxContainer = %Contributions
@onready var _total: KeyValuePairView = %Total

var _stat: Stat = null


func init(stat: Stat) -> void:
	_stat = stat
	_apply_data()


func init_data(data: Variant) -> void:
	if data is Stat:
		init(data as Stat)
	elif data is Dictionary:
		var raw_stat: Variant = (data as Dictionary).get("stat", null)
		if raw_stat is Stat:
			init(raw_stat as Stat)


func get_description_label() -> Label:
	return _description_label


func _ready() -> void:
	_apply_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_apply_data()


func _apply_data() -> void:
	if not is_node_ready():
		return

	for child: Node in _contributions.get_children():
		_contributions.remove_child(child)
		child.queue_free()

	if _stat == null:
		_stat_title_label.text = ""
		_description_label.text = ""
		_description_label.visible = false
		_description_separator.visible = false
		return

	_stat_title_label.text = _stat.get_display_name_long()
	var desc: String = _stat.get_description()
	_description_label.text = desc
	_description_label.visible = not desc.is_empty()

	var contribs: Dictionary = _stat.get_contributions()
	_description_separator.visible = not contribs.is_empty()
	var keys: Array = contribs.keys()
	keys.sort()
	for raw_cat: Variant in keys:
		var mod_cat: StatEnums.ModifierCategory = int(raw_cat) as StatEnums.ModifierCategory
		var row: KeyValuePairView = KEY_VALUE_PAIR_SCENE.instantiate() as KeyValuePairView
		_contributions.add_child(row)
		row.init("+ %s" % StatEnums.get_modifier_name(mod_cat), GameConfig.format_number(int(contribs[raw_cat])))

	_total.init("= %s" % _stat.get_display_name_long(), _stat.format_value())
