# Stil-Referenz-Prefix (je nach Gegnertyp)

## Prefix A — Humanoide Gegner (Goblin, Bandit, Skelett, Minenwächter …)

```text
Match the exact pixel art resolution, crisp nearest-neighbor pixel grid, chibi stylized RPG proportions, warm dark brown selective outlines, top-down cel shading, and muted dark fantasy color saturation of the reference image.
```

## Prefix B — Tiere & Fantasiewesen (Wolf, Hase, Bär, Schleim, Steingolem, Kristallgeist …)

```text
Match ONLY the pixel art resolution, pixel density, crisp nearest-neighbor pixel grid, warm dark brown selective outlines, top-down cel shading, and muted dark fantasy color saturation of the reference image — DO NOT copy the humanoid body shape or proportions from the reference.
```

---

# Master-Prompt-Vorlage

```text
[PREFIX A ODER B]

Create a single 2D RPG pixel art enemy game sprite of a [ENEMY_TYPE_AND_NAME] in a 3/4 right-facing combat idle pose, designed for a 64x64 pixel sprite scale, centered with generous transparent-ready padding around all edges.

Silhouette & anatomy: [BODY_SHAPE_AND_PROPORTIONS]
Key features & baked-in gear: [DETAILS_FUR_SCALES_OR_EQUIPMENT]
Pose & expression: [IDLE_STANCE_AND_EXPRESSION]
Size & presence: [SIZE_TIER]

Color palette uses muted, earthy dark fantasy tones ([2–4 HAUPTFARBEN]) with clean pixel clusters and 3–4 shading steps per color. Place the creature cleanly on a completely flat, solid uniform medium-grey (#808080) background with NO ground shadow, NO floor, NO particles, and NO background scenery.

Style constraints: authentic crisp retro pixel art game sprite with sharp nearest-neighbor pixels, warm dark brown selective outlines (no pure black #000000 outlines), no anti-aliasing, no blur, no soft gradients, no 3D rendering, no text, no grid lines, and no UI elements.
```

---

# Beispiel-Bausteine für weitere Gegner

| Platzhalter | Beispiel 1: **Humanoid (Goblin Raider)** | Beispiel 2: **Tier (Dornen-Wolf)** | Beispiel 3: **Fantasiewesen (Kristall-Steingolem)** |
| --- | --- | --- | --- |
| **Prefix** | Prefix A *(Humanoid)* | Prefix B *(Tier / Wesen)* | Prefix B *(Tier / Wesen)* |
| `[ENEMY_TYPE_AND_NAME]` | scrappy forest goblin raider | fierce dark woodland wolf | rugged crystal-veined stone golem |
| `[BODY_SHAPE_AND_PROPORTIONS]` | compact hunched chibi goblin slightly shorter than a human hero, large expressive head, long pointed ears, hooked nose | compact stylized quadrupedal RPG beast on four paws, slightly oversized head and fluffy chest ruff so it reads cleanly next to chibi heroes | chunky asymmetrical bipedal rock construct with broad heavy shoulders, small sunken head, and massive stony fists |
| `[DETAILS_FUR_SCALES_OR_EQUIPMENT]` | ragged leather vest with iron shoulder pad, stitched cloth loincloth, worn brown boots, gripping a notched rusty short sword in the forward right hand and a cracked round wooden buckler on the left arm | shaggy dark grey-brown fur, tangled briar twigs and tiny muted green thorns caught in the shoulder mane, sharp pale fangs, fierce amber pixel eyes | layered cracked slate-grey boulders held together by dark earthy seams, a glowing muted pale-blue crystal cluster jutting from one shoulder, faint ancient carved runes on the chest |
| `[IDLE_STANCE_AND_EXPRESSION]` | alert crouched combat stance, wicked toothy grin, narrow yellow pixel eyes | low prowling ready-to-pounce stance, ears pinned back, snarling muzzle | heavy grounded stance with fists raised slightly, calm dim cyan glowing eye slits |
| `[SIZE_TIER]` | standard enemy size matching the hero's pixel scale | compact-to-medium beast matching the hero's pixel scale | bulky imposing enemy, slightly wider and taller than a standard hero while staying inside the canvas |
| `[2–4 HAUPTFARBEN]` | muted olive-green skin, warm worn leather brown, dull rusty iron | dark charcoal-brown fur, dusty grey highlights, muted briar green, warm amber eyes | dark slate grey, muted charcoal stone, dusty brown earth, soft pale cyan crystal accents |

## Größen-Varianten für `[SIZE_TIER]`

- **Kleine Tiere / Schleime (z. B. Hase, Wald-Schleim):** `small nimble creature, roughly 65–75% of the hero's height so it feels small and readable on the battlefield`
- **Bosse (z. B. Dornen-Kriegsherr, Tiefen-Golem-Boss):** `imposing boss creature, broad dramatic silhouette with stronger crown/horn/weapon accents, filling about 80–85% of the canvas height` *(Die Engine skaliert Bosse in `BattleUnitToken` zusätzlich automatisch um `1.24×`.)*

---

# Tipps für maximale Konsistenz

- **Immer nach rechts blickend generieren (`3/4 right-facing`):** `BattleUnitToken` spiegelt Gegner auf der rechten Kampfhälfte automatisch per `scale.x = -1`. So bleibt die Licht-/Schattenrichtung konsistent zu den Helden und die Gegner schauen in Details/Karten sauber nach rechts.
- **Kein eingebauter Bodenschatten (`NO ground shadow`):** Die Arena rendert einen eigenen dynamischen Schatten (`arena_ground_shadow.gdshader`), der bei Sprüngen und Angriffen mitwandert. Ohne Schatten im Sprite lässt sich der Hintergrund sauber in einem Klick freistellen.
- **Einfarbiger Hintergrund:** `#808080` funktioniert für fast alle Paletten; bei sehr grauen Stein-Golems alternativ `flat solid muted magenta (#C846A0)` verwenden, damit sich die Outlines leichter trennen lassen.
- **Passende Stil-Referenz mitgeben:** Für Humanoide sowie Tiere/Fantasiewesen einen fertigen, angezogenen Chibi-Helden hochladen — bei Tieren und Fantasiewesen unbedingt **Prefix B** nutzen, damit keine humanoiden Körperproportionen kopiert werden.
- **Farben im Zaum halten:** Bei Adjektiven wie `muted`, `soft`, `dusty` oder `dark` bleiben, damit der einheitliche Dark-Fantasy-Stil erhalten bleibt.
