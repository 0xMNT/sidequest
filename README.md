# Neon Survivor

Ein wellenbasiertes 2D-Action-Roguelite mit [LÖVE](https://love2d.org/) und Lua.
Überstehe 20 Wellen und vier Bosse. Zwischen den Wellen baust du im Shop mit der Währung **Flux** deinen Build: Waffen, Waffen-Upgrades, Module, Attribute und Spezialteile.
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

Während einer Welle erscheinen alle 18–30 s Kisten in 220–480 Einheiten Abstand. Ein Pfeil am Bildrand zeigt die Richtung, nach 25 s verschwinden sie. Inhalt:

- Flux, Reparatur (35 % LP), Waffe, Modul
- Power-ups: Overdrive (+60 % Angriffstempo), Phasenschild (unverwundbar), Flux-Magnet, Zeitlupe (Gegner und Geschosse 60 % langsamer), Überladung (+50 % Schaden), Schockwelle

Eine gefundene Waffe oder ein Modul wird ausgerüstet, wenn ein Slot frei ist. Sonst landet der Fund unter **Fundstücke** (bis zu 4). Im Shop entscheidest du: ausrüsten oder in Flux umwandeln (35 % des Werts). Bestehende Ausrüstung wird nie stillschweigend ersetzt. Ist auch der Fundstücke-Speicher voll, wird der Fund sofort in Flux umgewandelt und angezeigt.

### Speichern

Der Run wird beim Öffnen des Shops und nach jeder Shop-Transaktion gespeichert (`run.lua` im LÖVE-Speicherordner). Im Hauptmenü erscheint dann „Fortsetzen · Welle N“. Fortgesetzt wird im Shop vor dieser Welle. Ein Abbruch mitten in der Welle setzt also auf den Stand davor zurück. Nach Sieg oder Game over wird der Spielstand gelöscht.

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
src/ui.lua             HUD, Menüs, Shop, Inventar, Popups, Werteansicht, Treffertests für Maus/Touch
src/fx.lua             Visuelle Effekte aus Gameplay-Events
src/post.lua           Hintergrund-Shader und Postprocessing (Bloom, CRT)
src/shaders.lua        GLSL-Quellen (GLSL ES 1.00 kompatibel)
src/font.lua           Prozedurale Pixelschrift (ImageFont aus Bitmaps im Code)
src/tween.lua          Springs und Easing
src/shapes.lua         Neon-Formen für render.lua und ui.lua
src/settings.lua       Einstellungen dauerhaft speichern (settings.txt)
src/audio/             Synthese, Sounddesign, Musik, Wiedergabe (siehe Audio)
tools/test_logic.lua   Unit-Tests für Wirtschaft, Shop, Inventar und Speichern
tools/headless_test.lua  Automatischer Spieltest ohne LÖVE mit Bot
tools/export_audio.lua   Exportiert alle Sounds und Musik-Stems als WAV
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
- **Typografie:** eine eigene 5×7-Pixelschrift, als Bitmaps im Code definiert (`src/font.lua`). Sie wird zur Laufzeit als `ImageFont` erzeugt. Die Punkte rasten auf ganze Bildschirmpixel ein, so bleibt die Schrift bei jeder Auflösung scharf.
- **Panels:** mit abgeschrägten Ecken, statt runder.

### Hintergrund und Postprocessing

| Stufe | Inhalt |
|---|---|
| Hintergrund-Shader | Farbverlauf, langsam treibender Nebel mit Parallax, Welt-Raster, Vignette. Am Wellenende läuft ein Lichtring durch das Raster. |
| Parallax-Staub | drei Sternenebenen mit unterschiedlicher Tiefe, leichtes Funkeln |
| Bloom | Bright Pass und Gauß-Blur in 1/4-Auflösung (günstig auf Mobile). Er wirkt nur auf die Welt, die UI bleibt scharf. |
| CRT | Scanlines, Film Grain, leichte chromatische Aberration am Rand, Vignette |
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
- **Wellen:** Banner „Welle N“ beim Start (Bosswellen in Magenta mit Bossname), Strahlenkranz und Raster-Puls beim Wellenende.
- **Shop-Karten:** fallen versetzt mit Federung ins Bild; beim Reroll drehen sie sich um (Kartenrückseite); Kauf: Karte federt, „−Preis ◆“ steigt auf, „Verkauft“-Stempel springt auf; unbezahlbar: Karte wackelt mit Fehlerton; gesperrt: cyan Glow und Schloss-Animation. Seltenheit: Lauflicht am Rand, Funkeln und pulsierender Glow.
- **Slots:** federn bei Kauf, Kombinieren und Ausrüsten; Stufen-Punkte; goldenes Dreieck bei möglicher Kombination; Tooltip mit Werten.
- **HUD:** LP-Leiste mit verzögertem Schadensstück, Waffen-Leiste mit Abklingzeit, Power-ups mit Restzeit, Wellen-Timer (letzte 10 s gold), Flux-Zähler zählt animiert, Meldungen für Kistenfunde.

### Grafikoptionen

Im Einstellungsmenü unter „Grafik“, je 0–100 % und gespeichert:
- CRT-Effekte
- Bloom
- Screen Shake
- Partikel (steuert auch Sterne, Nebel-Detail und das Partikellimit)

### Performance

- Die Welt wird nach Blend-Modus gruppiert gezeichnet: erst alle additiven Glows, dann alle festen Formen. So bleibt das automatische Batching von LÖVE 11 wirksam.
- Gemessen (vor dem Wellen-Umbau) mit 320 Gegnern, 40 Projektilen, 150 Kristallen, 900 Partikeln und 60 Schadenszahlen: 18 Blend-Wechsel pro Frame, ca. 1,8 ms CPU für die Welt (LuaJIT, GPU gestubbt). Waffeneffekte kommen als eigene Blend-Gruppen dazu.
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

Die Spiellogik ruft nie Audio auf. `game.lua` erzeugt Events wie `fire`, `hit`, `kill`, `explosion`, `flux`, `buy` oder `wavestart`. `main.lua` reicht sie an `Audio.event` weiter. Der Manager liest den Spielzustand nur, um Track, Intensität und Ducking zu bestimmen.

### Soundeffekte

- Alle Effekte werden beim Start einmal gerendert (ca. 0,3 s) und als `SoundData` gecacht.
- Der Tonvorrat ist A-Moll/A-Dur, wie die Musik.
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

- **Hauptmenü:** 80 BPM, ruhiger Ambient-Synthwave mit Septakkorden, Arpeggio mit Echo, FM-Glocken und Reverb.
- **Gameplay:** 112 BPM, Synthwave/Chiptune mit Oktav-Bass, Sidechain-Pad, Drums mit Fills, Puls-Arpeggio und Chiptune-Lead.
- **Drei Stems:** `base`, `drive` und `lead` laufen sample-synchron. Sie werden nach Run-Fortschritt eingeblendet (`Game:musicTime`, etwa 26 s pro Welle plus Wellenzeit): `drive` ist ab Welle 4 voll, `lead` kommt ab Welle 6 dazu.
- **Ducking:** Im Shop, in der Pause und in den Einstellungen wird die Musik leiser. Wo OpenAL-EFX verfügbar ist, kommt ein Tiefpass dazu.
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
- schmale Bildschirme: Shop mit 2×2-Karten und gestapeltem Inventar, Zeitanzeige versetzt, Popups und Werteansicht passen sich an
- Audio: Source-Pools werden erst bei Bedarf befüllt (insgesamt ca. 30 Sources), die Musik wird im Thread gerendert
- Auf iOS läuft LuaJIT ohne JIT, das Rendern der Musik dauert dort deutlich länger. Dann `config.audio.musicSampleRate = 22050` setzen. Das halbiert Rechenzeit und Speicher.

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

Außerdem: Fortsetzen über das Hauptmenü, Shop im Hochformat per Touch, alle sechs Waffen auf Legendär mit allen Synergien (alle Waffensounds müssen erklingen), Boss-Welle, Kisten mit vollem Inventar (keine Ersetzung, Fundstücke, dann Flux), Pause und Einstellungen, Grafik aus/an, Musikwechsel, Game over, Beenden.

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
