# Neon Survivor

Ein kleines 2D-Survival-Roguelite mit [LÖVE](https://love2d.org/) und Lua.
Überlebe zehn Minuten gegen immer mehr Gegner. Du greifst automatisch an, sammelst Erfahrung und wählst bei jedem Levelaufstieg eines von drei Upgrades.
Die Grafik besteht nur aus geometrischen Formen, Neonfarben und Partikeln. Es gibt keine externen Assets.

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
src/render.lua      Zeichnet die Welt (Raster, Entitäten, Partikel, Schadenszahlen)
src/ui.lua          HUD, Menüs, Level-up-Karten, Treffertests für Maus/Touch
src/shapes.lua      Neon-Formen, die render.lua und ui.lua gemeinsam nutzen
tools/headless_test.lua  Automatischer Test ohne LÖVE (siehe unten)
```

Zur Struktur aus der Vorgabe kommen drei Dateien hinzu:
- `render.lua` trennt die Weltdarstellung von der Logik.
- `shapes.lua` vermeidet doppelten Zeichencode in `render.lua` und `ui.lua`.
- `tools/headless_test.lua` testet das Spiel automatisch.

### Architektur

- **Logik und Darstellung sind getrennt.** `game.lua` und die Entitäten rufen kein `love.graphics` auf. `render.lua` und `ui.lua` lesen den Zustand nur und ändern ihn nie. Das erleichtert spätere Erweiterungen, zum Beispiel einen Server-seitigen Multiplayer oder Replays.
- **Eingaben sind abstrakt.** `input.lua` liefert einen Bewegungsvektor und Aktionen wie `up`, `confirm`, `pause` oder `choice1`. Die Logik weiß nicht, ob die Eingabe von Tastatur, Controller oder Touch kommt.
- **Werte sind datengetrieben.** Neue Gegner, Upgrades oder Spawn-Phasen sind Einträge in `src/config.lua`. Ein neuer Gegner braucht nur `shape`, `color` und seine Werte. Ein Upgrade verändert über `stat` mit `mult` oder `add` einen Spielerwert.
- **Die Bewegung ist framerate-unabhängig.** Sie nutzt delta time. `dt` ist auf 1/20 s begrenzt, damit nach Rucklern nichts durch Wände tunnelt.
- **Die Darstellung skaliert.** Die logische Höhe ist 720 Einheiten, die Breite folgt dem Seitenverhältnis. Es gibt keine schwarzen Ränder. Schriften werden in echter Pixelgröße gerastert und bleiben deshalb scharf.

### Mobile (Android/iOS)

Vorbereitet sind:
- Touch-Joystick und tippbare Menüs
- Pause-Button
- automatische Pause bei Fokusverlust
- kein „Beenden“-Menüpunkt auf iOS
- schmale Bildschirme: Level-up-Karten untereinander, Zeitanzeige versetzt

Für einen Build das Projekt als `.love` packen und mit [love-android](https://github.com/love2d/love-android) bzw. dem iOS-Xcode-Projekt von LÖVE bauen.

## Test

LÖVE wird für den automatischen Test nicht gebraucht, nur LuaJIT:

```bash
luajit tools/headless_test.lua [runs] [seed]
```

Der Test stubbt die LÖVE-API und prüft jeden Zeichenaufruf auf gültige Zahlen (nil/NaN). Ein Bot spielt komplette Runden. Getestet werden außerdem Menü, Pause, Mausklick, Touch-Auswahl im Hochformat, Größenänderung und Beenden.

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
