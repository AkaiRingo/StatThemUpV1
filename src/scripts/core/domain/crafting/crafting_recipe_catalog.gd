class_name CraftingRecipeCatalog
extends Resource

## Central Resource bundling CraftingRecipeDefinition resources.

const DEFAULT_CATALOG_PATH: String = "res://data/crafting_recipe_catalog.tres"

@export var recipes: Array[CraftingRecipeDefinition] = []
