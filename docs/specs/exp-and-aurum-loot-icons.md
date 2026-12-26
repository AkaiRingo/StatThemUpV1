# Spezifikation: EXP- & Aurum-Icons in Loot-Listen & Stage-Details

**Status:** Entwurf (Design-Spec — noch nicht implementiert)

**Ziel:** Eigene Pixel-Art-Icons für **EXP** und **Aurum** einführen und beide Belohnungen als gleichwertige Kacheln direkt in den Loot-Listen (`BattleOutcomeDialogView`, AFK-Claim, First-Clear, optional `RewardView`) sowie in der Drops-Vorschau des Stage-Detail-Dialogs (`MapStagesDialogView`) darstellen — ohne Fake-Items ins Inventar aufzunehmen.

---

## 1. Ausgangslage & Festgelegte Entscheidungen

### Ist-Stand
- In `src/assets/icons/` fehlen derzeit eigene Icons für EXP und Aurum.
- In `src/scripts/ui/dialogs/battle_outcome_dialog_view.gd` werden EXP und Aurum bei Sieg und AFK-Claim nur als reine Textzeile (`_outcome_details_label`) oberhalb des Loot-Grids angezeigt; First-Clear-Aurum steht nur als Textzusatz in `_first_clear_header_label`.
- In `src/scripts/ui/dialogs/map_stages_dialog_view.gd` stehen EXP und Aurum als reine Textzeile (`_rewards_label`) oberhalb von `_drops_row`.
- `src/scripts/ui/components/slot_button_view.gd` unterstützt bereits `ItemStack`, `Character`, neutrale `ItemDefinition` und neutrale Icons (`init_neutral_icon`), aber noch keinen dedizierten Währungs-/Belohnungs-Modus mit Mengen-Badge.

### Verbindliche Produkt-Entscheidungen
1. **Keine doppelten Textzeilen:**
   - `_outcome_details_label` entfällt bei **Sieg** und **AFK-Claim** vollständig.
   - `_outcome_details_label` bleibt **ausschließlich bei Niederlage mit Timeout** (`BATTLE_TIME_UP`) sichtbar.
   - `_rewards_label` im Stage-Detail-Dialog (`MapStagesDialogView`) entfällt vollständig.
2. **Helden-EXP-Progressbars bleiben erhalten:** Die einzelnen Helden-Zeilen in `_heroes_list` von `BattleOutcomeDialogView` zeigen weiterhin pro aktivem Charakter die volle gewonnene Stage-EXP samt Fortschrittsbalken (bekommt eine Stage `100 EXP`, erhält jeder aktive Charakter `100 EXP`, und unten im Loot steht zusätzlich die Kachel `EXP 100`).
3. **Skill-EXP bleibt an den Helden-Zeilen:** Da Skill-EXP durch Diminishing Returns pro Charakter-Level unterschiedlich ausfallen kann, bleibt sie ausschließlich in den jeweiligen Helden-Zeilen (`_heroes_list`) und erscheint **nicht** als pauschale Loot-Kachel.
4. **First-Clear-Aurum als Kachel:** First-Clear-Aurum wird ebenfalls als Aurum-Kachel im First-Clear-Grid (`_first_clear_loot_grid` bzw. `_first_clear_row`) dargestellt statt nur als Textzusatz im Header.

---

## 2. Icons & Assets

Neue Pixel-Art-Icons im bestehenden Icon-Stil unter `src/assets/icons/`:

| Pfad | Verwendung | Rahmenfarbe (Vorschlag) |
| :--- | :--- | :--- |
| `src/assets/icons/icon_reward_exp.png` | Stage- & AFK-EXP-Belohnungskachel | Grün/Türkis *(z. B. `Color(0.32, 0.86, 0.56, 0.96)`)* |
| `src/assets/icons/icon_reward_aurum.png` | Stage-, AFK- & First-Clear-Aurum-Belohnungskachel | Gold *(z. B. `Color(0.95, 0.78, 0.30, 0.96)`)* |

---

## 3. Datenmodell & UI-Architektur

### 3.1 `CurrencyRewardEntry` (keine Fake-Items im Inventar)

Neue leichtgewichtige Domain-Klasse `src/scripts/core/domain/world/currency_reward_entry.gd` (`class_name CurrencyRewardEntry extends RefCounted`):

```gdscript
enum Kind {
	EXP = 0,
	AURUM = 1,
}

var kind: Kind = Kind.AURUM
var amount: int = 0
var icon: Texture2D = null
var border_color: Color = Color(0.95, 0.78, 0.30, 0.96)
var title_key: String = ""
var description_key: String = ""
```

- **Kein Eintrag im `Inventory`:** Währungs-/EXP-Belohnungen werden niemals als `ItemStack` oder `ItemDefinition` im Inventar gespeichert und sind weder verkaufbar noch verschrottbar.
- **Statische Factory-Methoden:** `CurrencyRewardEntry.create_exp(amount: int)` und `CurrencyRewardEntry.create_aurum(amount: int)` kapseln Icons, Rahmenfarben und Lokalisierungsschlüssel zentral.
- **Optionales Vorschau-Hilfs-Dictionary:** `to_drop_preview_dict()` liefert ein strukturiertes Dictionary mit `"is_currency_reward": true`, `"entry": self`, `"overall_chance_pct": 100.0` für die Anzeige in `DropChancesDialogView`.

### 3.2 `SlotButtonView` (`src/scripts/ui/components/slot_button_view.gd`)

Neue Methode:

```gdscript
func init_currency_reward(entry: CurrencyRewardEntry) -> void
```

Verhalten:
- Setzt `_data = null`, `_character = null`, `_neutral_definition = null`, `_neutral_icon_texture = null` und speichert `_currency_reward = entry` (plus Getter `get_currency_reward() -> CurrencyRewardEntry`).
- Zeigt `entry.icon` in `_texture_button` (Pixel-Art `TEXTURE_FILTER_NEAREST`).
- Nutzt `entry.border_color` als Rahmenfarbe im `StyleBoxFlat`.
- Blendet `_quantity_control` ein und formatiert `entry.amount` mit `GameConfig.format_number(entry.amount)` (z. B. `100`, `1.2K` bzw. gemäß Projektkonvention).
- Blendet `_placeholder_icon` und `_new_badge_icon` stets aus.
- Im Selection-Mode (`set_selection_state`) ist eine Currency-Kachel **nicht selektierbar**.

### 3.3 `ItemStackGridView` & `ItemGridView`

Beide Grid-Komponenten werden minimal und abwärtskompatibel erweitert:

- **`src/scripts/ui/components/item_stack_grid_view.gd`:**
  - Neues Signal: `signal currency_reward_clicked(entry: CurrencyRewardEntry)`
  - Neues optionales Feld/Parameter in `init(...)`: `currency_rewards: Array[CurrencyRewardEntry] = []`
  - Render-Reihenfolge der Kacheln im `_slot_container`:
    1. `currency_rewards` *(EXP vor Aurum)*
    2. `items` (`Array[ItemStack]`)
    3. `characters` (`Array[Character]`)
    4. ggf. leere Rest-Slots bis `_slot_count`
  - Bei Klick auf eine Currency-Kachel im Nicht-Selection-Mode: `currency_reward_clicked.emit(entry)` (kein Öffnen von `ItemStackDetailView`).
- **`src/scripts/ui/components/item_grid_view.gd`:**
  - Neues Signal: `signal currency_reward_clicked(entry: CurrencyRewardEntry)`
  - Weiterleitung von `currency_rewards: Array[CurrencyRewardEntry] = []` an `_item_stack_grid_view.init(...)` (und optional in `init_data(dict)` über Key `"currency_rewards"`).
  - Keine Änderung an bestehenden Aufrufern ohne Currency-Rewards.

### 3.4 `BattleOutcomeDialogView` (`src/scripts/ui/dialogs/battle_outcome_dialog_view.gd`)

- **Sieg (`CombatResult.Outcome.VICTORY`):**
  - `_outcome_details_label.text = ""` und `_outcome_details_label.visible = false`.
  - Baut `currency_rewards: Array[CurrencyRewardEntry]` aus `exp_awarded` (wenn `> 0`) und `aurum_awarded` (wenn `> 0`) auf.
  - Übergibt `currency_rewards` als erstes Element in `_outcome_loot_grid.init(...)`.
  - `_loot_section.visible` ist `true`, sobald `currency_rewards.size() + stacks.size() + valid_recruits.size() > 0` (also auch dann, wenn bei einem Sieg kein Item droppt, aber EXP/Aurum vergeben wurden).
  - Die Zeilenanzahl für `set_grid_min_height(...)` berücksichtigt `total_count` inklusive `currency_rewards.size()`.
- **AFK-Claim (`_afk_result != null`):**
  - Identisches Verhalten: `_outcome_details_label` ausgeblendet, EXP- und Aurum-Summen stehen als Currency-Kacheln ganz vorne in `_outcome_loot_grid`.
- **Niederlage (`CombatResult.Outcome.DEFEAT`):**
  - Keine Loot-Sektion, keine Currency-Kacheln; bei `timed_out == true` bleibt `BATTLE_TIME_UP` in `_outcome_details_label` sichtbar.
- **First-Clear-Sektion (`_apply_first_clear_section()`):**
  - `_first_clear_header_label.text` zeigt nur noch `tr("BATTLE_OUTCOME_FIRST_CLEAR_TITLE")` (ohne angehängten Aurum-Text).
  - Wenn `_result.first_clear_aurum_awarded > 0`, wird `CurrencyRewardEntry.create_aurum(_result.first_clear_aurum_awarded)` ganz vorne an `_first_clear_loot_grid` übergeben.
  - `_first_clear_loot_grid.visible` ist `true`, sobald Aurum, Items oder Rekruten vorhanden sind.
- **Helden-Zeilen (`_heroes_list`):** Unverändert — jeder Held zeigt weiterhin Charakter-EXP-Progressbar + individuelle Skill-EXP/Level-Ups.

### 3.5 `MapStagesDialogView` & `DropChancesDialogView`

- **`src/scripts/ui/dialogs/map_stages_dialog_view.gd`:**
  - `_rewards_label` entfällt (aus Anzeige/Szene entfernen oder dauerhaft ausblenden, bis Szene bereinigt ist).
  - In `_rebuild_stage_details()` werden **vor** den regulären Item-Drops folgende garantierte Kacheln an den Anfang von `_drops_row` gesetzt:
    1. `CurrencyRewardEntry.create_exp(_current_encounter.exp_reward)` *(wenn `> 0`)*
    2. `CurrencyRewardEntry.create_aurum(_current_encounter.aurum_reward)` *(wenn `> 0`)*
  - **Prestige-Synergie:** Sobald Stage-Prestige (`docs/specs/stage-prestige.md`) umgesetzt ist, spiegeln `_current_encounter.exp_reward` und `_current_encounter.aurum_reward` automatisch die skalierten Werte wider — die Kacheln zeigen sofort die aktuellen Beträge ohne UI-Sonderlogik.
  - **First-Clear-Vorschau (`_rebuild_first_clear_rewards()`):** Analog zum Outcome-Dialog wandert `fc_aurum` als `CurrencyRewardEntry`-Kachel ganz vorne in `_first_clear_row`; der Aurum-Text im `_first_clear_header_label` entfällt.
  - Beim Antippen einer Currency-Kachel in `_drops_row` oder `_first_clear_row` öffnet sich `DropChancesDialogView` mit `entry.to_drop_preview_dict()`.
- **`src/scripts/ui/dialogs/drop_chances_dialog_view.gd`:**
  - Neuer Anzeigemodus für `bool(_chance_info.get("is_currency_reward", false))`:
    - `_item_slot.init_currency_reward(entry)`
    - `_item_name_label.text` = lokalisierter Name (`EXP` / `Aurum`)
    - `_quantity_label.text` = kurze Beschreibung (z. B. *„Jeder aktive Held erhält diese Erfahrung.“* / *„Wird deinem Goldbestand gutgeschrieben.“*)
    - `_overall_chance_label.text` = `100 % garantiert pro Sieg` (bei First-Clear-Aurum optional *„Einmalige Erstabschluss-Belohnung“*)
    - `_rarity_panel.visible = false` (keine Rarity-Balken für Währungen/EXP)

### 3.6 `RewardView` (`src/scripts/ui/dialogs/reward_view.gd`)

- Optionales Parameter-Feld `currency_rewards: Array[CurrencyRewardEntry] = []` in `init(...)` und `init_data(...)` (Key `"currency_rewards"`), das direkt an `_item_grid_view.init(...)` durchgereicht wird. Dadurch können künftige Belohnungsdialoge (z. B. Quests, Mail, Meilensteine) dieselbe Kachel-Logik nutzen.

---

## 4. Persistenz & Lokalisierung

- **SQLite:** Keine Schema-Migration erforderlich (`DatabaseMigrations` bleibt unverändert).
- **Lokalisierung (DE/EN):** Neue Keys für Titel, Beschreibung und Garantie-Hinweis:
  - `REWARD_EXP_NAME`, `REWARD_EXP_DESC`
  - `REWARD_AURUM_NAME`, `REWARD_AURUM_DESC`
  - `WORLD_MAP_DROP_GUARANTEED` *(z. B. „100 % garantiert pro Sieg“)*
  - `WORLD_MAP_FIRST_CLEAR_GUARANTEED_HINT` *(für einmaliges First-Clear-Aurum wiederverwendbar)*

---

## 5. Meilensteine & Verifikation

### M1 — Icons, `CurrencyRewardEntry` & Grid-Komponenten
- Pixel-Art-Icons `icon_reward_exp.png` und `icon_reward_aurum.png` anlegen & importieren.
- `CurrencyRewardEntry` erstellen; `SlotButtonView`, `ItemStackGridView`, `ItemGridView` und `RewardView` erweitern.

### M2 — Dialog-Integration (`BattleOutcomeDialogView`, `MapStagesDialogView`, `DropChancesDialogView`)
- Alte Textzeilen (`_outcome_details_label` bei Sieg/AFK, `_rewards_label`, First-Clear-Aurum-Textzusatz) entfernen.
- Currency-Kacheln in Loot-, First-Clear- und Stage-Drop-Grids verdrahten + Guaranteed-Ansicht in `DropChancesDialogView`.

### Verifikation
- Headless Import-Check: `/Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path src --import`
- Relevante GUT-Tests anpassen/erweitern und ausführen:
  - `src/tests/unit/test_battle_stage_view.gd` (prüft Loot-Grid inkl. EXP/Aurum-Kacheln, ausgeblendetes `_outcome_details_label` bei Sieg/AFK, Timeout-Hinweis bei Niederlage, First-Clear-Aurum als Kachel, unveränderte Helden-EXP-Bars & Skill-EXP)
  - `src/tests/unit/test_world_map.gd` (prüft Currency-Kacheln ganz vorne in `_drops_row`, Antippen → `DropChancesDialogView` mit `is_currency_reward = true`, kein `_rewards_label`)
  - Volle Suite auf Regressionen prüfen.
