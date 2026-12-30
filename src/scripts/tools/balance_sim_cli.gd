extends SceneTree

## Headless CLI runner for Monte-Carlo balancing simulations, outlier replay exports,
## and A/B JSON/Markdown report comparison.
##
## Usage:
##   Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- --config=res://data/balancing/sample_progression_matrix.json
##   Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- --map=map_whispering_woods --stages=1,5,10 --runs=50 --seed=1000 --team=starter


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if bool(args.get("help", false)):
		_print_usage()
		quit(0)
		return

	var config: Dictionary = {}
	var config_path: String = str(args.get("config", ""))
	if not config_path.is_empty():
		var loaded: Dictionary = _load_json_dict(config_path)
		if loaded.is_empty():
			push_error("balance_sim_cli: Failed to load config JSON from '%s'." % config_path)
			quit(1)
			return
		config = loaded
	else:
		config = _build_adhoc_config(args)

	_apply_cli_overrides(config, args)

	var registry: ItemRegistry = ItemRegistry.from_catalog(ItemRegistry.load_default_catalog())
	var report: Dictionary = CombatBalancingSimulator.run_matrix(config, registry)

	var comparison: Dictionary = {}
	var compare_path: String = str(args.get("compare", ""))
	if not compare_path.is_empty():
		var baseline: Dictionary = _load_json_dict(compare_path)
		if baseline.is_empty():
			push_error("balance_sim_cli: Failed to load baseline report from '%s'." % compare_path)
			quit(1)
			return
		comparison = CombatBalancingAggregator.compare_reports(baseline, report)
		report["comparison"] = comparison

	var out_json: String = str(args.get("out-json", ""))
	if not out_json.is_empty():
		if not _write_text_file(out_json, JSON.stringify(report, "\t")):
			push_error("balance_sim_cli: Failed to write JSON report to '%s'." % out_json)
			quit(1)
			return

	var md_text: String = CombatBalancingAggregator.format_report_markdown(report, comparison)
	var out_md: String = str(args.get("out-md", ""))
	if not out_md.is_empty():
		if not _write_text_file(out_md, md_text):
			push_error("balance_sim_cli: Failed to write Markdown report to '%s'." % out_md)
			quit(1)
			return

	print(md_text)
	quit(0)


func _parse_args(raw_args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for raw: String in raw_args:
		var token: String = raw.strip_edges()
		if token == "--help" or token == "-h":
			out["help"] = true
			continue
		if token == "--no-timer":
			out["no-timer"] = true
			continue
		if token.begins_with("--"):
			var body: String = token.substr(2)
			var eq_idx: int = body.find("=")
			if eq_idx >= 0:
				var k: String = body.substr(0, eq_idx).strip_edges()
				var v: String = body.substr(eq_idx + 1).strip_edges()
				out[k] = v
			else:
				out[body] = true
	return out


func _build_adhoc_config(args: Dictionary) -> Dictionary:
	var scenario: Dictionary = {
		"name": "cli_adhoc",
		"map_id": str(args.get("map", "map_whispering_woods")),
		"stages_spec": str(args.get("stages", "1")),
		"prestige_spec": str(args.get("prestige", "0")),
		"runs": int(args.get("runs", 30)),
		"base_seed": int(args.get("seed", 1000)),
		"team_preset": str(args.get("team", "starter")),
	}
	return {"defaults": {}, "scenarios": [scenario]}


func _apply_cli_overrides(config: Dictionary, args: Dictionary) -> void:
	var defaults: Dictionary = config.get("defaults", {}) as Dictionary if config.get("defaults", null) is Dictionary else {}
	if args.has("runs"):
		defaults["runs"] = maxi(1, int(args["runs"]))
	if args.has("seed"):
		defaults["base_seed"] = int(args["seed"])
	if args.has("map"):
		defaults["map_id"] = str(args["map"])
	if args.has("stages"):
		defaults["stages_spec"] = str(args["stages"])
	if args.has("prestige"):
		defaults["prestige_spec"] = str(args["prestige"])
	if args.has("team"):
		defaults["team_preset"] = str(args["team"])
	if args.has("save-db"):
		defaults["save_db_path"] = str(args["save-db"])
	if args.has("level"):
		defaults["level_override"] = maxi(1, int(args["level"]))
	if args.has("cleared-buff"):
		defaults["cleared_stage_buff_bonus"] = maxf(0.0, float(args["cleared-buff"]))
	if bool(args.get("no-timer", false)):
		defaults["simulate_battle_timer"] = false
	if args.has("export-outliers"):
		defaults["export_outliers"] = {
			"output_dir": str(args["export-outliers"]),
			"max_replays": maxi(0, int(args.get("max-outliers", 5))),
		}
	config["defaults"] = defaults

	if args.has("runs") or args.has("seed") or args.has("map") or args.has("stages") or args.has("prestige") or args.has("no-timer") or args.has("export-outliers") or args.has("cleared-buff") or args.has("level") or args.has("team") or args.has("save-db"):
		var raw_scenarios: Variant = config.get("scenarios", [])
		if raw_scenarios is Array:
			for s_var: Variant in raw_scenarios as Array:
				if not (s_var is Dictionary):
					continue
				var s_dict: Dictionary = s_var as Dictionary
				if args.has("runs"):
					s_dict["runs"] = int(defaults["runs"])
				if args.has("seed"):
					s_dict["base_seed"] = int(defaults["base_seed"])
				if args.has("map"):
					s_dict["map_id"] = str(defaults["map_id"])
				if args.has("stages"):
					s_dict.erase("stages")
					s_dict["stages_spec"] = str(defaults["stages_spec"])
				if args.has("prestige"):
					s_dict.erase("prestiges")
					s_dict.erase("prestige_level")
					s_dict["prestige_spec"] = str(defaults["prestige_spec"])
				if args.has("team"):
					s_dict["team_preset"] = str(defaults["team_preset"])
				if args.has("save-db"):
					s_dict["save_db_path"] = str(defaults["save_db_path"])
				if args.has("level"):
					s_dict["level_override"] = int(defaults["level_override"])
				if args.has("cleared-buff"):
					s_dict["cleared_stage_buff_bonus"] = float(defaults["cleared_stage_buff_bonus"])
				if bool(args.get("no-timer", false)):
					s_dict["simulate_battle_timer"] = false
				if args.has("export-outliers"):
					s_dict["export_outliers"] = (defaults["export_outliers"] as Dictionary).duplicate(true)


func _resolve_path(raw_path: String) -> String:
	if raw_path.begins_with("res://") or raw_path.begins_with("user://"):
		return ProjectSettings.globalize_path(raw_path)
	if raw_path.is_absolute_path():
		return raw_path
	if FileAccess.file_exists(raw_path):
		return raw_path
	var parent_candidate: String = ProjectSettings.globalize_path("res://").get_base_dir().path_join(raw_path)
	if FileAccess.file_exists(parent_candidate):
		return parent_candidate
	return raw_path


func _load_json_dict(raw_path: String) -> Dictionary:
	var abs_path: String = _resolve_path(raw_path)
	if not FileAccess.file_exists(abs_path):
		return {}
	var text: String = FileAccess.get_file_as_string(abs_path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _write_text_file(raw_path: String, content: String) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(raw_path) if (raw_path.begins_with("res://") or raw_path.begins_with("user://")) else raw_path
	var parent_dir: String = abs_path.get_base_dir()
	if not parent_dir.is_empty() and not DirAccess.dir_exists_absolute(parent_dir):
		var err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if err != OK and err != ERR_ALREADY_EXISTS:
			return false
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(content)
	f.close()
	return true


func _print_usage() -> void:
	print("Usage: Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- [options]")
	print("  --config=<path>           Load scenario matrix JSON config")
	print("  --map=<map_id>            Map ID (default: map_whispering_woods)")
	print("  --stages=<spec>           Stages list/range e.g. '1,5,10' or '1-20:5'")
	print("  --prestige=<spec>         Prestige list/range e.g. '0,5,10' or '0-10:2'")
	print("  --runs=<int>              Monte-Carlo runs per scenario/stage (default: 30)")
	print("  --seed=<int>              Base RNG seed (default: 1000)")
	print("  --team=<starter|save_db>  Team preset when no custom heroes array is used")
	print("  --save-db=<path>          SQLite path for --team=save_db (read-only)")
	print("  --level=<int>             Override hero level for preset teams")
	print("  --cleared-buff=<float>    Cleared stage buff bonus (e.g. 0.1)")
	print("  --no-timer                Disable estimated real-time battle timer")
	print("  --export-outliers=<dir>   Export outlier CombatReplayRecord JSON files")
	print("  --max-outliers=<int>      Max exported replays per scenario/stage (default: 5)")
	print("  --compare=<baseline.json> Compare results against baseline report JSON")
	print("  --out-json=<path>         Write full JSON report")
	print("  --out-md=<path>           Write Markdown summary report")
