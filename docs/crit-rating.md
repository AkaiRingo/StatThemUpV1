Ein Crit Rating (Wertung als int-Wert, z. B. 211) entkoppelt die Werte auf der Ausrüstung von der tatsächlichen Prozentchance. Es wird im Hintergrund erst in eine Prozentzahl umgerechnet.
1. Kernprinzip & Verrechnung
Gegenrechnung auf Werte-Ebene: Bei vorhandener Crit-Resistenz (int) werden die Werte vor der Umrechnung direkt subtrahiert und bei 0 abgeriegelt:
Effektives Rating
=
max
⁡
(
0
,
CritRating
Angreifer
−
CritResistenz
Verteidiger
)
Effektives Rating=max(0,CritRating 
Angreifer
​	
 −CritResistenz 
Verteidiger
​	
 )
Umrechnung in Prozent: Das effektive Rating wird durch einen Skalierungsfaktor (oft abhängig vom Charakter-Level) geteilt:
CritChance
=
Effektives Rating
Skalierungsfaktor
CritChance= 
Skalierungsfaktor
Effektives Rating
​	
 
Kombination mit Crit Damage: Der kritische Schaden (150%) bleibt als fester Prozent-Multiplikator unabhängig. Die Resistenz beeinflusst nur, wie oft ein Crit auslöst, nicht wie hoch er ausfällt.
2. Vorteile & Nachteile
Aspekt	Auswirkung
Skalierbarkeit	Gut geeignet für lange Level-Phasen. Mit steigendem Level sinkt der Prozentwert desselben Ratings – Spieler brauchen besseres Gear.
Loot-Design	Feingranulare Upgrades möglich (z. B. +15 Crit Rating statt +0.35%).
Counter-Play	Direktes Balancing zwischen Spielern und Bossen (z. B. 100 Boss-Resistenz erfordert mindestens 101 Rating).
Nachteil	Ohne Tooltip-Umrechnung (z. B. „211 Wertung = 7,4 %“) für Spieler nicht sofort durchschaubar.
3. Alternative bei hoher Skalierung
Um 100% Dauer-Crits im Endgame zu verhindern, lässt sich das Rating alternativ mit Diminishing Returns (abnehmendem Ertrag) verknüpfen:
CritChance
=
Effektives Rating
Effektives Rating
+
K
CritChance= 
Effektives Rating+K
Effektives Rating
​	
 
(Bei Rating = K liegt die Chance exakt bei 50% und nähert sich 100% nur an, ohne sie zu erreichen.)


Offene Fragen:
- Wie können wir dem Spieler die Crit Chance mit einem Crit Rating anzeigen? Wir müssen immer die aktuellen Gegner mit einbeziehen, da wir immer die Ratings A zu B vergleichen und sich daraus der Prozentwert ergibt
    - In den Charakter Details Dialog im Crit Chance Stat Details Dialog die Crit Chance anhand der aktuellen Stage berechnen und dort dem Spieler zeigen. In den normalen Stat-View steht das Rating.
        - Anhand welches Gegners wird die Crit Chance ermittelt? Mittelwert aller Gegner einer Stage? Es muss glaube auch kein exakter Wert sein. Es könnte "Auf dieser Stage ca. 30% Crit Chance"