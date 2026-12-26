# Spezifikation: Charakter-Skilltree & Klassen-Spezialisierung

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Bezug:** Ergänzt `docs/specs/skills-and-runes.md` um die Freischaltung aktiver und passiver Skills, klassenspezifische Flat-Stat-Zwischenknoten sowie exklusive Spezialisierungspfade pro Charakter.

---

## 1. Grundprinzip & Skillpunkt-Vergabe

- **Start auf Charakter-Level 1:** Jeder Charakter startet **ohne** aktive oder passive Skills und nutzt zunächst ausschließlich **Basic Attack**.
- **Skillpunkt-Taktung:** **`1` Skillpunkt alle `3` Charakter-Level** (`Lv 3, 6, 9, 12, 15, 18, 21, 24, 27, …` → $\lfloor \text{level} / 3 \rfloor$).
  - Das Intervall ist zentral in `src/scripts/core/domain/game_configuration.gd` konfigurierbar (z. B. `skill_point_level_interval = 3`).
- **Kein Punktelimit (vorerst):** Es gibt kein künstliches Punkt-Cap. Mit ausreichend Charakter-Level lassen sich alle Knoten im Basis-Stamm und im gewählten Spezialisierungspfad (inklusive sämtlicher Zwischenknoten) freischalten.
  - Die Build-Entscheidung bleibt dauerhaft über den **exklusiven Spezialisierungspfad**, die **3 aktiven Slots**, die **3 passiven Slots** sowie die **Runen-Sockelung** erhalten.
- **Knotenkosten:** Jeder Knoten im Baum kostet genau **`1` Skillpunkt** (`0/1` Freischalten). Aktive Skills werden nicht im Baum hochgestuft, sondern sammeln mitgeführt Skill-EXP (`Lv 1–10`) gemäß `docs/specs/skills-and-runes.md`.

---

## 2. Baum-Struktur & Exklusive Spezialisierung (ab Lv 25)

- **Vertikaler Klassen-Skilltree (Top-Down):** Jede Klasse (`knight`, `mage`, `ranger`, `cleric`) besitzt einen eigenen Baum als Godot-Resource (`SkillTreeDefinition`), aufgebaut für bequemes vertikales Scrollen auf Mobile.
- **Phase 1 — Basis-Stamm (Lv 3 bis Lv 24):** Gemeinsamer Stamm aller Charaktere dieser Klasse. Der erste aktive Skill ist direkt mit dem ersten Skillpunkt auf `Lv 3` erreichbar. Bis inkl. `Lv 24` stehen `8` Skillpunkte zur Verfügung.
- **Phase 2 — Exklusive Spezialisierung (ab Charakter-Level 25):**
  - Am Gabelungspunkt teilt sich der Klassen-Baum in **2 exklusive Pfade**.
  - **Zugangsvoraussetzung:** **Charakter-Level ≥ 25** **UND** ein **verbundener Vorgängerknoten** ist freigeschaltet *(keine zusätzliche Mindestanzahl investierter Punkte im Basis-Stamm erforderlich)*.
  - **Exklusivitäts-Regel:** Sobald der Einstiegsknoten eines Pfads freigeschaltet wird (mit explizitem Bestätigungsdialog!), wird der andere Pfad dauerhaft gesperrt (ausgegraut + Schloss-Symbol), bis ein **Skilltree-Reset** in der Bibliothek durchgeführt wird.

### Klassen-Spezialisierungen im Überblick

| Klasse | Pfad A | Pfad B |
| :--- | :--- | :--- |
| **Knight** | **Bastion** — Tank, Taunt, Schilde, Block | **Vanguard** — Bruiser, Stun, Cleave, ATK-Down |
| **Mage** | **Feuermagier** — Feuer-Burst, Brennen, Meteor | **Eismagier** — Frost, Verlangsamung, Kontrolle, Eisbarriere |
| **Ranger** | **Scharfschütze** — Single-Target, Crit, DEF-Down, Aim | **Waldläufer** — Gift-DoTs, AoE-Salven, Team-Haste |
| **Cleric** | **Lichtpriester** — Direktheilung, Cleanse, Notfall-Heal | **Schutzpriester** — Schilde, Regen, Team-DEF |

---

## 3. Knotentypen & Regeln

Jeder Baum besteht aus drei klar abgegrenzten Knotentypen (alle `0/1` für `1` Skillpunkt):

| Knotentyp | Wirkung | Slot-Verbrauch | Progression |
| :--- | :--- | :--- | :--- |
| **`ACTIVE_SKILL`** | Schaltet eine aktive `SkillDefinition` frei | Ja — einer der **3 aktiven Slots** | Skill-EXP (`Lv 1–10`) + **3 Runen-Slots** *(nur wenn mitgeführt)* |
| **`PASSIVE_SKILL`** | Schaltet eine passive Fähigkeit (`PassiveDefinition`) frei | Ja — einer der **3 passiven Slots** | **Keine** (keine Skill-EXP, keine Level, keine Runen-Slots) |
| **`STAT_BONUS`** *(Zwischenknoten)* | Klassenspezifischer **Flat-Stat-Increase** (z. B. `+INT`, `+END`, `+STR`, `+WIS`, `+DEX` oder Sekundär-Flats wie `+Max Mana`, `+P-DEF`) | **Nein** — wirkt sofort & permanent nach Freischaltung | **Keine** |

- **`PASSIVE_SKILL`:** Wirkt über `StatEnums.ModifierCategory.PASSIVE` und/oder kompakte Kampf-Hooks in `src/scripts/core/domain/combat/combat_engine.gd`. Skalierende Stats (z. B. Primärstats, `P/M_DEFENSE`, `P/M_DAMAGE`, `MAX_MANA`, `CRIT_CHANCE`, `AIM`, `EVASION`, `INITIATIVE`) nutzen Prozentwerte mit Early-Game-Flat-Minimum (`max(min_flat, round(basis * percent))`), während feste Rate-/Mana-Stats (`BLOCK_CHANCE`, `CRIT_DAMAGE`, `ATTACK_SPEED`, `MANA_REGENERATION`) weiterhin flat bleiben.
- **`STAT_BONUS`:** Fließt nach Freischaltung automatisch als Flat-Bonus über `StatEnums.ModifierCategory.PASSIVE` in `Character.get_total_stats()` ein (bewusst flat gehalten).
- **Tuning-Hinweis (Stat-Knoten):** Da Charaktere bereits `5` freie Stat-Punkte pro Level erhalten (`GameConfig.CHARACTER_STATS_PER_LEVEL`), sollten die Flat-Werte der `STAT_BONUS`-Knoten in den Baum-Ressourcen beim späteren Balancing spürbar dimensioniert werden (statt zu kleiner Werte, die neben `15` Level-Up-Punkten pro 3 Level untergehen).

---

## 4. Ausrüsten: 3 Aktive Slots + 3 Passive Slots

- **3 Aktive Slots:**
  - Kompatibel mit der bestehenden `PartyUnitCard` (`SKILL_SLOT_COUNT = 3`).
  - Freie Auswahl aus allen freigeschalteten aktiven Skills des Charakters inkl. Prioritäts-Reihenfolge für Auto-Battle.
  - Nur die **3 mitgeführten** aktiven Skills sammeln Skill-EXP bei Siegen.
- **3 Passive Slots:**
  - Eigene 3-Slot-Zeile in `CharacterDetailView` unterhalb der 3 aktiven Skills.
  - Belegen keinen Platz auf der kompakten `PartyUnitCard` im Kampf.
  - Derselbe passive Skill darf maximal `1×` gleichzeitig ausgerüstet sein.
- **Auto-Equip-Komfort:** Wird im Skilltree ein neuer aktiver oder passiver Skill freigeschaltet und ist noch ein entsprechender Slot frei, wird er automatisch im ersten freien Slot eingesetzt.

---

## 5. Beispiel-Baum (Referenz: Mage)

Exemplarische Top-Down-Struktur mit bestehenden Skills (`src/scripts/core/domain/combat/skill_definition.gd`), Beispiel-Passiven und Flat-Stat-Zwischenknoten:

```text
[Charakter Lv 1: nur Basic Attack]

── Basis-Stamm (gemeinsam, ab Lv 3) ────────────────────────────
Reihe 1 (ab Lv 3):    [Aktiv] Arkaner Blitz (Single-Target)
                              │
                   ┌──────────┴──────────┐
Reihe 2:      [Stat] +INT / +Max Mana  [Passiv] Manafluss (+Mana-Regen)
                   └──────────┬──────────┘
                              │
                   ┌──────────┴──────────┐
Reihe 3:    [Aktiv] Arkaner Schild     [Passiv] Arkaner Fokus (+M-DMG / +Crit)
                   └──────────┬──────────┘
                              │
Reihe 4:            [Stat] +WIS / +M-DEF
                              │
── Exklusive Spezialisierung (ab Lv 25 + Vorgänger) ────────────
                   ┌──────────┴──────────┐
            Pfad A: Feuermagier    Pfad B: Eismagier
                   │                     │
Reihe 5:   [Aktiv] Feuerball       [Aktiv] Frostnova
                   │                     │
Reihe 6:   [Stat] +INT / +Feuer    [Stat] +INT / +INIT
           [Passiv] Flächenbrand   [Passiv] Kälteschock
                   │                     │
Reihe 7:   [Aktiv] Arkaner Meteor  [Aktiv] Eislanze
                   │                     │
Reihe 8:   [Passiv] Krit. Hitze    [Passiv] Eisbarriere
```

*(Die genauen Zahlen, Namen und Baum-Layouts für alle vier Klassen werden beim späteren Anlegen der `.tres`-Ressourcen final abgestimmt.)*

---

## 6. Skilltree-Reset in der Bibliothek (Tab C)

Der **Skilltree-Reset** wird als **Tab C** in `LibraryView` neben **Tab A (*Skill-EXP-Extraktion*)** und **Tab B (*Runen-Verschmelzung*)** aus `docs/specs/skills-and-runes.md` integriert.

- **Voraussetzung:** Der ausgewählte Charakter hat mindestens `1` investierten Skillpunkt.
- **Kosten:** **Aurum** (skaliert z. B. mit Anzahl zurückgesetzter Skillpunkte oder Charakter-Level; zentral in `GameConfiguration` konfigurierbar).
- **Wirkung & Sicherheitsregeln:**
  1. Alle freigeschalteten Knoten werden zurückgesetzt; sämtliche verdienten Skillpunkte ($\lfloor \text{level} / 3 \rfloor$) stehen sofort wieder frei zur Verfügung.
  2. Eine gewählte **Lv-25-Spezialisierung** wird aufgehoben, sodass anschließend der andere exklusive Pfad gewählt werden kann.
  3. Alle ausgerüsteten aktiven und passiven Slots werden geleert.
  4. **Sichere Runen-Rückgabe:** Alle gesockelten Runen abgewählter aktiver Skills wandern automatisch zurück ins Inventar. Reicht der Inventarplatz (inkl. bestehender Stapel) nicht aus, wird der Reset **vorab mit klarer Fehlermeldung blockiert** — keine Rune geht verloren.
  5. **Eingefrorene Skill-EXP:** Gesammelte Skill-EXP abgewählter aktiver Skills bleibt am Charakter in `character_skill_progress` gespeichert. Beim späteren Wiederskillen startet der Skill sofort auf seinem alten Level.
     - Zudem können eingefrorene aktive Skills mit `exp > 0` weiterhin in **Tab A (*Skill-EXP-Extraktion*)** gegen Aurum mit `80 %` Erstattung in den globalen `mastery_exp_pool` extrahiert werden.

---

## 7. UI- & UX-Konzept (Mobile)

- **Einstieg (`CharacterDetailView`):** Neuer Button **„Skilltree“** mit Badge für verfügbare Skillpunkte (analog zu `AvailableStatPointsBadge`).
- **`SkillTreeDialogView`:**
  - Vertikal scrollbarer Top-Down-Baum (kein Pinch-Zoom erforderlich).
  - Kopfzeile mit Klassenwappen, aktiver Spezialisierung (sobald gewählt), verfügbaren Skillpunkten und Hinweis auf das nächste Level mit neuem Skillpunkt.
  - **4 eindeutige Knoten-Zustände:**
    1. *Freigeschaltet* (farbig, aktiv)
    2. *Verfügbar* (hervorgehoben, sofort freischaltbar)
    3. *Gesperrt* (gedimmt, mit Level- oder Vorgänger-Hinweis)
    4. *Ausgeschlossen* (ausgegraut + Schloss, da der andere exklusive Lv-25-Pfad gewählt wurde)
  - **Detail-Popup:** Tippen auf einen Knoten zeigt Typ, Effekt/Stat-Bonus, Voraussetzungen sowie den Freischalten-Button.
  - **Spezialisierungs-Bestätigung:** Vor dem Freischalten des Einstiegsknotens eines exklusiven Lv-25-Pfads erscheint ein expliziter Bestätigungsdialog mit Hinweis, dass der andere Pfad gesperrt wird (zurücksetzbar in der Bibliothek).
- **`CharacterDetailView` (Slots):**
  - Anzeige der **3 aktiven Slots** (wie bisher inkl. Skill-Level, EXP-Balken & Runen-Slots) sowie einer zweiten Zeile mit **3 passiven Slots**.
  - Hinweis-Badge auf leeren Slots, sobald ungenutzte freigeschaltete aktive oder passive Skills verfügbar sind.

---

## 8. Technischer Architektur- & Persistenz-Überblick *(Ausblick)*

Geplante Anknüpfungspunkte an die bestehende Projektstruktur (ohne Vorgriff auf die Implementierung):

### Ressourcen & Domain
- **`SkillTreeDefinition` (Resource):** Baum-Definition pro Klasse (`class_id`, Liste von `SkillTreeNodeDefinition`).
- **`SkillTreeNodeDefinition` (Resource):**
  - `id: String`
  - `node_type: enum { ACTIVE_SKILL, PASSIVE_SKILL, STAT_BONUS }`
  - `skill_id: String` *(für `ACTIVE_SKILL`)*
  - `passive_id: String` *(für `PASSIVE_SKILL`)*
  - `stat_bonuses: Dictionary` *(für `STAT_BONUS`, Flat-Werte)*
  - `prerequisite_node_ids: Array[String]`
  - `min_character_level: int`
  - `exclusive_group_id: String`
  - `exclusive_branch_id: String`
  - `grid_row: int`, `grid_col: int`
- **`PassiveDefinition` (Resource):** Definiert statische `Stat`-Modifikatoren und/oder optionale Kampf-Trigger für `PASSIVE_SKILL`.
- **`Character` (`src/scripts/core/domain/team/character.gd`):**
  - `unlocked_skill_node_ids: Array[String]`
  - `equipped_active_skill_ids: Array[String]` *(max. 3)*
  - `equipped_passive_skill_ids: Array[String]` *(max. 3)*
  - `_passive_stats: StatGroup` über `StatEnums.ModifierCategory.PASSIVE` im `_initialize_total_stats()` (kombiniert freigeschaltete `STAT_BONUS`-Knoten + ausgerüstete passive Stat-Effekte).
- **`CombatUnit` & `CombatEngine` (`src/scripts/core/domain/combat/combat_unit.gd`, `src/scripts/core/domain/combat/combat_engine.gd`):**
  - Lädt nur die ausgerüsteten aktiven Skills (bei `Lv 1` leer → nur Basic Attack) sowie die bis zu `3` ausgerüsteten Passiven.
- **Zentrale Konfiguration (`src/scripts/core/domain/game_configuration.gd`):**
  - `skill_point_level_interval = 3`
  - Aurum-Kostenparameter für Tab C (*Skilltree-Reset*).

### Persistenz (`src/scripts/core/persistence/database_migrations.gd`)
Aktueller Schema-Stand ist `v11`. Zusammen mit den Tabellen aus `docs/specs/skills-and-runes.md` ab **`v12`** geplant:
- `character_skill_tree_nodes`: `(character_id, node_id, unlocked_at_utc)` — Primärschlüssel `(character_id, node_id)`
- `character_equipped_skills`: `(character_id, kind, slot_index, target_id)` — Primärschlüssel `(character_id, kind, slot_index)` *(mit `kind` ∈ `{'active', 'passive'}`)*
