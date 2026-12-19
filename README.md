# Neon Survivor

Ein kleines 2D-Survival-Roguelite mit [LÖVE](https://love2d.org/) und Lua.
Überlebe zehn Minuten gegen immer mehr Gegner. Du greifst automatisch an, sammelst Erfahrung und wählst bei jedem Levelaufstieg eines von drei Upgrades.
Die Grafik besteht nur aus geometrischen Formen, Neonfarben und Partikeln. Soundeffekte und Musik werden prozedural erzeugt. Es gibt keine externen Assets.

## Installation und Start

1. LÖVE **11.5** installieren (11.x funktioniert):
   - Arch Linux: `sudo pacman -S love`
   - Debian/Ubuntu: `sudo apt install love`
   - macOS: `brew install --cask love`
   - Windows: Installer von <https://love2d.org/>
2. Im Projektordner starten:

   ```bash
   love .
   ```

## Steuerung

| Aktion | Tastatur | Controller | Touch / Maus |
|---|---|---|---|
| Bewegen | WASD oder Pfeiltasten | linker Stick / Steuerkreuz | Finger ziehen (schwebender Joystick) |
| Angriff | automatisch auf den nächsten Gegner | automatisch | automatisch |
| Menü wählen | W/S, Pfeiltasten, Enter / Leertaste | Steuerkreuz, A | tippen / klicken |
| Upgrade wählen | 1–3 oder Pfeiltasten + Enter | Steuerkreuz, A | Karte tippen / klicken |
| Pause | Esc oder P | Start | Pause-Symbol oben rechts |
| Einstellung ändern | Links/Rechts, Enter | Steuerkreuz, A | Slider klicken / ziehen |
| Vollbild | F11 oder Alt+Enter | – | – |

Das Spiel pausiert automatisch, wenn das Fenster den Fokus verliert.

## Spielregeln

- **Gegner:** roter Kreis (normal), oranges Dreieck (schnell, wenig LP), violettes Sechseck (langsam, viele LP).
- **Erfahrung:** Besiegte Gegner hinterlassen grüne Kristalle. In der Nähe fliegen sie zu dir.
- **Levelaufstieg:** Das Spiel pausiert und du wählst eines von drei zufälligen Upgrades. Jeder Aufstieg heilt dich außerdem um 10 % der maximalen LP.
- **Upgrades:** Mehr Schaden, Höhere Angriffsfrequenz, Mehr Tempo, Zusätzliches Projektil, Größere Reichweite, Mehr Lebenspunkte. Einige haben eine Maximalstufe.
- **Schwierigkeit:** Spawnrate, Gegner-LP und Gegnertempo steigen mit der Zeit. Jede Minute erscheint ein Ring aus Gegnern.
- **Ziel:** 10:00 Minuten überleben.

## Projektstruktur

```
main.lua            Einstieg: verbindet LÖVE-Callbacks mit Eingabe, Logik und Darstellung
conf.lua            Fenster- und Modulkonfiguration
src/config.lua      Alle Spielwerte: Spieler, Waffe, Gegner, Spawn-Kurve, XP, Upgrades, Farben
src/game.lua        Spielzustand und Simulation (State-Machine, Kollisionen, Effekte); kein Zeichnen
src/player.lua      Spieler: Bewegung, Werte, Schaden
src/enemy.lua       Gegner-Entität (Werte aus config.enemies)
src/projectile.lua  Projektil-Entität
src/spawner.lua     Zeitbasiertes Spawnen und Skalierung der Schwierigkeit
src/upgrades.lua    Upgrade-Auswahl und -Anwendung (Definitionen in config.upgrades)
src/input.lua       Tastatur, Gamepad, Touch-Joystick → Bewegungsvektor und abstrakte Aktionen
src/render.lua      Zeichnet die Welt: Parallax-Staub, Gegner, Projektile, Spieler, Partikel, Schadenszahlen
src/ui.lua          HUD, Menüs, Upgrade-Karten, Übergänge, Treffertests für Maus/Touch
src/fx.lua          Visuelle Effekte aus Gameplay-Events: Partikel, Splitter, Shake, Flashes
src/post.lua        Hintergrund-Shader und Postprocessing (Bloom, CRT)
src/shaders.lua     GLSL-Quellen (GLSL ES 1.00 kompatibel)
src/font.lua        Prozedurale Pixelschrift (ImageFont aus Bitmaps im Code)
src/tween.lua       Springs und Easing für Animationen
src/shapes.lua      Neon-Formen, die render.lua und ui.lua gemeinsam nutzen
src/settings.lua    Einstellungen dauerhaft speichern (settings.txt im LÖVE-Speicherordner)
src/audio/synth.lua         Audiosynthese: Oszillatoren, Noise, ADSR, FM, Filter, Delay, Reverb
src/audio/sfx.lua           Sounddesign der Effekte (Rezepte)
src/audio/music.lua         Komposition und Instrumente der Musik
src/audio/music_thread.lua  Hintergrund-Thread, der die Musik rendert
src/audio/manager.lua       Wiedergabe: Pools, Voice-Limit, Musik-Crossfade, Intensität
tools/headless_test.lua  Automatischer Test ohne LÖVE (siehe unten)
tools/export_audio.lua   Exportiert alle Sounds und Musik-Stems als WAV
tools/check_shaders.lua  Kompiliert alle Shader mit glslangValidator (Mobile + Desktop)
```

Zur Struktur aus der Vorgabe kommen Dateien hinzu:
- `render.lua` trennt die Weltdarstellung von der Logik.
- `shapes.lua` vermeidet doppelten Zeichencode in `render.lua` und `ui.lua`.
- `settings.lua` und `src/audio/` bilden das Audio-System.
- `fx.lua`, `post.lua`, `shaders.lua`, `font.lua` und `tween.lua` bilden die Präsentationsschicht.
- `tools/` enthält den automatischen Test und den Audio-Export.

### Architektur

- **Logik und Darstellung sind getrennt.** `game.lua` und die Entitäten rufen kein `love.graphics` auf. `render.lua` und `ui.lua` lesen den Zustand nur und ändern ihn nie. Das erleichtert spätere Erweiterungen, zum Beispiel einen Server-seitigen Multiplayer oder Replays.
- **Eingaben sind abstrakt.** `input.lua` liefert einen Bewegungsvektor und Aktionen wie `up`, `confirm`, `pause` oder `choice1`. Die Logik weiß nicht, ob die Eingabe von Tastatur, Controller oder Touch kommt.
- **Werte sind datengetrieben.** Neue Gegner, Upgrades oder Spawn-Phasen sind Einträge in `src/config.lua`. Ein neuer Gegner braucht nur `shape`, `color` und seine Werte. Ein Upgrade verändert über `stat` mit `mult` oder `add` einen Spielerwert.
- **Die Bewegung ist framerate-unabhängig.** Sie nutzt delta time. `dt` ist auf 1/20 s begrenzt, damit nach Rucklern nichts durch Wände tunnelt.
- **Die Darstellung skaliert.** Die logische Höhe ist 720 Einheiten, die Breite folgt dem Seitenverhältnis. Es gibt keine schwarzen Ränder. Schriften werden in echter Pixelgröße gerastert und bleiben deshalb scharf.

## Grafik und Game Feel

### Stil

- **Palette** (`config.colors`): tiefes Indigo als Grund, Cyan für den Spieler, warme Farben für Gegner, Lime für XP, Gold für Belohnungen, Magenta als Akzent.
- **Typografie:** eine eigene 5×7-Pixelschrift, als Bitmaps im Code definiert (`src/font.lua`). Sie wird zur Laufzeit als `ImageFont` erzeugt. Die Punkte rasten auf ganze Bildschirmpixel ein, so bleibt die Schrift bei jeder Auflösung scharf.
- **Panels:** mit abgeschrägten Ecken, statt runder.

### Hintergrund und Postprocessing

| Stufe | Inhalt |
|---|---|
| Hintergrund-Shader | Farbverlauf, langsam treibender Nebel mit Parallax, Welt-Raster, Vignette. Bei Levelaufstieg läuft ein Lichtring durch das Raster. |
| Parallax-Staub | drei Sternenebenen mit unterschiedlicher Tiefe, leichtes Funkeln |
| Bloom | Bright Pass und Gauß-Blur in 1/4-Auflösung (günstig auf Mobile). Er wirkt nur auf die Welt, die UI bleibt scharf. |
| CRT | Scanlines, Film Grain, leichte chromatische Aberration am Rand, Vignette |
| Flash | additive Farbblitze bei Treffer, Levelaufstieg, Start, Sieg und Game over |

Sind CRT und Bloom auf 0 %, werden keine Canvases genutzt. Das ist der günstigste Pfad für schwache Geräte. Kompiliert ein Shader nicht, wird nur dieser Effekt ausgelassen.

### Game Feel

- **Gegner:** Sie wachsen beim Spawnen mit Überschwinger ins Bild. Bei Treffern blitzen sie weiß und dehnen sich kurz. Jeder Typ hat ein eigenes Innenmotiv, das hält die Silhouetten auch in großen Gruppen lesbar.
- **Explosionen:** Die Umrisse zerfallen in Splitter, die rotierend wegfliegen. Dazu kommen Funken, Lichtblitz und Ring. Sechsecke explodieren größer.
- **Projektile:** sich verjüngende Leuchtspuren. Der Spieler zieht Nachbilder und Triebwerksfunken.
- **Schadenszahlen:** Ihre Größe wächst mit dem Schaden. Starke Würfe (über 110 %) werden gold. Schnelle Treffer auf denselben Gegner werden zu einer wachsenden Zahl zusammengefasst, das verhindert Zahlensalat.
- **Screen Shake:** Trauma-Modell mit weichem Rauschen statt Zufallszittern. Treffer am Spieler schütteln stark, Sechseck-Explosionen mittel, normale Kills kaum.
- **Levelaufstieg:** Ringe, Funkenregen, Gold-Flash, Raster-Puls, chromatischer Impuls, Strahlenkranz und ein federnder Banner.
- **Upgrade-Karten:** Sie fallen versetzt mit Federung ins Bild. Die ausgewählte Karte hebt sich. Nach der Wahl wächst sie und blendet aus, die anderen fallen weg.
- **Seltenheit** (rein visuell, ändert keine Werte): Gewöhnlich, Selten, Episch, Legendär. Legendär erscheint, wenn eine Wahl die letzte Stufe eines Upgrades erreicht. Höhere Stufen bekommen Lauflicht am Rand, Funkeln und pulsierenden Glow.
- **UI:** Buttons fahren gefedert ein. Übergänge blenden weich ab. Titel wellen sich mit RGB-Versatz, Game-over-Buchstaben fallen einzeln. Die Statistik zählt hoch.
- **HUD:** Level-Badge, LP-Leiste mit verzögertem Schadensstück, XP-Leiste mit Pickup-Blitz. Der Timer ist das größte Element und pulsiert in der letzten Minute gold. Kills federn bei jedem Treffer. Bei wenig LP pulsiert eine rote Vignette.

### Grafikoptionen

Im Einstellungsmenü unter „Grafik“, je 0–100 % und gespeichert:
- CRT-Effekte
- Bloom
- Screen Shake
- Partikel (steuert auch Sterne, Nebel-Detail und das Partikellimit)

### Performance

- Die Welt wird nach Blend-Modus gruppiert gezeichnet: erst alle additiven Glows, dann alle festen Formen. So bleibt das automatische Batching von LÖVE 11 wirksam.
- Gemessen mit 320 Gegnern, 40 Projektilen, 150 Kristallen, 900 Partikeln und 60 Schadenszahlen: 18 Blend-Wechsel pro Frame, ca. 1,8 ms CPU für die Welt (LuaJIT, GPU gestubbt).
- Ohne Bloom bekommen die Gegner einen zweiten Halo, damit sie trotzdem leuchten. Mit Bloom reicht einer.

### Shader prüfen

```bash
luajit tools/check_shaders.lua
```

Das kompiliert alle Shader mit `glslangValidator` unter einem LÖVE-ähnlichen Header, für GLSL ES 1.00 (Mobile) und GLSL 1.20 (Desktop).

## Audio

### Überblick

| Schicht | Datei | Aufgabe |
|---|---|---|
| Synthese | `src/audio/synth.lua` | DSP auf Float-Puffern: Oszillatoren (Sinus, Dreieck, Sägezahn und Puls mit PolyBLEP-Antialiasing), Noise, ADSR, FM, Zero-Delay-Feedback-Filter, Delay, Reverb, Sättigung, Mastering |
| Sounddesign | `src/audio/sfx.lua`, `src/audio/music.lua` | Rezepte der Effekte, Komposition als Daten (Akkorde, Melodien, Patterns) |
| Wiedergabe | `src/audio/manager.lua` | Source-Pools, Voice-Limit, Musik-Crossfade, Intensität |
| Konfiguration | `config.audio` in `src/config.lua` | Lautstärken, Pools, Mindestabstände, Prioritäten, Intensitätskurven |

Die Spiellogik ruft nie Audio auf. `game.lua` erzeugt Events wie `shoot`, `hit`, `kill`, `pickup`, `levelup` oder `wave`. `main.lua` reicht sie an `Audio.event` weiter. Der Manager liest den Spielzustand nur, um Track, Intensität und Ducking zu bestimmen.

### Soundeffekte

- Alle Effekte werden beim Start einmal gerendert (ca. 0,3 s) und als `SoundData` gecacht.
- Der Tonvorrat ist A-Moll/A-Dur, wie die Musik.
- **Schuss:** Ab 3 Projektilen wird der Schuss schwerer (`shoot_multi`).
- **Gegner:** Treffer und Tod klingen je Gegnertyp anders hoch. Ein besiegtes Sechseck explodiert hörbar größer.
- **Erfahrung:** Aufeinanderfolgende XP-Pickups steigen eine pentatonische Leiter hinauf (Combo).
- **Gegnerring:** Der minütliche Ring wird mit einem tiefen Warnhorn angekündigt (`wave`). Echte Bosse gibt es im Spiel noch nicht. Für einen späteren Boss ist der Sound schon da.

Gegen Lautstärkespitzen und Clipping:
- Jeder Sound hat einen eigenen Pool. Insgesamt sind höchstens 16 Effekte gleichzeitig hörbar. UI-Sounds und Stinger (Priorität ≥ 4) dürfen das Limit überschreiten.
- Häufige Sounds haben einen Mindestabstand und eine leichte zufällige Tonhöhe.
- Sounds, die sich in kurzer Zeit häufen, werden automatisch leiser (Dichte-Abschwächung).
- Jeder Effekt bekommt einen DC-Filter, kurze Fades gegen Knackser und eine Peak-Normalisierung mit Headroom.

### Musik

- **Hauptmenü:** 80 BPM, ruhiger Ambient-Synthwave mit Septakkorden, Arpeggio mit Echo, FM-Glocken und Reverb.
- **Gameplay:** 112 BPM, Synthwave/Chiptune mit Oktav-Bass, Sidechain-Pad, Drums mit Fills, Puls-Arpeggio und Chiptune-Lead.
- **Drei Stems:** `base`, `drive` und `lead` laufen sample-synchron. Sie werden nach Spielzeit eingeblendet: `drive` wird bis 1:30 voll, `lead` kommt ab 2:30 dazu.
- **Ducking:** In Pause, Level-up und Einstellungen wird die Musik leiser. Wo OpenAL-EFX verfügbar ist, kommt ein Tiefpass dazu.
- **Nahtlose Loops:** Noten, Delay-, Reverb- und DC-Filter-Ausklänge laufen über das Loop-Ende zurück an den Anfang (zweiter Durchlauf). So entsteht kein hörbarer Übergang.
- **Lautstärke:** Die Peaks der Stems summieren sich auf unter 1. Der volle Mix erreicht Peak 0,71.
- **Laden:** Die Musik wird in einem `love.thread` gerendert (Desktop ca. 5 s, das Menü zuerst). Das Spiel startet sofort, die Musik blendet ein, sobald sie fertig ist.
- **Speicher:** ca. 11 MB (16 Bit, Mono, 44,1 kHz).

### Einstellungen

Im Hauptmenü und im Pausenmenü unter „Einstellungen“ (Audio):
- Master-Lautstärke
- Musik
- Soundeffekte
- Stumm

Änderungen wirken sofort. Sie werden in `settings.txt` im LÖVE-Speicherordner gespeichert (Linux: `~/.local/share/love/neon-survivor/`).

### Anhören ohne LÖVE

```bash
luajit tools/export_audio.lua audio_export
```

Das schreibt alle Effekte, alle Musik-Stems (je zwei Loops, um die Nahtstelle zu prüfen) und den vollen Gameplay-Mix als WAV-Dateien.

### Mobile (Android/iOS)

Vorbereitet sind:
- Touch-Joystick und tippbare Menüs
- Pause-Button
- automatische Pause bei Fokusverlust
- kein „Beenden“-Menüpunkt auf iOS
- schmale Bildschirme: Level-up-Karten untereinander, Zeitanzeige versetzt
- Audio: Source-Pools werden erst bei Bedarf befüllt (insgesamt ca. 30 Sources), die Musik wird im Thread gerendert
- Auf iOS läuft LuaJIT ohne JIT, das Rendern der Musik dauert dort deutlich länger. Dann `config.audio.musicSampleRate = 22050` setzen. Das halbiert Rechenzeit und Speicher.

Für einen Build das Projekt als `.love` packen und mit [love-android](https://github.com/love2d/love-android) bzw. dem iOS-Xcode-Projekt von LÖVE bauen.

## Test

LÖVE wird für den automatischen Test nicht gebraucht, nur LuaJIT:

```bash
luajit tools/headless_test.lua [runs] [seed]
```

Der Test stubbt die LÖVE-API und prüft jeden Zeichenaufruf auf gültige Zahlen (nil/NaN). Ein Bot spielt komplette Runden. Getestet werden außerdem:
- Menü, Pause, Mausklick, Touch-Auswahl im Hochformat, Größenänderung, Beenden
- Audio: Samples und Lautstärken im gültigen Bereich, Voice-Limit, Musikwechsel zwischen Menü, Spiel und Game over
- Einstellungen: Slider per Taste und Klick, Stumm, Speichern und Neuladen
- Grafik: alle Effekte aus (ohne Canvas) und alle auf Maximum, Shader-Uniforms gültig

Umgebungsvariablen:

| Variable | Wirkung |
|---|---|
| `NODRAW=1` | zeichnet nur einmal pro Sekunde (schnell, gut fürs Balancing) |
| `RANDOMPICK=1` | Bot wählt Upgrades zufällig |
| `VERBOSE=1` | zeigt Fortschritt pro Spielminute |

## Balancing

Alle Werte stehen in `src/config.lua`. Den Stand von Hand gemessen mit dem Bot (`NODRAW=1`):

| Upgrade-Wahl des Bots | Ergebnis |
|---|---|
| sinnvoll priorisiert | gewinnt in 5 von 6 Runden |
| zufällig | stirbt zwischen 5:40 und 8:20 oder gewinnt knapp |
