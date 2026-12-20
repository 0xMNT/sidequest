# Neon Survivor

Ein wellenbasiertes 2D-Action-Roguelite mit [LÖVE](https://love2d.org/) und Lua.
Überstehe 20 Wellen und vier Bosse. Zwischen den Wellen baust du im Shop mit der Währung **Flux** deinen Build: Waffen, Waffen-Upgrades, Module, Attribute und Spezialteile.
Die Grafik ist ein prozeduraler Print-Stil im Bauhaus-Geist: flache geometrische Formen auf warmem Papier, Tuschekonturen und harte Schatten. Soundeffekte werden zur Laufzeit synthetisiert. Der Soundtrack ist eine eigene Komposition, die das Skript `tools/render_music.lua` offline als OGG rendert. Es gibt keine fremden Assets oder Samples.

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
- **Sperren:** kostenlos. Gesperrte Angebote bleiben bei Rerolls und über die nächste Welle hinweg erhalten. Sie haben einen blauen Innenrahmen, einen kräftigeren Tuscherahmen und ein geschlossenes Schloss.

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

Während einer Welle erscheinen alle 18–30 s Kisten in 220–480 Einheiten Abstand. Liegt eine Kiste außerhalb des Bildes, zeigt ein Indikator am Bildrand die Richtung: eine runde Kartonplakette mit Tuscherand und Kistensymbol, ein Tuschepfeil und ein dezenter Ringpuls. Er hält Abstand zu Rand und HUD und blendet aus, sobald die Kiste sichtbar ist. Nach 25 s verschwinden die Kisten. Inhalt:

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
src/render.lua         Welt: Kisten, Flux, Gegner, Waffeneffekte, Geschosse, Spieler, Partikel
src/ui.lua             HUD, Pause/Ende, Einstellungen, Shop, Inventar, Popups, Werteansicht, Treffertests
src/menu.lua           Hauptmenü: Hintergrund, Motiv, Titel, Übergänge, Button-Widget
src/typo.lua           Schriften: geometrische Groteske und TrueType, gemeinsame Text-API
src/geofont.lua        Prozedurale geometrische Groteske (Vektorpfade → ImageFont)
src/fx.lua             Visuelle Effekte aus Gameplay-Events
src/post.lua           Papier-Hintergrund (Shader) und Frame-Hooks, kein Postprocessing
src/shaders.lua        GLSL-Quellen (GLSL ES 1.00 kompatibel)
src/tween.lua          Springs und Easing
src/shapes.lua         Regelmäßige Formen für render.lua und ui.lua
src/solid.lua          Flache Körper: harte Schatten, Zwei-Ton-Facetten, Squash and Stretch
src/batch.lua          Dreiecks-Batcher (gestreamtes Mesh, FFI)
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

### Stil: Bauhaus-Print

- **Palette** (`config.palette` in `src/config.lua`, die einzige Stelle mit Farbwerten):

  | Rolle | Farbe |
  |---|---|
  | Papier | `#EDE5D2` |
  | Tusche (Konturen, Schatten, Schrift) | `#292820` |
  | Spieler | `#315D78` (Blau) |
  | normale Gegner | `#C74E42` (Rot) |
  | schnelle Gegner | `#D9A441` (Ocker) |
  | Elite-Gegner | `#806B98` (Violett) |
  | Flux | `#4F8569` (Grün) |
  | Raster | `#C9C0AA` |

  Abgeleitete Töne (Kartenkarton, Schattenton, Himmelblau, Orange) mischt `config.mix` aus diesen Grundfarben. `config.colors`, Seltenheiten, Elemente, Waffen, Power-ups und Bosse greifen nur auf die Palette zu.
- **Formen:** flach gefüllt, mit Tuschekontur. Größere Körper werfen einen harten, nach rechts unten versetzten Schatten. Es gibt keine Verläufe, keinen Glow, kein Bloom und keine additive Mischung.
- **Typografie** (`src/typo.lua`):
  - Titel, Überschriften, Buttons, HUD-Zahlen und Labels nutzen eine eigene geometrische Groteske (`src/geofont.lua`). Die Buchstaben sind Vektorpfade aus Linien und Bögen mit runden Gelenken. Beim Start werden sie in ein MSAA-Canvas gezeichnet und zu einer ImageFont aufgelöst. Es gibt keine Font-Dateien.
  - Fließtext und Beschreibungen nutzen die eingebaute TrueType-Schrift von LÖVE (Bitstream Vera Sans).
  - Bei beiden Schriften ist `y` die Oberkante der Großbuchstaben.
- **Objekte:**
  - Spieler: blaues Dreieck mit hellen und dunklen Facetten, Tuschekontur und Papier-Cockpit.
  - Normale Gegner: rote Kreise mit einem Auge in Laufrichtung. Schnelle Gegner: ockerfarbene Dreiecke mit Querstreifen. Elite: größere violette Sechsecke mit gegenläufigem Innen-Sechseck.
  - Bosse: Kompositionen aus Grundform, Papierscheibe, rotierendem Tuschebalken, gegenläufigem Dreieck und vier umlaufenden Quadraten.
  - Flux: kleine grüne Rauten. Kisten: ockerfarbene Behälter mit Tuschedeckel, Riemen und Nieten.
  - Kollisionsgrößen sind unverändert.

### Hauptmenü (`src/menu.lua`)

- **Hintergrund:** dasselbe Papier wie im Spiel, das langsam driftet.
- **Motiv:** eine Bauhaus-Komposition aus ockerfarbener Scheibe, blauem Dreieck, rotem Quadrat, Tuschebalken und Papierauge, jeweils mit hartem Schatten. Drei geneigte Umlaufbahnen tragen kleine farbige Quadrate. Alle paar Sekunden laufen konzentrische Ringe nach außen.
- **Atmosphäre:** schwebende Papierschnitt-Formen in drei Tiefenebenen und feine Papierpartikel, mit Parallaxe nach Mausposition.
- **Titel:** geometrische Groteske in Blau mit hartem Tuscheschatten und Wellenbewegung pro Buchstabe. Darunter fährt ein Balken in Rot, Ocker und Blau ein. Die Buchstaben fallen beim Start einzeln ein.
- **Buttons:** Kartonfläche mit Tuscherahmen und hartem Schatten. Der fokussierte Button hebt sich (der Schatten wächst) und bekommt einen farbigen Streifen links. Ein Pfeil links markiert den Fokus für Controller. „Play“ ist ocker. Bestätigen drückt den Button flach auf das Papier. Pause, Game over und Einstellungen nutzen dasselbe Widget.
- **Übergänge und Layout:** unverändert (Intro, Einstellungen, Flug ins Spiel; Querformat links/rechts, Hochformat zentriert).

### Hintergrund

| Stufe | Inhalt |
|---|---|
| Papier (Shader) | Cremefarbener Grund mit Faserrauschen und Korn. Ein feines Punktraster (alle 32 Einheiten, kräftiger alle 128) und wenige kleine Bodenmarken (Kreuz, Ring, Dreieck, Striche) sind fest in Weltkoordinaten verankert und scrollen mit Kamera und Screen Shake. Keine großen Formen, keine Farbänderung oder Verzerrung durch Bewegung. Leichte Vignette. |
| Welt | harte Schatten, flache Körper, Effekte; dazu Screen Shake |
| Overlays (Screen Space) | Kistenindikatoren, UI |

Es gibt kein Postprocessing und keine Canvases im Frame. Kompiliert der Shader nicht, wird eine flache Papierfläche gezeichnet.

### Game Feel

Rückmeldung kommt über Form und Bewegung statt über Leuchten:

- **Squash and Stretch:** Getroffene Gegner stauchen sich kurz und blitzen in Kartonfarbe. Beim Spawnen wachsen sie mit Überschwinger. Das Schiff streckt sich beim Beschleunigen, staucht beim Abbremsen und neigt sich in Kurven.
- **Hit-Stop:** Bei starken Kills (ca. 0,05 s), Treffern am Spieler (ca. 0,07 s), Bosskills (0,12 s) und Bosstod (0,16 s) läuft die Simulation für einen Moment fast still. Das betrifft nur das Spiel, nicht Menü oder Shop.
- **Kamera:** weich nachgeführt mit leichtem Vorausblick (`config.camera`). Screen Shake nach Trauma-Modell.
- **Waffen:** Laser als kräftige rote Linie auf Tuschekante, Blitze als eckiger Zickzack in Ocker (Himmelblau bei Supraleiter), Frost als geometrische Kristallrauten, Bomben im Bogen mit hartem Bodenschatten und gestricheltem Zielkreis, Explosionen als wachsende Kreise mit polygonalen Splittern, Satelliten als violette Quadrate auf sichtbaren, gestrichelten Bahnen, Schockwellen als konzentrische Ringe.
- **Partikel:** Dreiecke (Splitter), Kreise und Ringe, Linien (Funken), Quadrate (Staub). Alle normal gemischt.
- **Statuseffekte:** gefroren (Kristallkranz), unterkühlt (Ring), brennend (rote Flammen-Dreiecke), betäubt (kreisende Quadrate).
- **Schadenszahlen:** geometrische Schrift mit Kartonrand, wachsen mit dem Schaden.
- **Bewegung:** flaches, sich verjüngendes Band hinter dem Schiff, Triebwerksflamme als Ocker-Dreieck, länger mit der Geschwindigkeit.
- **UI:** Kartonflächen, dunkle Schrift, Tuscherahmen und harte Schatten. Shop-Karten wirken wie gedruckte Karten: Seltenheitsband oben, Icon auf einer Scheibe, Schatten wächst beim Hover, Rückseite mit geometrischem Muster beim Reroll, Stempel „Sold“ beim Kauf, Rahmen in Blau bei gesperrten Angeboten. Hover-, Kauf- und Auswahlanimationen sind erhalten. Bei wenig LP pulsiert ein roter Rahmen am Bildrand.

### Grafikoptionen

In den Einstellungen unter „Graphics“, je 0–100 % und gespeichert:
- Screen Shake
- Particles (Partikellimit, Formen und Papierpartikel im Menü)

Die alten Werte `crt` und `bloom` bleiben in `settings.txt` erhalten, damit bestehende Speicherstände unverändert laden. Sie haben keine Wirkung mehr und erscheinen nicht in den Einstellungen.

### Performance

- Körper laufen über einen Dreiecks-Batcher (`src/batch.lua`): ein gestreamtes Mesh, beschrieben per FFI, ein Draw-Call pro Gruppe (Schatten, Flächen). Konturen und Innenelemente sind einfache Linienaufrufe.
- Kein Postprocessing, keine Canvases, nur normales Alpha-Blending: günstig für Steam Deck und Mobile.
- Gemessen im echten LÖVE mit über 200 Gegnern (Crowd-Screenshot): ca. 6 ms CPU für `love.draw` bei 1280×720 und ca. 2 ms bei 720×1280 (Desktop, LuaJIT, Offscreen-Treiber). Den GPU-Anteil kann der Offscreen-Treiber nicht realistisch messen.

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
