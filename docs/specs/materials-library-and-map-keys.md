# Spezifikation: Materialien (Slime-Chapter), Library-Forschungsbaum & Map-Schlüssel

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Bezug:** Erweitert `docs/specs/map-stage-definitions.md` um strukturierte Monster-Drops für das Slime-Chapter (`1-1` bis `1-10`), ergänzt `LibraryView` um einen zeit- und ressourcenbasierten Forschungs-Skilltree (u. a. für `docs/specs/stage-prestige.md`) und löst die bisherige reine Stage-50-Map-Freischaltung (`docs/progression-roadmap.md` / `WorldMapProgress`) durch **Boss-Drop → Library-Rezept → Schmiede-Schlüssel → Consumable** ab.

> **Hinweis zum Inhaltsstand:** Alle Stages nach `1-10` gelten derzeit noch als **Work in Progress**. Deshalb wird die initiale Material- und Map-Schlüssel-Kette bewusst ausschließlich mit dem **Slime-Chapter (`1-1` bis `1-10`)** und dem **Slime-King (`boss_slime_king`)** ausgelegt.

---

## 1. Übersicht des Kern-Loops

```text
Slime-Chapter (1-1 bis 1-10) farmen
  ├── Reguläre Mats: Grüner Schleim (Common), Violetter Schleim (Common)
  ├── Seltener Drop: Schleimkern (Rare)
  └── Boss-Drop (1-10): Essenz des Schleimkönigs (Epic)
           │
           ▼
Library → Forschungs-Skilltree (Zeit + Materialien + Aurum)
  ├── Knoten 1: Stage-Prestige freischalten  ──▶ Höhere Drop-Chancen (docs/specs/stage-prestige.md)
  └── Knoten 2: Rezept „Schlüssel zum Steingebirge“ freischalten
           │
           ▼
Schmiede (SmithView) → Schlüssel herstellen (Consumable)
           │
           ▼
Inventar → Schlüssel benutzen (Consume) → Map 2 dauerhaft freischalten
```

---

## 2. Teil A — Materialien & Slime-Chapter (`1-1` bis `1-10`)

### 2.1 Feste Seltenheit für Monster-Materialien

Aktuelle Materialien wie `mat_iron_scrap` nutzen `all_rarities_profile.tres`, wodurch ein einzelnes Material in bis zu `6` verschiedenen Inventar-Slots zerfallen kann. Neue Monster- und Crafting-Materialien erhalten stattdessen **eine feste Seltenheit** (1 sauberer Stack im Inventar, eindeutige Rezept-Kosten):

| Item-ID | Name (DE/EN) | Feste Rarity | Herkunft | Kategorie |
| :--- | :--- | :---: | :--- | :--- |
| `mat_green_slime` | Grüner Schleim / Green Slime | `Common` | Regulärer Drop im gesamten Slime-Chapter (`1-1` bis `1-10`) | `MATERIAL` |
| `mat_purple_slime` | Violetter Schleim / Purple Slime | `Common` | Regulärer Drop ab Stage `1-3` (ab erstem Auftreten von `purple_slime`) | `MATERIAL` |
| `mat_slime_core` | Schleimkern / Slime Core | `Rare` | Seltener unabhängiger Prozent-Drop (`1-1` bis `1-10`, höher auf `1-10`) | `MATERIAL` |
| `mat_slime_king_essence` | Essenz des Schleimkönigs / Slime King Essence | `Epic` | Seltener Boss-Drop **exklusiv auf Stage `1-10`** (`boss_slime_king`) | `MATERIAL` |

*(Dateien unter `src/data/items/`, referenziert in `src/data/item_catalog.tres`; eigene Pixel-Art-Icons unter `src/assets/icons/`.)*

### 2.2 Unabhängige Prozent-Material-Drops (`material_chance_drops`)

Seltene Drops wie `mat_slime_core` oder Boss-Key-Materialien sollen **nicht** in den gewichteten `entries`-Pool gemischt werden, da sie dort Ausrüstung verdrängen würden und Prestige-Multiplikatoren dort nicht transparent wirken.

Erweiterung von `StageDropTable` (`src/scripts/core/domain/world/stage_drop_table.gd`), `DropTableLoader` (`src/scripts/core/domain/world/drop_table_loader.gd`) und des JSON-Schemas (`schema_version = 1`):

```json
{
  "material_chance_drops": [
    {
      "item_id": "mat_slime_core",
      "drop_chance": 0.08,
      "min_quantity": 1,
      "max_quantity": 1,
      "rarity": "rare",
      "min_stage": 1,
      "boss_only": false
    }
  ]
}
```

- **Unterstützt an zwei Stellen:** In `src/data/drop_tables/<id>.json` (wiederverwendbar) sowie lokal in `stage.extra_drops.material_chance_drops` (z. B. `mat_slime_king_essence` direkt an Stage `1-10`).
- **Neutrale JSON-Defaults:** `min_stage = 1`, `boss_only = false`, `min_quantity = 1`, `max_quantity = 1`.
- **Unabhängiger Roll:** Jeder Eintrag rollt separat in `StageDropTable.roll_material_chance_drops(...)` und skaliert später direkt mit dem Prestige-Drop-Multiplikator (`clampf(drop_chance * prestige_chance_mult, 0.0, 1.0)`).
- **Vorschau:** `get_material_chance_drop_previews(...)` liefert Prozentchance, feste Rarity und Mengenbereich für `MapStagesDialogView` & `DropChancesDialogView`.
- **Slime-Chapter-Drop-Tables:** Neue Drop-Table-Dateien unter `src/data/drop_tables/` für `src/data/maps/stages/map_whispering_woods/chapter_01_s001_010.json` (z. B. `dt_slime_ch1_common.json`, `dt_slime_ch1_purple.json`, `dt_slime_ch1_core.json`) + `mat_slime_king_essence` lokal in `stage 10 -> extra_drops.material_chance_drops`.
- **Validator:** `src/tests/unit/test_stage_definitions_validation.gd` um die Key-Whitelist, `item_id`-Prüfung, `drop_chance` (`0.0 < c <= 1.0`) und gültige `rarity`-Werte für `material_chance_drops` erweitern.

---

## 3. Teil B — Library-Forschungsbaum (Skilltree mit Zeit, Ressourcen, Parallelität & Abbruch)

### 3.1 Architektur (echter Skilltree — bewusst ohne Lückenfüller)

Die Forschung wird von Beginn an als **datengetriebener Skilltree** aufgebaut (analog zu `SkillTreeDefinition` / `SkillTreeNodeDefinition`), enthält zum Start aber **ausschließlich die tatsächlich benötigten Knoten** — keine künstlichen Lückenfüller:

- Neue Domain-Klassen unter `src/scripts/core/domain/library/`:
  - `library_research_node_definition.gd` (`Resource`):
    - `id: String`
    - `name_key: String`, `description_key: String`, `icon: Texture2D`
    - `prerequisite_node_ids: Array[String]`
    - `grid_row: int`, `grid_col: int` *(für vertikale Top-Down-Darstellung)*
    - `duration_seconds: int` *(unterstützt kurze bis mehrtägige Timer: z. B. `600 s` = 10 min, `3600 s` = 60 min, bis `604800 s` = 7 Tage)*
    - `aurum_cost: int`
    - `material_costs: Array[Dictionary]` *(`{ "item_id": String, "quantity": int, "rarity": ItemEnums.RarityType }`)*
    - `unlock_kind: UnlockKind` *(`FEATURE`, `CRAFTING_RECIPE`, `STAT_BONUS`, …)*
    - `unlock_target_id: String` *(z. B. `"stage_prestige"` oder `"recipe_key_stone_mountains"`)*
  - `library_research_tree_definition.gd` (`Resource`): Container der Knoten + Katalog-Loader (`src/data/library_research_tree.tres`).
  - `library_research_state.gd` (`RefCounted`): Laufzeitzustand (`completed_node_ids: Dictionary`, `active_slots: Dictionary` → `{ slot_index: { node_id, started_at_utc, duration_seconds, paid_costs } }`).
  - `library_research_service.gd` (`RefCounted`): Start-, Abbruch-, Claim- und Abfrage-Logik (`is_node_completed()`, `is_feature_unlocked()`, `is_recipe_unlocked()`, `get_remaining_seconds()`, `get_max_concurrent_slots()`).

### 3.2 Initiale Knoten (Start-Stand ohne Lückenfüller)

| Knoten-ID | Voraussetzung | Effekt (`unlock_kind` → `unlock_target_id`) | Ressourcen *(Start-Tuning)* | Dauer *(Start-Tuning)* |
| :--- | :--- | :--- | :--- | :---: |
| `lib_prestige_unlock` | *(Wurzel)* | `FEATURE` → `"stage_prestige"` (schaltet Stage-Prestige frei) | `mat_green_slime` ×10, `mat_slime_core` ×2, Aurum ×250 | `600 s` *(10 min)* |
| `lib_recipe_map2_key` | `lib_prestige_unlock` | `CRAFTING_RECIPE` → `"recipe_key_stone_mountains"` (Rezept für Map-2-Schlüssel) | `mat_slime_king_essence` ×1, `mat_slime_core` ×5, `mat_green_slime` ×25, Aurum ×1.000 | `3600 s` *(60 min)* |

*(Spätere Erweiterungen — z. B. für Map 3/4 mit mehreren Boss-Drops und Mehrtages-Timern bis `7 Tage` / `604800 s`, oder zusätzliche Forschungs-Slots — docken ohne Schema-Umbau an denselben Baum an.)*

### 3.3 Zeit, Offline-Fortschritt, Parallelität & Abbruch

- **Offline-fähig über UTC-Timestamps:** Jeder aktive Slot speichert `started_at_utc` und `duration_seconds` (analog zu `AfkState` / `AfkService`). Beim Öffnen der Library oder App-Start ergibt sich die Restzeit deterministisch aus `maxi(0, (started_at_utc + duration_seconds) - now_utc)`.
- **Parallelität von Anfang an eingeplant:**
  - `GameConfiguration`: `library_base_research_slots: int = 1` *(später leicht erweiterbar auf `2–3` über Knoten oder Account-Upgrades)*.
  - Sowohl `LibraryResearchState`, `LibraryResearchService` als auch die SQLite-Tabelle `library_active_research` nutzen `slot_index` als Primärschlüssel und unterstützen beliebig viele parallele aktive Forschungen.
- **Fertigstellung & Einsammeln:**
  - Ist die Restzeit `0`, wechselt der Slot in den Zustand **`READY_TO_CLAIM`**.
  - Aktives Einsammeln markiert den Knoten in `completed_node_ids`, gibt den Slot frei und triggert einen Notification-Hint an Stadt/Library, solange mindestens ein Slot `READY_TO_CLAIM` ist.
- **Abbruch-Mechanik (verbindliche Entscheidung):**
  - Jede laufende Forschung kann jederzeit über einen Bestätigungsdialog abgebrochen werden.
  - **Konfigurierbare Erstattungsquote:** `library_research_cancel_refund_ratio: float = 0.80` in `GameConfiguration` *(Start-Tuning `80 %` auf Aurum und Materialien, jeweils abgerundet; bei `0` wird nichts erstattet)*.
  - **Inventarplatz-Sicherheitsregel:** Vor dem Abbruch wird geprüft, ob alle zu erstattenden Materialien ins Inventar passen (analog zur Runen-Rückgabe in `LibraryView`). Reicht der Platz nicht aus, wird der Abbruch mit klarer Fehlermeldung blockiert — es gehen keine Ressourcen verloren.
  - Da `paid_costs_json` pro aktivem Slot gespeichert ist, bleibt die Erstattung selbst bei späteren Rezept-Balancing-Änderungen exakt.

### 3.4 UI-Integration (`LibraryView`)

- `src/scripts/ui/dialogs/library_view.gd` erhält einen neuen Tab **„Forschung“** neben *Skill-Reset*, *Runen-Fusion* und *Tree-Reset* (Tab-Reihenfolge / Sichtbarkeit bei Bedarf abstimmen).
- Aufbau des Tabs:
  - **Kopfzeile:** Aktive Forschungs-Slots (`1/1` belegt, später `X/Y`) mit Knoten-Icon, Fortschrittsbalken, Live-Countdown (`HH:MM:SS` bzw. `Xd HH:MM`), **Abbrechen**-Button und (wenn fertig) **Abschließen**-Button.
  - **Baum-Bereich:** Vertikal scrollbarer Top-Down-Skilltree (analog zum visuellen Muster von `SkillTreeDialogView`). Jeder Knoten zeigt seinen Zustand: *Gesperrt*, *Erforschbar*, *In Forschung*, *Fertig zum Einsammeln*, *Abgeschlossen*.
  - **Knoten-Detaildialog:** Zeigt Effekt, Dauer, benötigte vs. vorhandene Materialien & Aurum sowie **Forschung starten**.

---

## 4. Teil C — Schmiede-Crafting & Consumable Map-Schlüssel

### 4.1 `CraftingRecipeDefinition` & `CraftingService`

- `src/scripts/core/domain/crafting/crafting_recipe_definition.gd` (`Resource`):
  - `id: String`
  - `required_research_node_id: String` *(optional; leer = sofort verfügbar)*
  - `output_item_id: String`, `output_quantity: int = 1`, `output_rarity: ItemEnums.RarityType = ItemEnums.RarityType.COMMON`
  - `aurum_cost: int = 0`
  - `ingredient_costs: Array[Dictionary]` *(`{ "item_id": String, "quantity": int, "rarity": ItemEnums.RarityType }`)*
  - `one_time_if_map_unlocked_id: String` *(verhindert sinnloses Doppel-Craften eines Map-Schlüssels, wenn die Ziel-Map bereits frei ist oder der Spieler bereits ein Exemplar besitzt)*
- `src/scripts/core/domain/crafting/crafting_service.gd`: Atomare Prüfung von Forschungs-Freischaltung, Materialien, Aurum und Inventarplatz (inkl. Platzfreigabe durch verbrauchte Stacks) über `Inventory`.
- **Erstes Rezept (`src/data/recipes/recipe_key_stone_mountains.tres`):**
  - `required_research_node_id = "lib_recipe_map2_key"`
  - Ergebnis: `1× key_stone_mountains` (`Epic`)
  - Kosten *(Start-Tuning)*: `mat_slime_king_essence` ×1, `mat_slime_core` ×3, `mat_green_slime` ×20, Aurum ×500.

### 4.2 Schmiede (`SmithView`)

- `src/scripts/ui/dialogs/smith_view.gd` wird von einem leeren Platzhalter zu einem ersten funktionalen **Crafting-Tab** ausgebaut:
  - Listet freigeschaltete Rezepte (gesperrte Rezepte erscheinen entweder ausgeblendet gemäß Roadmap oder als kompakter Teaser mit Hinweis auf den benötigten Library-Knoten).
  - Zeigt Zutaten (`Vorhanden / Benötigt`), Aurum-Kosten, Ergebnis-Kachel und **Herstellen**-Button.

### 4.3 Map-Schlüssel als Consumable (`key_stone_mountains`)

- Erweiterung von `src/scripts/core/domain/inventory/consumable_definition.gd`:
  - Neues Export-Feld: `@export var unlock_map_id: String = ""`
  - `has_effect()` gibt `true` zurück, wenn `not unlock_map_id.is_empty()` **oder** die bestehende Buff-Bedingung erfüllt ist.
- Neues Item `src/data/items/con_key_stone_mountains.tres`:
  - `category = ItemEnums.ItemCategory.CONSUMABLE` (feste Rarity `Epic`, `max_stack_size = 1` oder `99`).
  - `unlock_map_id = "map_stone_mountains"`.
- Nutzung im Inventar (`src/scripts/ui/dialogs/item_stack_detail_view.gd`):
  - **„Benutzen“**-Action prüft `progress.is_map_unlocked(def.unlock_map_id)`:
    - Ist die Map bereits freigeschaltet → Aktion blockiert mit klarem Hinweis/Toast (kein Verlust des Schlüssels).
    - Andernfalls → verbraucht `1×` Schlüssel aus `Inventory`, ruft `progress.unlock_map(def.unlock_map_id)` auf und zeigt einen Erfolgs-Toast.

### 4.4 Anpassung von `MapDefinition`, `WorldMapProgress` & `WorldMapView`

- **`src/scripts/core/domain/world/map_definition.gd`:**
  - Neue Enum: `enum UnlockMode { FREE = 0, STAGE_CLEAR = 1, KEY_ITEM = 2 }`
  - Neue Exports:
    - `@export var unlock_mode: UnlockMode = UnlockMode.FREE` *(Map 1 = `FREE`; Map 2+ = `KEY_ITEM`)*
    - `@export var unlock_key_item_id: String = ""`
  - Bestehendes `unlock_next_map_stage` bleibt vorerst für `STAGE_CLEAR`-Abwärtskompatibilität/Migrationen optional erhalten.
- **`src/scripts/core/domain/world/world_map_progress.gd`:**
  - Neues Feld: `unlocked_map_ids: Dictionary = {}` *(map_id → `unlocked_at_utc`)*.
  - Neue Methoden: `unlock_map(map_id: String, unlocked_at_utc: int = -1) -> bool` und `is_map_unlocked(map_id: String)` prüft bei `UnlockMode.KEY_ITEM` direkt `unlocked_map_ids.has(map_id)`.
- **`src/scripts/ui/dialogs/world_map_view.gd`:**
  - Zeigt bei gesperrter `KEY_ITEM`-Map einen klaren Hinweis, welcher Schlüssel benötigt wird (mit Hinweis auf Library-Forschung und Schmiede).

---

## 5. Persistenz (`src/scripts/core/persistence/database_migrations.gd`)

Aktueller Schema-Stand ist `v17`. Die Migration für dieses Feature nutzt die **nächste freie Schema-Version ab `v18+`** (abgestimmt mit den anderen Specs):

```sql
CREATE TABLE IF NOT EXISTS library_completed_research (
	node_id TEXT PRIMARY KEY,
	completed_at_utc INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS library_active_research (
	slot_index INTEGER PRIMARY KEY,
	node_id TEXT NOT NULL UNIQUE,
	started_at_utc INTEGER NOT NULL,
	duration_seconds INTEGER NOT NULL,
	paid_costs_json TEXT NOT NULL DEFAULT '{}'
);

ALTER TABLE world_map_progress ADD COLUMN unlocked_maps_json TEXT NOT NULL DEFAULT '{}';
```

*(Repositories + `GameStateService` persistieren Start, Abbruch, Abschluss und Map-Unlock atomar; bestehende Spielstände ohne `unlocked_maps_json` behalten Map 1 als `FREE`.)*

---

## 6. Meilensteine & Verifikation

### M1 — Slime-Chapter-Materialien & `material_chance_drops`
- 4 Materialien mit fester Rarity inkl. Icons anlegen, `material_chance_drops` in `StageDropTable`/`DropTableLoader` ergänzen, `chapter_01_s001_010.json` bestücken, `test_stage_definitions_validation.gd` erweitern.

### M2 — Library-Forschungsbaum (Domain & Persistenz)
- `LibraryResearchNodeDefinition`, `LibraryResearchTreeDefinition`, `LibraryResearchState`, `LibraryResearchService`, `library_research_tree.tres` (`lib_prestige_unlock`, `lib_recipe_map2_key`) und SQLite-Migration ab `v18+` (inkl. Parallel-Slots und Abbruch-Erstattung).

### M3 — Library-Forschungs-UI
- Neuer Tab **„Forschung“** in `LibraryView` mit aktiven Slot-Karten (Countdown, Abbrechen, Einsammeln) und scrollbarer Skilltree-Ansicht.

### M4 — Schmiede, Map-Schlüssel-Consumable & Map-Unlock
- `CraftingRecipeDefinition`, `CraftingService`, `SmithView`-Crafting-Tab, `ConsumableDefinition.unlock_map_id`, `con_key_stone_mountains.tres`, `MapDefinition.unlock_mode = KEY_ITEM`, `WorldMapProgress.unlocked_map_ids` und gesperrte Map-Hinweise in `WorldMapView`.

### Verifikation
- Headless Import-Check: `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- GUT-Tests:
  - `src/tests/unit/test_stage_definitions_validation.gd` (Validierung `material_chance_drops` & Slime-Chapter)
  - `src/tests/unit/test_world_map.gd` (`UnlockMode.KEY_ITEM`, `unlock_map()`, Persistenz)
  - `src/tests/unit/test_consumables_and_team_buffs.gd` (Nutzung von `key_stone_mountains`, Block bei bereits offener Map)
  - `src/tests/unit/test_library_mastery_fusion_m3.gd` bzw. neuer Test `test_library_research.gd` (Parallel-Slots, Offline-Zeitberechnung, Abbruch mit Erstattung + volles Inventar, Claim, Crafting-Gate)
