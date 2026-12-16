# Ordnerstruktur — godot-pixel-project-template

Dieses Projekt trennt das **Godot-4.8-Projekt** (`src/`) strikt von den **Rohquellen und Rezepten** (`raw/`), der **Dokumentation** (`docs/`) und den **Hilfsskripten** (`tools/`).

## Überblick

```text
godot-pixel-project-template/
├── README.md                   # Projekt-README
├── branding.build.json         # App-Icon- & Launch-Screen-Manifest (im Repo-Root)
├── pixelbolt.build.json        # Pixelbolt-Build-Manifest (im Repo-Root)
├── vfx.build.json              # pixelfx-VFX-Build-Manifest (im Repo-Root)
├── sfx.build.json              # SFX/UI-Audio-Build-Manifest (im Repo-Root)
├── raw/                        # Alle Asset-Quellen & Rezepte (außerhalb von src/)
│   ├── branding/               # Master App-Icon & Launch-Logo PNGs
│   ├── palettes/               # Farbpaletten
│   ├── templates/              # Pixelbolt-Starter-Vorlagen (.template.json)
│   ├── icons/                  # Pixelbolt Icon-Rezepte (.pixel.json)
│   ├── sprites/                # Pixelbolt Sprite- & Sheet-Rezepte (.pixel.json)
│   ├── work/                   # Aseprite-Arbeitsdateien (.aseprite)
│   ├── vfx/                    # Eigene projektspezifische pixelfx-Effekte (.js)
│   └── audio/                  # SFX-Rezepte (.sfx.json) & optionale raw/*.wav
├── docs/                       # Projekt-Dokumentation
│   ├── folder_structure.md     # Diese Ordnerstruktur-Übersicht
│   ├── release/                # Release-Checklisten (ios_release_checklist.md)
│   └── specs/                  # Spezifikationen, GDD & Bilder (imgs/)
├── tools/                      # CLI-Pipeline-Skripte
│   ├── setup_addons.py         # Stellt godot-sqlite Binaries bereit (Cache / GitHub v4.9)
│   ├── init_project.py         # Initialisiert Template-Name, Bundle-ID, Team-ID & Version
│   ├── branding_tool.py        # App-Icon- (RGB) & Launch-Screen-Generator + Check
│   ├── art_tool.py             # Aseprite + Pixelbolt CLI
│   ├── vfx_tool.py             # Global pixelfx CLI (~/.local/share/pixelfx)
│   ├── sfx_tool.py             # Prozeduraler SFX/UI-Audio-Generator & Preview
│   └── ios_deploy.py           # Ein-Befehl-iOS-Export, Build & Deploy aufs iPhone
└── src/                        # Godot-Projektroot (res://) — nur fertige Outputs & Code
    ├── project.godot           # Godot-Projektkonfiguration (60 FPS, iPhone-Akku-Defaults)
    ├── export_presets.cfg      # Export-Presets (iPhone-only, Icons & Launch Screen)
    ├── .gutconfig.json         # Konfiguration für GUT-Unit-Tests
    ├── default_bus_layout.tres # Audio-Busse (Master, Music, SFX, UI, Ambient, Voice)
    ├── default_theme.tres      # Pixel-UI-Theme
    ├── addons/                 # Plugins (gut, godot-sqlite)
    ├── assets/                 # Gebaute PNGs, Sprite-Sheets, WAVs & Fonts
    │   ├── audio/              # Gebaute .wav-Dateien + audio_manifest.json
    │   ├── branding/           # Gebaute opake RGB-Icons + splash_logo@{2x,3x}.png
    │   ├── fonts/              # Schriftarten (m5x7.ttf)
    │   ├── icons/              # Gebaute Icon-PNGs
    │   ├── localization/       # Übersetzungen (strings.csv + .translation)
    │   ├── sprites/            # Gebaute Sprite-PNGs
    │   └── vfx/                # Gebaute pixelfx PNGs + Atlas-JSONs
    ├── data/                   # Statische Spieldaten (.tres)
    ├── scenes/                 # Godot-Szenen (main.tscn, demo_transition.tscn, ui/, tests/)
    ├── scripts/                # GDScript-Code (core/, ui/)
    ├── shaders/                # 2D-Shader (.gdshader)
    └── tests/unit/             # GUT-Unit- und Integrationstests
```

---

## Bereiche im Detail

### Root-Dateien
* **`README.md`**: Allgemeine Projektbeschreibung und Schnellstart-Befehle.
* **`branding.build.json` / `pixelbolt.build.json` / `vfx.build.json` / `sfx.build.json`**: Build-Manifeste im Repository-Root, über die `tools/branding_tool.py`, `tools/art_tool.py`, `tools/vfx_tool.py` und `tools/sfx_tool.py` aus `raw/` nach `src/assets/` bauen.

### `raw/` — Rohquellen & Rezepte (außerhalb von `src/`)
* **`branding/`**: Master-Dateien `app_icon.png` und `splash_logo.png` für alle iOS-App-Icons und Launch-Screens.
* **`palettes/` & `templates/`**: Zentrale Farbpaletten und Pixelbolt-Vorlagen (`.template.json`).
* **`icons/` & `sprites/`**: Pixelbolt-Quellrezepte (`.pixel.json`).
* **`work/`**: Editierbare `.aseprite`-Arbeitsdateien unter `icons/` und `sprites/`.
* **`vfx/`**: Projektspezifische `pixelfx`-Effekte (`.js`), die über das global installierte `pixelfx` (`~/.local/share/pixelfx`) gerendert und geprüft werden.
* **`audio/`**: Deklarative `.sfx.json`-Rezepte für UI/SFX-Sounds sowie optional `raw/*.wav` zum automatischen Normalisieren.

### `tools/` — Pipeline-Werkzeuge
* **`setup_addons.py`**: Lädt oder verknüpft die großen nativen `godot-sqlite`-Binaries nach `src/addons/godot-sqlite/bin/` (nutzt lokalen Cache `~/.local/share/godot-addons/` oder den gepinnten GitHub-Release `v4.9`; `--check`, `--clean`, `--seed-cache`).
* **`init_project.py`**: Initialisiert oder benennt ein geklontes Template-Projekt um (`--name`, `--bundle-id`, `--team-id`, `--scheme`, `--version`, `--dry-run`, `--reimport`).
* **`branding_tool.py`**: Erzeugt aus `raw/branding/` opake RGB-App-Icons (`color_type=2`, kein Alpha) sowie `@2x`/`@3x`-Splash-Logos nach `src/assets/branding/` und prüft deren iOS-/Godot-Konfiguration (`init-starter`, `build`, `check`).
* **`art_tool.py`**: Wrapper für Aseprite-Roundtrips und Pixelbolt-Builds/Checks.
* **`vfx_tool.py`**: Wrapper für `pixelfx` (`list`, `new`, `preview`, `build`, `check`).
* **`sfx_tool.py`**: Generator & Audition-Tool für `raw/audio/*.sfx.json` (`list`, `presets`, `new`, `play`, `build`, `check`).
* **`ios_deploy.py`**: Exportiert iOS-Projekt/Pack aus `src/export_presets.cfg`, baut & signiert per `xcodebuild` und installiert/startet die App via `devicectl` auf dem gekoppelten iPhone (`--pack-only` für schnelle Iteration).

### `src/` — Godot-4.8-Projekt (`res://`)
* **`project.godot`, `export_presets.cfg` & `.gutconfig.json`**: Engine-Einstellungen (strikte Typisierung, Nearest-Filter, 60-FPS-Akku-Defaults), iPhone-only iOS-Preset (`targeted_device_family=0`, Icons & Launch-Screen) und Testrunner-Konfiguration.
* **`addons/`**: Externe Godot-Plugins (`gut`, `godot-sqlite`). Die großen nativen `godot-sqlite/bin/`-Binaries sind per `.gitignore` ausgeschlossen und werden über `./tools/setup_addons.py` wiederhergestellt.
* **`assets/`**: Ausschließlich gebaute Runtime-Assets (`audio/`, `branding/`, `fonts/`, `icons/`, `localization/`, `sprites/`, `vfx/`).
* **`data/`**: Statische Ressourcen-Definitionen (`.tres`).
* **`scenes/`**: Godot-Szenen inkl. `main.tscn` / `main.gd` und `demo_transition.tscn`, unterteilt in `ui/` (`dialogs/`) und `tests/`.
* **`scripts/`**:
  * **`core/`**: Kernmodule (`audio/`, `mobile/` für `HapticsService` & `AppLifecycleService`, `navigation/` für `SceneRouterService`, `persistence/` für SQLite & `AppSettingsService`, `tweening/`, `vfx/`).
  * **`ui/`**: `SafeAreaContainer`, `UiLayers`, `components/` (`ButtonFeedback`), `debug/` (`DebugOverlayService`), `dialogs/` (`DialogService`, `ConfirmDialogView`, `SettingsDialogView`), `toasts/` (`ToastService`) und Views.
* **`shaders/`**: 2D-`CanvasItem`-Shader (`.gdshader`).
* **`tests/unit/`**: Automatisierte GUT-Unit-Tests.

---

## Wichtige Prinzipien
* **`src/` ist der Godot-Projektroot (`res://`)**: Alles außerhalb von `src/` (`raw/`, `tools/`, `docs/`) wird nicht ins Spiel-Bundle exportiert.
* **Einheitliche `raw/` → `src/assets/` Pipeline**: Alle Rohdateien/Rezepte liegen in `raw/`, alle fertigen Runtime-Outputs (inkl. Atlas- & Audio-Manifest-JSONs) in `src/assets/`.
* **Trennung von Logik & View**: Kernlogik liegt in `src/scripts/core/`, visuelle Steuerung in `src/scripts/ui/`.
