# Spezifikation: Datengetriebene Stage- & Kapitel-Definitionen (JSON-Hybrid)

**Status:** M1, M2 & M2.5 umgesetzt; M3 & M4 ausstehend

**Ziel:** Starre, formelbasierte Wellen-Bundles (`StageBundleDefinition`) und Legacy-Map-Fallbacks vollständig durch explizite, LLM- und Balancing-freundliche **10er-Kapitel-JSONs pro Map** sowie **wiederverwendbare Drop-Tables (`src/data/drop_tables/<id>.json` via `drop_table_ids` + lokale `extra_drops`)** ersetzen — skalierbar auf **`100+` Stages pro Map**, mit stabilem Laufzeit-Vertrag über `StageEncounter`, vererbten Drop-Defaults, `first_clear_rewards`, automatischer GUT-Schema-/Referenzvalidierung sowie einem schlanken Erweiterungshaken für zukünftige Ressourcen-/Workstation-Stages.

---

## 1. Motivation & Architektur-Entscheidung (Kapitel-JSON-Hybrid)

### Grenzen der aktuellen Berechnung

- **`src/scripts/core/domain/world/stage_bundle_definition.gd`** berechnet Wellen starr aus einem einzigen Stage-1-Template:
  - Stages 1–3 einer 10er-Gruppe nutzen exakt dieselbe 3er-Startwelle.
  - Ab Stage 4 wird ein Gegner per Modulo-Index aus `bonus_enemy_pool` ersetzt.
  - Ab Stage 6 wird per `max_extra_enemies` automatisch ein weiterer Gegner angehängt.
  - Eine gezielte Onboarding-Dramaturgie *(z. B. Stage 1: 1 Goblin → Stage 2: 2 Goblins → Stage 3: 1 Goblin + 1 Archer → Stage 4: kleiner Skill-/Gear-Check)* ist damit kaum ausdrückbar.
- **`src/scripts/core/domain/combat/enemy_definition.gd`** skaliert alle Stages linear mit `(1.0 + (tier - 1) * 1.15) * (1.0 + (stage - 1) * 0.10)` (und `1.35×` für Bosse) — ohne Raum für Verschnaufpausen, gezielte Difficulty-Spikes oder Mini-Bosse.
- **Zukünftige Nicht-Kampf-Stages** (z. B. passive Ressourcen-/Workstation-Stages aus `docs/features.md`) passen nur als Fremdkörper in das starre „9 normale Wellen + 1 Boss“-Bundle-Modell.

### Format-Vergleich bei 100 Stages pro Map

| Kriterium | Berechnete Bundles *(aktuell)* | `.tres` pro Stage / SubResources | 1 großes Map-JSON | **10er-Kapitel-JSON-Hybrid *(Empfohlen)*** |
| :--- | :--- | :--- | :--- | :--- |
| **Individuelles Pacing & Onboarding** | Stark eingeschränkt | Hoch | Hoch | **Hoch** |
| **Übersichtlichkeit & Git-Diffs (100 Stages)** | Kompakt, aber starr | 1.500–2.500+ Zeilen **oder** 100 Dateien/Map (+ `.uid`) | ~800–1.000 Zeilen, unhandlich für gezielte Edits | **Optimal** (~100 Zeilen je Kapitel, genau 10 Stages inkl. Boss) |
| **LLM- & Batch-Balancing-Tauglichkeit** | Gering | Schlecht (Inspector-/UID-Overhead) | Gut | **Sehr gut** (1 Kapitel komplett im Kontext) |
| **Redundanz-Schutz (Loot/Basiswerte)** | Hoch | Mittel | Hoch (mit Defaults) | **Hoch** (Kapitel-Defaults + zentrale `EnemyDefinition`) |
| **Ressourcen-/Workstation-Stages** | Fremdkörper | Möglich, aber unübersichtlich | Möglich | **Sauber** über `type`-Feld (`"battle"` / `"resource"`) |
| **Referenzsicherheit (umbenannte IDs)** | Editor-`.tres` | Editor-`.tres` | Keine ohne Validator | **Stark** durch GUT-Schema- & Referenz-Validator (Abschnitt 5) |

### Hybrid-Grundprinzip

- **Explizit pro Stage im Kapitel-JSON:** Wellen-Zusammensetzung, Gegner-Anzahl/Reihenfolge, optionale Skalierungs-Overrides, `exp_reward`/`aurum_reward`-Overrides, Sonder-Drops, `first_clear_rewards` und Stage-Typ (`"battle"` / `"resource"`).
- **Zentral vererbt (kein Copy-Paste):**
  - Gegner-Basiswerte, Skills und KI-Zielpriorität bleiben in `src/data/enemies/*.tres` (`EnemyDefinition`).
  - Gemeinsame Drop-Tables und Standard-Skalierungsparameter werden auf **Kapitel-Ebene (`defaults`)** definiert.
  - Map-Metadaten, Hintergrundbilder, Beleuchtung, Akzentfarbe und Reihenfolge bleiben in `src/data/maps/*.tres` (`MapDefinition`).

---

## 2. Dateistruktur, Mobile-Export-Sicherheit & Ablösung von Legacy

### Verzeichnislayout

```text
src/data/drop_tables/
  dt_t1_materials.json               # Wiederverwendbar (ca. 15–25 Zeilen): Tier-1-Materialien
  dt_woods_gear_ch1.json             # Wiederverwendbar: frühe Woods-Ausrüstung
  dt_t1_boss_bonus.json              # Wiederverwendbar: Boss-Bonus-Pool (Tier 1)
  ...
src/data/maps/
  map_whispering_woods.tres          # Visuelle Daten, Tier, order_index, stage_chapter_files[]
  stages/
    map_whispering_woods/
      chapter_01_s001_010.json       # Kompakt: Defaults (drop_table_ids) + Stages 1–10 (inkl. Boss)
      chapter_02_s011_020.json       # Kompakt: Defaults (drop_table_ids) + Stages 11–20 (inkl. Boss)
      ...
      chapter_10_s091_100.json       # Kompakt: Defaults (drop_table_ids) + Stages 91–100 (inkl. Boss)
```

- **Skalierung:** Selbst bei `10` Maps × `100` Stages (`1.000` Stages) entstehen nur `100` kompakte, lesbare Kapitel-Dateien statt `1.000` `.tres`-Dateien samt `.uid`-Seitenwagen.
- **1 Datei pro Drop-Table (`res://data/drop_tables/<drop_table_id>.json`):**
  - Der Dateipfad folgt deterministisch aus der `drop_table_id` und wird über `FileAccess.file_exists()` / `FileAccess.get_file_as_string()` geladen — **weder** `DirAccess`-Scanning zur Laufzeit **noch** ein separat gepflegtes Catalog-/Manifest-File sind nötig (voll `.pck`-sicher auf iOS/Android).
  - Reine JSON-Dateien ohne `.uid`-Seitenwagen (~15–25 Zeilen je Table), extrem saubere Git-Diffs und außerhalb der Kampagne für Dungeons, Events oder Truhen direkt wiederverwendbar.

### Explizite Pfade statt `DirAccess`-Scanning (Mobile-`.pck`-Sicherheit)

`MapDefinition` (`src/scripts/core/domain/world/map_definition.gd`) erhält eine explizite Export-Liste:

```gdscript
@export var stage_chapter_files: Array[String] = []
```

- **Kein Verzeichnis-Scan über `DirAccess` zur Laufzeit:** In exportierten Godot-`.pck`-Paketen (iOS/Android) kann `DirAccess` Verzeichnisinhalte anders oder unvollständig auflisten, während explizite `res://...`-Pfade über `FileAccess.file_exists()` und `FileAccess.get_file_as_string()` deterministisch funktionieren.
- **Export-Preset prüfen:** Beim ersten Einsatz in `src/export_presets.cfg` sicherstellen, dass `*.json` im Ressourcen-Export enthalten ist (`include_filter`).

### Vollständige Ablösung & Entfernung von Legacy

Alle bestehenden Maps (`src/data/maps/map_whispering_woods.tres`, `map_ashen_crypt.tres`, `map_obsidian_citadel.tres`) werden bei Umsetzung von **M1** direkt auf `stage_chapter_files` migriert (initial je `3 × 10 = 30` Stages, später erweiterbar auf `10 × 10 = 100` Stages). Es werden **keine** dauerhaften Bundle- oder Legacy-Fallbacks mitgezogen.

Folgende Altlasten werden in **M1** vollständig entfernt bzw. bereinigt:
- **Datei löschen:** `src/scripts/core/domain/world/stage_bundle_definition.gd`
- **Legacy-Properties & Fallbacks in `src/scripts/core/domain/world/map_definition.gd`:** `stage_bundles`, `regular_enemies`, `boss_enemy`, `_legacy_regular_enemy_ids`, `_legacy_boss_enemy_id`, `regular_enemy_ids`, `boss_enemy_id`, `drop_table`, `boss_interval`, `resolve_bundle_for_stage()`, `get_regular_enemies()`, `get_boss_enemy()` sowie alle Bundle-/Legacy-Fallback-Zweige in `build_encounter()`, `is_boss_stage()` und `get_effective_drop_table()`.
- **Inline-SubResources in den 3 Map-`.tres`-Dateien:** Alle `StageBundleDefinition`-, `StageDropTable`-, `StageDropEntry`-, `RuneDropEntry`- und `CharacterDropEntry`-SubResources in `map_whispering_woods.tres`, `map_ashen_crypt.tres` und `map_obsidian_citadel.tres` entfernen — jede Map-`.tres` enthält danach nur noch visuelle/Lighting-/Metadaten-Properties und `stage_chapter_files`.
- **Unit-Tests aktualisieren:** Legacy-Assertions in `src/tests/unit/test_world_map.gd` und `src/tests/unit/test_game_configuration_and_sandbox.gd` umstellen (Tests können bei Bedarf In-Memory-`chapters: Array[StageChapterDefinition]` an `MapDefinition.new(...)` übergeben).

---

## 3. Datenmodell & JSON-Schema (`schema_version = 1`)

### 3.0 Wiederverwendbare Drop-Table (`src/data/drop_tables/<id>.json`)

```json
{
  "schema_version": 1,
  "id": "dt_t1_materials",
  "entries": [
    { "item_id": "mat_apple", "weight": 4.0, "min_quantity": 1, "max_quantity": 2, "max_rarity": "uncommon" },
    { "item_id": "mat_iron_scrap", "weight": 3.0, "min_quantity": 1, "max_quantity": 2, "max_rarity": "rare" }
  ]
}
```

```json
{
  "schema_version": 1,
  "id": "dt_t1_boss_bonus",
  "entries": [
    { "item_id": "eq_iron_helm", "weight": 2.6, "min_rarity": "rare", "max_rarity": "legendary" }
  ]
}
```

| Feld | Typ | Pflicht | Bedeutung |
| :--- | :--- | :--- | :--- |
| `schema_version` | `int` | Ja | Aktuell `1` |
| `id` | `String` | Ja | Muss exakt dem Dateinamen ohne `.json` entsprechen |
| `base_roll_count` | `int` | Nein | Optionale Vorgabe für normale Item-Rolls |
| `boss_bonus_rolls` | `int` | Nein | Optionale Vorgabe für zusätzliche Boss-Rolls |
| `rarity_weights_override` | `Dictionary` | Nein | Optionale Rarity-Gewichte dieser Table |
| `entries` | `Array` | Nein | Item-Drop-Einträge (`item_id`, `weight`, `min_quantity`, `max_quantity`, optional `min_stage`, `boss_only`, `min_rarity`, `max_rarity`) |
| `character_drops` | `Array` | Nein | Optionale wiederverwendbare Charakter-Drop-Einträge (`class_id`, `drop_chance`, optional `name_pool`, `min_stage`, `boss_only`, `starting_experience`, `min_rarity`, `max_rarity`) |

- **Keine `rune_drops` in globalen Drop-Tables:** Da Runen im Spiel stage-exklusiv sind, gehören `rune_drops` nicht in wiederverwendbare Drop-Tables, sondern lokal in `stage.extra_drops` (oder `defaults.extra_drops`).
- **Neutrale JSON-Defaults:** Beim Parsen aus JSON gelten immer `min_stage = 1` und `boss_only = false` (vermeidet die frühere versteckte `CharacterDropEntry`-Falle `min_stage = 10, boss_only = true`).

### Beispiel 1 — Kampagnen-Kapitel (`chapter_01_s001_010.json`, Auszug)

```json
{
  "schema_version": 1,
  "map_id": "map_whispering_woods",
  "chapter_id": "woods_ch01",
  "chapter_index": 1,
  "name_key": "CHAPTER_WOODS_01_NAME",
  "defaults": {
    "scale_base": 1.0,
    "scale_step": 0.10,
    "boss_scale_multiplier": 1.35,
    "base_roll_count": 2,
    "boss_bonus_rolls": 2,
    "drop_table_ids": ["dt_t1_materials", "dt_woods_gear_ch1"]
  },
  "stages": [
    {
      "stage": 1,
      "type": "battle",
      "recommended_level": 1,
      "scale_multiplier": 0.80,
      "enemies": ["goblin_raider"],
      "drop_table_ids": ["dt_t1_materials"],
      "first_clear_rewards": {
        "aurum": 25,
        "items": [
          { "item_id": "mat_apple", "quantity": 2, "rarity": "common" }
        ]
      }
    },
    {
      "stage": 2,
      "type": "battle",
      "recommended_level": 1,
      "scale_multiplier": 0.95,
      "enemies": ["goblin_raider", "goblin_raider"],
      "drop_table_ids": ["dt_t1_materials"],
      "extra_drops": {
        "rune_drops": [
          { "rune_id": "rune_might", "drop_chance": 0.25 }
        ]
      }
    },
    {
      "stage": 3,
      "type": "battle",
      "recommended_level": 2,
      "scale_multiplier": 0.80,
      "enemies": ["goblin_raider", "forest_archer"],
      "first_clear_rewards": {
        "aurum": 40,
        "items": [
          { "item_id": "eq_iron_helm", "quantity": 1, "rarity": "uncommon" }
        ]
      }
    },
    {
      "stage": 10,
      "type": "battle",
      "is_boss": true,
      "recommended_level": 6,
      "scale_multiplier": 1.0,
      "enemies": [
        { "id": "boss_briar_warlord", "scale_mult": 1.0, "formation_pos": [0.22, 0.50] },
        { "id": "goblin_raider", "scale_mult": 0.90 },
        { "id": "goblin_raider", "scale_mult": 0.90 }
      ],
      "drop_table_ids": ["dt_t1_materials", "dt_woods_gear_ch1", "dt_t1_boss_bonus"],
      "extra_drops": {
        "character_drops": [
          { "class_id": "ranger", "drop_chance": 0.35 }
        ]
      }
    }
  ]
}
```

### Beispiel 2 — Zukünftige Ressourcen-/Workstation-Stage (Vertrag reserviert)

```json
{
  "stage": 35,
  "type": "resource",
  "name_key": "STAGE_OAK_GROVE",
  "workstation": {
    "resource_id": "mat_oak_wood",
    "max_slots": 2,
    "base_yield_per_hour": 12,
    "bonus_stat": "STRENGTH",
    "preferred_class_ids": ["knight", "ranger"]
  }
}
```

### 3.1 Kapitel-Ebene (`CHAPTER_STAGE_COUNT = 10`)

Jede Kapitel-JSON enthält **fest genau `10` Stages** für den Bereich `(chapter_index - 1) * 10 + 1` bis `chapter_index * 10` (passend zum Boss-Takt alle 10 Stages).

| Feld | Typ | Pflicht | Bedeutung |
| :--- | :--- | :--- | :--- |
| `schema_version` | `int` | Ja | Aktuell `1`; für künftige Migrationen/Validierung |
| `map_id` | `String` | Ja | Muss zur besitzenden `MapDefinition.id` passen |
| `chapter_id` | `String` | Ja | Eindeutige ID innerhalb der Map (z. B. `"woods_ch01"`) |
| `chapter_index` | `int` | Ja | 1-basierter Kapitel-Index |
| `name_key` | `String` | Nein | Lokalisierungsschlüssel für UI-Überschriften |
| `defaults` | `Dictionary` | Nein | Kapitelweite Defaults für alle Stages in `stages[]` |
| `stages` | `Array` | Ja | Exakt `10` Stage-Einträge (`(chapter_index - 1) * 10 + 1 .. chapter_index * 10`) |

Innerhalb von `defaults`:
- `drop_table_ids` *(Array[String], optional)* — Standard-Liste wiederverwendbarer Drop-Table-IDs (`res://data/drop_tables/<id>.json`), die von allen 10 Stages geerbt wird.
- `base_roll_count` *(int, optional, Default `2`)* — Kapitelweite Anzahl regulärer Item-Rolls.
- `boss_bonus_rolls` *(int, optional, Default `2`)* — Kapitelweite Zusatz-Rolls auf Boss-Stages.
- `extra_drops` *(Dictionary, optional)* — Optionale kapitelweite Zusatzeinträge (`entries`, `rune_drops`, `character_drops`, optional `base_roll_count`, `boss_bonus_rolls`, `rarity_weights_override`), die oben auf `drop_table_ids` gemergt werden.
- `scale_base` *(float, optional, Default `1.0`)* — Basis-Skalierung auf Stage 1 (relativ zum Map-Tier-Faktor).
- `scale_step` *(float, optional, Default `0.10`)* — Zuwachs pro Stage.
- `boss_scale_multiplier` *(float, optional, Default `1.35`)* — Boss-Faktor.
- `rarity_weights_override` *(Dictionary, optional)* — Optionale Kapitel-Gewichte für Rarity-Rolls.

**Auflösungs-Priorität für Roll-Counts & `rarity_weights_override`:**
`stage.extra_drops` > `chapter.defaults` > referenzierte Drop-Tables (`max` bei Roll-Counts, zuletzt definierte bei `rarity_weights_override`) > Fallback (`2` / `2`).

### 3.2 Stage-Ebene (`stages[]`) & polymorphe Stage-Typen

Gemeinsame Felder für alle Stage-Typen:
- `stage` *(int, Pflicht)* — globale Stage-Nummer innerhalb der Map (`1..N`).
- `type` *(String, optional, Default `"battle"`)* — `"battle"` oder `"resource"`.
- `name_key` *(String, optional)* — optionaler Stage-Name für besondere Knoten oder Ressourcen-Stages.
- `recommended_level` *(int, optional)* — Fallback auf `MapDefinition.get_recommended_level(stage)`.

#### Battle-Stage (`type == "battle"`)
- `is_boss` *(bool, optional, Default `false`)*
- `enemies` *(Array, Pflicht)* — jeder Eintrag ist entweder:
  - Kurzform: `"<enemy_id>"`
  - Objektform: `{ "id": "<enemy_id>", "scale_mult": 1.0, "effective_scale": <optional float>, "level": <optional int>, "formation_pos": [x, y], "is_boss": <optional bool> }`
- `scale_multiplier` *(float, optional, Default `1.0`)* — multipliziert die berechnete Stage-Skalierung der gesamten Welle.
- `effective_scale` *(float, optional)* — absoluter Skalierungsfaktor (ersetzt die Formel komplett; hilfreich für handgetunte Boss-/Onboarding-Spikes).
- `exp_reward` / `aurum_reward` *(int, optional)* — Override; ohne Angabe Summe der skalierten Gegner-Rewards.
- `drop_table_ids` *(Array[String], optional)* — weggelassen: erbt `chapter.defaults.drop_table_ids`; gesetzt: ersetzt die geerbte Liste für diese Stage.
- `extra_drops` *(Dictionary, optional)* — wird **immer** oben auf die aufgelösten `drop_table_ids` gemergt (`entries`, `rune_drops`, `character_drops`, optional `base_roll_count`, `boss_bonus_rolls`, `rarity_weights_override`).
  - In `stage.extra_drops.rune_drops[]` ist `exact_stage` optional und wird automatisch auf die Nummer der besitzenden Stage (`stage`) gesetzt.
  - In `stage.extra_drops.character_drops[]` und `stage.extra_drops.entries[]` gelten die neutralen Defaults `min_stage = 1` und `boss_only = false` (kein redundantes `"boss_only": true` auf einer Boss-Stage nötig).
  - *(Das frühere `drop_table_mode` samt inline `drop_table` entfällt in **M2.5** vollständig.)*
- `first_clear_rewards` *(Dictionary, optional)* — garantierte Einmal-Belohnung beim ersten Abschluss:
  - `aurum`: `int`
  - `items`: `Array[{ "item_id": String, "quantity": int, "rarity": String }]`
  - `runes`: `Array[{ "rune_id": String, "quantity": int, "rarity": String }]`
  - `characters`: `Array[{ "class_id": String, "rarity": String, "starting_experience": int, "name": String }]`
- `workstation` *(Dictionary, optional)* — nur für die unten beschriebene Hybrid-Variante B.

#### Ressourcen-/Workstation-Stage (`type == "resource"` — reservierter Zukunfts-Haken)

> **Hinweis:** Ressourcen-/Workstation-Stages sind **Zukunftsmusik** und werden zu einem späteren Zeitpunkt in einer eigenen Feature-Spec entworfen. In **M1–M3** erfolgt **keine** Laufzeit-Implementierung und **keine** Vorfestlegung zwischen den untenstehenden Varianten — im Schema werden lediglich das `type`-Feld (Standard `"battle"`) sowie ein optionales Passthrough-Dictionary `workstation` reserviert, damit spätere Erweiterungen nicht gegen das Format arbeiten müssen.

- `workstation` *(Dictionary, optional / später bei `type == "resource"` Pflicht)* — grober Platzhalter:
  - `resource_id`: `String` *(Item-ID aus `ItemRegistry`)*
  - `max_slots`: `int` (`>= 1`)
  - `base_yield_per_hour`: `float` (`> 0.0`)
  - `bonus_stat`: `String` *(optional, `StatEnums.Type`-Name wie `"STRENGTH"`)*
  - `preferred_class_ids`: `Array[String]` *(optional, z. B. `["knight", "ranger"]`)*

**Zwei später mögliche Design-Varianten:**
- **Variante A — Reine Ressourcen-Stage (`"type": "resource"`):** Keine Gegner, sofort als Abbau-Knoten gedacht. Auto-Battle-Loop, `AfkService` und `CombatBalancingSimulator` überspringen bzw. filtern automatisch alle Stages mit `type != "battle"`.
- **Variante B — Hybrid („Erst freikämpfen, dann bewirtschaften“):** `"type": "battle"` mit zusätzlichem `workstation`-Block. Der Spieler erobert die Stage einmalig im Kampf; danach wird der passive Abbau auf genau dieser Stage freigeschaltet. **Vorteil:** Der 10er-Boss-Rhythmus und die lineare Kampf-Progression (`1..100`) werden nicht unterbrochen.

**Strikte Trennung von Definition und Spielstand:**
- **Kapitel-JSON** hält ausschließlich die statische Konfiguration (Ressource, Slots, Ertragsrate, Bonus-Stat).
- **SQLite (`app.db`)** hält später ausschließlich den Laufzeit-Zustand (welche Charaktere welchem Knoten zugewiesen sind, Start-Timestamp, ggf. angesammelte Erträge).

---

## 4. Integration in die bestehende Codebase

### 4.1 Neue Domain-Klassen (`src/scripts/core/domain/world/`)

| Datei | Klasse | Aufgabe |
| :--- | :--- | :--- |
| `enemy_spawn_spec.gd` | `EnemySpawnSpec` | Kapselt Gegner-Slot (`enemy_def`, `scale_mult`, `effective_scale`, `level_override`, `formation_pos_override`, `has_formation_override`, `is_boss_override`) |
| `stage_definition.gd` | `StageDefinition` | Typisierte Repräsentation einer einzelnen Stage inkl. `stage_type`, `enemy_spawns`, Rewards, `drop_table`, `first_clear_rewards`, `workstation_config` |
| `stage_chapter_definition.gd` | `StageChapterDefinition` | Hält Kapitel-Metadaten, Defaults und die Stage-Liste eines Kapitel-JSONs |
| `drop_table_loader.gd` | `DropTableLoader` | *(M2.5)* Rein lesendes Laden/Cachen von `res://data/drop_tables/<id>.json` über `FileAccess`, Zusammenführen von `drop_table_ids[]` + `extra_drops` in eine aufgelöste `StageDropTable` |
| `stage_chapter_loader.gd` | `StageChapterLoader` | Rein lesendes Laden/Cachen der JSON-Dateien, Auflösen der Defaults (ab **M2.5** via `DropTableLoader`), Rückfall bei ungültigen IDs ohne Crash |

### 4.2 Minimale Erweiterungen an bestehenden Klassen

- **`src/scripts/core/domain/world/stage_encounter.gd`:** Erweitern um `stage_type: String = "battle"`, `enemy_spawns: Array[EnemySpawnSpec] = []`, `stage_scale_multiplier: float = 1.0`, `stage_effective_scale: float = -1.0`, `first_clear_rewards: Dictionary = {}`, `workstation_config: Dictionary = {}`. Das bestehende `enemies: Array[EnemyDefinition]` bleibt vollständig befüllt, sodass alle UI- und Test-Aufrufer rückwärtskompatibel weiterarbeiten.
- **`src/scripts/core/domain/world/map_definition.gd`:** `@export var stage_chapter_files: Array[String] = []`, Caching der geladenen `StageChapterDefinition`s (inkl. `DropTableLoader.clear_cache()` in `clear_catalog_cache()` ab **M2.5**), direkte Nutzung der Kapitel-Stages in `get_effective_stage_count()` (`chapters.size() * 10`; `stage_count` abgeleitet bzw. synchron gehalten), `is_boss_stage()`, `get_recommended_level()`, `get_effective_drop_table()` und `build_encounter()` — **ohne** `stage_bundles`- oder Legacy-Fallback (Details zur Bereinigung siehe Abschnitt 2).
- **`src/scripts/core/domain/world/stage_chapter_loader.gd` & `stage_definition.gd` *(M2.5)*:** Delegieren die Drop-Table-Komposition an `DropTableLoader` und entfernen `drop_table_mode` sowie Inline-`drop_table` aus dem JSON-Schema vollständig (kein Legacy-Ballast). `test_stat_rolls_and_character_drops.gd` Zeile 106 prüft entsprechend `woods.build_encounter(9).drop_table` statt `boss_enc.drop_table`.
- **`src/scripts/core/domain/combat/enemy_definition.gd`:** `build_scaled_stats(map_tier, stage_number, scale_multiplier = 1.0, effective_scale = -1.0, boss_scale_multiplier = 1.35)` sowie optionale Multiplikatoren für Rewards/Defaults abwärtskompatibel ergänzen.
- **`src/scripts/core/domain/combat/combat_unit.gd` & `combat_engine.gd`:** `CombatUnit.from_enemy()` akzeptiert optionale `EnemySpawnSpec`-Overrides (`scale_mult`, `effective_scale`, `formation_pos_override`, `level_override`). `CombatEngine.setup()` nutzt `encounter.enemy_spawns`, sofern befüllt, sonst Fallback auf `encounter.enemies`.
- **`src/scripts/core/domain/combat/combat_reward_service.gd`:** In `settle_victory()` *vor* `progress.mark_stage_cleared(...)` prüfen:
  `var was_first_clear: bool = progress != null and not progress.is_stage_cleared(encounter.map_id, encounter.stage_number)`.
  Dadurch funktionieren `first_clear_rewards` für lineare Progression **ohne SQLite-Migration**. Die Anzeige der garantierten Erstabschluss-Belohnungen wird in `MapStagesDialogView` (Vorschau) und `BattleOutcomeDialogView` (Ergebnis) ergänzt.
- **Bestehende Unit-Tests:** `src/tests/unit/test_world_map.gd` und `src/tests/unit/test_game_configuration_and_sandbox.gd` an die entfernten `stage_bundles`- / `regular_enemies`- / `boss_enemy`-Properties anpassen.

### 4.3 Bereits identifizierte 100-Stage-Altlasten (in M1 mitbeheben)

Folgende Stellen gehen heute noch von fest `30` Stages oder `map_def.stage_count` statt `get_effective_stage_count()` aus:

1. **`src/scripts/core/domain/world/stage_drop_table.gd` (`get_rarity_weights_for_stage`, Zeilen 30–31):**
   Hardcodet aktuell `clampi(stage_number, 1, 30)` und `... / 89.0`. Muss künftig gegen `map_stage_count` (Standard `30` für Abwärtskompatibilität) normalisieren und optionale `rarity_weights_override`-Werte akzeptieren, damit 100-Stage-Maps über den vollen Bereich sauber skalieren.
2. **`src/scripts/core/domain/world/world_map_progress.gd`:**
   `is_map_unlocked()`, `is_stage_unlocked()`, `is_stage_cleared()` und `mark_stage_cleared()` lesen derzeit `map_def.stage_count` direkt → auf `map_def.get_effective_stage_count()` umstellen (konsistent mit `MapStagesDialogView` und `WorldMapView`).
3. **`src/scripts/core/domain/world/afk_service.gd`:**
   `_resolve_current_progress_stage()` und `resolve_effective_stage()` lesen derzeit `stage_count` direkt → auf `get_effective_stage_count()` umstellen *(und bei späterem `type == "resource"` nur Battle-Stages für Kampf-AFK wählen)*.
4. **`src/scripts/core/domain/combat/balancing/combat_balancing_simulator.gd`:**
   `parse_stages()` liest derzeit `map_def.stage_count` direkt → auf `map_def.get_effective_stage_count()` umstellen und in `run_matrix()` Stages mit `stage_type != "battle"` automatisch überspringen.

---

## 5. Automatisierte Validierung (GUT-Schema- & Referenz-Check)

Da Godot umbenannte IDs innerhalb von JSON-Dateien nicht automatisch nachzieht, ersetzt ein strikter GUT-Validierungstest (`src/tests/unit/test_stage_definitions_validation.gd`) die Editor-Referenzsicherheit von `.tres` — und deckt darüber hinaus Logikfehler ab:

- **Syntax & Version:** Jede Map in `map_catalog.tres` besitzt mindestens `1` Kapitel-Datei (`not stage_chapter_files.is_empty()`). Alle gelisteten Dateien existieren, sind valides JSON, besitzen `schema_version == 1` und passende `map_id`.
- **Strikte Key-Whitelist:** Unbekannte Keys auf Kapitel-, Defaults-, Stage-, Enemy- oder Drop-Ebene lassen den Test sofort fehlschlagen (fängt Tippfehler wie `"enemys"` oder `"dropchance"`).
- **Harte 10er-Kapitel-Regel & Lückenlosigkeit:** Jede Kapitel-Datei besitzt **exakt `10` Stages** (`stages.size() == 10`) mit exakt den fortlaufenden Nummern `(chapter_index - 1) * 10 + 1 .. chapter_index * 10`, passend zur `chapter_index`-Reihenfolge in `stage_chapter_files`; keine doppelten Stage-Nummern oder Lücken über Kapitel hinweg (`1..N`).
- **Referenz-Integrität:**
  - *(M2.5)* Jede Datei unter `src/data/drop_tables/*.json` ist valides JSON, besitzt `schema_version == 1`, ein `id`-Feld passend zum Dateinamen (ohne `.json`), eine strikte Key-Whitelist, gültige `item_id`-/`class_id`-/`rarity`-Referenzen und enthält **keine** `rune_drops`.
  - *(M2.5)* Jede `drop_table_id` in `defaults.drop_table_ids` und `stage.drop_table_ids` verweist auf eine existierende Datei `res://data/drop_tables/<id>.json`.
  - *(M2.5)* Kapitel-/Stage-Whitelists enthalten weder `drop_table_mode` noch Inline-`drop_table`; falls `exact_stage` in `stage.extra_drops.rune_drops[]` explizit gesetzt ist, muss es exakt `stage` entsprechen.
  - Jede `enemy_id` existiert in `EnemyDefinition` (`enemy_catalog.tres`).
  - Jede `item_id`, `rune_id` und `workstation.resource_id` existiert in `ItemRegistry`.
  - Jede `class_id` / `preferred_class_ids` ist gültig (`knight`, `mage`, `ranger`, `cleric`), jede `rarity` gültig in `ItemEnums.RarityType`, jedes `bonus_stat` gültig in `StatEnums.Type`.
- **Typ-Verträge:**
  - `type == "battle"`: mindestens `1` gültiger Gegner; `scale_multiplier > 0.0` (bzw. `effective_scale > 0.0`).
  - `type == "resource"`: `workstation`-Block vorhanden, `max_slots >= 1`, `base_yield_per_hour > 0.0`.
- **Smoke-Check:** `map_def.build_encounter(stage_num)` baut für jede `"battle"`-Stage ein gültiges `StageEncounter` ohne Null-Referenzen.

---

## 6. Zusammenspiel mit LLM-Authoring & Headless Balancing-Harness

Kapitel-JSONs greifen direkt in den bestehenden Balancing-Workflow (`.agents/skills/combat-balancing/SKILL.md` und `src/scripts/tools/balance_sim_cli.gd`) ein:

1. **Entwurf:** LLM oder Designer erstellt/anpasst ein einzelnes Kapitel-JSON (z. B. `chapter_01_s001_010.json`, ~100 Zeilen).
2. **Validierung:** `test_stage_definitions_validation.gd` via GUT ausführen (Referenzen, Schema, Lücken).
3. **Simulation:** Baseline per `balance_sim_cli.gd --runs=100 --out-json=...` fahren (Winrate, Timeout-Anteil, P50/P90 Züge, Todesursachen).
4. **Feintuning:** Gezielt `enemies`, `scale_multiplier`, `effective_scale`, `first_clear_rewards` oder `boss_scale_multiplier` im Kapitel-JSON anpassen.
5. **A/B-Gegenprobe:** Mit identischen Seeds und `--compare=<baseline.json>` verifizieren; Auffälligkeiten per `--export-outliers` im `BattleReplayDialogView` prüfen.

---

## 7. Empfohlener Umsetzungsplan (Meilensteine)

- **M1 *(umgesetzt)* — Datenmodell, Loader, 100-Stage-Fixes, Migration aller 3 Maps, Legacy-Bereinigung & GUT-Validator:**
  `EnemySpawnSpec`, `StageDefinition`, `StageChapterDefinition`, `StageChapterLoader`, Erweiterung von `MapDefinition`/`StageEncounter`/`EnemyDefinition`/`CombatUnit`/`CombatEngine`, Migration aller 3 bestehenden Maps (je `3 × 10 = 30` Stages) in Kapitel-JSONs, vollständige Entfernung von `StageBundleDefinition` und allen Legacy-Properties/-Fallbacks in `MapDefinition` sowie den Map-`.tres`-Dateien, 100-Stage-Fixes in `StageDropTable`, `WorldMapProgress`, `AfkService` und `CombatBalancingSimulator`, `export_presets.cfg`-Prüfung (`*.json`), Aktualisierung von `test_world_map.gd` & `test_game_configuration_and_sandbox.gd` sowie neuer Validator `test_stage_definitions_validation.gd`.
- **M2 *(umgesetzt)* — `first_clear_rewards` & Onboarding-Tuning (`map_whispering_woods` Kapitel 1, Stages 1–10):**
  `was_first_clear`-Auswertung in `CombatRewardService`, Vorschau-/Ergebnis-Anzeige in `MapStagesDialogView` & `BattleOutcomeDialogView`, anschließend Ausgestaltung und Balancing von `chapter_01_s001_010.json` (gemäß `.agents/skills/combat-balancing/SKILL.md`).
- **M2.5 *(umgesetzt)* — Wiederverwendbare Drop-Tables (`drop_table_ids` + `extra_drops`):**
  `DropTableLoader`, Extraktion aller Drop-Tables der 3 Maps nach `src/data/drop_tables/<id>.json`, Umstellung aller 9 Kapitel-JSONs auf `drop_table_ids` + lokale `extra_drops` (inkl. Runen und Boss-Rekruten direkt an ihren Stages), Entfernung von `drop_table_mode` und Inline-`drop_table` aus `StageChapterLoader` & `StageDefinition`, Anpassung von `test_stat_rolls_and_character_drops.gd` & `test_world_map.gd` sowie Erweiterung von `test_stage_definitions_validation.gd`.
- **M3 — Inhaltsausbau der Kampagnen-Maps (`30 → 100` Stages):**
  Schrittweise Ergänzung der Kapitel 4–10 pro Map parallel zum Balancing.
- **M4 — Ressourcen-/Workstation-Stages *(Zukunftsmusik — eigene spätere Feature-Spec)*:**
  Wird separat geplant (inkl. SQLite-Persistenz für Zuweisung/Timestamps, Offline-Ertrag und UI) und dockt an den reservierten `type`-/optionalen `workstation`-Haken der Kapitel-JSONs an.

---

## 8. Festgelegte Produkt-Entscheidungen

1. **Ressourcen-/Workstation-Stages:** Derzeit nur Zukunftsmusik — wird später separat geplant und spezifiziert. Im JSON-Schema bleiben lediglich `type` (Standard `"battle"`) und optionales `workstation` als zukunftssicherer Haken reserviert (keine Laufzeit-Logik und keine Vorfestlegung auf Variante A oder B in M1–M3).
2. **`first_clear_rewards`:** Direkt mitnehmen und in **M2** umsetzen (inkl. `was_first_clear`-Check in `CombatRewardService` sowie Vorschau-/Ergebnis-UI).
3. **Kapitelgröße:** Fest **`10` Stages pro Kapitel-JSON** (`CHAPTER_STAGE_COUNT = 10`), hart validiert in `test_stage_definitions_validation.gd`.
4. **Kein Legacy-Ballast:** Bei Umsetzung von **M1** werden alle 3 bestehenden Maps direkt auf Kapitel-JSONs migriert und `StageBundleDefinition` sowie sämtliche Legacy-Properties, Fallbacks und Inline-SubResources in `MapDefinition` und den Map-`.tres`-Dateien vollständig entfernt.
5. **Wiederverwendbare Drop-Tables (`M2.5`):** 1 JSON-Datei pro wiederverwendbarer Drop-Table unter `src/data/drop_tables/<id>.json` (deterministischer Mobile-`.pck`-Pfad ohne separates Manifest oder `DirAccess`). Kapitel und Stages komponieren Loot ausschließlich über zwei Primitiven: `drop_table_ids` (auf Stage weggelassen = erbt Kapitel-Default, gesetzt = ersetzt) und lokale `extra_drops` (immer gemergt). `drop_table_mode` und Inline-`drop_table` entfallen. Stage-exklusive `rune_drops` liegen in `stage.extra_drops` (ohne redundantes `exact_stage`); JSON-Defaults für `min_stage` und `boss_only` sind neutral (`1` / `false`).
