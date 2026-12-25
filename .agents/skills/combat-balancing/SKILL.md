---
name: combat-balancing
description: >-
  Use this skill when the user asks to balance combat, tune onboarding or stage
  pacing (e.g., Stages 1-10), adjust enemy/boss/hero/skill/rune/equipment stats,
  run headless Monte-Carlo combat simulations, export outlier battle replays, or
  compare A/B balancing reports in StatThemUp.
---

# Combat Balancing & Headless Simulation

Use the repository's headless Monte-Carlo balancing harness to measure, analyze, and iterate on combat balance without UI overhead or touching the live player database.

## Tooling & Core Files

- CLI runner: `src/scripts/tools/balance_sim_cli.gd`
- Simulator: `src/scripts/core/domain/combat/balancing/combat_balancing_simulator.gd`
- Streaming aggregator & A/B diff/Markdown formatter: `src/scripts/core/domain/combat/balancing/combat_balancing_aggregator.gd`
- Sample matrix config: `src/data/balancing/sample_progression_matrix.json`
- Design & CLI spec: `docs/specs/combat-replay.md` (Section 8)
- Unit tests: `src/tests/unit/test_combat_balancing_harness.gd`, `src/tests/unit/test_combat_replay.gd`

## 5-Step Balancing Workflow

1. **Clarify target pacing & true starting state**
   - Define target winrate bands, battle duration targets vs. the `60.0s` battle timer (`battle_timer_seconds` in `src/data/game_configuration.tres`), and intended walls/farming gates per stage range.
   - Confirm whether new-player onboarding starts from `src/data/starter_team_default.tres` (solo Common Lv.1 Mona, no gear/skills) or a different multi-hero setup.
2. **Run a seeded baseline matrix**
   - Author a scenario matrix JSON (e.g., *Rush*, *Normal*, and *Prepared* player checkpoints across the target stages) with `100–200` runs per stage and fixed `base_seed`.
   - Save both `--out-json=<baseline.json>` and `--out-md=<baseline.md>` to a scratch/temp location.
3. **Analyze metrics & inspect outlier replays**
   - Review winrate, timeout rate, P50/P90 turns & elapsed seconds, `death_causes`, mana starvation, shield efficiency, passive triggers, DoT/HoT shares, and crit/dodge/block rates.
   - Export targeted outlier replays with `--export-outliers=<dir>` (`battle_mode = "balancing_sim"`) and inspect interesting seeds (unexpected defeats, timeouts, crit spikes) in detail or in `BattleReplayDialogView`.
4. **Tune targeted levers**
   - Check the smallest relevant data/formula lever before broad stat changes:
     - `src/data/game_configuration.tres` (`starter_team`, `starter_inventory`, `battle_timer_seconds`, `cleared_stage_buff_bonus`, `stat_points_per_level`)
     - `src/data/starter_team_default.tres` (onboarding hero roster)
     - `src/data/maps/*.tres` (wave definitions, drop tables, rune/character drops)
     - `src/data/enemies/*.tres` (base stats, target preference, skills, EXP/Aurum rewards)
     - `src/scripts/core/domain/combat/enemy_definition.gd` (tier/stage scaling formula, boss `1.35x` multiplier)
     - `src/scripts/core/domain/world/stage_bundle_definition.gd` (wave size swaps and `max_extra_enemies`)
     - `src/scripts/core/domain/world/character_drop_entry.gd` (recruit drop eligibility defaults)
     - Skill, passive, rune, and item `.tres` definitions
   - Note: If the user later asks to simulate the full sequential economy/drop loop (EXP accumulation, RNG drops, retries, and farming counts across Stages 1→10), layer a progression wrapper on top of `CombatBalancingSimulator.run_single_battle()` + `CombatRewardService`.
5. **A/B compare & regress**
   - Re-run the exact same scenario matrix and seeds with `--compare=<baseline.json>`.
   - Verify no unintended regressions on other stages, then run GUT unit tests.

## CLI Commands & Flags

Binary (macOS): `/Applications/Godot_mono.app/Contents/MacOS/Godot`

```bash
# Run a scenario matrix and save JSON + Markdown reports
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --config=res://data/balancing/sample_progression_matrix.json \
  --runs=100 \
  --out-json=/tmp/balance_baseline.json \
  --out-md=/tmp/balance_baseline.md

# Ad-hoc run with outlier replay JSON exports
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --map=map_whispering_woods --stages=1-10:1 --runs=100 --seed=1000 --team=starter \
  --export-outliers=/tmp/balancing_outliers --max-outliers=5

# A/B comparison against a saved baseline using identical seeds
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --config=res://data/balancing/sample_progression_matrix.json \
  --runs=100 \
  --compare=/tmp/balance_baseline.json
```

Supported flags:
- `--config=<path>` — Load scenario matrix JSON config (`res://`, `user://`, absolute, or repo-relative path).
- `--map=<map_id>` — Map ID (default: `map_whispering_woods`).
- `--stages=<spec>` — Stage list/range, e.g. `1,5,10` or `1-20:5`.
- `--runs=<int>` — Monte-Carlo runs per scenario/stage (default: `30`).
- `--seed=<int>` — Base RNG seed (default: `1000`).
- `--team=<starter|save_db>` — Team preset when no custom `heroes` array is defined.
- `--save-db=<path>` — SQLite path for `--team=save_db` (opened read-only).
- `--level=<int>` — Override hero level for preset teams.
- `--cleared-buff=<float>` — Cleared stage buff bonus (e.g. `0.1`).
- `--no-timer` — Disable estimated real-time battle timer.
- `--export-outliers=<dir>` — Export outlier `CombatReplayRecord` JSON files.
- `--max-outliers=<int>` — Max exported replays per scenario/stage (default: `5`).
- `--compare=<baseline.json>` — Compare results against a saved baseline report JSON.
- `--out-json=<path>` — Write full JSON report.
- `--out-md=<path>` — Write Markdown summary report.
- `--help` / `-h` — Print CLI usage and exit.

Note: Any CLI override flags (`--runs`, `--seed`, `--map`, `--stages`, `--team`, `--save-db`, `--level`, `--cleared-buff`, `--no-timer`, `--export-outliers`) override the matching fields across all scenarios loaded from `--config`.

## Scenario Matrix JSON Schema

Top-level object with `defaults` (object) and `scenarios` (array of objects). Each scenario merges on top of `defaults`.

- **Stage selectors** (checked in this order):
  - `stages`: `int[]` (e.g. `[1, 5, 10]`)
  - `stages_spec`: `string` (e.g. `"1,5,10"` or `"1-20:5"`)
  - `stage_from`, `stage_to`, `stage_step`: inclusive range
  - `stage_number`: single stage `int` (default `1`)
- **Combat options**:
  - `runs` (default `30`), `base_seed` (default `1000`)
  - `map_id` (default `"map_whispering_woods"`)
  - `cleared_stage_buff_bonus` (default `0.0`), `battle_time_limit` (default `GameConfiguration.get_battle_timer_seconds()`), `simulate_battle_timer` (default `true`)
  - `auto_battle` (default `true`), `max_turns` (default `CombatEngine.MAX_TURNS`)
  - `export_outliers`: `{ "output_dir": "...", "max_replays": 5, "rules": [...] }`
    - Default `rules`: `first_defeat`, `timeout`, `earliest_hero_death`, `biggest_crit_spike`, `slowest_victory`, `fastest_victory`
- **Team specifications**:
  - `heroes`: array of custom hero dicts (takes priority over `team_preset`). Supported keys:
    - `id`, `name`, `class_id`, `level` (or `experience`), `rarity_type` (`common|uncommon|rare|epic|legendary|mythic` or int)
    - `formation_pos`: `[x, y]`
    - `equipment_ids`: `string[]`, `equipment_rarity_type`
    - `unlocked_skill_nodes`: `string[]`, `equipped_skills`: `string[]`, `equipped_passives`: `string[]`
    - `skill_levels`: `{ "<skill_id>": <int> }`, `skill_experience`: `{ "<skill_id>": <int> }`
    - `skill_runes`: `{ "<skill_id>": { "<slot_idx>": { "rune_definition_id": "...", "rarity_type": "..." } } }` (or rune id string)
    - `spent_stats`: `{ "<STAT_ENUM_NAME_OR_INT>": <int> }`, `stat_rolls`: `{ "<STAT_ENUM_NAME_OR_INT>": <int> }`
  - `team_preset`: `"starter"` (optional `level_override`, `rarity_override`)
  - `team_preset`: `"save_db"` with `save_db_path` (opened read-only; optional `level_override`, `rarity_override`)

See `src/data/balancing/sample_progression_matrix.json` for a complete working example.

## Known Project Pitfalls & Guardrails

- **`starter` preset is NOT the true new-player start:** `team_preset: "starter"` in `CombatBalancingSimulator` loads `res://data/starter_team.tres` (dev/demo roster: 3× ~Lv.7 heroes including Legendary Viking-geared Mona), NOT `res://data/starter_team_default.tres` (solo Common Lv.1 Mona, no gear/skills). For true onboarding tests, always define an explicit `heroes` array in the matrix JSON, and verify which starter resources `src/data/game_configuration.tres` currently references.
- **`CharacterDropEntry` defaults hide behind omitted fields:** In `src/scripts/core/domain/world/character_drop_entry.gd`, defaults are `min_stage = 10` and `boss_only = true`. In `src/data/maps/map_whispering_woods.tres` (`woods_bundle_1`), `Resource_char_drop_ranger` omits both, so the Ranger recruit currently only drops from the Stage 10 boss.
- **`woods_bundle_1` wave structure (`StageBundleDefinition`):**
  - Stages 1–3: 3 enemies (`2× goblin_raider` + `1× forest_archer`).
  - Stages 4–5: 1 unit replaced from `bonus_enemy_pool` (`forest_archer`).
  - Stages 6–9: +1 extra enemy (4 total via `max_extra_enemies = 1`).
  - Stage 10: `boss_briar_warlord` (`1.35×` boss multiplier on top of `+10%/stage` scaling) + 2 `goblin_raider` escorts.
- **Protect `user://app.db`:** Never write simulation outputs into or mutate the developer's real `user://app.db`. Write JSON/Markdown reports and outlier replays to `/tmp/...` or dedicated non-DB scratch directories.

## Verification

1. After any balancing adjustment, re-run the CLI with identical seeds and `--compare=<baseline.json>` to confirm the exact delta per stage.
2. When modifying simulation or combat code, run:
   ```bash
   /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://addons/gut/gut_cmdln.gd \
     -gtest=res://tests/unit/test_combat_balancing_harness.gd -gexit
   /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://addons/gut/gut_cmdln.gd \
     -gtest=res://tests/unit/test_combat_replay.gd -gexit
   ```
   plus any unit tests covering the modified domain scripts or data resources.
