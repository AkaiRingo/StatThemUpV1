# godot-pixel-project-template

Godot-4.8-Projekt Template.

## Schnellstart

- Erst-Setup nach `git clone` (stellt `godot-sqlite` v4.9 Binaries aus lokalem Cache `~/.local/share/godot-addons/` oder GitHub-Release bereit): `./tools/setup_addons.py` (`--check` zur Prüfung)
- Neues Projekt aus Template initialisieren (Name, Bundle-ID, Team-ID, Scheme, Version): `./tools/init_project.py` (`--dry-run` zur Vorschau)
- Godot-Projektroot (`res://`): `src/`
- Rohquellen & Rezepte (außerhalb von `src/`): `raw/` (`branding/`, `icons/`, `sprites/`, `palettes/`, `templates/`, `work/`, `vfx/`, `audio/`)
- App-Icon- & Launch-Screen-Pipeline (iPhone-only, opake RGB-Icons, 60-FPS-Akku-Defaults): [tools/branding_tool.py](tools/branding_tool.py) + `branding.build.json` + `raw/branding/` → `src/assets/branding/` (`init-starter`, `build`, `check`)
- Pixel-Art-Pipeline: [tools/art_tool.py](tools/art_tool.py) + `pixelbolt.build.json` → `src/assets/{icons,sprites}/`
- VFX-Pipeline (`pixelfx` global unter `~/.local/share/pixelfx`): [tools/vfx_tool.py](tools/vfx_tool.py) + `vfx.build.json` + `raw/vfx/` → `src/assets/vfx/` (`VfxSheetLoader`, `VfxPlayer`)
- SFX/UI-Audio-Pipeline: [tools/sfx_tool.py](tools/sfx_tool.py) + `sfx.build.json` + `raw/audio/` → `src/assets/audio/` (`*.wav` + `audio_manifest.json`)
- Audio-Manager (`Audio` Autoload): `src/scripts/core/audio/audio_manager.gd` & `src/default_bus_layout.tres` (`Master`, `Music`, `SFX`, `UI`, `Ambient`, `Voice`)
- Mobile UX & Plattform (`SafeAreaContainer`, `Haptics`, `AppLifecycle`, `ButtonFeedback`): `src/scripts/ui/safe_area_container.gd`, `src/scripts/core/mobile/`, `src/scripts/ui/components/button_feedback.gd`
- Settings, Persistenz & Lokalisierung (`AppSettings` Autoload, `en`/`de`): `src/scripts/core/persistence/app_settings_service.gd`, `src/assets/localization/strings.csv`
- Dialoge, Toasts, Navigation & Debug-Overlay (`Dialogs`, `Toasts`, `SceneRouter`, `DebugOverlay` Autoloads): `src/scripts/ui/dialogs/` (inkl. `ConfirmDialogView` & `SettingsDialogView`), `src/scripts/ui/toasts/`, `src/scripts/core/navigation/`, `src/scripts/ui/debug/` (`F12`, 5× Tap oben rechts oder 3-Finger-Tap)
- Tween-Builder (`FluentTween`): `src/scripts/core/tweening/fluent_tween.gd`
- Unit-Tests (GUT) & SQLite-Persistenz: `src/addons/gut/`, `src/addons/godot-sqlite/`, `src/scripts/core/persistence/`, `src/tests/unit/`
- Gesamtprüfung (Import + Smoke + GUT-Tests): `./tools/branding_tool.py check --godot --test`, `./tools/art_tool.py check --godot --test`, `./tools/vfx_tool.py check --godot --test` und `./tools/sfx_tool.py check --godot --test`
- iOS-Deploy aufs iPhone (Export + Xcode-Build + Install + Launch): `./tools/ios_deploy.py` (`--pack-only` für schnelle Code-/Asset-Iteration; Team-ID & Bundle-ID via `--team-id`, `APPLE_TEAM_ID` oder gitignoriertes `.ios_local.json`)
- Dokumentation, Ordnerübersicht & Release-Checkliste: `docs/folder_structure.md`, `docs/release/ios_release_checklist.md`
