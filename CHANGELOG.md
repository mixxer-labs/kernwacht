# Änderungsprotokoll

## Unreleased

Noch keine Änderungen.

## 6.0.0 – 2026-12-30

Riesiges Upgrade zur vollwertigen Versions-, Update- und App-Zentrale –
inklusive automatischer Selbst-Aktualisierung über GitHub-Releases,
System-Snapshots mit exaktem Diff, erweitertem App-Manager und Rollback.

- **Echtes automatisches Kernwacht-Update (GitHub-Releases):**
  - Neuer Standard-Schalter `app_auto_install` (in „Versionen → Releases“
    und „Einstellungen → App-Aktualisierung“): prüft GitHub-Releases,
    verifiziert die SHA-256-Prüfsumme doppelt, sichert die Alt-Version unter
    `backup-app` und installiert neue stabile Releases automatisch – sowohl
    im Hintergrund-Timer (`kernwacht-check.py`) als auch direkt in der App
    (wartet sicher auf Klick zum Neustarten, statt mitten in einer Bedienung
    zu schließen).
  - **Repo-Umzug behoben:** `DEFAULT_REPO` auf `mixxer-labs/kernwacht`
    aktualisiert; Download-URLs des bisherigen Repos bleiben für Übergangs-
    Releases weiter sicher erkannt.
  - **1-Klick-Rollback:** die gesicherte Vorversion von Kernwacht lässt
    sich jederzeit direkt aus „Versionen → Releases“ wiederherstellen.
  - **Release-Historie & Changelog-Vorschau:** lädt veröffentlichte stabile
    GitHub-Releases inklusive Datum, Archivgröße und aufklappbaren
    Release-Notizen direkt in die App.
- **Neuer Bereich „Versionen“ (`Strg+4`, 5-Tab-Navigation):**
  - **Releases:** Kernwacht-Status, Auto-Update-Schalter, Rollback und
    GitHub-Release-Historie.
  - **Pausiert & Übersprungen:** angereicherte Pin-Regeln mit lesbarem
    Namen, Quelle, Zeitstempel und optionalem Grund; Suche, „Alle freigeben“
    sowie JSON-Export und -Import.
  - **Snapshots & Vergleich:** neues Snapshot-Modul (`snapshots.py`, ohne
    Root) – erfasst Systempakete, Flatpaks, Kernel und Pin-Anzahl; beliebige
    zwei Snapshots lassen sich direkt vergleichen (`↑ aktualisiert`, `+ neu`,
    `− entfernt`, Kernel-Wechsel).
  - **Verlauf:** voll integrierter, durchsuch- und filterbarer Update-Verlauf
    für Systempakete und Kernwacht mit Kopier-Button.
- **Pro-App-Manager (`Apps`):**
  - **Favoriten:** Apps per Stern markieren und über den Chip „Favoriten“
    sofort filtern.
  - **Deutsche Kategorien:** automatische Übersetzung aus `.desktop`-Dateien
    (Büro, Entwicklung, Medien, Internet, Grafik, Spiele, Werkzeuge u. a.)
    samt Filter-Chips.
  - **Flatpak-Berechtigungen & Cache:** verständliche Risiko-Badges
    (Netzwerk, Alle Dateien, SSH-Schlüssel, USB/Geräte u. a.) live im
    Detail-Dialog sowie 1-Klick-„Cache leeren“.
  - **Markdown-Export:** „Liste kopieren“ exportiert alle installierten Apps
    samt Version, Quelle und Kennung.
- **Stärkere Update-Verwaltung (`Updates`) & Systempflege (`Einstellungen`):**
  - Automatischer Vorab-Snapshot vor Update-Läufen
    (`auto_snapshot_before_update`, Standard: ein).
  - Neue Update-Presets **„Nur Apps“** und **„Nur Werkzeuge“** zusätzlich zu
    „Nur Sicherheit“, sowie optionaler Grund-Dialog beim Überspringen oder
    Pausieren.
  - Neue 1-Klick-Wartungswerkzeuge ohne Root: **„Flatpak reparieren
    (Benutzer)“** und **„Icon-Cache neu aufbauen“**.
  - `Strg+K` Schnellbefehle erweitert um Versionen, Snapshots, Pausierte,
    Kernwacht-Update und App-Export; `Strg+5` / `Strg+,` für Einstellungen.

## 5.0.0 – 2026-12-30

Ruhiger, echter Apple-Dark-Mode, Spotlight-Schnellbefehle (`Strg+K`), volles
System-Kontrollzentrum und wichtige Bugfixes.

- **Echter Apple Dark Mode (macOS-Stil):** Klassische, ruhige Farbpalette
  (`#161618` Seitenleiste, `#1C1C1E` Canvas, `#252527` Gruppenkarten,
  `#0A84FF` Akzent) mit integrierter Split-View und feiner 1-px-Trennlinie –
  ohne grelle Ambient-Glows. Auch der Hellmodus folgt demselben sauberen Stil.
- **Spotlight-Schnellbefehle (`Strg+K`):** Zentrale Befehls-Palette zum
  sofortigen Steuern der gesamten App: Bereiche wechseln, nach Updates suchen,
  Verlauf öffnen, Speicher aufräumen, Energieprofil umschalten, Design &
  Bewegung ändern, Diagnose kopieren, Tastaturkürzel öffnen und neu starten.
- **Zugänglichkeit & Tastaturbedienung:** Neue Kürzel `Strg+,` (Einstellungen)
  und `Strg+/` (Tastaturkürzel-Übersicht); konsequentes Fokus-Ring-Handling
  nur bei Tastatur-Navigation (`_fromMouse` korrigiert), vollständige
  Screenreader-Namen und ruhigere Kontraste.
- **Task-Manager als vollständiges Kontrollzentrum:** Neue Telemetrie-Leiste
  mit Live-Netzwerk (↓/↑), Laufwerk-Aktivität (Lesen/Schreiben), GPU-Daten
  (falls erkannt), Laufzeit & Kernel; Anzeige aller aktiven System-Hinweise
  inkl. „Aufräumen“-Aktion; integrierter Speicher-Assistent für inaktive
  Speicherfresser (`reclaimableList` / `reclaimProcesses`); Suche & Sortierung
  (CPU/Speicher/Name) auch in „Geöffnete Apps“; Prozess-Priorität (`Nice`)
  im `•••`-Menü; Laufwerke-Übersicht bei mehreren Mounts; sauberere
  App-Gruppierung durch Filterung weiterer Session-/Hintergrundhelfer.
- **Updates, Apps & Einstellungen erweitert:**
  - `Updates`: `•••`-Optionen (Version überspringen / pausieren) auf allen
    Update-Kategorien, „Ordner“-Button bei AppImages, automatisches
    Aufklappen von „System & Sicherheit“ bei Suche und Empty-State mit
    „Filter zurücksetzen“.
  - `Apps`: Sortier-Button „Updates“, direktes „Installieren“ im
    Entdecken-Tab, Kennung kopieren & Ordner öffnen im Detail-Dialog,
    rechtsbündige Aktions-Buttons sowie Empty-State mit „Filter zurücksetzen“.
  - `Einstellungen`: Monitor-Aktualisierungsrate (Standard 1,5 s / Sparsam
    2,5 s), „Neu messen“ & „Alle/Keine“ beim Aufräumen, Autostart-Suche mit
    Benutzer/System-Label und „Ordner öffnen“, sowie Schnellzugriffe auf
    Schnellbefehle und Tastaturkürzel.
- **Fehler behoben:**
  - Ungültiges `Qt.transparent` in `Theme.qml` (führte bei „Weniger
    Transparenz“ zu schwarzen Rahmen um aktive Navigations- und
    Segmented-Auswahlen) durch `"transparent"` ersetzt.
  - Inkonsistente Textgrößen-Skalierung zwischen `Main.qml` und
    `SettingsView.qml` vereinheitlicht (`1.0 / 1.12 / 1.25`).
  - `UpdatesView`: konsequente Nutzung von `activeTotalCount` statt
    `result.total`, korrekte Berechnung von `sumSelectedSize()` nur für
    ausgewählte Einträge und Original-Index-Fix beim Planen von
    Eigenständig-/AppImage-Updates.
  - `ActivityView`: doppelten toten Swap-Zweig repariert und redundante
    ALL-CAPS-Labels entfernt.
  - `SettingsView`: QML-Laufzeitwarnungen (`undefined` → `QString` und
    fehlender `backend ?`-Guard bei `powerChoices()`) behoben.

## 4.0.0 – 2026-12-30

Massives Design-, Animations- und Funktions-Upgrade: echtes Liquid Glass im
Dunkelmodus, federnde Übergänge überall und zentrale Versionsverwaltung.

- **Liquid Glass repariert (Dunkelmodus):** Alle Glas-Karten, die Seitenleiste,
  Dialoge, Menüs, Toasts und die aktive Navigations-Linse nutzen jetzt korrekte
  normalisierte Farbwerte statt überstrahlter Weißflächen – deutlich besserer
  Kontrast und edle Tiefenwirkung in Hell- und Dunkelmodus.
- **Saubere Seitenleiste & Fokus-Logik:** Die Seitenleiste schneidet lange
  Distributionsnamen sauber ab (`short_distro_name`), überlappt niemals den
  Inhalt, und Fokus-Ringe erscheinen nur noch bei Tastatur-Navigation.
- **Schlanker & butterweich animiert:** Einheitliche Kopfzeilen in allen vier
  Bereichen, federnde Spring-Physik auf Buttons, Karten, Switches, Checkboxen,
  Filter-Chips, Navigations-Linse, Dialogen und Toasts; weichere Bezier-Sparkline
  im Task-Manager sowie exakte Linsen-Breite in `SegmentedControl`.
- **Update-Steuerung & Versionsverwaltung:** Einzelne Update-Versionen lassen
  sich überspringen oder Apps dauerhaft pausieren (`pinned.json`, ohne Root) –
  mit eigenem Bereich zum Wiederaktivieren. Dazu Kategorie-Filter-Chips, Suche,
  „Nur Sicherheit installieren“ und „Übersicht kopieren“.
- **Erweiterte Quellen & Verlauf:** Unterstützung für `pipx` (automatisch) und
  `snap` (Prüfung mit Update-Hinweis); durchsuch- und filterbarer Update-Verlauf
  inklusive `apt`- und `pacman`-Logs sowie Kopier-Button.
- **Apps, Task-Manager & Systempflege:** Versionsanzeige, Quellen-Filter-Chips
  und Sortierung nach Name/Größe in Apps; dekodierte systemd-App-Namen (`\x2d`)
  und weniger Rauschen in „Geöffnete Apps“; bunte Monogramm-Badges statt grauer
  Platzhalter-Icons; Distributions-übergreifendes Aufräumen (`apt`/`pacman`/
  `zypper`/`dnf`), Top-Caches mit „Öffnen“-Button, `powerprofilesctl`-Fallback,
  1-Klick-Polkit-Befehl kopieren und „Standardwerte“ zurücksetzen.
- **Fehler behoben:** Selbst-Überdeckung von `busy` im Update-Hauptbutton
  beseitigt, QML-Bool-Warnungen entfernt und deutsche Pluralformen korrigiert.
- **Tastaturkürzel:** Zusätzlich `Strg+R` / `F5` (aktuelle Ansicht aktualisieren)
  und `Esc` (Suche leeren).

## 3.1.0 – 2026-12-30

UI-Feinheiten und eine ruhigere Oberfläche beim ersten Laden.

- Beim Öffnen der App erscheinen keine TypeError-Meldungen mehr in den
  Logdateien: Alle Ansichten prüfen jetzt, ob `backend` schon bereit ist,
  bevor sie auf dessen Eigenschaften zugreifen.
- Der Titel „Task-Manager“ steht jetzt auf derselben Höhe wie die Titel
  in den anderen Ansichten (16 px Innenabstand oben).

## 3.0.0 – 2026-12-30

Universal für alle Linux-Distributionen, mit App-Autoupdate in der App
selbst – schlanker, schneller und deutlich zugänglicher.

- Kernwacht aktualisiert sich jetzt selbst: Die App prüft (standardmäßig
  automatisch, gedrosselt auf einmal pro Tag) die offiziellen Releases auf
  GitHub, lädt die neue Version nur nach deinem Klick, prüft die SHA-256-
  Prüfsumme, sichert die aktuelle Installation und startet danach neu.
  Schlägt ein Schritt fehl, bleibt die alte Installation unverändert.
  Der Hintergrund-Check meldet neue Kernwacht-Versionen per Benachrichtigung.
- Für alle Linux-Distributionen gebaut: Der Name der erkannten Distribution
  erscheint in der Oberfläche statt eines festen „Fedora“. Systempaket-
  Prüfung, Installation und Entfernen laufen über apt, pacman und zypper
  ebenso wie über DNF5; die Store-Suche nutzt die Paketquellen des Systems
  (apt/pacman/zypper/DNF). Passwortfreie Updates funktionieren mit der
  passenden Gruppe (`wheel` oder `sudo`) und prüfen, ob die System-Richtlinie
  überhaupt installiert ist.
- Zugänglicher: Textgröße Standard/Groß/Extra groß, vollständige Tastatur-
  bedienung aller Schalter, Kontrollkästchen, Buttons und Bereiche
  (Fokus-Ring, Leertaste aktiviert), bessere Kontraste im Hellmodus und eine
  kompakte Seitenleiste auf schmalen Fenstern. Ansichten bleiben beim Wechseln
  erhalten, statt neu zu laden.
- Ehrlicher und klarer: Teilfehler (z. B. nur Flatpak offline) zeigen die
  gefundenen Updates trotzdem; fehlendes Flatpak ist kein Fehler. Die
  Info-Ansicht sagt offen, ob die System-Richtlinie fehlt oder der
  System-Helfer veraltet ist, und kopiert auf Wunsch einen kompakten
  Diagnosebericht. Lösch-Schritte melden Fehler statt still zu scheinen.
- Schneller: Der Hintergrund-Check liest frische Paket-Metadaten, die
  Fenster-Grafiken zeichnen bei Größenänderung gebündelt neu, App-Icons
  werden zwischengespeichert. Neustart-Hinweis erscheint auf allen
  Distributionen (Debian/Ubuntu über /run/reboot-required).

## 2.2.0 – 2026-12-16

Eigenständige Apps werden erkannt und die Update-Prüfung wird deutlich
schneller.

- Google Antigravity wird jetzt erkannt: Kernwacht vergleicht den
  installierten Build mit der offiziellen Downloadseite und aktualisiert
  die App direkt (ohne Passwort, wenn der Installationsordner dir gehört) –
  mit Schutz gegen unsichere Archive und Rückroll-Möglichkeit.
- Weitere eigenständige Apps aktualisiert Kernwacht automatisch selbst:
  Electron-Apps (z. B. OpenWhispr) aus ihrem offiziellen Archiv – bei
  schreibgeschütztem Installationsordner über einen neuen, streng
  geprüften Helfer-Schritt (`openwhispr-install`: feste Version, feste
  Pfade, Austausch mit Rückrolle, kein Entpacken als Root) – und llama.cpp
  durch Neubau der neuesten Fassung. AppImages mit `.zsync` werden per
  Delta-Aktualisierung mitgezogen.
- Jetzt für mehrere Distributionen: System-Update-Prüfung und -Installation
  laufen auch auf Debian/Ubuntu (apt), Arch Linux (pacman/checkupdates)
  und openSUSE (zypper) – über neue, streng geprüfte Helfer-Schritte.
  Fedora bleibt das Haupt-Testsystem.
- Alle Update-Quellen laufen jetzt parallel im Hintergrund (Systempakete,
  Flatpak-Apps und -Laufzeiten, Firmware, Werkzeuge, eigenständige Apps);
  Fortschritt wird als „x/y Quellen“ angezeigt. Firmware-Metadaten werden
  nur bei erzwungener Neusuche erneut geladen.
- Neuer Hintergründog-Check (systemd-User-Timer) prüft eigenständige Apps
  mit und meldet verfügbare automatische Updates.
- Tests für Erkennung, sicheres Entpacken und Austauschen, Installationsplan
  und parallele Prüfung.

## 2.1.0 – 2026-12-16

Updates vollständig erfassen, Icons zuverlässig anzeigen und die Bedienung
für Einsteiger klarer machen.

- Update-Prüfung erfasst jetzt zusätzlich Flatpak-Laufzeiten (Runtimes),
  global installierte npm-Werkzeuge, Cargo-Installationen und rustup-
  Toolchains – jeweils getrennt auswählbar und ohne Administratorpasswort
  aktualisierbar (außer System-Flatpaks).
- AppImages in üblichen Benutzerordnern und aus Desktop-Startern werden
  gefunden und verständlich als manuell zu prüfende Programme erklärt.
- Fehlende optionale Werkzeuge werden sauber übersprungen und sichtbar
  ausgewiesen; Fehler einzelner Quellen blockieren die übrigen nicht.
- Neue Oberflächengruppen „Flatpak-Laufzeiten“, „Werkzeuge & Entwicklung“
  und „AppImages“ mit Erklärungen, Auswahlhilfen und Statusanzeige.
- Zuverlässigere Icons: Auflösung für Flatpak-Refs, Runtime-IDs,
  Desktop-Namen und CLI-Werkzeuge wie npm, Cargo, rustup und VS Code;
  generische Fallbacks statt leerer Flächen.
- Icon-Cache wird bei Theme- und Index-Wechsel geleert; App-Icon lädt nach
  App-Installationen und Designwechseln zuverlässig neu.
- Kleine Bedienhilfen in Apps- und Update-Ansicht (Mehrfachauswahl,
  geschützte Systemkomponenten, Passwort- und Auswahlhinweise).
- Tests für alle neuen Parser, Sicherheitsvalidatoren, Installationsschritte
  und Icon-Fallbacks (73 Tests).

## 2.0.0 – 2026-12-14

Erste öffentliche Version von Kernwacht.

- Vier Bereiche: Updates, Apps, Task-Manager und Einstellungen
- Update-Prüfung für DNF5, Flatpak und Geräte-Firmware
- App-Verwaltung inklusive Flathub-/Fedora-Suche und Deinstallationsvorschau
- Prozess- und Speicherübersicht mit gebündelten App-Gruppen
- Optionaler Passwortfrei-Modus für Updates über eine eng begrenzte
  Polkit-Regel
- Streng validierter Root-Helper mit drei getrennten Polkit-Aktionen
- Ruhige Qt-6/QML-Oberfläche mit Glas-Flächen, Hell-/Dunkelmodus und
  reduzierter Bewegung
- Ultraleichter Oneshot-Hintergrundcheck über einen systemd-User-Timer
- MIT-Lizenz und vollständige Testsuite
