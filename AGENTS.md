# AGENTS.md — StatThemUpV1

Mobile portrait RPG built with **Godot 4.8** (`src/project.godot`, viewport `1080x1920`).

## Commands (macOS)

- **Godot binary:** `/Applications/Godot_mono.app/Contents/MacOS/Godot`
- **Headless import check:**
  `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- **Run a single GUT unit test:**
  `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://addons/gut/gut_cmdln.gd -gtest=res://tests/unit/<test>.gd -gexit`
- **Run the full GUT suite:**
  `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit`

## GDScript Conventions

- Strict static typing is enforced as errors in `src/project.godot` (`untyped_declaration=2`, `unsafe_void_return=2`).
- Explicitly type every variable, parameter, loop variable, and return value.
- Avoid untyped ternary array expressions when assigning to typed `Array[T]`; initialize an explicit typed array variable instead.

## Database & Test Safety

- Never mutate or pollute the developer's real `user://app.db` from unit tests or CLI tools.
- Tests and headless runners must isolate persistence using temporary DB paths, detached setups, or read-only DB access.

## Documentation & Skills

- **Feature specs:** `docs/specs/` (`class-identities.md`, `combat-replay.md`, `character-skilltree.md`, `skills-and-runes.md`, `map-stage-definitions.md`).
- **Ideas backlog:** `docs/features.md` — do **not** implement items from it unless explicitly instructed.
- **Combat balancing & headless simulations:** Read `.agents/skills/combat-balancing/SKILL.md` before running simulations, exporting outlier replays, or tuning onboarding/stage pacing.
