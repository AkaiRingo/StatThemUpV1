# Spezifikation: Stage-Prestige (Vertikale Progression 1–25)

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Bezug:** Ergänzt `docs/specs/map-stage-definitions.md` um vertikale Stage-Wiederholbarkeit (`1-1` → `1-1-1` … `1-1-25`) und wird über den Library-Forschungsknoten `lib_prestige_unlock` aus `docs/specs/materials-library-and-map-keys.md` freigeschaltet. Synergiert direkt mit `docs/specs/pets.md` (mehr Gegner + höhere Drop-Chancen).

---

## 1. Ziel & Progressions-Regeln

- **Vertikale Stage-Tiefe:** Jede bereits geschaffte Battle-Stage (`Prestige 0`) kann in bis zu **`25`** schwereren Prestige-Stufen gespielt werden (`1-1-1` bis `1-1-25`).
- **Globale Freischaltung über die Library (verbindliche Entscheidung):**
  - Prestige wird erst sichtbar und nutzbar, nachdem der Library-Forschungsknoten **`lib_prestige_unlock`** (`docs/specs/materials-library-and-map-keys.md`) abgeschlossen wurde.
  - Vor Abschluss bleibt jegliche Prestige-UI verborgen (Minimal Information Overload).
- **Sequenzielle Freischaltung je Stage:**
  - `Prestige 0` ist die normale Stage (z. B. `1-1`).
  - Erst nach erfolgreichem Abschluss von `Prestige 0` wird `Prestige 1` (`1-1-1`) frei; jeder Sieg auf `P` schaltet `P + 1` frei bis `max_prestige_level = 25` (konfigurierbar in `GameConfiguration`).
- **Anzeigeformat:**
  - `P == 0` → `1-1`
  - `P >= 1` → `1-1-1` bis `1-1-25`
- **Cleared-Stage-Buff:** Der bestehende Stage-Buff für bereits abgeschlossene Stages gilt exakt auf `(map_id, stage_number, prestige_level)`, d. h. nur wenn `prestige_level <= get_highest_cleared_prestige(map_id, stage_number)`.

---

## 2. Gegner-Anzahl, Limit `6` & Overflow-Umrechnung

### 2.1 Alle 5 Stufen `+1` Gegner (mit konfigurierbarem Arena-Limit)

- **Anforderung:** Alle `5` Prestige-Stufen wird `+1` zusätzlicher Gegner angefordert:
  $$\text{extra\_requested} = \left\lfloor \frac{P}{5} \right\rfloor$$
  - `P0–P4`: `+0` · `P5–P9`: `+1` · `P10–P14`: `+2` · `P15–P19`: `+3` · `P20–P24`: `+4` · `P25`: `+5`
  - Beispiel `1-1` (Basis: `1` `green_slime`): `1-1-0..4` = `1`, `1-1-5..9` = `2`, `1-1-10..14` = `3`, `1-1-15..19` = `4`, `1-1-20..24` = `5`, `1-1-25` = `6`.
- **Konfigurierbares Gegner-Limit (`max_enemies_per_wave = 6` in `GameConfiguration`):**
  - Zunächst auf **`6`** Gegner begrenzt (symmetrisch zu `Team.MAX_ACTIVE_CHARACTERS = 6` und passend zur schmalen Portrait-Arena).
  - Der Wert liegt zentral in `GameConfiguration`, sodass er später problemlos angehoben werden kann, falls das Endgame extremer eskalieren soll.

### 2.2 Overflow-Umrechnung (verbindliche Entscheidung)

Besitzt eine Stage bereits mehrere Gegner (z. B. `1-6` mit `4` Schleimen), würde `+5` auf `P25` das Limit von `6` überschreiten (`9 > 6`). Statt den Zuwachs zu verschlucken, wird der Überhang mathematisch umgerechnet:

```gdscript
var actual_extra: int = clampi(extra_requested, 0, maxi(0, max_enemies_per_wave - base_count))
var overflow_enemies: int = maxi(0, extra_requested - actual_extra)
var actual_enemy_count: int = base_count + actual_extra
```

- **Stat-Boost für die verbleibenden Gegner (`overflow_stat_mult`):**
  $$\text{overflow\_stat\_mult} = \left(1 + \frac{\text{overflow\_enemies}}{\text{actual\_enemy\_count}}\right)^{\alpha} \quad (\text{Start-Tuning } \alpha = 0{,}70,\text{ konfigurierbar in } GameConfiguration)$$
  - Beispiel `1-6` (`base_count = 4`, Limit `6`, `P25`: `extra_requested = 5`): `actual_extra = 2`, `actual_enemy_count = 6`, `overflow_enemies = 3` → `overflow_stat_mult ≈ (1 + 3/6)^0.70 ≈ 1.33×` oben auf die reguläre Prestige-Stat-Skalierung.
- **Fairer Reward- & Pet-Drop-Ausgleich:** `overflow_stat_mult` skaliert neben den Gegner-Stats auch EXP und Aurum der Gegner über `PrestigeScaling.compute_total_reward_multiplier(P, overflow_stat_mult)` (sodass Stage-Details und Enemy-Details exakt übereinstimmen). Zudem fließt `overflow_enemies` proportional als Bonus-Chance/Extra-Roll in die Pet-Drops (`docs/specs/pets.md`) ein, sodass 4-Gegner-Stages am Cap beim Farmen nicht schlechter abschneiden als 1-Gegner-Stages.

### 2.3 Auswahlregel bei mehreren Gegnertypen

Ohne manuellen Pflegeaufwand für jede einzelne Stage gilt folgende deterministische Regel:

1. **Bosse werden nie dupliziert:** Ein Eintrag mit `is_boss == true` darf niemals durch Prestige-Verstärkung verdoppelt werden.
2. **Optionaler JSON-Override pro Stage:** Enthält eine Stage im Kapitel-JSON das optionale Feld `"prestige_reinforcements": ["purple_slime", "green_slime"]`, werden Zusatzgegner zyklisch aus dieser Liste entnommen (`pool[k % pool.size()]`).
3. **Automatischer Fallback:** Ist kein Override angegeben, wird eine geordnete Liste der eindeutigen Nicht-Boss-Gegner der Basis-Stage aufgebaut (Reihenfolge des ersten Auftretens) und zyklisch durchlaufen (`pool[k % pool.size()]`).
   - Beispiel `[green_slime, purple_slime]`: `P5` +`green_slime`, `P10` +`purple_slime`, `P15` +`green_slime`, `P20` +`purple_slime`.
   - Beispiel **Solo-Boss ohne Adds:** `pool` ist leer → alle `extra_requested` zählen als `overflow_enemies` und verstärken den Boss direkt über `overflow_stat_mult`.

### 2.4 6-Slot-Formationsraster für Gegner

In `src/scripts/core/domain/combat/combat_unit.gd` wird ein sauberes 6-Slot-Standardraster auf der rechten Arena-Hälfte definiert (spiegelsymmetrisch zu `Team.DEFAULT_FORMATION_POSITIONS`), sodass auch `5–6` Gegner (bzw. Boss + Adds) ohne Überlappung in der Arena stehen.

---

## 3. Berechnete Skalierung (`PrestigeScaling`-Helper)

Alle Skalierungsparameter werden zentral in `src/scripts/core/domain/game_configuration.gd` hinterlegt und von einem neuen, reinen Helper `src/scripts/core/domain/world/prestige_scaling.gd` berechnet — sodass `MapDefinition.build_encounter(stage_number, prestige_level)`, UI-Vorschauen und `balance_sim_cli.gd` exakt dieselben Zahlen nutzen.

### 3.1 Gegner-Stat-Multiplikator

Wirkt oben auf `EnemyDefinition.build_scaled_stats(...)` (`src/scripts/core/domain/combat/enemy_definition.gd`):

$$\text{prestige\_stat\_mult}(P) = (1 + 0{,}10 \cdot P) \cdot 1{,}04^{P} \cdot \text{overflow\_stat\_mult}$$

| Prestige `P` | Basis-Stat-Faktor *(ohne Overflow)* | Extra-Gegner *(angefordert)* | Recommended-Level-Zuschlag | Unabhängiger Drop-Mult |
| :---: | :---: | :---: | :---: | :---: |
| **0** | `1.00×` | `+0` | `+0` | `1.00×` |
| **1** | `1.14×` | `+0` | `+1` | `1.08×` |
| **5** | `1.82×` | `+1` | `+4` | `1.40×` |
| **10** | `2.96×` | `+2` | `+8` | `1.80×` |
| **15** | `4.50×` | `+3` | `+12` | `2.20×` |
| **20** | `6.57×` | `+4` | `+16` | `2.60×` |
| **25** | `9.33×` | `+5` | `+20` | `3.00×` |

*(Start-Tuning — bewusst moderat gewählt, weil die zusätzlichen Gegner die gesamte Wellen-Kampfkraft alle 5 Stufen deutlich anheben. Feintuning erfolgt über den Headless-Simulator `src/scripts/tools/balance_sim_cli.gd`, der hierfür um `--prestige=<n>` bzw. Ranges erweitert wird.)*

### 3.2 Recommended Level (Skill-EXP-Fairness)

$$\text{recommended\_level}(P) = \text{base\_recommended\_level} + \lceil P \cdot 0{,}8 \rceil$$

Dadurch bleiben hochgepushte frühe Stages (z. B. `1-1-20`) auch beim Skill-EXP-Diminishing-Returns-System (`docs/specs/skills-and-runes.md`) fair und lohnend.

### 3.3 Drop-Chancen-Skalierung (3 Hebel)

Da reguläre Drops in `StageDropTable` (`src/scripts/core/domain/world/stage_drop_table.gd`) über **gewichtete Rolls** laufen, erhöht ein pauschales Skalieren der Gewichte die Drop-Chance nicht. Prestige wirkt deshalb über **3 klare Hebel**:

1. **Unabhängige Prozent-Drops** (`material_chance_drops`, Runen, Charakter-Drops, Pets):
   $$\text{chance\_mult}(P) = 1{,}0 + P \cdot 0{,}08 \quad (\text{P25} = 3{,}0\times,\text{ gecappt bei } 100\,\%)$$
2. **Reguläre Item-Rolls (`StageDropTable`):**
   - Zusätzliche Rolls: `bonus_rolls = floor(P / 5)` (auf `P25` also `+5` Bonus-Rolls).
   - Höhere Mengen bei stapelbaren Materialien: `+floor(P / 5)` auf `max_quantity` (und optional halbe Stufe auf `min_quantity`).
3. **Rarity-Shift:**
   - Prestige verschiebt den Progressions-Wert in `get_rarity_weights_for_stage(...)` nach oben (z. B. `+P * 0.025` geclampt auf `1.0` und frühere Entsperrung von `Rare`/`Epic`/`Legendary`/`Mythic`), sodass auch `1-1-20` im Mid-/Endgame attraktive Seltenheiten abwerfen kann.

### 3.4 EXP & Aurum

- EXP und Aurum werden über **alle Gegner der aufgelösten Prestige-Welle** (inkl. Prestige-Verstärkungen) aufsummiert und pro Gegner mit dem kombinierten Multiplikator aus Prestige und Overflow skaliert:
  $$\text{total\_reward\_mult}(P, \text{overflow\_stat\_mult}) = (1{,}0 + P \cdot \text{prestige\_reward\_mult\_per\_level}) \cdot \text{overflow\_stat\_mult}$$
- Dadurch entspricht die Stage-Belohnung in `MapStagesDialogView` (`docs/specs/exp-and-aurum-loot-icons.md`), `CombatRewardService` und `AfkService` ohne Rundungsabweichung exakt der Summe aller Einzelbelohnungen im `EnemyDetailView`.
- Optionale Stage-Overrides (`exp_reward` / `aurum_reward`) werden direkt mit `PrestigeScaling.scale_reward_amount(override, P, overflow_stat_mult)` skaliert.

---

## 4. First-Clear-Geschenke alle 5 Prestige-Stufen

- **Meilensteine:** **`P5`, `P10`, `P15`, `P20`, `P25`**.
- **Standardmäßig berechnet (kein Copy-Paste für 100+ Stages):**
  - `PrestigeScaling.build_milestone_first_clear_reward(map_def, stage_number, prestige_level)` erzeugt tier- und meilensteinbasiert garantierte Einmal-Belohnungen:
    - Skaliertes **Aurum** *(z. B. Basis-Aurum × Meilenstein-Multiplikator)*
    - Kapitel-Materialien bzw. seltene Drops aus dem Drop-Pool der Stage *(z. B. `mat_slime_core` auf Slime-Stages)*
    - Optional kleine Menge **Meisterschafts-Essenz (`mastery_exp_pool`)** auf höheren Meilensteinen (`P15/P20/P25`)
  - **Optionaler JSON-Override:** Im Kapitel-JSON kann eine Stage optional `"prestige_first_clear_overrides": { "5": { ... }, "25": { ... } }` angeben, um Highlight-Stages handzutunen.
- **Einmaligkeits-Prüfung ohne eigene Claim-Tabelle:**
  - Da Prestige streng sequenziell (`0 → 1 → … → 25`) steigt, reicht in `CombatRewardService.settle_victory()` *vor* dem Speichern:
    ```gdscript
    var prev_best: int = progress.get_highest_cleared_prestige(encounter.map_id, encounter.stage_number)
    var is_milestone_first_clear: bool = (
        encounter.prestige_level > 0
        and encounter.prestige_level % 5 == 0
        and encounter.prestige_level > prev_best
    )
    ```
  - Darstellung erfolgt über die bestehende `first_clear_rewards`-Sektion in `MapStagesDialogView` (Vorschau auf nächsten 5er-Meilenstein) und `BattleOutcomeDialogView` (Ergebnis).

---

## 5. Integration in Gameplay, UI, AFK & Replays

### 5.1 Domain-Erweiterungen
- `src/scripts/core/domain/world/stage_encounter.gd`: neues Feld `prestige_level: int = 0` sowie `overflow_enemies: int = 0`, `overflow_stat_multiplier: float = 1.0`, `drop_chance_multiplier: float = 1.0`, `prestige_bonus_rolls: int = 0`.
- `src/scripts/core/domain/world/map_definition.gd`: `build_encounter(stage_number: int, prestige_level: int = 0)` baut automatisch Gegner-Verstärkungen, Skalierungen, Drops, EXP/Aurum und ggf. das 5er-First-Clear-Geschenk auf.
- `src/scripts/core/domain/world/world_map_progress.gd`:
  - `cleared_prestige_by_stage: Dictionary` (Key `"<map_id>:<stage_number>"` → `int`, `-1` nicht gecleart bzw. `0..25` für höchste geclearte Prestige-Stufe).
  - `selected_prestige: int = 0`.
  - Methoden: `get_highest_cleared_prestige(map_id, stage_number)`, `is_prestige_unlocked(map_id, stage_number, prestige_level)`, `mark_stage_prestige_cleared(map_id, stage_number, prestige_level)`, `select_stage(map_id, stage_number, prestige_level = 0)`.
- `src/scripts/core/domain/world/stage_definition.gd` & `stage_chapter_loader.gd`: optionale JSON-Felder `prestige_reinforcements` und `prestige_first_clear_overrides`.

### 5.2 UI
- **`MapStagesDialogView`:**
  - Sobald `lib_prestige_unlock` abgeschlossen ist **und** die gewählte Stage mindestens auf `P0` gecleart wurde, erscheint ein kompakter **Prestige-Stepper** (`< P0 / P25 >`, nur bis `highest_cleared + 1` wählbar).
  - Alle Vorschauen (Gegner-Liste, EXP/Aurum-Kacheln, Drop-Chancen, nächstes 5er-Geschenk) aktualisieren sich sofort.
- **`BattleStageView`:**
  - Dreiteiliger Stage-Titel bei `P >= 1`: z. B. `1-1-5` (ggf. mit kompaktem Prestige-Stepper oder Tippen zum Öffnen des Stage-Detail-Dialogs).
  - **`Prev`- / `Next`-Buttons navigieren weiterhin horizontal** durch die Stages (setzen `prestige_level` auf `0` oder höchste freigeschaltete/zuletzt genutzte Stufe — Default `0` für saubere Orientierung).

### 5.2.1 Hervorhebung von Overflow Enemies

Sobald eine Prestige-Welle das Arena-Limit überschreitet (`encounter.overflow_enemies > 0` bzw. `overflow_stat_multiplier > 1.0`), werden die dadurch verstärkten **Overflow Enemies** auf allen drei Ebenen klar hervorgehoben — visuell eindeutig von regulären Gegnern **und** von Bossen unterscheidbar:

1. **Stage Details (`MapStagesDialogView` & `EnemyDetailView`):**
   - Betroffene Gegner-Karten in `%EnemiesList` erhalten einen eigenen Overflow-Rahmen bzw. eine dezente Akzent-Tönung (z. B. violett-goldener Akzent abseits des roten Boss-Rahmens) sowie ein kompaktes Badge mit Multiplikator oder Overflow-Zähler (z. B. `×1.33` bzw. `+3`).
   - Im `EnemyDetailView` erscheint bei aktivem Overflow ein entsprechender Hinweis/Badge (inkl. `overflow_enemies` und `overflow_stat_multiplier`).
2. **Gegnerliste (`CombatDamageMeterView` -> Enemies-Spalte):**
   - Zeilen verstärkter Gegner erhalten einen Overflow-Akzentrahmen bzw. ein kompaktes Overflow-Badge neben dem Namen, damit im Live-Kampf und im Replay sofort erkennbar ist, welche Gegner durch den Overflow-Bonus gestärkt wurden.
3. **Battlefield (`BattleArenaView` / `BattleUnitToken`):**
   - Overflow-verstärkte Gegner erhalten eine dezente visuelle Hervorhebung direkt auf dem Schlachtfeld (z. B. subtile Aura-/Umriss-Tönung, akzentuierte HP-Bar bzw. Namens-Badge/Markierung sowie eine leichte Skalierung oberhalb normaler Gegner, aber klar unterhalb der Boss-Skalierung `1.24×`).

### 5.3 AFK & Replays
- **`AfkState` & `AfkService`:** Neues optionales Feld `target_prestige: int = 0`. Der Spieler kann AFK gezielt auf jeder bereits abgeschlossenen `(map_id, stage_number, prestige_level)`-Stufe laufen lassen; Offline-Drops und Rewards nutzen denselben `build_encounter(stage, prestige)`-Pfad.
- **`CombatReplayRecord`:** Neues Feld `prestige_level: int = 0` in `meta` und `setup`, sodass Replays korrekt als `1-1-5` beschriftet sind.

---

## 6. Persistenz (`src/scripts/core/persistence/database_migrations.gd`)

Aktueller Schema-Stand ist `v17`. Erweiterungen erfolgen in der **nächsten freien Schema-Version ab `v18+`**:

```sql
ALTER TABLE world_map_progress ADD COLUMN cleared_prestige_json TEXT NOT NULL DEFAULT '{}';
ALTER TABLE world_map_progress ADD COLUMN selected_prestige INTEGER NOT NULL DEFAULT 0;
ALTER TABLE afk_sessions ADD COLUMN target_prestige INTEGER NOT NULL DEFAULT 0;
ALTER TABLE combat_replays ADD COLUMN prestige_level INTEGER NOT NULL DEFAULT 0;
```

---

## 7. Meilensteine & Verifikation

### M1 — `PrestigeScaling`, `StageEncounter` & `CombatUnit`-Raster
- Konfigurationsparameter in `GameConfiguration`, `PrestigeScaling`-Helper, 6-Slot-Gegner-Raster in `CombatUnit`, `build_encounter(stage, prestige)` inkl. Overflow-Umrechnung und `prestige_reinforcements`-Schema-Unterstützung.

### M2 — `WorldMapProgress`, `CombatRewardService` & Persistenz
- Prestige-Fortschritt, Library-Gate (`lib_prestige_unlock`), 5er-Meilenstein-First-Clear-Logik, `AfkState`/`AfkService`, `CombatReplayRecord` und SQLite-Migration ab `v18+`.

### M3 — UI-Integration
- Prestige-Stepper in `MapStagesDialogView`, dreiteiliger Titel (`1-1-5`) in `BattleStageView`, Darstellung der skalierten Drop-Chancen in `DropChancesDialogView` (inkl. Prestige-Bonus-Hinweis).
- Visuelle Hervorhebung von Overflow Enemies (`overflow_enemies > 0` / `overflow_stat_multiplier > 1.0`) in `MapStagesDialogView` (+ `EnemyDetailView`), `CombatDamageMeterView` (Enemies-Spalte) und auf dem Battlefield (`BattleArenaView` / `BattleUnitToken`).

### M4 — Balancing-CLI & Simulation
- `--prestige=<n>` in `src/scripts/tools/balance_sim_cli.gd` ergänzen und Kurven für `1-1` (`P0..P25`) sowie `1-6` (Overflow-Check) simulieren.

### Verifikation
- Headless Import-Check: `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- GUT-Tests:
  - Neuer Unit-Test `test_stage_prestige.gd` (Sequenzielle Freischaltung, Overflow-Umrechnung bei `1-6 P25`, Boss-Nicht-Duplizierung, `prestige_reinforcements`-Override, 3-Hebel-Drop-Scaling, 5er-Meilenstein-Einmaligkeit)
  - `src/tests/unit/test_stage_definitions_validation.gd` (Whitelists für optionale Prestige-Felder)
  - `src/tests/unit/test_afk_and_persistence_v7.gd` & `src/tests/unit/test_combat_replay.gd` (Persistenz von `prestige_level`)
  - `src/tests/unit/test_world_map.gd` & `src/tests/unit/test_battle_stage_view.gd`
