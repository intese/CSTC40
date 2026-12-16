# CSTC40 Monitor

Menüleisten-App für macOS, die als halbtransparentes, klick-durchlässiges Overlay die Belegung des
aktiven Layers der **CSTC40** (40-%-Keyboard mit QMK/VIA, USB) anzeigt, sobald eine Layer-Taste
gehalten oder umgeschaltet wird.

Geschrieben in Swift/AppKit, ohne Fremd-Frameworks. Gebaut wird nur mit `swiftc`.

## Funktionen

- Liest Keymap und gedrückte Tasten per VIA-Raw-HID, **ohne Firmware-Änderung**.
- Bildet die QMK-Layerlogik nach (`MO`, `LT`, `TG`, `TO`, `TT`, `OSL`, `DF`, `LM`), weil VIA keinen „aktiven Layer" liefert.
- Tastenbeschriftung folgt dem aktiven macOS-Tastaturlayout (z. B. QWERTZ). Bei gehaltener `⇧`-Taste zeigt das Overlay die Shift-Ebene.
- Liegt über Vollbild-Apps und allen Spaces; reagiert nicht auf Mausklicks.
- Keymap-Änderungen in VIA werden im Leerlauf automatisch übernommen (alle 15 s).

## Voraussetzungen

- macOS 13 oder neuer (Apple Silicon und Intel, Universal-Binary)
- Xcode Command Line Tools (`xcode-select --install`) zum Bauen
- Eine CSTC40 mit Standard-VIA-Firmware (Protokoll v9)

## Installation

### Aus dem Quelltext

```sh
./build.sh
open CSTC40Monitor.app
```

### Als DMG

```sh
./make-dmg.sh   # erzeugt CSTC40Monitor.dmg
```

Die App in `/Programme` ziehen. Sie ist nur ad-hoc signiert und **nicht notarisiert**. Beim ersten
Start meldet macOS deshalb einen „nicht verifizierten Entwickler". Abhilfe:

- Rechtsklick auf die App → **Öffnen** → bestätigen, oder
- `xattr -dr com.apple.quarantine /Applications/CSTC40Monitor.app`

### Berechtigung und Autostart

- Beim ersten Start unter *Systemeinstellungen → Datenschutz & Sicherheit → Eingabeüberwachung* die
  App erlauben. Ohne diese Berechtigung kann sie die Tastatur nicht lesen.
- Autostart: App unter *Systemeinstellungen → Allgemein → Anmeldeobjekte* hinzufügen.

## Bedienung

Das Symbol ⌨︎ in der Menüleiste öffnet das Menü:

| Eintrag | Wirkung |
|---|---|
| Immer anzeigen | Overlay auch auf dem Basis-Layer anzeigen |
| Deckkraft | 30 – 100 %, die aktuelle Stufe ist abgehakt |
| Größe | 60 – 200 % |
| Position | Unten Mitte, Oben Mitte, Unten links, Unten rechts |
| Overlay verschieben | Overlay frei per Maus platzieren; „Verschieben beenden" speichert die Position |
| Keymap neu laden | Keymap sofort neu von der Tastatur lesen |

Einstellungen werden in `UserDefaults` gespeichert.

## Debug

```sh
BIN=CSTC40Monitor.app/Contents/MacOS/CSTC40Monitor
$BIN --dump                              # Keymap aller Layer im Terminal ausgeben
$BIN --demo=2 --png=/tmp/layer2.png      # Layer 2 als PNG rendern
$BIN --demo=2 --shift --png=/tmp/l2.png  # dasselbe mit Shift-Ebene
$BIN --demo=2                            # Overlay zeigt Layer 2 dauerhaft
```

## App-Icon

`Resources/AppIcon.icns` wird mit `./tools/make-icon.sh` aus `tools/make-icon.swift` erzeugt. Das Skript ist nur nötig, wenn das Icon geändert wird.

## Anpassung an eine andere Tastatur

Hardware-Konstanten stehen in `Sources/VIAProtocol.swift` und `Sources/HIDDevice.swift`:

- USB-Hersteller `Latenpow`, VID `0xC005`, PID `0x586A`
- Raw-HID-Interface: Usage Page `0xFF60`, Usage `0x61`, 32-Byte-Reports
- Matrix 4 Reihen × 12 Spalten, Index = `reihe * spalten + spalte`

Die Beschriftung der 2u-Leertaste (Spalte 5 und 6) ist auf die CSTC40 zugeschnitten.

## Bekannte Einschränkungen

- `TT` und `OSL` werden nur als „halten" behandelt. Dauerhaftes Umschalten durch Mehrfachtippen und
  One-Shot erkennt das Overlay nicht.
- Die Shift-Anzeige reagiert nur auf die normale `⇧`-Taste, nicht auf Mod-Tap- oder One-Shot-Shift.
- Unbekannte Keycodes erscheinen als Hex-Wert (z. B. `7482`).
- Das Overlay zeigt das Zeichen, das macOS für den Keycode erzeugt. Programme wie Vial beschriften
  nach US-Layout. Auf dem deutschen Layout liefert `KC_SLSH` z. B. ein `-`, und `^` liegt auf `KC_NUBS`.
- Die Layer-Erkennung setzt voraus, dass die Firmware die Switch-Matrix über VIA (`0x02`/`0x03`) liefert.

## Lizenz

[MIT](LICENSE)
