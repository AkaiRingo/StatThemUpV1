class_name LibraryNodeDefinition
extends RefCounted

## Compatibility facade delegating to LibraryResearchTreeDefinition.


static func all_nodes() -> Array[LibraryResearchNodeDefinition]:
	return LibraryResearchTreeDefinition.all_nodes()


static func get_by_id(node_id: String) -> LibraryResearchNodeDefinition:
	return LibraryResearchTreeDefinition.get_by_id(node_id)


static func get_for_feature(p_feature_id: String) -> LibraryResearchNodeDefinition:
	return LibraryResearchTreeDefinition.get_for_feature(p_feature_id)
