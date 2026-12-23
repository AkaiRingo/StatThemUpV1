class_name CharacterDropEntry
extends Resource

## Repeatable RNG character drop entry within a StageDropTable (e.g., boss recruit drops).

const DEFAULT_NAMES_BY_CLASS: Dictionary = {
	"knight": ["Aldric", "Rowan", "Garrick", "Freya", "Cedric"],
	"mage": ["Lyra", "Soren", "Elara", "Thalen", "Vesper"],
	"ranger": ["Kael", "Mira", "Tarin", "Sylvie", "Bram"],
	"cleric": ["Elowen", "Lucian", "Nora", "Dorian", "Talia"],
}

@export_enum("knight", "mage", "ranger", "cleric") var base_class_id: String = "ranger"
@export var name_pool: Array[String] = []
@export_range(0.0, 1.0, 0.01) var drop_chance: float = 0.25
@export_range(1, 999, 1) var min_stage: int = 10
@export var boss_only: bool = true
@export_range(0, 999999, 1) var starting_experience: int = 0
@export var min_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON
@export var max_rarity: ItemEnums.RarityType = ItemEnums.RarityType.MYTHIC


func _init(p_config: Dictionary = {}) -> void:
	if p_config.is_empty():
		return
	base_class_id = ClassVisualProfile.normalize_class_id(str(p_config.get("base_class_id", "ranger")))
	var raw_names: Variant = p_config.get("name_pool", [])
	if raw_names is Array:
		for raw_n: Variant in raw_names as Array:
			var n_str: String = str(raw_n).strip_edges()
			if not n_str.is_empty():
				name_pool.append(n_str)
	drop_chance = clampf(float(p_config.get("drop_chance", 0.25)), 0.0, 1.0)
	min_stage = maxi(1, int(p_config.get("min_stage", 10)))
	boss_only = bool(p_config.get("boss_only", true))
	starting_experience = maxi(0, int(p_config.get("starting_experience", 0)))
	min_rarity = int(p_config.get("min_rarity", ItemEnums.RarityType.COMMON)) as ItemEnums.RarityType
	max_rarity = int(p_config.get("max_rarity", ItemEnums.RarityType.MYTHIC)) as ItemEnums.RarityType
	if int(max_rarity) < int(min_rarity):
		max_rarity = min_rarity


func is_eligible(stage_number: int, is_boss: bool) -> bool:
	if drop_chance <= 0.0:
		return false
	if maxi(1, stage_number) < min_stage:
		return false
	if boss_only and not is_boss:
		return false
	return true


func create_dropped_character(
	rng: RandomNumberGenerator = null,
	p_rarity_type: int = -1,
	registry: ItemRegistry = null
) -> Character:
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	var pool: Array[String] = _get_effective_name_pool()
	var chosen_name: String = pool[local_rng.randi_range(0, pool.size() - 1)]
	var eff_rt: ItemEnums.RarityType = (p_rarity_type as ItemEnums.RarityType) if p_rarity_type > 0 else min_rarity
	var resolved_rarity: Rarity = registry.get_rarity(eff_rt) if registry != null else null
	if resolved_rarity == null:
		resolved_rarity = Rarity.get_default(eff_rt)
	return Character.create_rolled(base_class_id, chosen_name, local_rng, starting_experience, null, resolved_rarity)


func get_display_name() -> String:
	var job_def: JobDefinition = JobDefinition.get_for_class_id(base_class_id)
	var class_name_str: String = job_def.get_display_name() if job_def != null else base_class_id.capitalize()
	return TranslationServer.translate("DROP_CHARACTER_CLASS_FMT") % class_name_str


func get_icon_texture() -> Texture2D:
	var job_def: JobDefinition = JobDefinition.get_for_class_id(base_class_id)
	if job_def != null:
		return job_def.get_crest_icon_texture()
	return null


func _get_effective_name_pool() -> Array[String]:
	if not name_pool.is_empty():
		return name_pool
	var normalized: String = ClassVisualProfile.normalize_class_id(base_class_id)
	var raw_pool: Variant = DEFAULT_NAMES_BY_CLASS.get(normalized, DEFAULT_NAMES_BY_CLASS["ranger"])
	var out: Array[String] = []
	if raw_pool is Array:
		for entry: Variant in raw_pool as Array:
			out.append(str(entry))
	if out.is_empty():
		out.append(normalized.capitalize())
	return out
