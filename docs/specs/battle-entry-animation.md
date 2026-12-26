# Spezifikation: Kampf-Einzugsanimation (Offscreen-Entry & Zap-Debounce)

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Ziel:** Beim Öffnen einer Stage stehen Helden und Gegner nicht mehr statisch auf ihren Kampfpositionen, sondern ziehen dynamisch von außerhalb des sichtbaren Bereichs in die Arena ein — kombiniert mit einem kurzen Debounce, damit schnelles Durchschalten („Zappen“) mit den `Prev`-/`Next`-Buttons nicht ständig neue Einzugsanimationen auslöst.

---

## 1. Ausgangslage & Bewegungs-Choreografie

### Ist-Stand
- `BattleUnitToken` (`src/scripts/ui/components/battle_unit_token.gd`) besitzt bereits eine robuste `MotionState`-Maschine auf `_visual_pivot`, inklusive Parabel-Bogen, Boden-Schatten-Skalierung (`_ground_shadow`) und `CharacterRigData.AnimState.WALK`.
- `BattleArenaView` (`src/scripts/ui/components/battle_arena_view.gd`) ruft in `rebuild_tokens(...)` direkt `layout_tokens()` auf; Einheiten erscheinen sofort an ihrer Zielposition.
- `BattleStageView` (`src/scripts/ui/components/battle_stage_view.gd`) ruft bei `Prev`/`Next` unmittelbar `load_stage_preview(...)` auf.

### Gewünschte Choreografie
- **Helden (links) — Reinrennen (`ENTRY_RUN`):**
  - Starten links außerhalb von `ArenaCanvas` (z. B. `target_x - canvas_width * 0.55` oder festes Offscreen-Padding links von `x = 0`, sodass selbst bei Formation-Positionen nahe der Mitte niemand im Bild aufploppt).
  - Laufen mit `CharacterRigData.AnimState.WALK` geradlinig (oder mit minimalem Lauf-Hop) auf ihre individuelle `formation_position`.
  - Leichter Stagger zwischen den Helden (`~0.04–0.06 s` je `slot_index`), damit das Team organisch und nicht wie ein starrer Block einläuft.
  - Bei Ankunft: kurzer Brems-Squash (optional subtil), Wechsel auf `CharacterRigData.AnimState.IDLE`.
- **Gegner (rechts) — Reinspringen (`ENTRY_LEAP`):**
  - Starten rechts außerhalb von `ArenaCanvas` (rechts von `canvas_width`).
  - Springen in einem Parabel-Bogen auf ihre Formationsposition — angelehnt an `BattleUnitToken.LEAP_IN`, jedoch mit **größerem Bogen**:
    - Normale Gegner: Bogenhöhe `~70–110 px` *(skaliert leicht mit Sprungdistanz, geclampt für die Arena-Höhe)*.
    - Bosse (`unit.is_boss`): etwas schwerer/langsamer (`~1.2×` Dauer), kräftigerer Lande-Squash und optional dezenter Staub-VFX beim Aufsetzen.
  - `_ground_shadow` bleibt auf Bodenhöhe und skaliert/fadet während des Sprungs dynamisch wie beim bestehenden Melee-Leap.
  - Leichter Stagger zwischen den Gegnern (`~0.05–0.07 s` je `slot_index`).
- **Dauer & Speed-Skalierung:**
  - Gesamtdauer bei `1.0×` Geschwindigkeit: ca. **`0.45–0.65 s`** (knackig genug, um nie träge zu wirken).
  - Skaliert während des Einzugs mit `get_speed_multiplier()`.
- **HUD-Handling:**
  - HP-/Gauge-Bars und Status-Pips (`_top_hud_container`) bleiben während des Einzugs ausgeblendet.
  - Nach Abschluss (oder bei sofortigem Abbruch) werden die HUDs eingeblendet und über `resolve_hud_overlaps()` sauber ausgerichtet.

---

## 2. Zap-Debounce (`Prev`- / `Next`-Navigation)

Beim schnellen Durchschalten von Stages per `Prev`/`Next` in `BattleStageView` soll die Arena nicht bei jedem einzelnen Zwischenklick das volle Einzugsszenario starten:

- **Konfigurierbares Delay:** `stage_zap_entry_delay_sec: float = 0.30` in `GameConfiguration` *(Startwert `0.30 s`)*.
- **Ablauf bei Klick auf `Prev`/`Next`:**
  1. Stage-Titel, `Prev`/`Next`-Button-States, Arena-Backdrop (`sync_backdrop(map_def)`) und `CombatEngine.setup()` aktualisieren **sofort** — der Spieler sieht unmittelbare Rückmeldung auf jeden Tap.
  2. Bereits vorhandene Arena-Tokens werden sofort entfernt bzw. geleert (`_arena.clear_tokens()`), sodass keine alte Welle stehen bleibt.
  3. `_pending_entry_delay` wird auf `GameConfiguration.get_stage_zap_entry_delay_sec()` gesetzt (bzw. bei erneutem Tap innerhalb des Fensters zurückgesetzt).
  4. Erst wenn `_pending_entry_delay <= 0.0` ohne weiteren `Prev`/`Next`-Klick erreicht ist, baut `_arena.rebuild_tokens(..., EntryMode.BOTH_SIDES)` die neuen Tokens auf und startet die Einzugsanimation.
- **Kein Delay beim normalen Betreten:** App-Start sowie Wechsel über `WorldMapView` / `MapStagesDialogView` („Go to“) lösen `EntryMode.BOTH_SIDES` **sofort ohne Debounce** aus.

---

## 3. Kontext-Matrix (verbindliche Entscheidungen)

| Auslöser | `EntryMode` | Zap-Debounce | Verhalten |
| :--- | :--- | :---: | :--- |
| **App-Start / Initial-Load / Map-Wechsel („Go to“)** | `BOTH_SIDES` | Nein | Helden rennen von links rein, Gegner springen von rechts rein |
| **`Prev` / `Next` Stage-Zapping** | `BOTH_SIDES` | Ja (`0.30 s`) | UI & Backdrop sofort; Tokens + Entry erst nach Ruhepause |
| **Retry derselben Stage *(Option A)*** | `ENEMIES_ONLY` | Nein | Helden bleiben kampfbereit stehen, **nur die neue Gegnerwelle springt von rechts rein** |
| **Auto-Loop-Neustart *(Option A)*** | `ENEMIES_ONLY` | Nein | Helden bleiben kampfbereit stehen, **nur die neue Gegnerwelle springt von rechts rein** |
| **Flee (Flucht)** | `NONE` | Nein | Sofortiger Reset auf Grundposition, kein erneuter Einzug |
| **Combat Replay (`BattleReplayDialogView`)** | `NONE` | Nein | Keine Einzugsanimation, damit O(1)-Scrubbing und Timeline-Sprünge sofort reagieren |

*(Option A für Retry & Auto-Loop vermeidet unnötige Farm-Wartezeit und vermittelt das Gefühl „nächste Welle betritt die Arena“.)*

---

## 4. Interaktion mit Kampfstart

- Tippt der Spieler **während des Zap-Debounce** oder **während einer laufenden Einzugsanimation** auf **Kampf starten** (`start_battle()`):
  1. Ein laufender Zap-Debounce wird **sofort abgebrochen** und die Tokens werden unmittelbar mit ihrem vorgesehenen `EntryMode` aufgebaut.
  2. `BattleStageView` setzt `_start_battle_after_entry = true` (statt das Team statisch einzufrieren oder den Kampf abrupt abzubrechen).
  3. Sobald `is_entry_in_progress()` auf `false` wechselt (nach wenigen Zehntelsekunden), startet der Kampf nahtlos mit `_running = true` und einem kurzen `_post_action_cooldown`.
- **Pause / Abbruch / Stage-Wechsel:** Setzen `_start_battle_after_entry = false` und brechen laufende Delays sauber ab.
- **Retry / Auto-Loop:** Startet im selben Muster direkt mit `EntryMode.ENEMIES_ONLY` und `_start_battle_after_entry = true`.

---

## 5. Technische Integration

### 5.1 `BattleUnitToken` (`src/scripts/ui/components/battle_unit_token.gd`)

Erweiterung der bestehenden `MotionState`-Enum:

```gdscript
enum MotionState {
	...
	ENTRY_RUN = 8,
	ENTRY_LEAP = 9,
}
```

Neue Methoden:
- `start_entry_run(offscreen_offset_x: float, delay_sec: float, duration_sec: float, speed_mult: float) -> void`
- `start_entry_leap(offscreen_offset_x: float, arc_height: float, delay_sec: float, duration_sec: float, speed_mult: float) -> void`
- `is_entering() -> bool` — liefert `true` bei `ENTRY_RUN` oder `ENTRY_LEAP` (inkl. laufendem Stagger-Delay).
- `finish_entry_immediate() -> void` — setzt `_visual_pivot`, `_ground_shadow`, Animation (`IDLE`) und HUD-Sichtbarkeit sofort auf Zielzustand.

### 5.2 `BattleArenaView` (`src/scripts/ui/components/battle_arena_view.gd`)

```gdscript
enum EntryMode {
	NONE = 0,
	BOTH_SIDES = 1,
	ENEMIES_ONLY = 2,
}
```

- Erweiterung von `rebuild_tokens(left_units, right_units, entry_mode: EntryMode = EntryMode.NONE) -> void`:
  - Abwärtskompatibler Default `EntryMode.NONE` (dadurch bleiben `BattleReplayDialogView` und bestehende Tests unverändert sofort bereit).
  - Berechnet `offscreen_offset_x` dynamisch aus `_get_arena_canvas_size().x`, sodass alle Tokens unabhängig vom Viewport-Seitenverhältnis sicher außerhalb starten.
  - Bei `EntryMode.BOTH_SIDES` starten `_hero_tokens` mit `ENTRY_RUN` und `_enemy_tokens` mit `ENTRY_LEAP`; bei `EntryMode.ENEMIES_ONLY` stehen `_hero_tokens` direkt in `IDLE` und nur `_enemy_tokens` nutzen `ENTRY_LEAP`.
- Neue Hilfsmethoden:
  - `is_entry_in_progress() -> bool`
  - `finish_entry_immediate() -> void`
- Einbindung in `tick(delta: float, speed_mult: float)`: Aktualisiert laufende Entry-Motions über das bestehende `_tick_token_motions(delta)`; sobald das letzte Token gelandet ist, werden alle HUDs eingeblendet und `resolve_hud_overlaps()` aufgerufen.

### 5.3 `BattleStageView` (`src/scripts/ui/components/battle_stage_view.gd`)

- Neue Parameter/Felder:
  - `_pending_entry_delay: float = 0.0`
  - `_pending_entry_mode: BattleArenaView.EntryMode = BattleArenaView.EntryMode.NONE`
  - `_start_battle_after_entry: bool = false`
- Erweiterung von `load_stage_preview(map_id: String, stage_number: int, entry_mode: BattleArenaView.EntryMode = BattleArenaView.EntryMode.NONE, use_zap_delay: bool = false) -> void` *(bzw. eigener Entry-Helper für `Prev`/`Next`, Retry und initiales Betreten)*.
- `_on_prev_stage_button_pressed()` / `_on_next_stage_button_pressed()` rufen `load_stage_preview(..., BOTH_SIDES, true)` auf.
- `_on_retry_button_pressed()` sowie der Auto-Loop-Timer starten mit `ENEMIES_ONLY` und `use_zap_delay = false`.
- `flee_battle()` nutzt `EntryMode.NONE`.
- **Re-Layout / Resize:** Bei Größenänderung von `_arena_canvas` während eines aktiven Entry werden die Zielpositionen sauber aktualisiert (`layout_tokens()`), ohne die laufende relative Pivot-Verschiebung zu zerstören.

### 5.4 Testbarkeit & `GameConfiguration`

- Konfigurierbare Parameter in `GameConfiguration`:
  - `stage_zap_entry_delay_sec: float = 0.30`
  - `entry_hero_run_duration_sec: float = 0.42`
  - `entry_enemy_leap_duration_sec: float = 0.48`
  - `entry_enemy_leap_arc_min_px: float = 70.0`
  - `entry_enemy_leap_arc_max_px: float = 110.0`
- Deterministischer Sofort-Abschluss über `EntryMode.NONE` und `finish_entry_immediate()`, damit bestehende Kampf-Tests nicht auf Echtzeit-Animationen warten müssen.

---

## 6. Persistenz

- **SQLite:** Keine Schema-Migration erforderlich (`DatabaseMigrations` bleibt unverändert).

---

## 7. Meilensteine & Verifikation

### M1 — Token- & Arena-Motions
- `ENTRY_RUN` / `ENTRY_LEAP` in `BattleUnitToken` inkl. Stagger, größerem Sprung-Bogen, Boss-Gewichtung und `finish_entry_immediate()`.
- `EntryMode`, `is_entry_in_progress()`, HUD-Ausblendung während Entry und `finish_entry_immediate()` in `BattleArenaView`.

### M2 — `BattleStageView`-Integration & Zap-Debounce
- Konfigurationsparameter in `GameConfiguration`.
- Zap-Debounce bei `Prev`/`Next`, `ENEMIES_ONLY` bei Retry & Auto-Loop, `NONE` bei Flucht & Replay sowie nahtloses `_start_battle_after_entry`.

### Verifikation
- Headless Import-Check: `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- GUT-Tests in `src/tests/unit/test_battle_stage_view.gd` erweitern für:
  - Debounce bei schnellem `Prev`/`Next` (mehrfache Klicks innerhalb von `0.30 s` spawnen nur einmal die letzte Stage)
  - `BOTH_SIDES` bei initialem Wechsel vs. `ENEMIES_ONLY` bei Retry/Auto-Loop
  - `NONE` bei Flucht und in `test_combat_replay.gd`
  - Sofort-Abbruch des Debounce bei Kampfstart + automatischer Start nach Landung
