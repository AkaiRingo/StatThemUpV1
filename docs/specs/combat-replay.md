# Spezifikation: Kampf-Logs & Replay-System

**Status:** M1 + M2 + Headless Balancing-Harness implementiert *(M3 optional/ausstehend)*

**Ziel:** Strukturierte Kampf-Logs als einheitliche Datenquelle („Single Source of Truth“) konzipieren, sodass abgeschlossene Kämpfe jederzeit als visuelles Replay zur **Kampfanalyse** abgespielt werden können (Standard: Ringpuffer der letzten `3` Kämpfe) — und architektonisch so ausgelegt sind, dass sie **Headless-Balancing-Simulationen** sowie langfristig **Turniere, PvP und Zuschauer-Replays** tragen.

---

## 1. Machbarkeit & Architektur-Entscheidung: Event-Log vs. Seed-Simulation

**Kurze Antwort:** Ja — die Kampf-Logs lassen sich direkt als Grundlage für vollwertige Kampf-Replays konzipieren. Dafür ist ein **selbsttragender Event-Stream („Event-Sourced Battle Log“)** gegenüber reinem Seed+Input-Determinismus der deutlich robustere und zukunftssichere Ansatz.

| Kriterium | Event-Log Replay *(Empfohlen)* | Seed + Input Re-Simulation |
| :--- | :--- | :--- |
| **Patch-/Balancing-Treue** | **Exakt** — Änderungen an `CombatRatingFormula`, `SkillDefinition`, `PassiveDefinition`, `EnemyDefinition` oder `GameConfiguration` verfälschen alte Replays nicht. | **Bruchgefahr (Desync)** — jede Formel- oder Balancing-Änderung lässt alte Replays anders ablaufen als im echten Kampf. |
| **Echtzeit-Timer (`battle_time_limit`)** | **Exakt** — `elapsed_seconds` und Timeouts werden direkt als Ereignis aufgezeichnet. | **Fragil** — `BattleStageView._process()` treibt `CombatEngine.advance_battle_time(delta * speed_mult)` über Frame-Deltas und Choreografie-Dauern; andere FPS/Speeds können divergieren. |
| **Kampfanalyse (Scrubbing / ±1 Zug / Jump-to-Log)** | **O(1)** — dank `post_units`-Schnappschüssen ist Vor- und Zurückspringen ohne Re-Simulation ab Zug `0` möglich. | **Aufwendig** — jeder Sprung rückwärts erfordert eine komplette Neu-Simulation ab Start. |
| **Entkopplung vom Live-Team** | **Vollständig** — spätere Änderungen an Charakter-Level, Equipment, Runen, Skilltrees oder `TeamBuff`s beeinflussen gespeicherte Replays nicht. | **Zusatzaufwand** — ohne eingefrorene Snapshots und historische Regelversionen nicht reproduzierbar. |
| **Zukunft (Turniere / PvP)** | **Optimal** — ein Server simuliert den Kampf autoritativ (z. B. `CombatEngine.run_to_completion()`) und verteilt das fertige Event-Log an alle Zuschauer. Kein Client muss gegnerische Berechnungen nachbilden; kein Desync-, kein Cheat-Risiko. | **Riskant** — jeder Client braucht identische Engine-Logik, RNG-Reihenfolge und Balance-Datenstand. |
| **Speicherbedarf** | Typisch ca. **`20–60 KB` Roh-JSON** pro Kampf (**`4–10 KB`** mit GZIP-Kompression). Bei `3` gespeicherten Kämpfen vernachlässigbar (`~15–30 KB` komprimiert bzw. `< 200 KB` Roh-JSON in SQLite). | Minimal (Seed + Inputs), erkauft durch alle oben genannten Risiken. |

### Anknüpfung an die bestehende Codebase

Die aktuelle Architektur ist bereits ideal auf Event-basiertes Replay vorbereitet:

- `BattleStageView` (`src/scripts/ui/components/battle_stage_view.gd`) rendert bereits nahezu die komplette Kampf-Choreografie (Melee-Leap, Projektile, Volley, AoE-VFX, Floating Numbers, Log-Zeilen) direkt aus `CombatActionEvent` (`src/scripts/core/domain/combat/combat_action_event.gd`).
- `CombatVisualProfile` (`src/scripts/ui/components/combat_visual_profile.gd`) löst Animationen und VFX rein über `skill_id` sowie Klasse bzw. `enemy_def.id` auf.
- `CombatDamageMeterView` (`src/scripts/ui/components/combat_damage_meter_view.gd`), `HeroCombatBreakdownDialogView` (`src/scripts/ui/dialogs/hero_combat_breakdown_dialog_view.gd`) und `EnemyDetailView` (`src/scripts/ui/dialogs/enemy_detail_view.gd`) lesen ausschließlich `CombatUnit`-Felder (`src/scripts/core/domain/combat/combat_unit.gd`).

---

## 2. Datenmodell: Selbsttragendes Replay (`CombatReplayRecord`)

Jedes gespeicherte Replay ist ein versioniertes Dokument (`schema_version = 1`) aus **3 klar getrennten Blöcken**:

### 2.1 `meta` (Kopfdaten)

Wird zusätzlich in eigene, indizierte SQLite-Spalten gespiegelt, damit Verlaufslisten sofort ohne JSON-Parsing des Event-Payloads geladen werden können:

- `replay_id: String` — eindeutige ID
- `schema_version: int` — aktuell `1`
- `battle_mode: String` — `"pve_stage"` *(optional `"balancing_sim"`, künftig `"pvp_arena"`, `"tournament_match"`)*
- `created_at_utc: int` — Unix-Timestamp des Kampfendes
- `map_id: String`, `stage_number: int`, `is_boss_stage: bool`
- `outcome: int` — `CombatResult.Outcome` (`VICTORY` / `DEFEAT`)
- `timed_out: bool`, `turns_taken: int`, `elapsed_seconds: float`
- `side_a_label: String`, `side_b_label: String`
- `is_pinned: bool` — Vorbereitung für spätere Favoriten/Pins
- `summary: Dictionary` — kompakter Listen-Summary (z. B. überlebende Einheiten pro Seite, Gesamtschaden)

### 2.2 `setup` (Eingefrorener Startzustand — symmetrisch `side_a` vs. `side_b`)

Umgebung und beide Kampfseiten werden bewusst symmetrisch gespeichert, sodass dasselbe Format sowohl **PvE** (Helden vs. Gegner) als auch künftiges **PvP / Turnier** (Spieler-Team vs. Spieler-Team) abbildet:

- **Umgebung:** `map_id`, `stage_number`, `battle_time_limit`, `cleared_stage_buff_bonus`, `team_buffs` (Snapshots)
- **Einheiten:** `side_a: Array[UnitSnapshot]` & `side_b: Array[UnitSnapshot]`

Pro `UnitSnapshot`:
- **Identität:** `uid`, `side` (`"a"` | `"b"`), `unit_kind` (`"hero"` | `"enemy"`), `slot_index`, `display_name`, `level`, `is_boss`, `formation_pos` (`[x, y]`)
- **Visuelle Rekonstruktion (ohne Live-`Character`):**
  - Für `unit_kind == "hero"`: `base_class_id`, `rarity_type`, `appearance` (`skin_tone`, `hair_style`, `hair_color` gemäß `CharacterAppearance.to_dict()` in `src/scripts/core/domain/team/character_appearance.gd`), `visible_equipment` (`{slot: definition_id}` für die 6 sichtbaren Paper-Doll-Slots `HEAD`, `CHEST`, `LEGS`, `HANDS`, `MAIN_HAND`, `OFF_HAND` aus `src/scripts/core/domain/team/character_visual_resolver.gd`)
  - Für `unit_kind == "enemy"`: `enemy_def_id`, `archetype_class_id`, `visual_tint` *(Fallback, falls sich eine `EnemyDefinition` später ändert)*
- **Startwerte:** `max_hp`, `start_hp`, `max_mana`, `start_mana`, `base_stats` (Snapshot-Dictionary für Inspect-Dialoge), `equipped_skill_ids`, `equipped_passive_ids`, `initial_statuses` *(inkl. `stage_buff` und Battle-Start-Passiv-Schilden nach `_apply_battle_start_passives()`)*

### 2.3 `events` (Geordneter, strukturierter Event-Stream)

Der Event-Stream ist die **Single Source of Truth** für Animationen, Kampfmeter und Text-Logs. Er erweitert das bestehende `CombatActionEvent`:

- `seq: int` — monoton steigend (`0, 1, 2, …`), da ein einzelner Zug mehrere Events auslösen kann (z. B. `DOT_TICK` → `SKILL_CAST` → `PASSIVE_TRIGGER`)
- `turn_number: int`, `elapsed_seconds: float`
- `kind: CombatActionEvent.Kind` — bestehende Werte (`BASIC_ATTACK`, `SKILL_CAST`, `DOT_TICK`, `HOT_TICK`, `STUN_SKIP`, `BATTLE_ENDED`) plus **neu** `PASSIVE_TRIGGER` *(und optional `BUFF_EXPIRED`)*
- `actor_uid: String` — handelnde Einheit
- `source_uid: String` *(neu)* — Verursacher-UID bei DoT/HoT/Passives für exakte Meter-Attribution
- `source_id: String` *(neu)* — Skill-ID, `"basic_attack"`, Passive-ID oder `"status:<id>"` für `HeroCombatBreakdownDialogView`
- `skill_id: String`, `status_id: String`, `status_stacks: int`, `hit_count: int`
- `targets: Array[Dictionary]` — pro Ziel: `uid`, `damage`, `shield_absorbed`, `heal`, `damage_type`, `is_crit`, `is_dodged`, `is_blocked`, `statuses_applied`, `cleansed`, `killed`, sowie **neu optional** `shield_granted: int`
- `post_units: Dictionary` — Zustand nach diesem Event pro `uid`:
  - `hp`, `max_hp`, `mana`, `max_mana`, `gauge`, `alive`, `cooldowns: Array[int]`, `reserved_slot`, `statuses: Array[{id, turns, stacks, potency, source_uid, source_skill_id}]`
  - Garantiert exaktes **O(1)-Seeking und Step-Back** ohne Delta-Drift.

**Sprachunabhängige Logs (i18n):**
- Im Replay werden **keine** hart lokalisierten `summary`-Strings als einzige Wahrheit eingefroren.
- Stattdessen formatiert ein gemeinsamer `CombatLogFormatter` die strukturierten Events dynamisch in der aktuell gewählten Sprache (DE/EN) — identisch für Live-Kampf und Replay.

**Deterministische Meter- & Breakdown-Rekonstruktion:**
- `damage_done`, `healing_done`, `damage_taken` und `ability_breakdown` werden beim Playback oder Seek direkt aus `events[0..cursor]` aufsummiert.
- Das spart Speicherplatz und liefert an jedem beliebigen Punkt der Timeline den exakt historischen Meter-Stand.

### 2.4 Kompaktes JSON-Beispiel *(gekürzt)*

```json
{
  "meta": {
    "replay_id": "rpl_01k2...",
    "schema_version": 1,
    "battle_mode": "pve_stage",
    "created_at_utc": 1766690000,
    "map_id": "map_whispering_woods",
    "stage_number": 10,
    "is_boss_stage": true,
    "outcome": 1,
    "timed_out": false,
    "turns_taken": 24,
    "elapsed_seconds": 31.4,
    "side_a_label": "Party",
    "side_b_label": "Stage 1-10 [BOSS]",
    "is_pinned": false,
    "summary": { "alive_a": 3, "alive_b": 0, "total_damage_a": 4820 }
  },
  "setup": {
    "map_id": "map_whispering_woods",
    "stage_number": 10,
    "battle_time_limit": 60.0,
    "cleared_stage_buff_bonus": 0.1,
    "team_buffs": [],
    "side_a": [
      {
        "uid": "hero_01",
        "side": "a",
        "unit_kind": "hero",
        "slot_index": 0,
        "display_name": "Alden",
        "level": 12,
        "is_boss": false,
        "formation_pos": [0.75, 0.5],
        "base_class_id": "knight",
        "rarity_type": 2,
        "appearance": { "skin_tone": 0, "hair_style": 1, "hair_color": 1 },
        "visible_equipment": { "0": "iron_helm", "4": "iron_sword" },
        "max_hp": 520,
        "start_hp": 520,
        "max_mana": 100,
        "start_mana": 50,
        "base_stats": {},
        "equipped_skill_ids": ["knight_shield_bash", "knight_iron_bastion"],
        "equipped_passive_ids": [],
        "initial_statuses": []
      }
    ],
    "side_b": [
      {
        "uid": "forest_golem_0",
        "side": "b",
        "unit_kind": "enemy",
        "slot_index": 0,
        "display_name": "Forest Golem",
        "level": 10,
        "is_boss": true,
        "formation_pos": [0.2, 0.5],
        "enemy_def_id": "forest_golem",
        "archetype_class_id": "knight",
        "visual_tint": "#ffffffff",
        "max_hp": 1800,
        "start_hp": 1800,
        "max_mana": 80,
        "start_mana": 36,
        "base_stats": {},
        "equipped_skill_ids": ["enemy_boss_cataclysm"],
        "equipped_passive_ids": [],
        "initial_statuses": []
      }
    ]
  },
  "events": [
    {
      "seq": 0,
      "turn_number": 1,
      "elapsed_seconds": 1.2,
      "kind": 2,
      "actor_uid": "hero_01",
      "source_uid": "hero_01",
      "source_id": "knight_shield_bash",
      "skill_id": "knight_shield_bash",
      "status_id": "",
      "status_stacks": 0,
      "hit_count": 1,
      "targets": [
        {
          "uid": "forest_golem_0",
          "damage": 142,
          "shield_absorbed": 0,
          "shield_granted": 0,
          "heal": 0,
          "damage_type": 0,
          "is_crit": true,
          "is_dodged": false,
          "is_blocked": false,
          "statuses_applied": ["stun"],
          "cleansed": 0,
          "killed": false
        }
      ],
      "post_units": {
        "hero_01": { "hp": 520, "max_hp": 520, "mana": 25, "max_mana": 100, "gauge": 0.0, "alive": true, "cooldowns": [2, 0], "reserved_slot": -1, "statuses": [] },
        "forest_golem_0": { "hp": 1658, "max_hp": 1800, "mana": 42, "max_mana": 80, "gauge": 410.0, "alive": true, "cooldowns": [0], "reserved_slot": -1, "statuses": [{ "id": "stun", "turns": 1, "stacks": 1, "potency": 0, "source_uid": "hero_01", "source_skill_id": "knight_shield_bash" }] }
      }
    },
    {
      "seq": 41,
      "turn_number": 24,
      "elapsed_seconds": 31.4,
      "kind": 7,
      "actor_uid": "",
      "source_uid": "",
      "source_id": "",
      "skill_id": "",
      "status_id": "",
      "status_stacks": 0,
      "hit_count": 0,
      "targets": [],
      "post_units": {}
    }
  ]
}
```

---

## 3. Notwendige Ergänzungen an `CombatEngine` & Visuals

Beim Abgleich mit dem aktuellen Stand wurden **5 konkrete Lücken** identifiziert, die für lückenlose Logs und Replays geschlossen werden sollten:

1. **Low-HP-Passiv-Trigger (`_check_low_hp_passive_triggers` in `src/scripts/core/domain/combat/combat_engine.gd`):**
   Heilungen und Status-Effekte von Notfall-Passiven werden aktuell still angewendet, ohne ein `CombatActionEvent` auszugeben → neues **`CombatActionEvent.Kind.PASSIVE_TRIGGER`** emittieren *(verbessert zugleich das Live-Feedback und die Kampfanalyse)*.
2. **Verursacher-UID bei DoT/HoT (`_process_turn_start_statuses` in `src/scripts/core/domain/combat/combat_engine.gd`):**
   `CombatUnit.record_damage_done` / `record_healing_done` nutzt bereits `inst.source_id`, `CombatActionEvent` trägt jedoch noch keine Verursacher-UID → Felder **`source_uid`** und **`source_id`** ergänzen.
3. **`BATTLE_ENDED`-Event (inkl. Timeout):**
   `CombatActionEvent.Kind.BATTLE_ENDED` existiert bereits im Enum (`src/scripts/core/domain/combat/combat_action_event.gd`), wird aber noch nicht emittiert → bei jedem Kampfende (Sieg, Niederlage sowie Timeout in `advance_battle_time()`) als finales Event ausgeben.
4. **Schild-Potenz (`shield_granted`):**
   Beim Schild-Effekt in `_execute_skill_cast` die erzeugte Schildstärke im Target-Record mitführen, damit Schild-Events auch im Text-Log und bei der Analyse exakt nachvollziehbar sind.
5. **Seiten-Spiegelung für künftige PvP-Helden (`BattleUnitToken._apply_binding` in `src/scripts/ui/components/battle_unit_token.gd`):**
   Aktuell spiegelt der Token nur im `elif _unit.enemy_def != null`-Zweig. Durch ein explizites Seiten-Flag (`LEFT` vs. `RIGHT`) kann künftig auch ein gegnerisches Spieler-Team (`unit_kind = "hero"` auf `side_b`) sauber gespiegelt mit vollständigen `CharacterVisuals` gerendert werden.

---

## 4. Aufnahme-Verhalten & Ringpuffer (Letzte 3 Kämpfe pro Battleground)

- **Standardmäßig aktiv (Auto-Record, Default: An):** Spieler wissen vor einem Kampf selten, welcher Versuch überraschend knapp oder interessant wird. Der Laufzeit-Overhead ist minimal (die Events fallen ohnehin an; gespeichert wird einmalig am Kampfende).
- **Speicherzeitpunkt:** Ausschließlich bei **abgeschlossenen** Kämpfen (`VICTORY` oder `DEFEAT` inkl. `Timeout`). **Flucht (`flee_battle()`)** und Stage-Wechsel vor Zug `1` werden **nicht** gespeichert, damit kein relevanter Kampf versehentlich aus dem 3er-Puffer verdrängt wird.
- **Reiner FIFO-Ringpuffer pro Battleground (`battle_mode`):**
  - Die Stage-Progression (`"pve_stage"`) hält die letzten **`3`** abgeschlossenen Kämpfe (`replay_recent_history_limit = 3`, konfigurierbar in `src/scripts/core/domain/game_configuration.gd`).
  - Beim Speichern werden ausschließlich die ältesten ungepinnten Einträge **desselben `battle_mode`** entfernt.
  - Jeder künftige gesonderte Battleground (z. B. Arena, Turnier, Boss-Rush) erhält dadurch einen eigenen, unabhängigen Ringpuffer — Stage-Farming / Auto-Loop überschreibt niemals Replays anderer Battlegrounds.
- **Auto-Loop-Verhalten:** Reines FIFO — der Puffer bleibt strikt bei `3` Einträgen (kein unbegrenztes SQLite-Wachstum, kein automatischer Sonder-Schutzslot für Niederlagen).
- **Einstellung / Opt-out:** Toggle in `SettingsDialogView` (`src/scripts/ui/dialogs/settings_dialog_view.gd`): *„Kampf-Replays aufzeichnen“* (Default: **An**) sowie optionale Aktion *„Replays löschen“*. Bei `GameStateService.reset_game_state()` (`src/scripts/core/persistence/game_state_service.gd`) werden gespeicherte Replays ebenfalls geleert.

---

## 5. UX-Konzept: Wo Replays aufrufen & wie aktivieren?

### 5.1 Bewertung möglicher Einstiegspunkte im bestehenden UI

| Option | Ort im UI | Taps | Stärken | Schwächen / Grenzen | Status |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **A. Post-Battle-Button** | `BattleOutcomeDialogView` (`ActionRow`) | `1` | Direkt im Moment nach Niederlage/knappem Sieg („Warum verloren?“); ideal bei Niederlagen, wo sonst kaum Buttons stehen | Nur für den gerade beendeten Kampf erreichbar | **Gewählt (MVP)** |
| **B. 3. Tab im Meter/Logs-Panel** | `CombatDamageMeterView` (`ViewTabsRow`: `Kampfmeter \| Logs \| Verlauf`) | `1` | Direkt auf dem Hauptscreen, mental 100 % bei Logs & Meter, **0 zusätzlicher Clutter** in `HudRow` oder Arena | Platz reicht für `3–5` kompakte Einträge; für fremde Battlegrounds ungeeignet | **Gewählt (Stage-Progression / MVP)** |
| **C. Menü-Eintrag** | `MenuView` (neben `Account` & `Einstellungen`) | `2` | Sehr viel freier Platz im `MenuView`; hätte Platz für ein globales Archiv | Zu weit vom Kampfgeschehen; unnötig, wenn jeder Battleground seine eigenen Replays führt | **Verworfen** |
| **D. Arena-Corner-Button** | `BattleStageView` (unten links, gespiegelt zu `StageDetailButton`) | `1` | Schnell erreichbar, symmetrisch zum Info-Button | Weiteres Overlay über dem Arena-Artwork | **Verworfen** |
| **E. Gesonderte Battlegrounds** | Eigene Oberflächen je Modus (z. B. Gebäude in `CityView` wie „Arena / Kolosseum“) | `2–3` | Thematisch perfekt und sauber getrennt: jeder Battleground hat eigene Replays (gefiltert nach `battle_mode`) | Für rein lokale PvE-Stage-Analyse zu weit vom Kampf entfernt | **Vorgemerkt (später)** |

### 5.2 Beschlossene Einstiegspunkte

- **Einstieg A (Sofort nach dem Kampf):** Button **„Replay“** in `BattleOutcomeDialogView` (`src/scripts/ui/dialogs/battle_outcome_dialog_view.gd`). Bei aktivem Auto-Loop stoppt Antippen automatisch den Countdown und öffnet das Replay.
- **Einstieg B (Die letzten 3 Stage-Kämpfe jederzeit am Kampf-HUD):** Neuer 3. Tab **„Verlauf“** in `CombatDamageMeterView` (`[Kampfmeter | Logs | Verlauf]`), gefiltert auf `battle_mode = "pve_stage"`. Zeigt die letzten `3` Kämpfe als kompakte Karten (Stage-Titel + Boss-Badge, Ergebnis-Tag Sieg/Niederlage/Zeit abgelaufen, Züge & Dauer, relativer Zeitstempel, Play-Icon). Ein Tap öffnet den Replay-Player.
- **Einstieg E (Später — pro gesondertem Battleground):** Jeder gesonderte Battleground neben der Stage-Progression (z. B. PvP-Arena, Turnier oder Boss-Rush in `CityView`, `src/scripts/ui/dialogs/city_view.gd`) bringt eine eigene, nach seinem `battle_mode` gefilterte Verlaufsliste mit und öffnet **denselben** `BattleReplayDialogView`. *(Optionen C `MenuView` und D Arena-Corner-Button werden bewusst nicht umgesetzt.)*

### 5.3 Replay-Modus & Player-UX (`BattleReplayDialogView`)

**Warum ein eigenständiges Vollbild-Modal über `DialogService` statt Umschalten des Live-`BattleStageView`?**
- Ein klares **`REPLAY`**-Banner verhindert jede Verwechslung mit einem Live-Kampf.
- **100 % Isolation:** Live-Stage, Live-Team, Auto-Loop, `PartyBarView` (`src/scripts/ui/components/party_bar_view.gd`) und `CombatRewardService` bleiben vollständig unangetastet. Läuft im Hintergrund ein Live-Kampf, wird er beim Öffnen des Replay-Modals automatisch pausiert.
- **Universalität:** Lässt sich identisch aus Outcome-Dialog, Verlauf-Tab oder später anderen Battlegrounds bzw. einem Turnier-Bracket öffnen.

**Mobile-Layout (`BattleReplayDialogView`):**

```text
┌─────────────────────────────────────────────┐
│ [REPLAY]  Flüsterwald · 1-10 [BOSS]     [X] │  Header: Match-Titel
│           00:14 / 00:31  ·  Zug 12 / 24     │  Timer & Zug-Fortschritt
├─────────────────────────────────────────────┤
│                                             │
│              BattleArenaView                │  Identische Pixel-Art-Arena
│      (Token, Projektile, VFX, Numbers)      │  + Lighting & Status-Overlays
│                                             │
├─────────────────────────────────────────────┤
│  ●──────────────○─────────────────────────  │  Timeline-Scrubber (HSlider)
│  [|◄]   [◄]   [▶ / ⏸]   [►]   [x1]         │  Start, -1 Zug, Play, +1 Zug, Speed
├─────────────────────────────────────────────┤
│  [Hero 1]   [Hero 2]   [Hero 3]   [Seite]   │  Read-only Unit-Status-Leiste
│  HP/MP/Schild/CD/Status (keine Reservierung)│  (PvP: umschaltbar A / B)
├─────────────────────────────────────────────┤
│  Kampfmeter (live bis aktuellem Cursor)     │  CombatDamageMeterView
│  oder Logs (Event hervorgehoben, Tap→Jump)  │  (Replay-Modus)
│          [ Kampfmeter ]  [ Logs ]           │
└─────────────────────────────────────────────┘
```

- **Transport & Speed:** `[|◄]` (Start), `[◄]` (`-1` Zug), `[▶ / ⏸]` (Play/Pause), `[►]` (`+1` Zug), Speed-Zyklus **`0.5x / 1x / 1.5x / 2x / 4x`**.
- **Timeline-Scrubber (`HSlider`):** Direktes Springen zu jedem Event/Zug *(in M3 zusätzlich mit farbigen Markern für Kills & Boss-Skills)*.
- **Analyse-Integration (`CombatDamageMeterView` im Replay-Modus):**
  - *Kampfmeter:* Live mitlaufende `DMG` / `HEAL` / `TAKEN` / `/s`-Balken bis zum aktuellen Replay-Cursor. Tippen auf einen Helden öffnet `HeroCombatBreakdownDialogView` (Daten bis zum aktuellen Zug!), Tippen auf einen Gegner öffnet `EnemyDetailView` (eingefrorene Stats & aktive Status-Effekte dieses Zugs!).
  - *Logs:* Chronologische Event-Liste mit Hervorhebung des aktuellen Events; Tippen auf eine Log-Zeile springt direkt zu diesem Zeitpunkt *(M3)*.

---

## 6. Technischer Architektur- & Persistenz-Überblick *(Ausblick)*

### 6.1 Shared Arena Renderer (keine duplizierte Animations-Logik)

- Extraktion der reinen Arena-Visualisierung aus `src/scripts/ui/components/battle_stage_view.gd` in eine wiederverwendbare Komponente **`BattleArenaView`** (Backdrop, Lighting, `BattleUnitToken`-Layout, Melee-/Projektile-/VFX-Choreografie, Floating Numbers).
- Sowohl `CombatEngine` (Live) als auch `CombatReplayPlayer` (Replay) bedienen dasselbe Signal-Interface (`state_changed`, `action_resolved(event: CombatActionEvent)`).
- **Strict Read-Only Guarantee:** `CombatReplayPlayer` ruft niemals `CombatRewardService` auf und mutiert niemals `Team`, `Inventory`, `WorldMapProgress` oder `AfkState`.

### 6.2 Geplante Domain-, Service- & UI-Klassen

| Geplante Datei | Verantwortung |
| :--- | :--- |
| `src/scripts/core/domain/combat/replay/combat_replay_record.gd` | Datenmodell (`meta`, `setup`, `events`), (De-)Serialisierung & Schema-Prüfung |
| `src/scripts/core/domain/combat/replay/combat_replay_recorder.gd` | Hört an `CombatEngine`-Signalen mit, friert `setup`-Snapshots ein, protokolliert alle Events inkl. `post_units` |
| `src/scripts/core/domain/combat/replay/combat_replay_player.gd` | Read-Only-Abspielsteuerung (Play/Pause, Speed, Seek, ±1 Zug); baut detached Snapshot-`CombatUnit`s & Proxy-`Character`s *(nutzt `ItemRegistry` rein lesend für Equipment-Visuals)* |
| `src/scripts/core/domain/combat/combat_log_formatter.gd` | Gemeinsamer, i18n-fähiger Event-zu-Text-Formatter (DE/EN) für Live-Log und Replay |
| `src/scripts/core/persistence/combat_replay_repository.gd` | SQLite-Speicherung, schnelle Listenabfrage pro Battleground (`list_replay_metas(battle_mode)`) & reines FIFO-Pruning pro `battle_mode` (Standard: `3` Einträge) |
| `src/scripts/ui/components/battle_arena_view.gd` | Wiederverwendbarer Arena-Renderer (extrahiert aus `BattleStageView`) |
| `src/scripts/ui/dialogs/battle_replay_dialog_view.gd` | Vollbild-Replay-Modal mit Header, Scrubber, Transport-Leiste, Read-Only-Status-Leiste & Analyse-Box |

### 6.3 Persistenz (`src/scripts/core/persistence/database_migrations.gd`)

Aktueller Schema-Stand ist **`v16`**. Für Replays ist Migration **`v17`** geplant:

```sql
CREATE TABLE IF NOT EXISTS combat_replays (
    replay_id TEXT PRIMARY KEY,
    schema_version INTEGER NOT NULL,
    battle_mode TEXT NOT NULL DEFAULT 'pve_stage',
    created_at_utc INTEGER NOT NULL,
    map_id TEXT NOT NULL DEFAULT '',
    stage_number INTEGER NOT NULL DEFAULT 1,
    is_boss_stage INTEGER NOT NULL DEFAULT 0,
    outcome INTEGER NOT NULL DEFAULT 0,
    timed_out INTEGER NOT NULL DEFAULT 0,
    turns_taken INTEGER NOT NULL DEFAULT 0,
    elapsed_seconds REAL NOT NULL DEFAULT 0.0,
    summary_json TEXT NOT NULL DEFAULT '{}',
    payload_encoding TEXT NOT NULL DEFAULT 'json',
    payload_data TEXT NOT NULL,
    is_pinned INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS idx_combat_replays_mode_created
    ON combat_replays (battle_mode, is_pinned DESC, created_at_utc DESC);
```

- **Getrennte Metadaten-Spalten:** Der „Verlauf“-Tab (bzw. jeder künftige Battleground) liest nur kompakte Listen-Spalten für seinen eigenen `battle_mode`, ohne das Event-Payload zu deserialisieren.
- **Index pro Battleground (`battle_mode`):** Der zusammengesetzte Index beschleunigt sowohl modusbezogene Verlaufsabfragen als auch das unabhängige FIFO-Pruning innerhalb jedes einzelnen Battlegrounds.
- **Erweiterbares Encoding (`payload_encoding`):** Im MVP einfach `'json'`, später ohne Schema-Änderung umstellbar auf `'gzip_base64'` über Godots `PackedByteArray.compress(FileAccess.COMPRESSION_GZIP)`.

### 6.4 Zentrale Konfiguration (`src/scripts/core/domain/game_configuration.gd`)

Geplante neue Export-Parameter in einer eigenen Gruppe `Combat Replays`:
- `replay_recording_enabled_default: bool = true`
- `replay_recent_history_limit: int = 3` *(Standard-Ringpuffer pro Battleground / `battle_mode`; später bei Bedarf pro Modus überschreibbar)*
- `replay_max_pinned_count: int = 3`
- `replay_schema_version: int = 1`

### 6.5 Versionierung, Fallbacks & Edge Cases

- **Fehlende Definitionen in älteren Replays:** Gelöschte oder umbenannte Item-, Skill-, Enemy- oder Map-IDs führen nicht zu einem Absturz, sondern zu sicheren Fallbacks (Standard-Klassen-Outfit, generisches Icon/VFX, Basis-Arena, gespeicherter `display_name`).
- **Inkompatible Major-Schema-Version:** Klarer Hinweis im Player statt stillem Fehler + direkte Lösch-Option.
- **Log-Limit-Trennung:** `CombatDamageMeterView.MAX_LOG_ENTRIES = 120` gilt ausschließlich für die UI-Kürzung im Live-Log. `CombatReplayRecorder` zeichnet stets **alle** Events bis `CombatEngine.MAX_TURNS` (`200`) lückenlos auf.
- **Hintergrund-Isolation:** Öffnet der Spieler ein Replay während ein Live-Kampf läuft, wird der Live-Kampf sauber pausiert und erst auf Wunsch des Spielers fortgesetzt.

---

## 7. Zukunftsperspektive: Turniere, PvP & Zuschauer-Modus

Das Datenmodell ist so ausgelegt, dass spätere Online- und Turnier-Features **keinen Neubau** des Players erfordern:

- **Server-autoritative Simulation:** Der Server führt ein Match einmalig aus und liefert das fertige `CombatReplayRecord`-JSON per API/CDN oder als kompakten Share-Code an alle Zuschauer.
- **Symmetrische Darstellung (`side_a` vs. `side_b`):** Beide Seiten können `unit_kind = "hero"` mit vollem Aussehen und Ausrüstungs-Visuals sein; `side_b` wird durch das Seiten-Flag in `BattleUnitToken` sauber gespiegelt.
- **Spoiler-Schutz für Zuschauer:** Option im Player, `meta.outcome` bis zum Ende des Abspielens zu verbergen.
- **Erweiterbare Metadaten:** `battle_mode` (`"pve_stage"`, `"pvp_arena"`, `"tournament_match"`) sowie optionale Turnier-Felder (`tournament_id`, `round_label`, `player_a_name`, `player_b_name`) lassen sich rückwärtskompatibel ergänzen, ohne den Player zu brechen.

---

## 8. Use Case: Headless Balancing-Simulation & Batch-Auswertung

Da `CombatEngine` eine reine, UI-freie `RefCounted`-Simulation mit injizierbarem `RandomNumberGenerator` ist, liefert dasselbe Event-Log-Format direkt eine robuste Grundlage für automatisiertes **Balancing-Testing**:

### 8.1 Headless-Ausführung (Monte-Carlo-Batches)
- Ein CLI-/Test-Skript startet über Godot Headless (`--headless`) Batches von z. B. **`100–1.000` Kämpfen** pro Szenario mit steuerbaren Seeds über `CombatEngine.run_to_completion()` und angehängtem `CombatReplayRecorder` — komplett ohne UI- oder VFX-Overhead.
- Über eine Matrix aus Team-Kompositionen, Leveln, Skilltrees, Runen, Equipment-Rarities und Stages lassen sich komplette Progression-Abschnitte in Sekunden durchspielen.

### 8.2 Auswertbare Balancing-Metriken
- **Aggregiert über `N` Läufe:**
  - Winrates & Zug-Verteilung (Median, Min/Max, Perzentile) pro Stage → Progression-Kurven und „Walls“ frühzeitig erkennen.
  - Klassen-, Spezialisierungs-, Runen- & Gear-Vergleiche (DPS, HPS, Schaden erhalten, `ability_breakdown`).
  - **A/B-Regressionstests:** Exakt dieselben Szenarien und Seeds vor und nach Änderungen an `GameConfiguration`, `SkillDefinition`, `PassiveDefinition` oder `EnemyDefinition` vergleichen.
- **Event-Log-Tiefenanalyse (Ursachen statt nur Endwerte):**
  - **Todesursachen & Sterbezug:** In welchem Zug fällt welche Rolle und wodurch (Crit-Spike, Boss-AoE, DoT-Stacks, Stun-Lock)?
  - **Ressourcen- & Effekt-Effizienz:** Häufigkeit von Mana-Engpässen (Fallback auf Basic Attack), abgefangener Schildschaden (`shield_absorbed` / `shield_granted`), Auslöserate von Low-HP-Passiven (`PASSIVE_TRIGGER`), DoT/HoT-Anteile, reale Crit-/Dodge-/Block-Raten sowie Status-Uptimes.

### 8.3 Ausreißer-Export ins In-Game-Replay
- Für große Batches genügt ein schlanker **Auswertungsmodus**, der Events nur im Speicher aggregiert und nicht alle `N` Läufe in SQLite persistiert.
- Auffällige Einzelläufe *(z. B. „Seed #47: Tank fällt unerwartet in Zug 9“ oder extreme Crit-Spikes)* können gezielt als reguläres `CombatReplayRecord`-JSON (`battle_mode = "balancing_sim"`) exportiert und direkt im `BattleReplayDialogView` visuell inspiziert werden.

### 8.4 Technische Hinweise für Headless-Runs
- **Kampftimer-Schätzung (`battle_time_limit`):** Da `BattleStageView._process()` im Headless-Modus nicht läuft, verwendet ein Balancing-Harness für realistische Timeout-Prognosen eine geschätzte Dauer pro Aktionstyp (Melee / Projektil / AoE / Status-Tick) statt Echtzeit-Frame-Deltas.
- **Steuerungsverhalten:** Getestet wird primär **Auto-Battle** (Deckungsgleich mit dem Loop-/Auto-System); manuelle Skill-Reservierungen können bei Bedarf über einfache Policy-Regeln im Harness abgebildet werden.

### 8.5 Implementierte Dateien & CLI-Beispiele

- `src/scripts/core/domain/combat/balancing/combat_balancing_aggregator.gd` — Streaming-Aggregator, Perzentile, Todesursachen, Ressourcen-/Schild-/Passiv-/Hit-Statistiken, A/B-Diff (`compare_reports`) und Markdown-Formatter.
- `src/scripts/core/domain/combat/balancing/combat_balancing_simulator.gd` — UI-freie Batch-/Matrix-Simulation, Timer-Schätzer, Custom-/Preset-/`save_db`-Team-Builder und gezielter Ausreißer-Export (`battle_mode = "balancing_sim"`).
- `src/scripts/tools/balance_sim_cli.gd` — Headless CLI-Runner (ohne Autoload-Abhängigkeit).
- `src/data/balancing/sample_progression_matrix.json` — Beispiel-Szenariomatrix (`starter_default` vs. `lv12_balanced_party`).

```bash
# Szenariomatrix ausführen
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --config=res://data/balancing/sample_progression_matrix.json --runs=50 --out-json=user://balance_report.json

# Ad-hoc Run mit Ausreißer-Replay-Export
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --map=map_whispering_woods --stages=1,5,10,15 --runs=100 --seed=1000 --team=starter \
  --export-outliers=user://balancing_outliers

# A/B-Vergleich gegen eine gespeicherte Baseline
/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src -s res://scripts/tools/balance_sim_cli.gd -- \
  --config=res://data/balancing/sample_progression_matrix.json --compare=user://balance_report.json
```

---

## 9. Empfohlener Umsetzungsplan (Meilensteine)

- **M1 — Event-Log-Fundament, Recorder & Persistenz (`v17`):**
  Lücken in `CombatEngine` / `CombatActionEvent` schließen (`PASSIVE_TRIGGER`, `source_uid`/`source_id`, `BATTLE_ENDED`, `shield_granted`), `CombatLogFormatter`, `CombatReplayRecord`, `CombatReplayRecorder`, `CombatReplayRepository` (Ringpuffer = `3`), Unit-Tests für Aufzeichnung, Serialisierung, Pruning und Meter-Rekonstruktion.
- **M2 — Replay-Player & UX-Einstiege (MVP):**
  `BattleArenaView`-Extraktion, `CombatReplayPlayer`, `BattleReplayDialogView` (Play/Pause, Speed `0.5x–4x`, ±1 Zug, Timeline-Scrubber, mitlaufendes Meter & Breakdown), Replay-Button im `BattleOutcomeDialogView`, 3. Tab „Verlauf“ in `CombatDamageMeterView`, Aufzeichnungs-Toggle in `SettingsDialogView`, Seiten-Spiegelung in `BattleUnitToken`.
- **M3 — Tiefere Kampfanalyse & Archiv *(Nachgelagert)*:**
  Jump-to-Turn per Tap auf Log-Zeile, Timeline-Marker (Kills/Boss-Skills), optional Pin/Favoriten im jeweiligen Battleground, komprimierter Export/Import-Code (`gzip_base64`) als Vorstufe für geteilte und Turnier-Replays.
- **Optional (ab M1 / Inspektion ab M2–M3) — Headless Balancing-Harness:**
  Schlankes CLI-Skript für Batch-/Monte-Carlo-Simulationen auf Basis von `CombatEngine` & `CombatReplayRecorder`, Aggregation der Balancing-Metriken sowie gezielter Replay-Export auffälliger Ausreißer für den `BattleReplayDialogView`.

---

## 10. Festgelegte Produkt-Entscheidungen

1. **Einstiegspunkte:** **A** (`BattleOutcomeDialogView`) + **B** (3. Tab „Verlauf“ in `CombatDamageMeterView`) für die Stage-Progression (`"pve_stage"`). **C** (`MenuView`) und **D** (Arena-Corner-Button) sind bewusst verworfen. **E** ist für später vorgemerkt: jeder gesonderte Battleground neben der Stage-Progression führt eigene Replays direkt in seiner Oberfläche (gefiltert nach `battle_mode`).
2. **Ringpuffer & Auto-Loop:** Reines **FIFO pro Battleground (`battle_mode`)**, Standard **`3`** Einträge *(kein Sonder-Schutzslot für Niederlagen)*.
3. **Aufnahme-Standard:** Standardmäßig aktiv mit **Opt-out-Toggle** in `SettingsDialogView`.
