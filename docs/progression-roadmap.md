# Progression- & Feature-Roadmap

**Status:** Leitstern nach **M2.5** *(Design abgestimmt — Grundlage vor den einzelnen Detail-Specs)*

Diese Roadmap hält die übergeordnete Welt-Struktur, Feature-Unlocks, Professions, Crafting-Interaktionen und Umsetzungsphasen von **StatThemUp** fest, bevor die jeweiligen Detail-Specs unter `docs/specs/` erstellt werden.

---

## 1. Leitprinzipien

- **Minimaler Information Overload:** Neue Systeme werden gestaffelt entlang klarer Map- und Kapitel-Meilensteine freigeschaltet. Noch nicht freigeschaltete Features, Gebäude oder Tabs bleiben in der UI **komplett verborgen** bis kurz vor/bei Unlock (optional darf höchstens der nächste nahe Meilenstein als Teaser erscheinen).
- **IdleOn-inspirierte Verzahnung:** Kampf, Sammeln, Crafting, Kochen, Achievements und Sammelkarten greifen ineinander und stärken sich gegenseitig.
- **Pragmatische Stat-Kopplung:** Stats skalieren Berufe nur dort, wo es thematisch natürlich passt (`STRENGTH` → Bergbau, `DEXTERITY` → Holzfällen). Es besteht ausdrücklich **kein Zwang**, jedes System oder jede künftige Workstation an einen Stat zu binden.

---

## 2. Welt-Struktur & 4 Biome

| Map | Biom | Typische Ressourcen & Materialien | Gegner-Thema |
| :--- | :--- | :--- | :--- |
| **Map 1** | **Flüsterwald** *(Whispering Woods)* | Holz, Beeren, Zutaten, frühe Handwerks-Mats | Waldmonster (Wölfe, Schleime, böse Hasen, Bären, Goblins …) |
| **Map 2** | **Steingebirge / Minen** | Erze, Steine, Kristalle | Fels- & Tiefenmonster |
| **Map 3** | **Sonnendüne** *(Wüste & Oase)* | Sandstein, Gold, Bernstein, Palmenholz, Datteln, Gewürze | Wüsten- & Ruinenmonster (Skorpione, …) |
| **Map 4** | **Schattenfestung / Vulkan** | Obsidian, verkohltes Holz, dunkle Essenzen | Festungs-, Schatten- & Vulkanmonster |

> **Hinweis:** Aktuell sind **Map 1 (`map_whispering_woods`)** und **Map 2 (`map_stone_mountains`)** in `map_catalog.tres` aktiv (sie lösen die früheren Platzhalter `map_ashen_crypt` und `map_obsidian_citadel` ab). **Map 3 *(Sonnendüne)*** und **Map 4 *(Schattenfestung / Vulkan)*** werden später hinzugefügt.

### Stage- & Übergangsregel

- Jede Map unterstützt bis zu **`100` Stages** (`10 × 10` Kapitel).
- Der Abschluss von **Stage 50** *(Kapitel-5-Boss)* schaltet die **nächste Map** frei.
- **Stages 51–100** jeder Map dienen als optionale **Tiefen-Progression** *(höhere Ressourcen-Knoten, stärkere Drops, Challenge)*.

---

## 3. Feature-Unlock-Leiter

| Meilenstein | Freigeschaltetes Feature | Zweck & UI-Einstieg |
| :--- | :--- | :--- |
| **Ab Start *(passiv)*** | **Gegner-Sammelkarten** | `1–2 %` Drop-Chance pro Gegner; Name & Icon sofort sichtbar, Gegner-Details erst nach Kartenfund; kleine permanente Stat-Boni (`+1–3`) |
| **Map 1, Ch 1** *(Stages 1–10)* | **Core-Loop** | Kampf, Loot, Leveln, Equipment, Skilltree, erste Rekruten *(ohne Meta-Ballast)* |
| **Map 1, Ch 2** *(Stage 1-11)* | **Quests** | Schwarzes Brett in der Taverne mit Aufgaben passend zu freigeschalteten Maps/Stages |
| **Map 1, Ch 3** *(Stage 1-21)* | **Workstations** | Hybrid auf der Map: Battle-Stage einmalig freikämpfen → schaltet dauerhaft eine Sammel-Workstation *(Holzfällen / Bergbau)* frei |
| **Map 1, Ch 5** *(Stage 1-41)* | **Craften + Kochen** | Equipment-Crafting in der Schmiede + Buff-Food/Rezepte in der Küche *(Vorbereitung auf den Stage-50-Boss)* |
| **Map 2, Ch 1** *(Stage 2-1)* | **Schmieden / Slot-Upgrades** | Ausrüstungsslots einer Einheit dauerhaft upgraden *(z. B. bis `+9`)* statt einzelner Items |
| **Map 2, Ch 3** *(Stage 2-21)* | **Runen** | Kampf-Optimierung: Runen-Drops, Sockelung & Runen-Fusion in der Bibliothek |

---

## 4. Stadt-Gebäude (`CityView`, 4er-Grid)

| Gebäude | Funktion | Sichtbarkeit / Freischaltung |
| :--- | :--- | :--- |
| **Taverne** | Quests *(Schwarzes Brett)* & Rekruten-Anbindung | Quests ab **M1 Ch 2** |
| **Schmiede** | **Tab 1:** Equipment-Crafting · **Tab 2:** Slot-Upgrades | Tab 1 ab **M1 Ch 5** · Tab 2 ab **M2 Ch 1** |
| **Küche / Lagerfeuer** | Kochen & Rezepte *(baut auf bestehendem Consumable-System wie `con_cake` auf)* | ab **M1 Ch 5** |
| **Bibliothek** | Skill-/Tree-Reset + Tab **Runen-Fusion** | Runen-Fusion-Tab erst ab **M2 Ch 3** sichtbar |

---

## 5. Professions, Workstations & Progressions-Schichten

### A. Passive Map-Workstations *(Gathering — nur Bank-Charaktere)*

- **Hybrid-Map-Modell:** Eine normale Battle-Stage wird einmalig freigekämpft und schaltet an derselben Stage dauerhaft eine Workstation frei *(z. B. Eichenhain, Erzader)*. Nutzt den in [map-stage-definitions.md](specs/map-stage-definitions.md) reservierten `workstation`-Haken *(Variante B)*.
- **Nur Bank-Charaktere:** Aktive Kampfteam-Helden können nicht gleichzeitig an Workstations arbeiten. Alle `6` aktiven Team-Slots (`Team.MAX_ACTIVE_CHARACTERS = 6`) bleiben ab Start frei; frühe First-Clear-Rekruten, Boss-Drops und Taverne lassen das Roster früh über `6` wachsen *(bis dahin bewusster Trade-off zwischen Kämpfen und Sammeln)*.
- **Berufe & Effizienz *(rein Stat-basiert, keine starre Klassenbindung)*:**
  - **Bergbau** ← skaliert mit `STRENGTH`
  - **Holzfällen** ← skaliert mit `DEXTERITY`
- **Charakter-Profession-Level:** Jeder Charakter sammelt eigene Levels je Sammelberuf → schnelleres Tempo, höhere Ausbeute, höhere Ressourcen-Tiers und kleine Charakter-Stat-Boni.

### B. Direkte Stadt-Interaktion *(Production — sofort per UI)*

- **Schmieden** *(Equipment-Crafting & Slot-Upgrades)* und **Kochen** *(Buff-Food & Rezepte)* funktionieren vorerst als **direkte, sofortige Spieler-Interaktion im UI** — ohne Wartezeit und ohne Charakter-Zuweisung.
- Fortschritt läuft **Account-weit** *(Account-Schmiede- und Account-Koch-Level)* → schaltet neue Rezepte, bessere Qualität/Bonus-Chancen und Achievements frei.

### C. Drei verzahnte Bonus-Schichten

1. **Charakter-Profession-Level** *(Gathering)* → Effizienz, Ausbeute, Ressourcen-Tiers & kleine Charakter-Stat-Boni.
2. **Account-Achievements / Meilensteine** *(Sammeln, Craften, Kochen, Progression)* → permanente globale Account-Buffs & zusätzliche Workstation-Slots.
3. **Gegner-Sammelkarten** *(`1–2 %` Drop)* → winzige permanente Account-Stat-Boni (`+1–3`) & Freischaltung der Gegner-Details.

---

## 6. Umsetzungs-Reihenfolge *(Vertikaler Slice nach M2.5)*

Jede Phase erhält vor der Implementierung eine fokussierte Detail-Spec unter `docs/specs/`.

1. **Phase 1 — Feature-Gating & Welt-Fundament:** Zentraler Unlock-Service + UI-Ausblendung, 4-Biome-Setup *(Platzhalter ablösen)* sowie Umzug der Runen nach **Map 2 Ch 3**.
2. **Phase 2 — Sammelkarten & Quests:** Gegner-Sammelkarten *(Drops, Detail-Enthüllung, Mini-Buffs)* + Taverne / Schwarzes Brett *(ab M1 Ch 2)*.
3. **Phase 3 — Gathering & Map-Workstations:** Profession-Basis + Hybrid-Map-Workstations für **Holzfällen & Bergbau** *(ab M1 Ch 3)*.
4. **Phase 4 — Crafting, Kochen & Achievements:** Sofort-UI in **Schmiede** & **Küche** *(ab M1 Ch 5)* inkl. Account-Berufslevel & Account-Achievements.
5. **Phase 5 — Map-Ausbau & Map-2-Systeme:** Map 1 bis **Stage 50** + **Map 2 *(Steingebirge)*** inkl. Slot-Upgrades *(M2 Ch 1)* & Runen-Re-Integration *(M2 Ch 3)*.

---

## 7. Spätere Ideen / Ausblick *(außerhalb Phase 1–5)*

- **Tempel / Meditieren:** Bank-Charaktere sammeln passiv EXP für andere Charaktere *(bewusst ohne künstliche Stat-Bindung)*.
- **Tiefen-Progression (`Stages 51–100`) & weitere Biome:** Ausbau von Map 1–2 sowie Umsetzung von **Map 3 *(Sonnendüne)*** und **Map 4 *(Schattenfestung / Vulkan)***.
- **Weitere mögliche Berufe:** z. B. Kräuterkunde, Alchemie, Fischen oder Jagen.

---

## Referenzen

- [Stage- & Kapitel-Definitionen](specs/map-stage-definitions.md)
- [Skills & Runen](specs/skills-and-runes.md)
- [Charakter-Skilltree](specs/character-skilltree.md)
- [Ideen-Backlog](features.md)
