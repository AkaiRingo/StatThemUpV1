## 1. Kampfsystem & Gameplay-Mechaniken

* **[Feedback] Auto-Loop für Kämpfe (Active AFK):** Neben dem Battle-Button soll es eine Option zum automatischen Wiederholen geben. Nach jedem Kampf öffnet sich der Reward-Dialog, schließt sich nach 5 Sekunden automatisch und startet erst danach den nächsten Durchlauf.
* **[Feedback] Kampf-Timer:** Alle Kämpfe erhalten einen Timer (vorerst 60 Sekunden). Läuft er ab, gilt der Kampf als verloren.
* **[Feedback] Flee-Button:** Neben dem Pause-Button soll ein Flucht-Button ergänzt werden, um laufende Kämpfe abbrechen zu können.
* **[Feedback] 0,5x Kampfgeschwindigkeit:** Zusätzliche Geschwindigkeitsstufe (0,5x) einführen.
* **[Feedback] Offline-EXP-Skalierung:** Offline-Kämpfe sollen initial nur 25 % der regulären EXP geben. Dieser Wert soll später durch Buffs steigerbar sein.
* **[Feedback] Start-Charakter-Auswahl:** Beim ersten Spielstart soll der Spieler wählen können, ob er einen männlichen oder weiblichen Krieger möchte. Müssen hier noch einen Initial Start (Onboarding) Plan ausarbeiten.
* **[Feedback] Clamin AFK Rewards:** When claming afk rewards it opens a dialog to confirm. after confirmation the afk dialog should be closed too.
* **[Frage] Buff für geschaffte Stages:** Auf bereits abgeschlossenen Stages soll das Team einen Buff von +10 % Damage (Magical & Physical) sowie +10 % M-Def & P-Def erhalten.
* **[Frage] Stat-Skalierung nach Level:** Sind MP, HP, Crit Chance, Init (und entsprechend AIM/Eva) relativ zum Level? Gibt es hierzu eine Empfehlung?

## 2. Kampf-UI, Battlefield & Combat Meter

* **[Feedback] Teamgröße auf 6 Charaktere erhöhen:** Party Cards auf 2 Reihen à 3 Charaktere umstellen. Dadurch können Skill- und Effekt-Icons größer werden (ein kleineres Battlefield ist dafür in Ordnung).
* **[Feedback] Shield in HP-Bar:** Schilde müssen visuell in der HP-Bar dargestellt werden.
* **[Feedback] Heal-Vorschau:** Heilung soll – analog zu Schaden (weiß) – zuerst farblich vorgeblendet und dann aktiv werden (auch bei Gegnern).
* **[Feedback] Status-Icons über HP-Bars:** Über den Lebensbalken der Einheiten sollen echte Statuseffekt-Icons statt nur grüner/roter Boxen angezeigt werden, inklusive verbleibender Rundenanzahl über dem Icon.
* **[Feedback] Boss-HP-Bar fixieren:** Der Lebensbalken eines Bosses soll oben *innerhalb* des Battlefields liegen, um Content-Shifts zu vermeiden.
* **[Feedback] Tabs für Combat Meter & Battlelog:** Der aktuelle Battlelog ist zu schnell zum Mitlesen. Der Bereich des Combat Meters soll durch eine Box mit zwei Tabs ersetzt werden: *Combat Meter* und *Logs*.
* **[Feedback] Combat Meter Drilldown:** Klick auf einen eigenen Charakter im Combat Meter öffnet einen Dialog mit Aufschlüsselung, welche Fähigkeit wie viel Schaden oder Heilung verursacht hat.
* **[Frage] Per-Second-Toggle im Combat Meter:** Kann ein Toggle für Werte pro Sekunde (DPS/HPS) ergänzt werden, um Ausrüstungsänderungen auf derselben Stage leichter zu vergleichen?

## 3. Map, Stages & Loot-System

* **[Feedback] Map-Navigation & Dialog-Aufbau:**
* Der Map-Button in der Bottom-Navigation öffnet eine vertikal scrollbare Liste der Karten (mit begrenzter Dialoghöhe).
* Klick auf eine Karte öffnet einen Dialog mit den Stages, two column und 5 rows sichtbar (ebenfalls höhenbeschränkt).
* Informationen zur ausgewählten Stage stehen oben, die Karten-/Stage-Auswahl unten, damit der User die Action Buttons mit dem Finger leicht erreichen kann.
* Der Button unten heißt „Go to“ statt „Battle“. Der Spieler soll dann außerhalb des Dialoges auf Battle klicken, um mit dem Kampf zu beginnen.


* **[Feedback] Drops als Icons:** Mögliche Drops auf einer Map sollen wie im Reward-Dialog aufgebaut sein (nur Icons).
* **[Feedback] Drop-Seltenheiten per Klick:** Bei möglichen Drops auf Karten sollen keine fixen Seltenheitsgrade direkt angezeigt werden, sondern ein neutraler Item-Slot. Erst beim Anklicken des Slots werden die Dropchancen pro Seltenheitsgrad in einem Dialog für die jeweilige Stage angezeigt.
* **[Feedback] Stage-Bundles (9 + 1 Boss):** Als Teil der Map-Definition sollen Stages in Gruppen (z. B. 9 normale Stages + 1 Boss) definierbar sein (z. B. 1–9 Hasen + Hasenboss, 11–19 Rehe/Hasen + Boss, 21–30 Schleime + Boss) für mehr Vielfalt und gezielte Drops (Crafting, Kochen). Um Wartungsaufwand zu sparen, wird pro Bundle nur Stage 1 definiert; Stages 2–9 werden daraus berechnet.
* **[Feedback] Charakter-Drops:** Auch Charaktere sollen droppen können (z. B. für Player Onboarding: Boss auf 1-10 droppt einen weiteren Charakter).
* **[Feedback] Zufällige Stat-Rolls (Items & Charaktere):**
* Ausrüstungsdrops würfeln ihre Stats zufällig um die Basiswerte herum (z. B. Helm mit 10 Str: Common 9–11, Uncommon 8–12, Rare 8–13 usw.) – als Farm-Anreiz, ohne frustrierend zu sein (Konzept noch ausarbeiten).
* Ähnliches System für Charaktere (ohne Seltenheitsgrad, aber mit Stat-Spanne) im Hinblick auf eine spätere Taverne zum Anheuern.

## 4. Charakter-, Gegner- & Item-Dialoge

* **[Feedback] Klassenwappen in Total Stats:** Das Klassenwappen soll neben dem Charakternamen im Total-Stats-Dialog angezeigt werden, um die Statpunkt-Verteilung nach Klasse zu erleichtern.
* **[Feedback] Equipment-Compare mit Total Stats:** Im Equipment-Compare-Dialog, beim Replacen eines Items sollen der Stat diff im Target Item angezeigt werden, bpsw. derzeit 15 Str. neues Item hat 12 Str. zeigt ein (-3) an, aber auch wenn ein Stat im alten nicht existiert, dann ist der gesamte Stat grün mit bspw. Max Mana 20, um direkt zu sehen, wie sich die Gesamtwerte durch neue Ausrüstung verändern würden.
* **[Feedback] Ausrüstung soll kein "Equip" Button mehr im Inventar haben.
* **[Feedback] Initiative-Beschreibung:** Beschreibung anpassen, damit klar ist, was ein konkreter Wert (z. B. „10 Init“) bedeutet.
* **[Feedback] Enemy Details – Farben entfernen:** Die bunten Stats in den Enemy Details entfernen.
* **[Feedback] Enemy Details – Aktive Effekte:** Beim Klick auf einen Gegner im Damage Meter sollen im Detail-Dialog auch dessen aktive Effekte sichtbar sein.
* **[Feedback] Enemy Details – Targets:** Im Gegner-Detail-Dialog fehlt die Anzeige des Zielverhaltens (z. B. Frontline, Highest Attack usw.).
* **[Frage] Skill-Reihenfolge in Char Details:** In den Charakter-Details soll die Reihenfolge der zu nutzenden Skills festgelegt werden können – wie ist das aktuell umgesetzt?

## 5. Grafik, Animation & Audio

* **[Feedback] UI-Sound-Lautstärke:** Die aktuelle maximale Lautstärke ist zu laut; die neue Maximallautstärke (100 %) soll den bisherigen 15 % entsprechen.
* **[Feedback] Farbpalette pro Klasse:** Eine eigene Color-Palette pro Klasse einführen.
* **[Frage] Große Ausrüstung (> 32x32):** Ist es derzeit möglich, große Ausrüstung (z. B. eine große Waffe) anzulegen, die über das 32x32-Format/Canvas hinausragt?
* **[Frage] Animationen vs. Transforms:** Wie wichtig sind aufwendige Animationen für das Spiel? Lohnt sich der Mehraufwand, oder lässt sich Movement größtenteils über Transforms lösen (wie bei Nahkampfattacken) und die Idle-Animation bei der niedrigen Auflösung per Scale-Change faken?

## 6. Godot-Architektur, Daten & Tooling

* **[Feedback] Zentrale Orchestrator-Ressource:** Eine zentrale Godot-Resource für alle Konfigurationen (z. B. `starter_team`, `starter_inventory`), in die andere Ressourcen hineingezogen werden können (analog zu einem Strategy Pattern), um Anpassungen zu vereinfachen.
* **[Feedback] Gegner & Maps als Ressourcen:** Alle Gegner (statt Code in der Enemy Definition) und Map Definitions in eigene Godot-Ressourcen auslagern.
* **[Feedback] `Base ClassId` als Auswahlfeld:** In `StartMemberEntry` soll `Base ClassId` im Inspector kein freier String sein, sondern auswählbar (Dropdown/Enum).
* **[Feedback] Debug-Szene mit Dummy:** Eine Debug-Szene, in der Skills frei auf einen Dummy gewirkt werden können, um Effekte, Visuals etc. zu testen.

## 7. Bugs

* **[Bug] AFK-Loot auf nicht geschaffter Stage:** Nach 2 Stunden AFK auf Stage 1-1 (ohne die Map geschafft zu haben) gab es AFK-Loot. Zu klären: Ist es aktuell auch möglich, auf einer nicht geschafften Boss-Stage AFK zu gehen und Boss-Loot zu erhalten, oder ist Stage 1-1 ein Sonderfall?
* **[Bug] Team Formating auf Battlefield mapping**: Die Position der Team Formation passt nicht zum eigentlichen Battlefield. Weiterhin soll das Battlefield gleich hoch wie der Bereich in der Teamformation sein. Heißt: Das Battlefield wird vertikal kleiner. Derzeit haben wir einen blauen und grünen Bereich im Battlefield. Es soll weiterhin einen blauen Bereich geben. dieser soll nur nicht Teil der begehbaren Fläche sein und später den Hintergrund darstellen.