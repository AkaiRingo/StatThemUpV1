# Spezifikation: Pets (Sammelbare Monster-Begleiter mit Utility-Skill & Team-Buff)

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Bezug:** Erweitert `Team` und `CombatEngine` um einen zusätzlichen Utility-Begleiter-Slot. Greift eng mit `docs/specs/stage-prestige.md` (mehr Gegner & höhere Drop-Chancen) und `docs/specs/skills-and-runes.md` (gleiche Seltenheitsstufen, Stapelbarkeit & 3-zu-1-Fusion wie bei Runen) zusammen.

---

## 1. Ziel & Abgrenzung zu Gegner-Sammelkarten

- **Alle Monster als Pets:** Jede `EnemyDefinition` (inklusive Bosse) kann zu einer **sehr geringen Drop-Chance** als Pet in denselben **6 Seltenheitsgraden** wie Ausrüstung und Runen (`Common` → `Mythic`) droppen.
- **Doppelte Rolle im Spiel:**
  1. **Seltene Collectables** mit langfristiger Farm-Motivation (verstärkt durch Prestige).
  2. **Taktische Kampf-Utility** gegen komplexe Gegnermechaniken (z. B. Gegner, die das ganze Team einschlafen lassen, hohen Feuerschaden verursachen oder starke Buffs stapeln).
- **Verbindliche Abgrenzung zu Sammelkarten (`docs/progression-roadmap.md`):**
  - **Pets ersetzen die geplanten Gegner-Sammelkarten ausdrücklich nicht.**
  - **Sammelkarten** bleiben der deutlich häufigere Drop (`1–2 %`), schalten die Gegner-Details frei und verleihen winzige permanente Account-Stat-Boni.
  - **Pets** sind bewusst **wesentlich seltener** *(Start-Tuning z. B. Basis `0,05 %–0,25 %` pro besiegtem Monster)* und agieren als aktiver Begleiter im Team.

---

## 2. Datenmodell (analog zu Runen)

Das Pet-System spiegelt das bewährte Muster von `RuneDefinition` / `RuneItem` (`docs/specs/skills-and-runes.md`):

- **Neue Inventar-Kategorie:** `ItemEnums.ItemCategory.PET` in `src/scripts/core/domain/inventory/item_enums.gd` (mit eigenem Filter-Icon im `InventoryFilterDialogView`).
- **Feste Werte pro `(pet_definition_id, rarity_type)` — stapelbar:**
  - Pets besitzen **keine zufälligen Stat-Rolls**.
  - Nicht ausgerüstete identische Pets derselben `(pet_definition_id, rarity_type)` sind im Inventar **stapelbar** (kein Inventar-Spam).
  - Verkaufbar (Aurum) und über ein `ScrapProfile` verschrottbar (inkl. Batch-Scrap).
- **Neue Klassen unter `src/scripts/core/domain/inventory/` (bzw. `pets/`):**
  - `pet_definition.gd` (`class_name PetDefinition extends ItemDefinition`, Ressourcen unter `src/data/items/pets/`):
    - `enemy_definition_id: String` *(wiederverwendet Monster-Sprite & `visual_tint` aus `EnemyDefinition`)*
    - `base_drop_chance: float` *(sehr gering, z. B. `0.0005`–`0.0025`)*
    - `pet_skill_id: String` *(Verweis auf den Utility-Skill des Pets)*
    - `cycle_interval: float` *(fester Auslöse-Takt in der eigenen Pet-Gauge, z. B. entspricht „alle 4 Runden“)*
    - `team_buff_by_rarity: Dictionary` *(feste passive Team-Boni je `ItemEnums.RarityType`)*
    - `skill_scaling_by_rarity: Dictionary` *(z. B. Anzahl gereinigter Effekte / Schildstärke / Cooldown-Reduktion je Rarity)*
  - `pet_item.gd` (`class_name PetItem extends Item`): Analog zu `RuneItem`.
- **Entdeckungs-/Codex-Tracking:** `discovered_pet_ids: Dictionary` in `WorldMapProgress` (analog zu `discovered_rune_ids`, protokolliert den ersten Fund pro Monster-Pet).
  - *(In `MapStagesDialogView` sind mögliche Pet-Drops der Stage sichtbar gelistet — unentdeckte Pets können optional schlicht als ausgegraute Silhouette oder direkt mit Icon + Chance gezeigt werden.)*

---

## 3. Drop-Mechanik (verbindliche Entscheidung: pro besiegtem Monster)

- **Einzel-Roll pro besiegtem Gegner:** Bei jedem Sieg rollt **jeder besiegte Gegner der Welle einzeln** auf seine zugehörige `PetDefinition.base_drop_chance` — vollkommen unabhängig vom regulären Item-, Runen- und Charakter-Drop-Pool.
- **Prestige-Synergie (`docs/specs/stage-prestige.md`):**
  1. Mehr Gegner pro Welle (`+1` alle `5` Prestige-Stufen) bedeuten **direkt mehr unabhängige Pet-Rolls** pro Sieg.
  2. Ist eine Stage am `6`-Gegner-Cap und besitzt `overflow_enemies > 0`, werden die überzähligen virtuellen Gegner fair als anteilige **Bonus-Rolls / erhöhte Chance** angerechnet.
  3. Zusätzlich multipliziert der Prestige-Drop-Multiplikator (`chance_mult(P)`) jede einzelne Pet-Drop-Chance.
- **Alle 6 Seltenheitsgrade ab Start:**
  - Unabhängige, steil abfallende Gewichtung in `GameConfiguration` (`pet_rarity_weights`, analog zu `rune_rarity_weights`):
    - `Common`: `55,0 %` · `Uncommon`: `28,0 %` · `Rare`: `11,5 %` · `Epic`: `4,2 %` · `Legendary`: `1,0 %` · `Mythic`: `0,3 %`
  - Optional leichte Verschiebung Richtung höherer Rarities auf hohen Prestige-Stufen.

---

## 4. 3-zu-1 Pet-Fusion (analog zu `RuneFusionService`)

- **Kernregel (100 % Erfolgschance, kein Fehlschlag-RNG):**
  - **`3` identische nicht ausgerüstete Pets** (gleiche `pet_definition_id`, gleiche `rarity_type < MYTHIC`) + **Aurum** → **`1` Pet desselben Typs** auf der nächsthöheren Seltenheitsstufe (`Common → Uncommon → Rare → Epic → Legendary → Mythic`).
- **Schutz aktiver Pets:** Im Team ausgerüstete Pets werden niemals verbraucht.
- **Komfort & Sicherheit:** Batch-Verschmelzung inkl. Mengenauswahl und **„Max“**-Button, Inventarplatz-Vorabprüfung über `Inventory.try_replace_items` (analog zu `RuneFusionService`).
- **Service & UI:** `PetFusionService` (`src/scripts/core/domain/pets/pet_fusion_service.gd`), UI-Integration konsistent zum bestehenden **Runen-Fusion**-Tab in `LibraryView` (eigener Tab oder gemeinsamer Fusions-Bereich).

---

## 5. Team-Integration & Kampf-Rolle

### 5.1 Aktiver Pet-Slot

- **Start-Cap (verbindliche Entscheidung):** **`1` aktiver Pet-Slot zusätzlich zum 6er-Team** (`Team.MAX_ACTIVE_PETS = 1`).
- **Zukunftssicher ausgelegt:** In `Team` (`src/scripts/core/domain/team/team.gd`) wird intern ein Array `_active_pets` mit dynamischem Cap geführt, sodass später ein 2. Slot (z. B. über den Library-Forschungsbaum) ohne Datenmodell-Umbau freigeschaltet werden kann.
- **Unverwundbarer Begleiter:**
  - Keine eigenen HP, nicht anvisierbar, stirbt nicht mit einzelnen Helden.
  - Belegt **keinen** Platz im kompakten `PartyBarView`.
  - Wird in `BattleArenaView` als etwas kleineres Begleiter-Token am linken/hinteren Rand der Helden-Formation dargestellt.

### 5.2 Taktung im Action-Gauge-System

`CombatEngine` (`src/scripts/core/domain/combat/combat_engine.gd`) nutzt eine **Action Gauge (`ACTION_GAUGE_THRESHOLD = 1000.0`)** — `turn_number` zählt dabei jeden einzelnen Zug einer beliebigen Einheit. Damit ein Pet-Skill wie „alle 4 Runden“ unabhängig davon funktioniert, ob 1 oder 6 Helden leben:

- Das aktive Pet besitzt eine **eigene deterministische Pet-Gauge** (entspricht z. B. einem festen Zyklus von `4` Standard-Runden / konfigurierbarer virtueller Initiative in `PetDefinition`).
- Vollständig deterministisch für `CombatEngine.step_turn()`, Headless-Balancing-Simulationen und Event-Sourced Replays (`docs/specs/combat-replay.md`).

### 5.3 Utility-Skills, Team-Buffs & Combat-Erweiterungen

- **Passiver Team-Buff:** Wirkt über `StatEnums.ModifierCategory.BUFF` (oder eigenes Pet-Modifier-Subgroup) auf alle aktiven Helden und skaliert fest von `Common` bis `Mythic`.
- **Utility-Skills:**
  - `CLEANSE` *(bereits in `CombatEnums.SkillEffectKind` vorhanden)*: Entfernt `1` (höhere Rarities: `2`) negative(n) Effekt(e) von einem Verbündeten bzw. dem gesamten Team.
  - `DISPEL` *(neu in `CombatEnums.SkillEffectKind`)*: Entfernt `1` (höhere Rarities: `2`) positive(n) Effekt(e) von einem oder mehreren Gegnern.
  - Heil-/Schild-/Resistenz-Ticks (z. B. Anti-Fire-Schild oder Gruppen-Reinigung).
- **Geplante Combat-Hooks für komplexe Gegner-Synergien:**
  - `CombatEnums.StatusKind.SLEEP`: Schlaf-Crowd-Control (überspringt Zug; bricht optional bei direktem Schaden).
  - Elementar-Resistenzen (z. B. `FIRE_RESIST`, `ICE_RESIST`, `POISON_RESIST` in `StatEnums` / Schadens-Resolver von `CombatEngine`) sowie Status-Resistenz, damit Pets gezielt als Konter gegen schwere Bosse glänzen.

### 5.4 Beispiel-Pets (Slime-Chapter-Referenz)

| Pet-ID | Monster | Basis-Drop *(Start-Tuning)* | Passiver Team-Buff *(skaliert mit Rarity)* | Utility-Skill *(alle ~4 Runden)* |
| :--- | :--- | :---: | :--- | :--- |
| `pet_green_slime` | `green_slime` | `0,15 %` | Kleiner Team-DEF-/HP-Bonus | Entfernt `1` negativen Effekt von einem Verbündeten *(ab Epic: `2` bzw. Team)* |
| `pet_purple_slime` | `purple_slime` | `0,12 %` | Gift-Resistenz fürs Team | `DISPEL`: Entfernt `1` positiven Effekt von einem Gegner *(ab Epic: `2`)* |
| `pet_boss_slime_king` | `boss_slime_king` | `0,25 %` | Max-HP- & Status-Resistenz-Bonus fürs Team | Team-Cleanse (`1` Debuff) + kleiner Team-Schild |

---

## 6. UI, Replays & Persistenz

### 6.1 UI
- **`TeamView` / `FormationView`:** Kompakter Pet-Slot (zeigt ausgerüstetes Pet oder leeren Slot mit Hint). Antippen öffnet ein vorgefiltertes Inventar-Grid (`ItemCategory.PET`) zum Ausrüsten, Wechseln oder Ablegen (mit Inventarplatz-Prüfung, damit kein Pet verloren geht).
- **`MapStagesDialogView` & `DropChancesDialogView`:** Zeigt alle droppbaren Monster-Pets der Stage inkl. Einzel-Monster-Chance, Wellengesamt-Chance (inkl. Prestige- & Overflow-Faktor) und allen 6 Rarity-Zeilen.
- **`BattleArenaView`:** Kleines Begleiter-Token am Rand der Helden-Formation; spielt bei Auslösung eine kompakte Cast-Animation + VFX ab.
- **`BattleOutcomeDialogView`:** Gedroppte Pets erscheinen im Loot-Grid (mit „Neu!“-Hinweis bei Erstfund).

### 6.2 Combat-Replays (`src/scripts/core/domain/combat/replay/combat_replay_record.gd`)
- Neues Event: `CombatActionEvent.Kind.PET_SKILL` (mit `actor_uid` des Pets, `skill_id`, Zielen und `post_units`-Snapshot).
- Neues Feld in `setup`: `side_a_pets: Array[Dictionary]` (eingefrorener Snapshot aus `pet_definition_id`, `enemy_definition_id`, `rarity_type`, `display_name`).

### 6.3 Persistenz (`src/scripts/core/persistence/database_migrations.gd`)

Aktueller Schema-Stand ist `v17`. Erweiterungen erfolgen in der **nächsten freien Schema-Version ab `v18+`**:

```sql
CREATE TABLE IF NOT EXISTS team_pets (
	team_id TEXT NOT NULL,
	slot_index INTEGER NOT NULL,
	pet_item_id TEXT NOT NULL,
	pet_definition_id TEXT NOT NULL,
	rarity_type INTEGER NOT NULL,
	PRIMARY KEY (team_id, slot_index),
	FOREIGN KEY (team_id) REFERENCES teams(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS discovered_pets (
	pet_definition_id TEXT PRIMARY KEY,
	discovered_at_utc INTEGER NOT NULL
);
```

---

## 7. Meilensteine & Verifikation

### M1 — Inventar-Kategorie, `PetDefinition`/`PetItem` & Persistenz
- `ItemEnums.ItemCategory.PET`, Filter-Icon, `PetDefinition`, `PetItem`, `discovered_pets`, `team_pets` (SQLite ab `v18+`), `PetFusionService` (3-zu-1).

### M2 — Drop-Integration & Prestige-Synergie
- Einzel-Roll pro besiegtem Gegner (+ Overflow-Ausgleich & Prestige-Multiplikator) in `CombatRewardService` / `AfkService`; Anzeige in `MapStagesDialogView` & `DropChancesDialogView`; erste 3 Slime-Pets anlegen.

### M3 — Combat-Integration & neue Effekte
- `Team.active_pets` (`MAX_ACTIVE_PETS = 1`), deterministische Pet-Gauge in `CombatEngine`, `SkillEffectKind.DISPEL`, Vorbereitungs-Hooks für `StatusKind.SLEEP` und Elementar-Resistenzen, `CombatActionEvent.Kind.PET_SKILL` + Replay-Snapshot.

### M4 — UI-Finish
- Pet-Slot in `TeamView`/`FormationView`, Begleiter-Token in `BattleArenaView`, Fusions-UI (analog Runen-Fusion).

### Verifikation
- Headless Import-Check: `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- GUT-Tests:
  - Neuer Test `test_pets_and_fusion.gd` (Stapelbarkeit, 3-zu-1-Fusion inkl. Schutz aktiver Pets & volles Inventar, Einzel-Monster-Drops + Prestige-Overflow)
  - `src/tests/unit/test_combat_engine.gd` (Pet-Gauge-Taktung, `CLEANSE`, `DISPEL`, Team-Buffs, Unverwundbarkeit)
  - `src/tests/unit/test_combat_replay.gd` (`PET_SKILL` & `side_a_pets`-Snapshot)
  - `src/tests/unit/test_runes_and_filter_m2.gd` (Filter-Dialog mit neuer Kategorie `PET`)
