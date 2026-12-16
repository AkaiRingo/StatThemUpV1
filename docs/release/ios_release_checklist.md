# iOS Release-Checkliste (iPhone-only)

Diese Checkliste deckt alle Schritte vom Initialisieren des Templates bis zur Einreichung über TestFlight und App Store Connect ab.

---

## 1. Projekt-Setup & App-Identität

- [ ] Template nach dem Klonen initialisiert (`./tools/init_project.py --reimport --clean-build`)
- [ ] Eindeutige **Bundle-ID** (`application/bundle_identifier`) in [`src/export_presets.cfg`](../../src/export_presets.cfg) eingetragen und im Apple Developer Portal registriert
- [ ] **Apple Team-ID** über `APPLE_TEAM_ID`, gitignoriertes `.ios_local.json`, `--team-id` oder `application/app_store_team_id` in [`src/export_presets.cfg`](../../src/export_presets.cfg) bereitgestellt
- [ ] **App-Name** in [`src/project.godot`](../../src/project.godot), [`src/export_presets.cfg`](../../src/export_presets.cfg) und `APP_TITLE` in [`src/assets/localization/strings.csv`](../../src/assets/localization/strings.csv) abgeglichen
- [ ] Semantische Version (`application/short_version` / `config/version`) und fortlaufende **Build-Nummer** (`application/version`) hochgezählt
- [ ] **iPhone-only** geprüft: `application/targeted_device_family=0` (kein iPad-Support erforderlich im Review)
- [ ] Orientierung festgelegt: `display/window/handheld/orientation=1` (Portrait) in [`src/project.godot`](../../src/project.godot)

---

## 2. Branding, App-Icon & Launch-Screen

- [ ] Finale Quell-PNGs unter `raw/branding/app_icon.png` und `raw/branding/splash_logo.png` hinterlegt
- [ ] `bg_color` in [`branding.build.json`](../../branding.build.json) entspricht dem Godot `boot_splash/bg_color` und `storyboard/custom_bg_color` (kein Flackern beim App-Start)
- [ ] `./tools/branding_tool.py build` ausgeführt
- [ ] `./tools/branding_tool.py check` bestätigt: alle Icon-PNGs liegen unter `src/assets/branding/` als **opake 8-Bit-RGB-PNGs** (`color_type=2`, **kein Alpha-Kanal**) in allen iOS-Größen inkl. `app_icon_1024.png` vor
- [ ] `splash_logo@2x.png` und `splash_logo@3x.png` sauber im iOS-Launch-Screen (`storyboard/custom_image@2x`, `@3x`) eingebunden

---

## 3. Automatisierte Checks & Export-Filter

- [ ] Native Addons verifiziert: `./tools/setup_addons.py --check`
- [ ] Alle Asset- & Test-Pipelines grün:
  - [ ] `./tools/branding_tool.py check --godot --test`
  - [ ] `./tools/art_tool.py check --godot --test`
  - [ ] `./tools/vfx_tool.py check --godot --test`
  - [ ] `./tools/sfx_tool.py check --godot --test`
- [ ] Export-Filter in [`src/export_presets.cfg`](../../src/export_presets.cfg) geprüft: `exclude_filter="tests/*,addons/gut/*"` (keine Unit-Tests im Release-Bundle)
- [ ] Verifiziert, dass `DebugOverlayService` in Release-Exports deaktiviert ist (`OS.is_debug_build() == false`)

---

## 4. Performance, Akku & Gerätetest auf echtem iPhone

- [ ] **60-FPS-Cap & ProMotion-Begrenzung** aktiv: `application/run/max_fps=60` und `display/window/ios/allow_high_refresh_rate=false`
- [ ] **Akku-Einstellung** geprüft: `display/window/energy_saving/keep_screen_on=false` (oder bei Echtzeit-Gameplay gezielt pro Szene gesteuert)
- [ ] **Safe Area** auf physischem iPhone mit Dynamic Island / Notch und Home Indicator per `./tools/ios_deploy.py` getestet (keine verdeckten Buttons oder Labels)
- [ ] **Audio-Verhalten** getestet: `mix_with_others=true` & `session_category=3` (fremde Musik läuft weiter), Stummschalter & Bluetooth-Kopfhörer geprüft
- [ ] **App-Lifecycle** getestet: App in den Hintergrund schicken → Audio pausiert sauber, Einstellungen werden per SQLite WAL-Checkpoint gesichert (`flush_for_background`), nach Kaltstart bleiben Settings erhalten
- [ ] **Haptik & Lokalisierung (`en`/`de`)** im `SettingsDialogView` am Gerät durchgetestet

---

## 5. Apple Privacy, Compliance & Release-Signing

- [ ] `PrivacyInfo.xcprivacy` im exportierten Xcode-Projekt auf Vollständigkeit prüfen (Standard-APIs für Godot bereits enthalten; zusätzliche Drittanbieter-SDKs/Analytics müssen eigene Privacy-Manifeste mitbringen)
- [ ] Export-Compliance geprüft: `ITSAppUsesNonExemptEncryption=false` (sofern nur Standard-HTTPS / iOS-Crypto genutzt wird)
- [ ] Ungenutzte Berechtigungs-Beschreibungen in `Info.plist` / Export-Preset geprüft (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSMicrophoneUsageDescription` leer lassen bzw. begründen, falls Berechtigungen aktiviert werden)
- [ ] Export im Release-Modus (`--export-release`) mit **Apple Distribution** Zertifikat und gültigem **App Store Provisioning Profile** gebaut und in Xcode (`Product -> Archive`) archiviert

---

## 6. TestFlight & App Store Connect

- [ ] Build per Xcode Organizer / Transporter hochgeladen und in TestFlight auf mindestens einem iPhone verifiziert
- [ ] Erforderliche **iPhone-Screenshots** erstellt (6.9" / 6.7" und ggf. 6.5"; durch `targeted_device_family=0` sind **keine iPad-Screenshots** nötig)
- [ ] App-Store-Metadaten gepflegt: Titel, Untertitel, Beschreibung, Keywords, Support-URL, Datenschutz-URL (Pflichtfeld), Altersfreigabe
- [ ] Fragebogen **App-Datenschutz (App Privacy)** wahrheitsgemäß ausgefüllt (z. B. „Keine Daten erhoben“, falls rein lokal mit SQLite)
- [ ] Kontaktinformationen & ggf. Demo-Hinweise für das Apple App Review hinterlegt und zur Prüfung eingereicht
