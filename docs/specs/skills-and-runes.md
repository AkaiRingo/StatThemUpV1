# Spezifikation: Fähigkeiten, Skill-Progress, Runen & Bibliothek

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Ziel:** Ein klares, mobile-freundliches Fähigkeits-System mit verlässlichen charaktergebundenen Skills (Vorbereitung für spätere Charakter-Skilltrees), motivierendem Stage-spezifischem Runen-Farming inkl. Bad-Luck-Protection (3-zu-1-Verschmelzung), sauberem Inventar-Filter-UX und schmerzfreiem Umskillen über die Bibliothek.

---

## 1. Skill-Besitz & Charakterbindung

- **Keine Skill-Drops als Items:** Skills droppen **nicht** im Loot und können **nicht** abgelegt oder zwischen Charakteren weitergegeben werden.
- **Fest an den Charakter gebunden:** Jeder Charakter besitzt seine Skills fest (aktuell über seine Klasse in `src/scripts/core/domain/combat/skill_definition.gd`, künftig freischaltbar über einen eigenen **Charakter-Skilltree**).
- **Keine freischaltbaren Spezial-Skills in der Bibliothek:** Die Bibliothek konzentriert sich im ersten Schritt auf Skill-Reset / Extraktion und Runen-Aufwertung.
- **Klare Trennung Aktive vs. Passive Skills:** Skill-EXP, Level-Fortschritt (`Lv 1–10`), Runen-Slots und die EXP-Extraktion gelten **ausschließlich für aktive Skills**. Passive Skills werden über den Charakter-Skilltree freigeschaltet, in bis zu 3 Passive-Slots ausgerüstet und besitzen keine eigene Level-Progression (siehe `docs/specs/character-skilltree.md`).

---

## 2. Skill-EXP & Level-Fortschritt

### 2.1 Vergabe-Regeln

- **Sieg:** Alle mitgeführten **aktiven Skills** (bis zu 3 ausgerüstete Slots) sämtlicher **aktiver Teammitglieder** erhalten Skill-EXP — **unabhängig davon**, ob der Skill im Kampf gewirkt wurde, und **unabhängig davon**, ob der Charakter den Kampf überlebt hat (auch besiegte Helden erhalten die volle Skill-EXP). Passive Skills sammeln keine Skill-EXP.
- **Niederlage, Timeout oder Flucht:** `0 EXP`.

### 2.2 Basiswert & Diminishing Returns

- **Basiswert pro Sieg:** `100 EXP`
- **Nach oben (Charakter-Level ≤ `stage.recommended_level`):** **Keine Bremse** — stets volle `100 EXP`. Das fördert das Nachziehen neuer oder niedrigerer Charaktere im Hauptteam.
- **Nach unten (Charakter-Level > `stage.recommended_level`):**
  - **Kulanz-Fenster:** Bis inkl. `+3` Level über `stage.recommended_level` gibt es weiterhin volle `100 EXP` *(konfigurierbar in `GameConfiguration`)*.
  - **Abfall:** Bei `diff = char_level - recommended_level` mit `diff > 3` sinkt die Skill-EXP sanft exponentiell bis auf ein **Minimum von `1 EXP`** (nie `0`):
    $$\text{SkillEXP} = \max\left(1,\; \left\lfloor 100 \cdot 0{,}85^{\,\max(0,\; \text{diff} - 3)} \right\rfloor\right)$$

| Level-Differenz (`char_level - recommended_level`) | Skill-EXP pro Sieg |
| :---: | :---: |
| `≤ +3` *(inkl. unter Stage-Level)* | **100 EXP** |
| `+5` | **72 EXP** |
| `+10` | **32 EXP** |
| `+15` | **14 EXP** |
| `+20` | **6 EXP** |
| `+30+` | **1 EXP** *(Minimum)* |

*(Alle Formel-Parameter — Basis-EXP, Kulanz-Fenster, Abfallfaktor und Minimum — werden zentral in `src/scripts/core/domain/game_configuration.gd` hinterlegt.)*

### 2.3 Offline-AFK (`AfkService`)

- Pro abgerechnetem AFK-Sieg erhalten die mitgeführten Skills anteilige Skill-EXP analog zum bestehenden `offline_exp_multiplier` (aktuell `0.25`, zentral aus `GameConfiguration`):
  $$\text{AFKSkillEXP} = \max\left(1,\; \text{round}\left(\text{StageSkillEXP} \cdot \text{offline\_exp\_multiplier}\right)\right)$$
- Berechnung erfolgt pro aktivem Charakter (wegen individueller Level-Differenz zur AFK-Stage).

### 2.4 Level-Kurve, Scaling & 3 Runen-Slots (Lv 1–10)

Kompakte Level-Spanne von **Lv 1 bis Lv 10** mit frühem ersten Slot für sofortiges Feedback:

| Skill-Level | Kumulierte EXP | ≈ Siege *(bei 100 EXP)* | Freischaltung / Fortschritt |
| :---: | :---: | :---: | :--- |
| **Lv 1** | 0 | 0 | Basis-Skill (0 Runen-Slots) |
| **Lv 2** | 500 | 5 | **Runen-Slot 1 frei** + Grundwert-Bonus |
| **Lv 3** | 1.000 | 10 | Grundwert-Bonus |
| **Lv 4** | 1.800 | 18 | Grundwert-Bonus |
| **Lv 5** | 3.000 | 30 | **Runen-Slot 2 frei** + Grundwert-Bonus |
| **Lv 6** | 4.500 | 45 | Grundwert-Bonus |
| **Lv 7** | 6.500 | 65 | Grundwert-Bonus |
| **Lv 8** | 9.000 | 90 | **Runen-Slot 3 frei** + Grundwert-Bonus |
| **Lv 9** | 12.500 | 125 | Grundwert-Bonus |
| **Lv 10** | 17.000 | 170 | **Max-Level** / volle Grundwert-Skalierung |

- **Werte-Wachstum pro Level:** Moderater Anstieg (Start-Tuning: **`+4 %` bis `+5 %`** auf den Basis-Skalierungsmultiplikator für Schaden, Heilung und Schild pro Level, gesamt `+36 %` bis `+45 %` auf Lv 10; optional leichte Steigerung der Status-Chance bei statusbasierten Basis-Skills).
- So fühlt sich kein Level-Up leer an, während die echten Build-Unterschiede über die **3 Runen-Slots** entstehen.

---

## 3. Runen (Skill-Modifikatoren)

### 3.1 Item-Modell & Lagerung

- Runen sind echte Items im **regulären Inventar** unter der neuen Kategorie `ItemEnums.ItemCategory.RUNE`.
- **Stapelbar:** Da Runen feste Werte pro `(rune_definition_id, rarity_type)` ohne zufällige Stat-Rolls besitzen, sind identische ungesockelte Runen im Inventar stapelbar. Das hält den Platzbedarf klein und macht das 3-zu-1-Verschmelzen komfortabel.
- **6 Seltenheitsgrade:** Verfügbar in `Common`, `Uncommon`, `Rare`, `Epic`, `Legendary` und `Mythic`. Die Effektstärke skaliert fest mit dem Seltenheitsgrad.
- **Handel & Verwertung:** Überschüssige Runen können verkauft (Aurum) und über ein `ScrapProfile` verschrottet werden (inkl. Batch-Scrap-Unterstützung).

### 3.2 Sockeln & Regeln

- Runen können jederzeit **kostenlos** in freigeschaltete Runen-Slots eines passenden Skills gesockelt und wieder entfernt werden.
- Beim Entfernen wandert die Rune als `1` Stück zurück ins Inventar. Ist das Inventar voll und es existiert kein freier Stapel für exakt diesen `(rune_definition_id, rarity_type)`, wird der Vorgang mit klarem Toast-Feedback abgebrochen (kein Item-Verlust).
- **Duplikat-Schutz pro Skill:** Derselbe Runen-Typ (`rune_definition_id`) darf pro Skill **maximal 1×** gesockelt sein (unabhängig von der Rarity). Das verhindert z. B. das mehrfache Stapeln von Cooldown-Reduktion auf einem einzelnen Skill.
- **Kompatibilität über Skill-Tags:** Jeder Skill leitet seine Tags automatisch aus `SkillDefinition` und `SkillEffectData` ab:
  - `DAMAGE` — besitzt mindestens einen Schadens-Effekt
  - `HEAL` — besitzt mindestens einen Heil-Effekt
  - `SHIELD` — besitzt mindestens einen Schild-Effekt
  - `BUFF` — wendet mindestens einen positiven Status-Effekt an
  - `DEBUFF` — wendet mindestens einen negativen Status-Effekt an
  - `SINGLE_TARGET` — `TargetType.SINGLE_ENEMY` (bzw. Einzelziel)
  - `AOE` — `TargetType.ALL_ENEMIES` / `ALL_ALLIES`
  - `COOLDOWN_2_PLUS` — `cooldown_turns >= 2`
- Im Auswahl-UI beim Sockeln werden nur kompatible Runen aus dem Inventar angezeigt.

### 3.3 Kompakter Starter-Runen-Katalog

Bewusst auf Effekte begrenzt, die direkt mit der bestehenden `CombatEngine` und `SkillEffectData` abbildbar sind (keine exotischen Mechaniken):

| Rune | Erforderliche Tags | Effekt (Common → Mythic, Start-Tuning) |
| :--- | :--- | :--- |
| **Macht-Rune** | `DAMAGE` | `+10 %` bis `+35 %` Schaden |
| **Segens-Rune** | `HEAL` | `+10 %` bis `+35 %` Heilung |
| **Bollwerk-Rune** | `SHIELD` | `+10 %` bis `+35 %` Schildstärke |
| **Präzisions-Rune** | `DAMAGE` | `+5 %` bis `+20 %` Bonus-Crit-Chance |
| **Fokus-Rune** | *(Alle)* | `-10 %` bis `-30 %` Manakosten |
| **Eile-Rune** | `COOLDOWN_2_PLUS` | `-1` Runde Cooldown *(min. 1)* *(Tuning-Option: kleiner Mana-Aufschlag auf niedrigen Rarities, abnehmend bis `0 %` auf Mythic — oder reiner CD-Bonus ab höherer Rarity)* |
| **Glut-Rune** | `DAMAGE` | `40 %` bis `100 %` Chance auf **Brennen** *(2 Runden)* |
| **Gift-Rune** | `DAMAGE` | `40 %` bis `100 %` Chance auf **Gift** *(2 Runden)* |
| **Frost-Rune** | `DAMAGE` | `40 %` bis `100 %` Chance auf **Verlangsamung** *(2 Runden)* |
| **Rüstungsbruch-Rune** | `DAMAGE` | `40 %` bis `100 %` Chance auf **DEF Down** *(2 Runden)* |
| **Dauer-Rune** | `BUFF` / `DEBUFF` / `SHIELD` | `+1` Runde Effekt-Dauer *(höhere Rarities: Bonus-Potenz oder `+2` Runden ab Mythic)* |
| **Reinheits-Rune** | `HEAL` / `ALLY` | `+1` Cleanse *(höhere Rarities: kleine Zusatzheilung/Schild oder `+2` Cleanse ab Legendary)* |
| **Vampir-Rune** | `DAMAGE` | Heilt den Wirker um `8 %` bis `20 %` des verursachten Schadens |
| **Übersprung-Rune** | `DAMAGE` + `SINGLE_TARGET` | Trifft `+1` zufälligen weiteren Gegner für `25 %` bis `55 %` Schaden |

---

## 4. Stage-Exklusive Runen-Drops & Map-Entdeckung

### 4.1 Einzigartig pro Stage & alle Seltenheitsgrade ab Start

- **Exklusive Zuordnung:** Jede Rune ist genau **einer festen Stage** zugeordnet (z. B. *Glut-Rune* ausschließlich auf Stage `3-1`). Nicht jede Stage enthält eine Rune — Stages mit Rune heben sich dadurch als gezielte Farm-Spots ab.
- **Unabhängiger Drop-Roll:** Runen droppen über eigene `RuneDropEntry`-Einträge (mit `exact_stage`, `drop_chance` und optionalem Boss-Multiplikator) getrennt vom allgemeinen `StageDropEntry`-Pool, sodass sie keine regulären Item-Drops verdrängen.
- **Alle 6 Seltenheitsgrade von Anfang an:** Da eine Rune nur auf ihrer eigenen Stage fällt, sind dort **alle 6 Rarities ab Start `> 0`** — unabhängig vom regulären Stage-Rarity-Cap in `StageDropTable.get_rarity_weights_for_stage`. Die Verteilung fällt Richtung Endgame steil ab:

| Seltenheitsgrad | Start-Gewichtung *(Runen-Drop)* |
| :--- | :---: |
| **Common** | `55,0 %` |
| **Uncommon** | `28,0 %` |
| **Rare** | `11,5 %` |
| **Epic** | `4,2 %` |
| **Legendary** | `1,0 %` |
| **Mythic** | `0,3 %` |

*(Alle Gewichtungen zentral konfigurierbar in `GameConfiguration`.)*

### 4.2 Entdeckungs-System (`discovered_rune_ids`)

- Der Account speichert eine Menge aller Runen-Definitionen (`rune_definition_id`), die der Spieler jemals mindestens `1×` erhalten hat (per Drop oder Verschmelzung).
- **Vor dem ersten Fund:**
  - In der Stage-Vorschau (`MapStagesDialogView`) erscheint die Rune als **komplett verborgenes / ausgegrautes `?`-Icon**.
  - Beim Antippen werden **keine Details** angezeigt (kein Name, kein Effekt, keine Dropchancen) — nur der neutrale Hinweis: *„Unbekannte Rune — Finde sie auf dieser Stage, um Details freizuschalten.“*
- **Nach dem ersten Fund (beliebige Rarity):**
  - Icon, Name, Effektbeschreibung und alle 6 Rarity-Dropchancen im `DropChancesDialogView` sind dauerhaft sichtbar.

---

## 5. Bibliothek (Gebäude in der Stadt)

Die **Bibliothek** wird als neues Gebäude in `CityView` neben Taverne und Schmied ergänzt und bietet **3 klare Tabs** (Tab A & B unten, **Tab C: Skilltree-Reset** detailliert in `docs/specs/character-skilltree.md`):

### 5.1 Tab A: Skill-Reset (Meisterschafts-Extraktion)

- **Auswahl:** Charakter → aktiver Skill (nur wählbar, wenn `level > 1` oder `exp > 0`; gilt auch für eingefrorene aktive Skills nach einem Skilltree-Reset).
- **Effekt:**
  - Der Skill wird auf **Lv 1 (`0 EXP`)** zurückgesetzt.
  - Alle gesockelten Runen werden automatisch ins Inventar zurückgelegt.
  - **Sicherheitsregel:** Reicht der Inventarplatz (inkl. bestehender Stapel) für alle zu entfernenden Runen nicht aus, wird der Reset vorab mit einer klaren Fehlermeldung blockiert — es geht keine Rune verloren.
- **Erstattung:** **`80 %`** der kumulierten Skill-EXP (abgerundet) werden dem globalen Account-Pool **Meisterschafts-Essenz (`mastery_exp_pool`)** gutgeschrieben.
- **Kosten:** **Aurum**, skaliert mit der extrahierten EXP *(Start-Formel, konfigurierbar in `GameConfiguration`)*:
  $$\text{Kosten} = \max\left(50,\; \text{round}\left(\text{extracted\_exp} \cdot 0{,}25\right)\right)$$
- **Investition:** Aus `mastery_exp_pool` kann der Spieler gezielt Skill-EXP in beliebige Skills beliebiger Charaktere investieren (sowohl in der Bibliothek als auch direkt im `SkillDetailView`). Das UI zeigt eine Vorschau auf das neue Level und ggf. neu freigeschaltete Runen-Slots; über `Lv 10` hinaus kann keine EXP verschwendet werden.

### 5.2 Tab B: Runen-Aufwerten / Verschmelzen (Fusion)

- **Kernregel (3-zu-1, 100 % Erfolgschance):**
  - **`3` identische ungesockelte Runen** (gleiche `rune_definition_id`, gleiche `rarity_type < MYTHIC`) + **Aurum** → **`1` Rune desselben Typs** auf der nächsthöheren Seltenheitsstufe (`Common → Uncommon → Rare → Epic → Legendary → Mythic`).
  - **Kein Fehlschlag-RNG:** Das Upgrade gelingt immer und dient als gezielte Bad-Luck-Protection für Stage-exklusive Runen.
- **Schutz ausgerüsteter Runen:** Ausschließlich ungesockelte Runen aus dem Inventar können verbraucht werden; gesockelte Runen werden nicht angefasst.
- **Komfort (Batch-Verschmelzung):**
  - Übersichtliche Liste aller aufwertbaren Runen-Stapel im Inventar (mit Anzeige `Verfügbar / 3`, Vorher-/Nachher-Vorschau der Werte und Aurum-Kosten).
  - Mehrfach-Verschmelzung per Mengenauswahl oder **„Max“**-Button (z. B. `9× Common` → direkt `3× Uncommon` in einem Schritt).
- **Beispiel-Aurumkosten pro Verschmelzung** *(konfigurierbar in `GameConfiguration`)*:

| Upgrade-Stufe | Aurum pro Verschmelzung |
| :--- | :---: |
| `Common → Uncommon` | `100` |
| `Uncommon → Rare` | `300` |
| `Rare → Epic` | `900` |
| `Epic → Legendary` | `2.500` |
| `Legendary → Mythic` | `7.500` |

- **Inventarplatz-Prüfung:** Da 3 Runen verbraucht und 1 Ziel-Rune erzeugt werden, ist die Operation zulässig, sobald bereits ein Ziel-Stapel mit Platz existiert, ein Slot frei ist **oder** durch vollständiges Leeren des Quell-Stapels ein Slot frei wird (analog zu `Inventory.try_replace_items`).

---

## 6. UI- & UX-Änderungen

### 6.1 Inventar-Filter-Dialog (`InventoryView`)

- Die wachsende horizontale `CategoryFilterBarView` (aktuell 7 Buttons: `Alle` + 6 Kategorien; mit `RUNE` 8+) wird durch einen kompakten **Filter-Button** ersetzt (zeigt aktives Kategorie-Icon/Label bzw. Reset-Indikator).
- Antippen öffnet einen eigenen **Filter-Dialog** mit einem übersichtlichen Kategorie-Grid (Icon + Name) — später leicht erweiterbar um Rarity- oder Runen-Tag-Filter.
- Spart vertikalen Platz im Inventar-Grid für Mobile.

### 6.2 Charakterdetails & Skill-Details (`CharacterDetailView` & `SkillDetailView`)

- Pro Skill sichtbar: aktuelles Level (`Lv X`), EXP-Fortschrittsbalken sowie die **3 Runen-Slots** (gesperrte Slots zeigen ihr Freischalt-Level: `Lv 2`, `Lv 5`, `Lv 8`).
- Tippen auf einen freien oder belegten Runen-Slot öffnet ein vorgefiltertes Auswahl-Grid mit allen kompatiblen Runen aus dem Inventar (analog zum bestehenden Equipment-Workflow).
- `SkillDescriptionFormatter` bezieht Level-Scaling und gesockelte Runen live in die Skill-Beschreibung ein (effektive Schadens-/Heil-/Schildwerte, angepasste Mana-/Cooldown-Werte, angehängte Zusatz-Effekte).
- Direkter Zugang zum Investieren aus dem globalen `mastery_exp_pool`.

### 6.3 Kampf-, Map- & Reward-UI

- **`PartyUnitCard`:** Bleibt unverändert übersichtlich bei 3 aktiven Skill-Slots.
- **`BattleOutcomeDialogView` & `AfkDialogView`:** Zeigen gewonnene Skill-EXP, Skill-Level-Ups (inkl. neu freigeschalteter Runen-Slots) sowie gedroppte Runen an (bei Erstfund mit **„Neu entdeckt!“**-Hinweis).
- **`MapStagesDialogView` & `DropChancesDialogView`:** Unterstützen die verborgene `?`-Darstellung für unentdeckte Runen sowie die Anzeige aller 6 Rarity-Chancen nach dem ersten Fund.

---

## 7. Technischer Architektur- & Persistenz-Überblick *(Ausblick)*

Geplante Anknüpfungspunkte an die bestehende Struktur (ohne Vorgriff auf die Implementierung):

### Domain & Logik
- **Runen-Datenmodell:** Neue Ressourcen-/Item-Klassen `RuneDefinition` (feste Effekt-Parameter pro Rarity, erlaubte Skill-Tags, `ScrapProfile`) und `RuneItem` (erbt `Item`, stapelbar, neue Kategorie `ItemEnums.ItemCategory.RUNE` in `src/scripts/core/domain/inventory/item_enums.gd`).
- **Skill-Progress & Essenz:** `SkillProgress` / `SkillMasteryService` für EXP-Vergabe (Sieg-Hook in `src/scripts/core/domain/combat/combat_reward_service.gd` und AFK-Hook in `src/scripts/core/domain/world/afk_service.gd`), Level-Kurve, Diminishing Returns und Reset-/Investitions-Logik.
- **Modifikator-Auflösung:** `SkillModifierResolver` berechnet aus einer statischen `SkillDefinition` (`src/scripts/core/domain/combat/skill_definition.gd` / `src/scripts/core/domain/combat/skill_effect_data.gd`), dem Skill-Level und den bis zu 3 gesockelten Runen die effektive Laufzeit-Variante für `src/scripts/core/domain/combat/combat_engine.gd` und `src/scripts/core/domain/combat/skill_description_formatter.gd`.
- **Runen-Fusion:** `RuneFusionService` kapselt Validierung, Slot-Prüfung, Aurum-Abbuchung und atomaren 3-zu-1-Umtausch über `src/scripts/core/domain/inventory/inventory.gd` (`try_replace_items`).
- **World / Loot:** `RuneDropEntry` (`exact_stage`, `drop_chance`, Boss-Multiplikator) in `src/scripts/core/domain/world/stage_drop_table.gd` / `src/scripts/core/domain/world/map_definition.gd` mit separater Runen-Rarity-Gewichtung.
- **Zentrale Konfiguration:** Alle Tuning-Werte (Basis-EXP, Kulanz-Fenster, Abfallfaktor, Level-Kurve, Reset-Erstattung `0.80`, Reset-Kostenfaktor, Runen-Rarity-Gewichte, Fusions-Kosten) in `src/scripts/core/domain/game_configuration.gd`.

### UI
- `src/scripts/ui/dialogs/city_view.gd`: Neuer Button für die Bibliothek (neben Taverne & Schmied) + neuer `LibraryView` mit den Tabs *Skill-Reset* und *Runen-Fusion*.
- `src/scripts/ui/dialogs/inventory_view.gd` / `src/scripts/ui/components/category_filter_bar_view.gd`: Auslagerung in einen neuen Kategorie-Filter-Dialog.
- `src/scripts/ui/dialogs/character_detail_view.gd` & `src/scripts/ui/dialogs/skill_detail_view.gd`: Skill-Level, EXP-Balken, 3 Runen-Slots, Essenz-Investition.
- `src/scripts/ui/dialogs/map_stages_dialog_view.gd` & `src/scripts/ui/dialogs/drop_chances_dialog_view.gd`: Verborgene `?`-Runen und freigeschaltete 6-Rarity-Vorschau.

### Persistenz (`src/scripts/core/persistence/database_migrations.gd`)
Aktueller Schema-Stand ist `v11`. Geplante Erweiterung ab **`v12`**:
- `character_skill_progress`: `(character_id, skill_id, experience)` — Primärschlüssel `(character_id, skill_id)`
- `character_skill_runes`: `(character_id, skill_id, slot_index, rune_definition_id, rarity_type)` — Primärschlüssel `(character_id, skill_id, slot_index)`
- `discovered_runes`: `(rune_definition_id, discovered_at_utc)`
- Account-Feld `mastery_exp_pool` (z. B. in eigener `account_state`-Tabelle oder `kv_store`)

---

## 8. Abgrenzung & Zukünftige Anknüpfungspunkte

- **Charakter-Skilltree (`docs/specs/character-skilltree.md`):** Spezifiziert die klassenspezifischen Skilltrees (Start auf Lv 1 nur mit Basic Attack, alle 3 Level 1 Skillpunkt, Flat-Stat-Zwischenknoten, exklusive Spezialisierung ab Lv 25, 3 aktive + 3 passive Slots sowie Tab C *Skilltree-Reset* in der Bibliothek).
- **Ausrüstungsslot-Upgrades (+9 beim Schmied):** Gleiche Anti-Frust-Philosophie wie Skill-Reset & Runen-Fusion — erarbeiteter Fortschritt wird durch neue Drops nicht entwertet.
- **Sammelkarten (Gegner-Entdeckung):** Einheitliche Entdeckungs-UX über das ganze Spiel hinweg (verborgen bis zum ersten Fund auf der Stage).
- **Taverne (Schwarzes Brett) & Workstations:** Können künftig gezielt Aurum für Skill-Resets / Runen-Fusionen oder zusätzliche `mastery_exp_pool`-Belohnungen liefern.
