# Stil-Referenz-Prefix

Lade beim Generieren `src/assets/backgrounds/bg_stone_mountains.png` oder `src/assets/backgrounds/bg_formation.png` als Stil-Referenz mit hoch und stelle diesen Prefix voran, damit das Modell den Pixel-Stil übernimmt — aber **nicht** den Außenraum oder den 40/60-Arena-Split:

```text
Match ONLY the pixel scale, crisp nearest-neighbor pixel grid, muted dark fantasy color saturation, and lighting contrast of the reference image — DO NOT copy the outdoor landscape, sky, or 40/60 battle arena horizon split.
```

---

# Master-Prompt-Vorlage

```text
[STIL-REFERENZ-PREFIX]

Crisp retro pixel art 2D RPG [BUILDING_TYPE] interior banner illustration, wide 21:9 aspect ratio, straight-on eye-level architectural view, completely empty with NO characters, NO people, NO NPCs, NO UI, NO borders, and NO text.

Composition & crop safety: keep all key focal props and storytelling details inside the central horizontal band (middle 60% of the height) so the banner reads cleanly even if slightly cropped at the top or bottom in a mobile dialog header.
Architecture & backdrop: [ROOM_ARCHITECTURE] framing [BACKWALL_ELEMENTS].
Central focal area: [CENTRAL_FOCAL_PROPS] flanked by [SIDE_DETAILS].
Lighting & atmosphere: [LIGHTING_MOOD] with [LIGHT_SOURCES] casting warm-and-cool contrast across the room and subtle [ATMOSPHERE_DETAILS].
Lower foreground edge (bottom 15-20%): [FLOOR_OR_COUNTER_EDGE] kept intentionally darker, low-contrast, and uncluttered so the image blends cleanly into a dark UI dialog below and any overlaid white or gold header text remains readable.

Color palette: muted dark fantasy tones ([PALETTE_COLORS]).
Style constraints: authentic crisp pixel art with sharp nearest-neighbor pixels, clean color clusters, subtle dithering only where needed, no anti-aliasing, no blur, no soft gradients, no 3D rendering. Do not render any text, letters, characters, NPCs, UI elements, or borders.
```

---

# Baustein-Tabelle: Library, Smith & Tavern

| Platzhalter | **Library (Bibliothek)** | **Smith (Schmiede)** | **Tavern (Taverne)** |
| --- | --- | --- | --- |
| `[BUILDING_TYPE]` | arcane library and research study | medieval blacksmith workshop and forge | cozy moody adventurer's tavern |
| `[ROOM_ARCHITECTURE]` | vaulted dark-stone arches and heavy carved oak pillars | soot-stained dark stone walls and heavy aged timber ceiling beams | dark timber support beams, rough stone accents, and aged plaster walls |
| `[BACKWALL_ELEMENTS]` | tall floor-to-ceiling dark-oak bookshelves packed with muted leather-bound tomes, rolled scrolls, and wooden ladders | a recessed dark brick forge hearth with glowing muted amber-orange embers beneath a wide riveted iron chimney hood | stacked oak ale barrels and kegs resting on sturdy timber racks behind a wide weathered oak bar counter lined with wooden tankards and dusty glass bottles |
| `[CENTRAL_FOCAL_PROPS]` | a carved dark wooden lectern and wide study table holding an open illuminated grimoire with abstract geometric diagrams (no readable letters or text) and scattered parchment scrolls | a heavy worn iron anvil seated on a scarred thick oak stump, framed by a pair of tongs and a resting blacksmith hammer | the long weathered oak bar counter with wooden mugs, a small brass bell, and warm hanging lantern reflections |
| `[SIDE_DETAILS]` | subtle pale cyan-blue glowing rune stones, corked glass alchemy vials, small brass astrolabe, and neatly stacked leather books | wooden weapon and armor racks holding dull steel swords, round shields, and iron helmets, hanging iron tongs and hammers on the stone wall, a wooden water quench barrel, and stacked iron ingots | a crackling stone fireplace on the left side, rustic wooden tables and benches with melting tallow candles, a tattered dark adventurer banner, and a pinned wooden notice board with blank parchment scraps (no readable letters or text) |
| `[LIGHTING_MOOD]` | quiet mystical twilight-indigo and warm candlelight mood | dramatic dim smoky workshop mood with warm forge fire against cool shadowed stone | warm inviting amber-and-umber evening mood against deep shadowy corners |
| `[LIGHT_SOURCES]` | warm flickering brass candlesticks and a wrought-iron hanging lantern balanced by soft pale-cyan rune glow | muted amber-orange forge embers and a single warm hanging iron lantern illuminating the anvil | warm golden-amber hanging lanterns, tabletop tallow candles, and crackling hearth firelight |
| `[ATMOSPHERE_DETAILS]` | floating dust motes and a faint cool arcane haze drifting near the arches | faint rising forge sparks, wisps of dark smoke drifting toward the chimney hood, and warm rim light on metal edges | gentle curled smoke drifting near the beams and cozy pools of warm light across worn wood |
| `[FLOOR_OR_COUNTER_EDGE]` | dark worn slate flagstone floor strip with subtle cracks and shadow | dark ash-dusted stone floor strip with faint scattered soot and shadow | dark worn wooden floorboards edge with subtle plank seams and deep shadow |
| `[PALETTE_COLORS]` | deep dark oak brown, slate grey-blue, muted indigo, warm antique brass, soft pale cyan accents | charcoal soot grey, dark weathered brick, muted iron steel, warm smoky umber, restrained amber-orange embers | warm aged oak brown, dark walnut timber, dusty stone grey, muted moss and burgundy banner accents, golden-amber candle glow |

---

# Fertige Copy-Paste-Prompts

## 1. Library (Bibliothek)

```text
Match ONLY the pixel scale, crisp nearest-neighbor pixel grid, muted dark fantasy color saturation, and lighting contrast of the reference image — DO NOT copy the outdoor landscape, sky, or 40/60 battle arena horizon split.

Crisp retro pixel art 2D RPG arcane library and research study interior banner illustration, wide 21:9 aspect ratio, straight-on eye-level architectural view, completely empty with NO characters, NO people, NO NPCs, NO UI, NO borders, and NO text.

Composition & crop safety: keep all key focal props and storytelling details inside the central horizontal band (middle 60% of the height) so the banner reads cleanly even if slightly cropped at the top or bottom in a mobile dialog header.
Architecture & backdrop: vaulted dark-stone arches and heavy carved oak pillars framing tall floor-to-ceiling dark-oak bookshelves packed with muted leather-bound tomes, rolled scrolls, and wooden ladders.
Central focal area: a carved dark wooden lectern and wide study table holding an open illuminated grimoire with abstract geometric diagrams (no readable letters, no text) and scattered parchment scrolls flanked by subtle pale cyan-blue glowing rune stones, corked glass alchemy vials, a small brass astrolabe, and neatly stacked leather books.
Lighting & atmosphere: quiet mystical twilight-indigo and warm candlelight mood with warm flickering brass candlesticks and a wrought-iron hanging lantern balanced by soft pale-cyan rune glow casting warm-and-cool contrast across the room and subtle floating dust motes and a faint cool arcane haze drifting near the arches.
Lower foreground edge (bottom 15-20%): dark worn slate flagstone floor strip with subtle cracks and shadow kept intentionally darker, low-contrast, and uncluttered so the image blends cleanly into a dark UI dialog below and any overlaid white or gold header text remains readable.

Color palette: muted dark fantasy tones (deep dark oak brown, slate grey-blue, muted indigo, warm antique brass, soft pale cyan accents).
Style constraints: authentic crisp pixel art with sharp nearest-neighbor pixels, clean color clusters, subtle dithering only where needed, no anti-aliasing, no blur, no soft gradients, no 3D rendering. Do not render any text, letters, characters, NPCs, UI elements, or borders.
```

## 2. Smith (Schmiede)

```text
Match ONLY the pixel scale, crisp nearest-neighbor pixel grid, muted dark fantasy color saturation, and lighting contrast of the reference image — DO NOT copy the outdoor landscape, sky, or 40/60 battle arena horizon split.

Crisp retro pixel art 2D RPG medieval blacksmith workshop and forge interior banner illustration, wide 21:9 aspect ratio, straight-on eye-level architectural view, completely empty with NO characters, NO people, NO NPCs, NO UI, NO borders, and NO text.

Composition & crop safety: keep all key focal props and storytelling details inside the central horizontal band (middle 60% of the height) so the banner reads cleanly even if slightly cropped at the top or bottom in a mobile dialog header.
Architecture & backdrop: soot-stained dark stone walls and heavy aged timber ceiling beams framing a recessed dark brick forge hearth with glowing muted amber-orange embers beneath a wide riveted iron chimney hood.
Central focal area: a heavy worn iron anvil seated on a scarred thick oak stump, framed by a pair of tongs and a resting blacksmith hammer flanked by wooden weapon and armor racks holding dull steel swords, round shields, and iron helmets, hanging iron tongs and hammers on the stone wall, a wooden water quench barrel, and stacked iron ingots.
Lighting & atmosphere: dramatic dim smoky workshop mood with warm forge fire against cool shadowed stone with muted amber-orange forge embers and a single warm hanging iron lantern illuminating the anvil casting warm-and-cool contrast across the room and subtle faint rising forge sparks, wisps of dark smoke drifting toward the chimney hood, and warm rim light on metal edges.
Lower foreground edge (bottom 15-20%): dark ash-dusted stone floor strip with faint scattered soot and shadow kept intentionally darker, low-contrast, and uncluttered so the image blends cleanly into a dark UI dialog below and any overlaid white or gold header text remains readable.

Color palette: muted dark fantasy tones (charcoal soot grey, dark weathered brick, muted iron steel, warm smoky umber, restrained amber-orange embers).
Style constraints: authentic crisp pixel art with sharp nearest-neighbor pixels, clean color clusters, subtle dithering only where needed, no anti-aliasing, no blur, no soft gradients, no 3D rendering. Do not render any text, letters, characters, NPCs, UI elements, or borders.
```

## 3. Tavern (Taverne)

```text
Match ONLY the pixel scale, crisp nearest-neighbor pixel grid, muted dark fantasy color saturation, and lighting contrast of the reference image — DO NOT copy the outdoor landscape, sky, or 40/60 battle arena horizon split.

Crisp retro pixel art 2D RPG cozy moody adventurer's tavern interior banner illustration, wide 21:9 aspect ratio, straight-on eye-level architectural view, completely empty with NO characters, NO people, NO NPCs, NO UI, NO borders, and NO text.

Composition & crop safety: keep all key focal props and storytelling details inside the central horizontal band (middle 60% of the height) so the banner reads cleanly even if slightly cropped at the top or bottom in a mobile dialog header.
Architecture & backdrop: dark timber support beams, rough stone accents, and aged plaster walls framing stacked oak ale barrels and kegs resting on sturdy timber racks behind a wide weathered oak bar counter lined with wooden tankards and dusty glass bottles.
Central focal area: the long weathered oak bar counter with wooden mugs, a small brass bell, and warm hanging lantern reflections flanked by a crackling stone fireplace on the left side, rustic wooden tables and benches with melting tallow candles, a tattered dark adventurer banner, and a pinned wooden notice board with blank parchment scraps (no readable letters, no text).
Lighting & atmosphere: warm inviting amber-and-umber evening mood against deep shadowy corners with warm golden-amber hanging lanterns, tabletop tallow candles, and crackling hearth firelight casting warm-and-cool contrast across the room and subtle gentle curled smoke drifting near the beams and cozy pools of warm light across worn wood.
Lower foreground edge (bottom 15-20%): dark worn wooden floorboards edge with subtle plank seams and deep shadow kept intentionally darker, low-contrast, and uncluttered so the image blends cleanly into a dark UI dialog below and any overlaid white or gold header text remains readable.

Color palette: muted dark fantasy tones (warm aged oak brown, dark walnut timber, dusty stone grey, muted moss and burgundy banner accents, golden-amber candle glow).
Style constraints: authentic crisp pixel art with sharp nearest-neighbor pixels, clean color clusters, subtle dithering only where needed, no anti-aliasing, no blur, no soft gradients, no 3D rendering. Do not render any text, letters, characters, NPCs, UI elements, or borders.
```

---

# Tipps für maximale Konsistenz & Godot-Integration

- **Beste Stil-Referenz:** Nutze `src/assets/backgrounds/bg_stone_mountains.png` (enthält bereits Holzbalken, Stein, warmes Laternenlicht und dezente blaue Kristall-Akzente) oder `src/assets/backgrounds/bg_formation.png` (Steinbögen, Säulen, Banner) statt `bg_whispering_woods.png`.
- **Seitenverhältnis & Dialog-Höhe in Godot:** `LibraryView`, `SmithView` und `TavernView` liegen in `DialogView` (`SafeArea`-Ränder `15px` L/R bei `1080×1920`-Viewport + `20–24px` View-Margins → ca. `1000 px` nutzbare Breite). Mit `21:9` beim Generieren vermeidest du Verzerrungen. In Godot empfiehlt sich ein `TextureRect` mit `texture_filter = 1` (Nearest), `expand_mode = EXPAND_IGNORE_SIZE`, `stretch_mode = STRETCH_KEEP_ASPECT_COVERED` und einer Banner-Höhe von ca. `180–240 px` (analog zu `MAP_CARD_MIN_HEIGHT = 180.0` in `WorldMapView`) — so bleibt genug Platz für Scroll-Bereiche wie `ResearchTreeScroll` oder `RecipesScroll`, und die mittlere Safe-Zone bleibt sauber sichtbar.
- **Zielauflösung beim Import:** Skaliere die generierten Bilder per **Nearest Neighbor** auf ca. `480×205 px` herunter (passend zu `bg_formation.png` und `bg_stone_mountains.png` mit `479×205 px`), damit die Pixel-Dichte im gesamten Spiel konsistent bleibt.
- **Titel-/Ressourcen-Overlay:** Falls Titel oder Währungen (Aurum / Mastery) direkt auf dem Banner liegen (ähnlich zu `WorldMapView`), lege ein dezentes dunkles Scrim (`ColorRect`) über den unteren Bereich, damit weiße und goldene Labels klar lesbar bleiben.
- **Warum `NO characters / NO NPCs`:** So entstehen keine Proportions- oder Outline-Brüche gegenüber den `64×64`-Chibi-Helden. Wenn später NPCs (Schmied, Bibliothekar, Wirt) gewünscht sind, generiere sie separat über `promts/equipment.md` / `promts/enemy.md` und platziere sie in Godot als eigenes Sprite-Node darüber.
