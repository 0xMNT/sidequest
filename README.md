# Neon Survivor

Ein wellenbasiertes 2D-Action-Roguelite mit [LÖVE](https://love2d.org/) und Lua.
Überstehe 20 Wellen und vier Bosse. Zwischen den Wellen baust du im Shop mit der Währung **Flux** deinen Build: Waffen, Waffen-Upgrades, Module, Attribute und Spezialteile.
Die Grafik besteht nur aus geometrischen Formen, Neonfarben und Partikeln. Soundeffekte werden zur Laufzeit synthetisiert. Der Soundtrack ist eine eigene Komposition, die das Skript `tools/render_music.lua` offline als OGG rendert. Es gibt keine fremden Assets oder Samples.

Die Texte im Spiel sind auf Englisch.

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

## Hauptmenü

- **Play** startet einen Run. Gibt es einen Spielstand, öffnet „Play“ eine zweite Seite mit **Continue · Wave N** und **New Run**.
- **Settings** enthält Audio, Grafik und die Seite **Controls** mit allen Belegungen für Tastatur, Controller und Touch. Die Steuerungshinweise stehen nicht mehr im Hauptmenü.
- **Quit** (nicht auf iOS).

## Steuerung

### Im Kampf

| Aktion | Tastatur | Controller | Touch / Maus |
|---|---|---|---|
| Bewegen | WASD oder Pfeiltasten | linker Stick / Steuerkreuz | Finger ziehen (schwebender Joystick) |
| Angriff | automatisch, jede Waffe für sich | automatisch | automatisch |
| Pause | Esc oder P | Start | Pause-Symbol oben rechts |
| Vollbild | F11 oder Alt+Enter | – | – |

### Im Shop

| Aktion | Tastatur | Controller | Touch / Maus |
|---|---|---|---|
| Fokus bewegen | Pfeiltasten / WASD | Steuerkreuz | Zeigen |
| Angebot kaufen | 1–4 oder Enter auf dem Angebot | A | Karte anklicken / antippen |
| Angebot sperren / entsperren | L | X | Schloss auf der Karte, Rechtsklick |
| Neu würfeln (Reroll) | R | Y | Button „Neu würfeln“ |
| Waffe/Modul/Fundstück verwalten | Enter auf dem Slot | A | Slot anklicken / antippen |
| Werteansicht | Tab | LB | Button „Werte“ |
| Nächste Welle starten | N | RB | Button „Welle starten“ |
| Popup / Werte schließen | Esc oder Backspace | B | außerhalb tippen |

Das Spiel pausiert automatisch, wenn das Fenster den Fokus verliert.

## Spielablauf

1. **Welle:** 30 s (Welle 1) bis 90 s (Welle 20). Gegner kommen dichter, zäher und schneller. Alle 18 s erscheint ein Ring aus Gegnern.
2. **Wellenende:** Übrige Gegner zerfallen, liegendes Flux fliegt automatisch zu dir. Du bekommst den Wellenbonus.
3. **Shop:** Die Simulation ist angehalten. Du kaufst, würfelst neu, sperrst, kombinierst und verkaufst, so lange du willst. Die nächste Welle startet erst auf deinen Befehl.
4. **Boss:** Welle 5, 10, 15 und 20. Die Welle endet, wenn der Boss fällt. Überschreitet der Kampf die Wellendauer, rastet der Boss aus (schneller, häufigere Angriffe).
5. **Sieg:** nach dem Boss in Welle 20. **Game over:** bei 0 LP (außer mit Phönix-Protokoll).

Zu Beginn jeder Welle hast du volle LP. Es gibt keine Level-ups im Kampf: Fortschritt entsteht nur im Shop.

### Gegner

| Gegner | Form | Eigenschaft |
|---|---|---|
| Normal | roter Kreis | ausgewogen |
| Schnell | oranges Dreieck | schneller als du, wenig LP (ab Welle 3) |
| Zäh | violettes Sechseck | langsam, viele LP, mehr Flux (ab Welle 4) |
| Bosse | Achteck, Fünfeck, Siebeneck, Zehneck | Ansturm mit Vorwarnlinie, Geschossringe, Spiralen, Beschwörungen |

### Flux (Währung)

- Besiegte Gegner lassen goldene Dreiecks-Splitter fallen. In deinem Sammelradius fliegen sie zu dir.
- **Wellenbonus:** 8 + 2 × Welle. **Bossbonus:** +40, dazu ein großer Flux-Regen beim Tod des Bosses.
- Nicht ausgegebenes Flux bleibt erhalten.
- **Gegen Inflation:** Flux pro Kill sinkt mit der Welle (`1 / (1 + 0,05 × (Welle − 1))`), während die Zahl der Gegner steigt. Shop-Preise steigen linear um 6 % pro Welle. Der Flux-Katalysator lässt sich höchstens zweimal kaufen, der Zinskern zahlt höchstens 25 Flux pro Welle.

### Shop

- **Vier Angebote** pro Seite aus fünf Kategorien: neue Waffe, Waffen-Upgrade (nur für Waffentypen, die du besitzt), Modul, Attribut, Spezialteil (selten).
- Jede Karte zeigt Name, Symbol, Seltenheit, Typ, Element, Beschreibung, konkrete Werte, Preis und die **Wirkung auf deinen Build**, z. B. „Kampfkraft 220 → 310“, „Schaden 108 % → 124 %“, „Synergie: Zersplittern!“ oder „Kombinierbar mit vorhandener Waffe“.
- Mehrere Käufe hintereinander sind möglich. Ein Kauf schließt den Shop nicht und startet keine Welle. Gekaufte Karten werden als „Verkauft“ markiert. Neue Angebote gibt es nur durch Reroll oder nach der nächsten Welle.
- Rot markiert: zu wenig Flux. Mit Hinweis: kein Slot frei, schon vorhanden, Maximalstufe.
- **Reroll:** kostet 5 Flux, jeder weitere Reroll im selben Shop +3. Der Aufschlag setzt sich nach jeder Welle zurück. Die Kosten stehen immer auf dem Button. Unbegrenzt, solange das Flux reicht.
- **Seltenheit:** Die Chancen auf Selten, Episch und Legendär steigen mit der Welle und mit dem Attribut Glück.
- **Sperren:** kostenlos. Gesperrte Angebote bleiben bei Rerolls und über die nächste Welle hinweg erhalten. Sie leuchten cyan und tragen ein geschlossenes Schloss.

### Waffen

Sechs Slots, Duplikate erlaubt. Stufen: Gewöhnlich, Selten, Episch, Legendär (mehr Schaden, kürzere Abklingzeit, stärkere Spezialwirkung).

| Waffe | Element | Verhalten |
|---|---|---|
| Plasma-Laser | Feuer | durchdringender Strahl bis zur vollen Reichweite, setzt in Brand |
| Kettenblitz | Blitz | springt zwischen Gegnern, Schaden fällt je Sprung, betäubt kurz |
| Frostkanone | Eis | Geschoss verlangsamt, drei Treffer frieren ein (gefrorene Gegner machen keinen Kontaktschaden) |
| Clusterbomben | Explosion | Bombe im Bogen, Flächenschaden, zerfällt in Bomblets |
| Orbitalsatelliten | Energie | kreisen um dich, Kontaktschaden mit Rückstoß; mehrere Orbital-Waffen bilden eigene Ringe |
| Energiepuls | Kinetik | Schockwelle um dich, starker Rückstoß, löscht feindliche Geschosse |

Jede Waffe hat eigene Effekte (Strahl, Zickzack-Blitz, Eisdiamanten, Bombenbogen mit Zielmarker, Satelliten, Schockring) und einen eigenen Sound. Höhere Stufen klingen tiefer und sehen breiter aus.

- **Kombinieren:** Zwei gleiche Waffen gleicher Stufe ergeben eine Waffe der nächsten Stufe. Der Slot zeigt dann ein goldenes Dreieck. Das Popup zeigt vorher die Werte alt → neu.
- **Verkaufen:** für 50 % des Grundwerts. Die letzte Waffe lässt sich nicht verkaufen.

### Module (6 Slots, je einmal)

| Modul | Wirkung |
|---|---|
| Overclock | +30 % Angriffstempo, −12 % Schaden |
| Glass Core | +40 % Schaden, −30 % max. LP |
| Splitter | Frostgeschosse teilen sich beim Treffer, Bomben +2 Bomblets |
| Recycler | 30 % Chance auf zusätzliches Flux pro Gegner |
| Resonance | pro weiterer Waffe gleichen Elements +12 % Schaden, +8 % Angriffstempo |
| Emergency Shield | unter 30 % LP: 3 s unverwundbar (alle 40 s) |
| Würfelchip | ein Gratis-Reroll pro Shop, Reroll-Aufschlag halbiert |
| Zinskern | nach jeder Welle +10 % deines Flux (max. 25) |
| Gravitonfeld | +60 % Sammelradius, Flux fliegt schneller |

Module lassen sich für 50 % ihres Preises verkaufen.

### Element-Synergien

Synergien ändern die Mechanik, nicht nur Zahlen. Sie sind aktiv, sobald beide Waffentypen ausgerüstet sind:

| Synergie | Waffen | Wirkung |
|---|---|---|
| Zersplittern | Frost + Cluster | Explosionen zerschlagen gefrorene Gegner unter 35 % LP. Sie zerplatzen in vier Eissplitter, die weitere Gegner kühlen. |
| Flächenbrand | Laser + Cluster | Brennende Gegner explodieren beim Tod und entzünden ihre Umgebung (Kettenreaktion). |
| Supraleiter | Frost + Kettenblitz | +2 Sprünge, von unterkühlten Gegnern springt der Blitz doppelt so weit. |
| Strahlengitter | Laser + Orbital | Jeder Laserschuss verbindet alle Satelliten zu einem schneidenden Strahlenring. |

### Attribute und Spezialteile

- **Attribute:** max. LP, Regeneration, Panzerung (zieht Schaden flach ab, höchstens 75 %), Tempo, Schaden, Angriffstempo, Fläche (Radius und Reichweite), Sammelradius, Glück. Der Wert steigt mit der Seltenheit.
- **Spezialteile:** Nanopanzer (+20 LP, +2 Panzerung), Prototyp-Kern (wertet eine zufällige Waffe um eine Stufe auf), Phönix-Protokoll (einmalige Wiederbelebung mit 50 % LP und Schockwelle), Flux-Katalysator (+20 % Flux, max. 2).

### Kisten und Power-ups

Während einer Welle erscheinen alle 18–30 s Kisten in 220–480 Einheiten Abstand. Liegt eine Kiste außerhalb des Bildes, zeigt ein magentafarbener Indikator am Bildrand die Richtung: eine runde Plakette mit Kistensymbol, ein Pfeil und ein dezenter Puls. Er hält Abstand zu Rand und HUD und blendet aus, sobald die Kiste sichtbar ist. Nach 25 s verschwinden die Kisten. Inhalt:

- Flux, Reparatur (35 % LP), Waffe, Modul
- Power-ups: Overdrive (+60 % Angriffstempo), Phasenschild (unverwundbar), Flux-Magnet, Zeitlupe (Gegner und Geschosse 60 % langsamer), Überladung (+50 % Schaden), Schockwelle

Eine gefundene Waffe oder ein Modul wird ausgerüstet, wenn ein Slot frei ist. Sonst landet der Fund unter **Fundstücke** (bis zu 4). Im Shop entscheidest du: ausrüsten oder in Flux umwandeln (35 % des Werts). Bestehende Ausrüstung wird nie stillschweigend ersetzt. Ist auch der Fundstücke-Speicher voll, wird der Fund sofort in Flux umgewandelt und angezeigt.

### Speichern

Der Run wird beim Öffnen des Shops und nach jeder Shop-Transaktion gespeichert (`run.lua` im LÖVE-Speicherordner). Im Hauptmenü öffnet „Play“ dann eine Seite mit „Continue · Wave N“ und „New Run“. Fortgesetzt wird im Shop vor dieser Welle. Ein Abbruch mitten in der Welle setzt also auf den Stand davor zurück. Nach Sieg oder Game over wird der Spielstand gelöscht.

Der Spielstand wird in einer leeren Umgebung geladen (kein Code-Zugriff) und vollständig validiert: Slots, Stufen, eindeutige Module, Angebote, keine negativen oder gebrochenen Flux-Werte. Ein ungültiger Spielstand wird ignoriert.

## Projektstruktur

```
main.lua               Einstieg: verbindet LÖVE-Callbacks mit Eingabe, Logik und Darstellung
conf.lua               Fenster- und Modulkonfiguration
src/config.lua         Zentrale Werte: Spieler, Gegner, Wirtschaft, Kisten, Farben, Audio, Effekte
src/data/waves.lua     20 Wellen und 4 Bosse, aus wenigen Kurven erzeugt
src/data/weapons.lua   Waffentypen, Stufen-Skalierung, Elemente
src/data/items.lua     Attribute, Waffen-Upgrades, Module, Spezialteile, Power-ups
src/game.lua           State-Machine, Wellen, Flux, Shop-Steuerung, Speichern; kein Zeichnen
src/economy.lua        Flux: verdienen, ausgeben (validiert), Preise, Belohnungen
src/inventory.lua      Waffen-, Modul- und Fundstück-Slots; Kombinieren
src/shop.lua           Angebote, Seltenheit, Reroll, Sperren, Kauf, Verkauf (alles validiert)
src/build.lua          Abgeleitete Werte aus Attributen, Modulen, Waffen; Synergien; Build-Vorschau
src/run.lua            Run-Zustand: Anlegen, Validieren, Serialisieren, Laden/Speichern
src/combat.lua         Waffenverhalten, Statuseffekte, Explosionen, Synergien
src/boss.lua           Boss-Angriffe
src/crates.lua         Kisten, Inhalte, Power-ups
src/player.lua         Spieler: Bewegung, Schaden mit Panzerung
src/enemy.lua          Gegner und Bosse mit Statuseffekten
src/projectile.lua     Geschosse (Frost, Eissplitter)
src/spawner.lua        Spawnen pro Welle
src/input.lua          Tastatur, Gamepad, Touch-Joystick → Bewegungsvektor und abstrakte Aktionen
src/render.lua         Welt: Staub, Kisten, Flux, Gegner, Waffeneffekte, Geschosse, Spieler, Partikel
src/ui.lua             HUD, Pause/Ende, Einstellungen, Shop, Inventar, Popups, Werteansicht, Treffertests
src/menu.lua           Hauptmenü: Hintergrund, Motiv, Titel, Übergänge, Button-Widget
src/typo.lua           Schriften: Pixelschrift und TrueType, gemeinsame Text-API
src/fx.lua             Visuelle Effekte aus Gameplay-Events
src/post.lua           Hintergrund-Shader und Postprocessing (Bloom, CRT)
src/shaders.lua        GLSL-Quellen (GLSL ES 1.00 kompatibel)
src/font.lua           Prozedurale Pixelschrift (ImageFont aus Bitmaps im Code)
src/tween.lua          Springs und Easing
src/shapes.lua         Neon-Formen für render.lua und ui.lua
src/settings.lua       Einstellungen dauerhaft speichern (settings.txt)
src/audio/             Synthese und Sounddesign der Effekte, Wiedergabe (siehe Audio)
assets/music/          Soundtrack (OGG, gerendert von tools/render_music.lua)
tools/test_logic.lua   Unit-Tests für Wirtschaft, Shop, Inventar und Speichern
tools/headless_test.lua  Automatischer Spieltest ohne LÖVE mit Bot
tools/export_audio.lua   Exportiert alle Soundeffekte als WAV
tools/render_music.lua   Komposition und Offline-Rendering des Soundtracks (tools/music/dsp.lua)
tools/check_music.lua    Prüft Loop-Länge, Naht und Pegel der OGG-Dateien
tools/shots.lua          Screenshot-Durchlauf im echten LÖVE (NEON_SHOTS=1 love .)
tools/check_shaders.lua  Kompiliert alle Shader mit glslangValidator
```

### Architektur

- **Getrennte Schichten:** Wirtschaft (`economy`), Inventar (`inventory`), Shop (`shop`), Wellen (`data/waves`, `spawner`) und Kampf (`combat`, `boss`) sind eigene Module. `economy`, `inventory`, `shop`, `build` und `run` brauchen kein LÖVE und sind isoliert testbar.
- **Validierte Transaktionen:** Kauf, Reroll, Verkauf, Kombinieren und Fundstück-Aktionen prüfen zuerst und ändern dann. Ein Fehlschlag lässt den Run unverändert und erzeugt ein `deny`-Event (Wackeln und Ton). Ausgeben akzeptiert nur ganze, nicht negative Beträge, der Kontostand kann nie negativ werden. Gekaufte Angebote sind gesperrt, ein Doppelkauf ist unmöglich.
- **Logik und Darstellung sind getrennt.** `game.lua` und die Entitäten rufen kein `love.graphics` auf. `render.lua` und `ui.lua` lesen den Zustand nur. Alle Rückmeldungen laufen über Events (`fire`, `hit`, `kill`, `explosion`, `buy`, `reroll`, `lock`, `combine`, `crate`, `wavestart`, `waveclear`, `bossspawn` …), die `main.lua` an Audio, FX und UI verteilt.
- **Eingaben sind abstrakt.** `input.lua` liefert einen Bewegungsvektor und Aktionen wie `confirm`, `reroll`, `lock`, `stats` oder `next`. Die Logik weiß nicht, ob die Eingabe von Tastatur, Controller oder Touch kommt.
- **Datengetrieben:** Preise, Belohnungen, Reroll-Kosten, Seltenheitskurven, Kategorien-Gewichte, Kistenintervalle und Inhalte stehen in `config.economy` und `config.crates`. Waffen, Module und Wellen stehen in `src/data/`.
- **Framerate-unabhängig:** delta time, `dt` auf 1/20 s begrenzt.
- **Die Darstellung skaliert.** Logische Höhe 720, Breite folgt dem Seitenverhältnis. Der Shop hat ein breites Layout (Inventar nebeneinander) und ein schmales für Hochformat (2×2-Karten, Inventar untereinander).

## Grafik und Game Feel

### Stil

- **Palette** (`config.colors`): tiefes Indigo als Grund, Cyan für den Spieler, warme Farben für Gegner, Gold für Flux, Magenta für Bosse und Akzente. Jedes Element hat eine eigene Farbe (Feuer orange, Blitz blassblau, Eis hellcyan, Explosion gold, Energie violett, Kinetik grün).
- **Typografie** (`src/typo.lua`): zwei Schriftfamilien ohne Asset-Dateien.
  - Für Titel, Überschriften und große Zahlen gibt es eine eigene 5×7-Pixelschrift (`src/font.lua`). Sie ist als Bitmaps im Code definiert. Die Punkte rasten auf ganze Bildschirmpixel ein.
  - Für Fließtext, Buttons und kleine Texte dient die eingebaute TrueType-Schrift von LÖVE (Bitstream Vera Sans). Sie ist ruhiger und auch klein gut lesbar.
  - Bei beiden Schriften ist `y` die Oberkante der Großbuchstaben, damit Layouts beide mischen können.
- **Panels:** Shop-Karten und Slots haben abgeschrägte Ecken. Menü-Buttons und Einstellungen sind abgerundet.
- **Körper mit Tiefe** (`src/solid.lua`): Spieler, Gegner, Flux, Kisten, Satelliten und Frostgeschosse sind gefüllte, facettierte Formen.
  - Ein festes Licht von oben links beleuchtet jede Kante als eigene Facette. Zur Mitte hin geht sie in einen hellen Energiekern über.
  - Kanten, die nach unten zeigen, werden extrudiert und bilden eine dunklere Seitenwand. Darunter liegt ein weicher Bodenschatten.
  - Eine dunkle Außenkante trennt überlappende Körper, eine helle Kante markiert die beleuchtete Seite.
  - Innere Elemente sind animiert: der Ring der Drohne pulsiert, im Sechseck dreht ein Innen-Sechseck gegenläufig, Bosse haben mehrere gegenläufige Ebenen.
  - Glow ist reduziert: Nur Bosse haben einen Halo, und Bloom ist schwächer eingestellt.
- **Gegner bleiben unterscheidbar:** rote Kugel-Drohne, oranges Dreieck, violettes Sechseck, Bosse mit eigenen Polygonen.

### Hauptmenü (`src/menu.lua`)

- **Hintergrund-Shader** (`S.menu`):
  - langsam fließende, domänen-verzerrte Farbverläufe in Violett, Blau und Türkis
  - feine Konturwellen, ein atmender Lichthof hinter dem Motiv und gelegentliche Lichtimpulse
  - Vignette, eine langsam rollende Helligkeitswelle und dezentes Film Grain
  - Bei niedrigen Partikel- und Bloom-Werten rechnet der Shader mit weniger Noise-Oktaven.
- **Motiv:** ein schwebender Energiekern.
  - Aufbau: eine Sechseck-Hülle mit Facetten, ein gegenläufig drehendes Dreieck und ein pulsierender Kern.
  - Drei geneigte Umlaufbahnen tragen Satelliten mit Leuchtspuren. Satelliten hinter dem Kern sind dunkler und kleiner.
  - Alle paar Sekunden sendet der Kern einen Lichtimpuls aus.
- **Atmosphäre:** schwebende, langsam rotierende geometrische Formen in drei Tiefenebenen und aufsteigender Staub. Dazu kommt eine Parallaxe nach Mausposition mit langsamer Eigenbewegung.
- **Titel:** Pixelschrift in Cyan mit Wellenbewegung pro Buchstabe und leichtem Magenta/Cyan-Versatz. Die Buchstaben fallen beim Start einzeln ein.
- **Buttons:**
  - Aufbau: gefüllte, abgerundete Flächen mit Lippe (Tiefe), weichem Schatten und Glanzverlauf.
  - Nur der fokussierte Button leuchtet. Er federt größer, und ein Pfeil links markiert ihn, damit der Fokus bei Controller-Bedienung klar ist.
  - „Play“ ist als Primäraktion türkis. Bestätigen drückt den Button sichtbar ein.
  - Pause, Game over und Einstellungen nutzen dasselbe Widget.
- **Übergänge:**
  - Beim Start blendet der Hintergrund aus Schwarz ein. Danach erscheint das Motiv mit Federung, der Titel fällt ein, und die Buttons folgen versetzt.
  - Zu den Einstellungen tritt das Motiv zurück, der Titel weicht nach oben aus, und die Einstellungskarte gleitet herein.
  - Bei „Play“ fliegt der Kern zur Bildmitte und schrumpft zum Spielerschiff, während der Menühintergrund in die Spielwelt überblendet.
- **Layout:** Im Querformat stehen Titel und Buttons links, das Motiv rechts. Im Hochformat ist alles zentriert und untereinander.

### Hintergrund und Postprocessing

| Stufe | Inhalt |
|---|---|
| Ferne Ebene (Shader) | dunkler Farbverlauf und Nebel, nur über die Zeit animiert. Kamera und Spieler verändern hier weder Farbe noch Form. |
| Mittlere Ebene (Screen Space) | wenig Staub in drei Tiefen und große, schwache Drahtgitter-Formen. Sie scrollen langsamer als die Welt (Parallax 0,12–0,4) und reagieren nicht auf Screen Shake. |
| Spielfläche (Shader) | Raster mit 64er- und 256er-Linien, fest in Weltkoordinaten verankert. Es scrollt mit der Kamera und dem Screen Shake und liefert so räumliche Referenzpunkte. Lokale Lichter (Spieler, Explosionen, Laser-Mündungen, Bomben, Frostgeschosse) heben die Linien an. Schockwellen (Explosionen, starke Kills, Treffer am Spieler, Bosse, Puls-Waffe, Kisten) biegen das Raster kurz und lassen es aufleuchten, höchstens 6 gleichzeitig. Am Wellenende läuft ein Lichtring durch das Raster. |
| Welt | Schatten, facettierte Körper, Effekte; dazu Screen Shake |
| Overlays (Screen Space) | Kistenindikatoren, UI |
| Bloom | Bright Pass und Gauß-Blur in 1/4-Auflösung (günstig auf Mobile). Er wirkt nur auf die Welt, die UI bleibt scharf. |
| CRT | Scanlines, Film Grain, sehr leichte chromatische Aberration am Rand, Vignette |
| Flash | additive Farbblitze bei Treffer, Wellenstart, Wellenende, Boss, Schockwelle, Sieg und Game over |

Sind CRT und Bloom auf 0 %, werden keine Canvases genutzt. Das ist der günstigste Pfad für schwache Geräte. Kompiliert ein Shader nicht, wird nur dieser Effekt ausgelassen.

### Game Feel

- **Gegner:** Sie wachsen beim Spawnen mit Überschwinger ins Bild und blitzen bei Treffern weiß. Statuseffekte sind sichtbar: gefroren (Eisschale), unterkühlt (Eisring), brennend (Flammenpunkte), betäubt (kreisende Funken).
- **Bosse:** eigene Formen mit rotierenden Innenringen, rote Vorwarnlinie vor dem Ansturm, pulsierender Rand im Rage-Modus, Boss-Leiste im HUD.
- **Waffen:** Strahl mit Glühkern, Zickzack-Blitze (eisblau bei Supraleiter), Eisdiamanten mit Spur, Bomben im Bogen mit Schatten und Zielmarker, rotierende Satelliten, Schockringe.
- **Explosionen und Kills:** Umrisse zerfallen in rotierende Splitter, dazu Funken, Lichtblitz und Ring. Treffer-Funken haben die Farbe des Elements.
- **Flux:** goldene Splitter springen aus Gegnern, fliegen mit Leuchtspur zum Spieler. Aufeinanderfolgende Pickups steigen tonal (Combo).
- **Schadenszahlen:** wachsen mit dem Schaden, starke Würfe gold, schnelle Treffer auf denselben Gegner werden zusammengefasst.
- **Screen Shake:** Trauma-Modell mit weichem Rauschen.
- **Kamera:** weich nachgeführt, mit leichtem Vorausblick in Bewegungsrichtung (höchstens 52 Einheiten, `config.camera`). Zwei Glättungsstufen erster Ordnung, deshalb schwingt nichts nach. Der Spieler sitzt beim Laufen etwas hinter der Bildmitte.
- **Bewegung:**
  - Eine kurze Leuchtspur hinter dem Schiff verjüngt sich und läuft nach dem Anhalten aus.
  - Energiepartikel hängen von der Geschwindigkeit ab: Menge, Größe und Tempo wachsen mit ihr.
  - Das Schiff streckt sich beim Beschleunigen, staucht beim Abbremsen und neigt sich in Kurven.
  - Es schwebt über seinem Schatten. Der Triebwerkskern wird mit der Geschwindigkeit heller.
- **Wellen:** Banner „Welle N“ beim Start (Bosswellen in Magenta mit Bossname), Strahlenkranz und Raster-Puls beim Wellenende.
- **Shop-Karten:** fallen versetzt mit Federung ins Bild; beim Reroll drehen sie sich um (Kartenrückseite); Kauf: Karte federt, „−Preis ◆“ steigt auf, „Verkauft“-Stempel springt auf; unbezahlbar: Karte wackelt mit Fehlerton; gesperrt: cyan Glow und Schloss-Animation. Seltenheit: Lauflicht am Rand, Funkeln und pulsierender Glow.
- **Slots:** federn bei Kauf, Kombinieren und Ausrüsten; Stufen-Punkte; goldenes Dreieck bei möglicher Kombination; Tooltip mit Werten.
- **HUD:** LP-Leiste mit verzögertem Schadensstück, Waffen-Leiste mit Abklingzeit, Power-ups mit Restzeit, Wellen-Timer (letzte 10 s gold), Flux-Zähler zählt animiert, Meldungen für Kistenfunde.

### Grafikoptionen

In den Einstellungen unter „Graphics“, je 0–100 % und gespeichert:
- Screen Effects (CRT: Scanlines, Grain, Aberration)
- Bloom
- Screen Shake
- Particles (steuert auch Sterne, Nebel-Detail, das Partikellimit, die Formen und den Staub im Menü)

Für schwache Hardware: Screen Effects und Bloom auf 0 % schalten nur die Canvases ab. Particles reduziert außerdem die Noise-Oktaven des Menü-Shaders.

### Performance

- Die Welt wird nach Blend-Modus gruppiert gezeichnet: erst alle additiven Glows, dann alle festen Formen. So bleibt das automatische Batching von LÖVE 11 wirksam.
- Gemessen (vor dem Wellen-Umbau) mit 320 Gegnern, 40 Projektilen, 150 Kristallen, 900 Partikeln und 60 Schadenszahlen: 18 Blend-Wechsel pro Frame, ca. 1,8 ms CPU für die Welt (LuaJIT, GPU gestubbt). Waffeneffekte kommen als eigene Blend-Gruppen dazu.
- Facettierte Körper laufen über einen Dreiecks-Batcher (`src/batch.lua`): ein gestreamtes Mesh, beschrieben per FFI, ein Draw-Call pro Objektgruppe. Pro Gegner bleiben drei bis vier Linienaufrufe für Kanten und Innenelement.
- Gemessen im echten LÖVE mit 350 Gegnern: ca. 5–7 ms CPU für `love.draw` (Desktop, LuaJIT). Den GPU-Anteil kann der Offscreen-Treiber nicht realistisch messen.

### Shader prüfen

```bash
luajit tools/check_shaders.lua
```

Das kompiliert alle Shader mit `glslangValidator` unter einem LÖVE-ähnlichen Header, für GLSL ES 1.00 (Mobile) und GLSL 1.20 (Desktop).

## Audio

### Überblick

| Schicht | Datei | Aufgabe |
|---|---|---|
| Synthese | `src/audio/synth.lua` | DSP für die Soundeffekte: Oszillatoren mit PolyBLEP, Noise, ADSR, FM, Filter, Delay, Reverb, Mastering |
| Sounddesign | `src/audio/sfx.lua` | Rezepte der Effekte |
| Soundtrack | `tools/render_music.lua`, `tools/music/dsp.lua` | Offline-Komposition und Stereo-DSP, rendert nach `assets/music/*.ogg` |
| Wiedergabe | `src/audio/manager.lua` | Source-Pools, Voice-Limit, Musik-Streaming, Crossfades, Schichten |
| Konfiguration | `config.audio` in `src/config.lua` | Lautstärken, Pools, Prioritäten, Musik-Tracks, Fades, Schichtkurven |

Die Spiellogik ruft nie Audio auf. `game.lua` erzeugt Events wie `fire`, `hit`, `kill`, `explosion`, `flux`, `buy` oder `wavestart`. `main.lua` reicht sie an `Audio.event` weiter. Der Manager liest den Spielzustand nur, um Track, Intensität und Ducking zu bestimmen.

### Soundeffekte

- Alle Effekte werden beim Start einmal gerendert (ca. 0,3 s) und als `SoundData` gecacht.
- Der Tonvorrat der Effekte ist A-Moll/A-Dur.
- **Menü:** weiche, runde „Glasperlen“-Ticks mit kurzem Raum (Navigation, Bestätigen, Zurück). Der Startsound ist eine luftige Schwellung in einen warmen Akkord.
- **Waffen:** je ein eigener Sound: Laser (zischender Sägezahn-Sweep), Kettenblitz (FM-Brummen mit Knistern), Frost (gläserner Ping), Cluster (Mörser-„Thoonk“ und Explosion, Bomblets heller), Puls (tiefes Wummern). Höhere Waffenstufen klingen tiefer. Dazu Einfrieren (Kristallknacken) und Zersplittern (Glasbruch).
- **Gegner:** Treffer und Tod klingen je Gegnertyp anders hoch. Sechsecke und Bosse explodieren hörbar größer.
- **Flux:** aufeinanderfolgende Pickups steigen eine pentatonische Leiter hinauf (Combo).
- **Shop:** Kauf (Münz-Doppelton), Verkauf (fallender Münzton), Reroll (Mischgeräusch), Sperren (mechanischer Klick, Entsperren tiefer), Fehler (tiefes Doppelsummen), Kombinieren (verschmelzende Töne in einen Akkord).
- **Welt:** Kiste, Power-up, Boss-Ankunft (tiefes Brüllen), Boss-Geschosse, Wellenende (Kadenz), Schild/Wiederbelebung, Gegnerring (Warnhorn).

Gegen Lautstärkespitzen und Clipping:
- Jeder Sound hat einen eigenen Pool. Insgesamt sind höchstens 16 Effekte gleichzeitig hörbar. UI-Sounds und Stinger (Priorität ≥ 4) dürfen das Limit überschreiten.
- Häufige Sounds haben einen Mindestabstand und eine leichte zufällige Tonhöhe.
- Sounds, die sich in kurzer Zeit häufen, werden automatisch leiser (Dichte-Abschwächung).
- Jeder Effekt bekommt einen DC-Filter, kurze Fades gegen Knackser und eine Peak-Normalisierung mit Headroom.

### Musik

Eigene Komposition in D-Moll mit phrygischen Farben. Sie verbindet Dark und Space Ambient mit hypnotischen elektronischen Schichten. Als Inspiration für Atmosphäre und Klang dienten die drei Referenzen: Blade-Runner-artige Ambience, Space-Ambient-Mix und Dark-Ambient-Soundfield. Melodien oder Aufnahmen wurden nicht übernommen. Alles ist synthetisiert, es gibt keine Samples.

| Zustand | Datei(en) | Musik |
|---|---|---|
| Hauptmenü, Einstellungen, Sieg | `menu_main.ogg` (96 s Loop) | Tiefe Drones, langsame Akkordflächen im CS-80-Stil mit Filterblüte, ein spärliches Glasmotiv mit Ping-Pong-Echo, ein ferner Brass-Swell, ein langsamer Sub-Herzschlag, Regen und Wind, langer Hall (9 s) |
| Wellen | `game_ambient/pulse/bass/seq.ogg` (80 s, 96 BPM, synchron) | Vier Schichten, nach Run-Fortschritt gemischt (siehe unten) |
| Shop | `game_ambient.ogg` | Nur die Ambient-Schicht des Wellen-Stücks, ohne Rhythmus. Die anderen Schichten laufen synchron weiter und kommen mit der nächsten Welle zurück. |
| Bosswelle | `boss_main.ogg` (40 s Loop) | Schwere Drums, verzerrtes Ostinato, dissonante Brass-Stabs, ein Tremolo-Cluster in kleinen Sekunden, Riser |
| Game over | `gameover_main.ogg` (26 s, einmalig) | Sinkende Akkorde und fallende Glastöne, die in einem langen Hall ausklingen |

**Schichten der Wellen-Musik** (`config.audio.music.layers`, nach Welle − 1 + Wellenfortschritt):

| Schicht | Inhalt | Einsatz |
|---|---|---|
| `ambient` | Drone, dunkle Pads, Luft, vereinzelte Glastöne | immer |
| `pulse` | weicher Four-on-the-floor-Puls, Offbeat-Pulsbass, leiser Shaker | ab Welle 1 (60 %), voll ab Welle 3 |
| `bass` | warmer, leicht verzerrter 16tel-Bass mit Oktav- und Quintsprüngen | ab Welle 3, voll ab Welle 9 |
| `seq` | dunkle Pluck-Sequenz mit Delay, Industrial-Drums (Snare mit Metallring, Hats, Clanks, Tom-Fills), zurückhaltendes Brass-Motiv in der zweiten Hälfte | ab Welle 6, voll ab Welle 13 |

- **Klang:** Stereo, 44,1 kHz.
  - Unison-Sägezähne liegen breit im Stereobild, dazu kommen analoger Drift und spätes Vibrato.
  - Die Filter sind Vierpol-Tiefpässe mit Hüllkurve. Bässe gehen durch eine Sättigung.
  - Als Hall dient ein 8-Kanal-FDN mit Diffusion und Dämpfung, dazu Ping-Pong-Delays.
- **Übergänge:**
  - Tracks blenden über etwa 2,5–3 s ineinander. Die Menümusik klingt beim Spielstart langsam aus.
  - Schichten gleiten mit 0,35 pro Sekunde, nichts startet oder stoppt abrupt.
  - Pause und Einstellungen senken die Musik ab, mit Tiefpass, wo OpenAL-EFX verfügbar ist.
- **Nahtlose Loops:**
  - Noten laufen über das Loop-Ende an den Anfang weiter. Delays und Hall rechnen zwei Durchläufe.
  - Durchgehende Schichten wie Drones und Rauschen werden per Equal-Power-Crossfade in sich selbst geblendet.
  - Die OGG-Dateien dekodieren sampelgenau auf die Loop-Länge (`tools/check_music.lua` prüft Länge und Naht).
- **Streaming:** Alle Tracks werden als `"stream"`-Sources geladen und starten sampelsynchron. Gestoppt werden sie erst, wenn ihr Pegel 0 ist. Es gibt keine Musiksynthese mehr beim Start. Das spart mehrere Sekunden CPU, was besonders auf Mobilgeräten zählt.
- **Größe:** ca. 6,5 MB (Vorbis q4).
- **Neu rendern:** `luajit tools/render_music.lua [menu|game|boss|gameover]` braucht ffmpeg mit libvorbis. Danach prüft `luajit tools/check_music.lua` Länge, Naht und Pegel.

### Einstellungen

Im Hauptmenü und im Pausenmenü unter „Settings“ (Audio):
- Master Volume
- Music
- Sound Effects
- Mute

Änderungen wirken sofort. Sie werden in `settings.txt` im LÖVE-Speicherordner gespeichert (Linux: `~/.local/share/love/neon-survivor/`).

### Anhören ohne LÖVE

```bash
luajit tools/export_audio.lua audio_export
```

Das schreibt alle Soundeffekte als WAV-Dateien. Die Musik liegt fertig in `assets/music/`.

### Mobile (Android/iOS)

Vorbereitet sind:
- Touch-Joystick und tippbare Menüs
- Pause-Button
- automatische Pause bei Fokusverlust
- kein „Beenden“-Menüpunkt auf iOS
- schmale Bildschirme: Shop mit 2×2-Karten und gestapeltem Inventar, Zeitanzeige versetzt, Popups und Werteansicht passen sich an
- Audio: Source-Pools werden erst bei Bedarf befüllt (insgesamt ca. 30 Sources). Die Musik wird gestreamt, im Spiel laufen bis zu vier Stems gleichzeitig, bei Crossfades kurz bis zu sechs.
- Das Hauptmenü funktioniert per Touch: große Buttons, Hochformat-Layout, keine Hover-Abhängigkeit.

Für einen Build das Projekt als `.love` packen und mit [love-android](https://github.com/love2d/love-android) bzw. dem iOS-Xcode-Projekt von LÖVE bauen.

## Test

LÖVE wird für die Tests nicht gebraucht, nur LuaJIT.

### Unit-Tests (Wirtschaft, Shop, Inventar, Speichern)

```bash
luajit tools/test_logic.lua
```

Geprüft wird unter anderem: kein negativer oder gebrochener Kontostand, kein Doppelkauf, keine Käufe ohne freien Slot, Waffen-Limit 6, eindeutige Module, Kombinieren nur bei gleicher Stufe (nicht über Legendär), Verkauf nicht der letzten Waffe, Reroll-Kosten steigen und setzen sich nach der Welle zurück, gesperrte Angebote überleben Reroll und Welle, Würfelchip, Seltenheit steigt mit Welle und Glück, 500 Angebotsseiten ohne ungültige Angebote, Build-Vorschau mit Synergien, Speichern und Laden identisch, manipulierte Spielstände werden abgelehnt.

### Spieltest mit Bot

```bash
luajit tools/headless_test.lua [runs] [seed]
```

Der Test stubbt die LÖVE-API und prüft jeden Zeichenaufruf auf gültige Zahlen. Ein Bot spielt komplette Runs über 20 Wellen und nutzt im Shop die echten Eingabewege: kaufen (1–4), sperren (Klick und L), Reroll (R), kombinieren und verkaufen über Popups, Fundstücke ausrüsten oder umwandeln, Werteansicht, nächste Welle (N). Nach jeder Shop-Aktion prüft er die Run-Invarianten und dass der Spielstand auf der Platte identisch ist.

Außerdem: Hauptmenü per Klick auf die echte Button-Position, Übergang ins Spiel, Seite „Controls“, Fortsetzen über die „Play“-Seite, Shop im Hochformat per Touch, alle sechs Waffen auf Legendär mit allen Synergien (alle Waffensounds müssen erklingen), Boss-Welle, Kisten mit vollem Inventar (keine Ersetzung, Fundstücke, dann Flux), Pause und Einstellungen, Grafik aus/an, Game over, Beenden. Musik: Menü-Track, sanfter Übergang ins Spiel, Schichten in Welle 1, Boss-Track in der Bosswelle, nur Ambient im Shop, Game-over-Track einmalig, Neustart.

### Visuelle Prüfung im echten LÖVE

```bash
NEON_SHOTS=1 love .                          # Querformat
NEON_SHOTS=1 NEON_SHOTS_SIZE=720x1280 love . # Hochformat
```

Ein Skript bedient das Spiel: Menü, Fokus, Einstellungen, Controls, Spielstart, Welle, Shop, Popup, Werte, Pause, Fortsetzen. Es speichert Screenshots in den LÖVE-Speicherordner unter `shots/`. Ohne Bildschirm geht das mit `SDL_VIDEODRIVER=offscreen`.

| Variable | Wirkung |
|---|---|
| `NODRAW=1` | zeichnet nur einmal pro Sekunde (schnell, gut fürs Balancing) |
| `RANDOMPICK=1` | Bot kauft zufällig statt priorisiert |
| `VERBOSE=1` | Zeile pro Welle: Kills, gesammeltes Flux, Bonus, niedrigste LP, Kontostand, Kampfkraft, Waffen |

## Balancing

Die zentralen Stellschrauben:

| Wo | Was |
|---|---|
| `src/data/waves.lua` | Dauer, Spawn-Intervall, LP/Tempo/Schaden-Skalierung, Flux pro Kill, Bursts, Boss-Werte |
| `config.economy` | Startkapital, Wellen- und Bossbonus, Inflation, Verkaufsquote, Reroll, Seltenheitskurven, Kategorien |
| `src/data/weapons.lua` | Grundwerte und Stufen-Skalierung jeder Waffe |
| `src/data/items.lua` | Attribute, Module, Spezialteile, Power-ups |

Stand der Bot-Messungen (`NODRAW=1`, je ein Run pro Seed, vor der letzten Erhöhung der Boss-LP):

| Bot | Ergebnis |
|---|---|
| priorisierte Käufe (Seeds 7, 11) | gewinnt; Kontostand spät 300–900 Flux |
| zufällige Käufe (Seeds 3, 5) | einmal Sieg, einmal Game over in Welle 8 |

Der Bot weicht sehr gut aus. Menschliche Spieler werden mehr Treffer einstecken.
