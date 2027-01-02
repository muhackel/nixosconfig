# NixOS-Konfiguration

Multi-Host NixOS-Flake unter `/home/muhackel/nixosconfig`.

## Projekttyp

Projekt — Git MEIST OHNE Branches.
Branches können für temporäre Experimente oder größere Refactorings genutzt werden. 
User wird Branches fordern wenn sie gewünscht sind.
Branches müssen erhalten bleiben wenn sie gemerged wurden "--no-ff" 

## Hosts

| Host | Rolle | Hardware | GPU | Besonderheiten |
|------|-------|----------|-----|----------------|
| **SPIELKISTE** | Hauptrechner / Gaming-PC | Framework Desktop | AMD (RDNA) | Lanzaboote Secure Boot, lokale KMT-VPN-VM |
| **HAL9000** | Notebook | Lenovo ThinkPad 25 | Nvidia (Optimus) | Lanzaboote Secure Boot, CPU-Undervolting, NFC-Reader, Autorandr/EDID |
| **BFG9000** | Arbeitslaptop | Lenovo X1 Extreme G3 | Nvidia (nur diskret, open) | Lanzaboote Secure Boot, LUKS mit TPM, 4K-Skalierung, Ferdium GPU-Workaround, kein Hamradio, lokale KMT-VPN-VM |
| **datengrab** | Heimserver (WIP) | — | — | ZFS, Plex/Jellyfin/*arr, noch nicht in flake.nix |

## Architektur

- **`flake.nix`** — Einstiegspunkt, definiert `nixosConfigurations`, `checks` und die VM-Tests (`legacyPackages.x86_64-linux.tests`)
- **`lib/default.nix`** — `mkHost`-Helper: baut Hosts aus `hostModule` + `features` + `commonModules`
- **`configuration.nix`** — Gemeinsame Basis (Overlays, Nix-Settings, GC, SSH, etc.)
- **`modules/options.nix`** — Feature-Flags via `lib.mkEnableOption` unter `local.features`
- **`modules/host/<NAME>/`** — Host-spezifische Module (Hardware-Imports, hostName, hostId)
- **`modules/hardware/`** — Hardware-spezifische Konfiguration
- **`modules/software/`** — Feature-Module, reagieren auf `local.features.*`
- **`modules/user/muhackel/`** — User-Konfiguration + Home Manager (`home.nix`)
- **`overlays/`** — Paket-Overlays
- **`packages/`** — Eigene Paket-Definitionen

`codexbar-plasma` wird nicht mehr lokal gepflegt. Das Paket liegt im externen
Flake-Input `github:muhackel/codexbar-plasma-nix`; dessen `overlays.default` wird in
`lib/default.nix` in `commonModules` eingebunden. Dadurch bleiben Versions- und
Hashpflege beim externen Projekt, während `configuration.nix` keine Flake-Inputs
sehen muss. Das externe Overlay gehört nicht zum lokalen Verzeichnis `overlays/`.

Die Upstream-Pflege läuft automatisiert im externen Repository. Ein neuer Release
landet dort zuerst als geprüfter, automatisch erzeugter Update-Pull-Request. Erst
die Übernahme dieses Pull-Requests bewegt den Stand im externen Repository;
anschließend holt ein manuelles `nix flake update codexbar-plasma-nix` diesen Stand
hierher. Der Befehl zieht keine neue Upstream-Version direkt.

### Feature-Flag-System

Hosts werden über `commonFeatures` in `flake.nix` konfiguriert. Einzelne Hosts können Features überschreiben (z.B. `commonFeatures // { hamradio = false; }`). Module unter `modules/software/` prüfen `config.local.features.<flag>`.

### Gruppen-Sammlung

Benutzergruppen werden über `local.userExtraGroups` von Feature-Modulen gesammelt und zentral am User gesetzt — nicht direkt in den Modulen.

## Designentscheidungen

### hostId — bewusst identisch (`DEADBEEF`)

Alle Desktop-Hosts teilen dieselbe `hostId`. ZFS nutzt die `hostId` als Import-Guard — USB-ZFS-Datenträger werden bewusst zwischen Rechnern gewechselt. Gemeinsame `hostId` ermöglicht automatischen Import ohne Force-Flag.

### Initial-Passwörter

Sind im Flake gespeichert — bewusst akzeptiert, da kein System ein Passwort länger als einen Reboot behält.

### stateVersion

Zentral gepinnt auf `27.05` — let-Variable `stateVersion` in `lib/default.nix`, gesetzt
an `system.stateVersion`. `home.stateVersion` folgt automatisch via
`osConfig.system.stateVersion` (nicht mehr hart in `home.nix`). Der mkHost-Parameter
`hostStateVersion ? "26.11"` bleibt als Override-Fallback (letzte stable) erhalten, wird
aktuell aber von keinem Host genutzt.

Der Wechsel 26.11 → 27.05 (2026-12-04) ist verifiziert folgenlos: drvPath von
`system.build.toplevel` für SPIELKISTE, HAL9000 und BFG9000 bit-identisch vorher/nachher
(nixpkgs-Lock `c555305`, Release 27.05).

Der Wechsel 26.05 → 26.11 ist verifiziert folgenlos (drvPath-Vergleich): SPIELKISTE/HAL9000
bit-identisch, BFG9000 verliert nur den ZFS-`forceImportRoot` (Default `true` → `false`) —
irrelevant, sobald die endgültige `hostId` im Pool-Label steht (Import-Guard greift nur bei
hostid-Mismatch auf einem unclean Pool, also praktisch nur direkt nach der Erstinstallation).

Nicht ohne guten Grund ändern.

### Lokale KMT-VPN-VM auf BFG9000 und SPIELKISTE

Das Feature `kmtVpnVm` erzeugt das persistente TAP `kmt-bue` für die vorhandene
libvirt-Session-VM `R2001-neu`. NetworkManager ignoriert das TAP; systemd-networkd
verwaltet ausschließlich dieses Interface. Es setzt bei Carrier die statische Adresse
`90.101.0.158/24` sowie Routen für `90.0.0.0/8` und `224.0.0.0/4`. Ohne laufende VM
entfernt networkd Adresse und Routen. Die VM startet weiterhin manuell.

VM-Definition und Image werden lokal außerhalb des Config-Repos verwaltet. Das Image
liegt unter `/home/muhackel/.local/share/libvirt/images/R2001-neu.qcow2`; die VM ist
unter `qemu:///session` registriert. Die Flake verwaltet ausschließlich das Host-Netzwerk.

### Rollenspiel-Software als eigene Pakete (statt /opt-Wrapper)

`genesis`, `commlink6` und `helden-software` liegen unter `packages/` und hängen am
Feature-Flag `games` (Liste `wantedGames` in `modules/software/applications/games.nix`).
Eigene Feature-Flags gibt es nicht mehr — die früheren `local.features.genesis` /
`.comlink6` samt ihrer Wrapper-Module sind entfallen.

Alle drei ziehen das offizielle Hersteller-`.deb` und entpacken es mit `dpkg-deb -x`;
die Debs bringen neben der Anwendung auch die Icons für den Menüeintrag mit.

| Paket | Aufbau | Start |
|-------|--------|-------|
| `helden-software` | reines Swing-JAR, kein JavaFX, keine nativen Libs | `jre` direkt, Argumente wie der Hersteller-Launcher (`-hsDebianMode`) |
| `genesis` | jpackage-Bundle mit eigener Java-17-Runtime + JavaFX | `steam-run` + `LD_LIBRARY_PATH` (GTK3/X11) |
| `commlink6` | jpackage-Bundle, nur der **Updater** | `steam-run` + `LD_LIBRARY_PATH` (GTK3/X11) |

Warum bei den jpackage-Bundles weiterhin `steam-run` statt `autoPatchelfHook`: JavaFX
entpackt seine nativen Libs erst zur Laufzeit aus den `javafx-*-linux.jar`, autoPatchelf
erreicht sie also gar nicht. Deshalb `dontPatchELF` + `dontStrip` — die RPATHs des
Bundles dürfen nicht angefasst werden. Der Launcher leitet sein `$ROOTDIR` aus dem
eigenen Pfad ab, das Bundle läuft daher unverändert aus dem Store.

Bei Commlink6 wird nur der Bootstrap deklarativ: der Updater lädt die eigentliche
Anwendung zur Laufzeit nach `~/CommLink6` und hält sie dort aktuell. Upstream liefert
nichts anderes aus. Der Launcher heißt mit Leerzeichen `Commlink6 Updater` und muss so
heißen — jpackage sucht die zugehörige `.cfg` über den eigenen Programmnamen.

**Platzbedarf:** genesis ~152 MB, commlink6 ~173 MB pro Generation. Bei
`--delete-older-than 21d` entsprechend einplanen.

**`curlOptsList = [ "--insecure" ]` in `packages/genesis` und `packages/comlink6`
entfernen, sobald das Zertifikat von `www.rpgframework.de` erneuert ist** (abgelaufen
am 2026-08-20, einziger Downloadserver, kein Alternativhost). Die Integrität sichert
der Hash der Fixed-Output-Derivation; der Workaround betrifft nur die
Transport-Validierung.

### BKM ConfigTool (`packages/configtool`, Feature `ptls`)

Seit 2.0.1 ist das ConfigTool ein Python-/PySide6-Port des Xojo-Tools 1.45, ausgeliefert
als Nuitka-Onefile (`pyConfigTool_2.0.1_Linux_x64_Trixie`, per LFS über eine eigene Regel
in `.gitattributes`, weil die Datei keine Endung hat). Der Bootstrap braucht nur libc und
entpackt bei jedem Start rund 170 MB nach `$TMPDIR`. Stattdessen entpackt
`unpack-nuitka.py` den zstd-Payload zur Build-Zeit (direkt hinter dem ELF-Ende: `KAY`,
zstd-Stream aus `name\0`, Flag-Byte, Größe als u64), danach verdrahtet `autoPatchelfHook`
die Laufzeit-Libs. Ignoriert werden nur `libQt6EglFsKmsGbmSupport.so.6` und
`libtiff.so.5` (Plugins eglfs-kms und qtiff, auf dem Desktop ungenutzt).

Trixie- statt Bullseye-Build: Qt/PySide6 6.11 und OpenSSL 3 statt 6.9 und OpenSSL 1.1.
Gegenüber 1.45 entfallen Emulator, `Tools/` und `keyimport.txt`. Einstellungen und Logs
liegen unter `~/.config/BKM/ConfigTool/`. Seriell über pyserial (Gruppe `dialout` ist
gesetzt), daneben TCP. Das Tool ruft `https://antunes.it/releasenote.xml` ab.

Bricht das Entpacken bei einem Update, hat BKM die Nuitka-Version und damit eventuell das
Payload-Format gewechselt.

### ThinkPad-Akkuwerkzeug (`thinkpadBattery`)

Feature-Flag für HAL9000 und BFG9000 (nicht in `commonFeatures` — SPIELKISTE hat keinen
Akku). Installiert `pkgs.tlp` plus das eigene GUI `packages/thinkpad-battery`.

**`services.tlp.enable` bleibt bewusst aus.** power-profiles-daemon behält die
Power-Verwaltung (beide schließen sich in NixOS gegenseitig aus); tlp wird nur als
Werkzeug für die Batteriepflege-Kommandos installiert:

| Kommando | Wirkung |
|----------|---------|
| `tlp setcharge <start> <stop> [BAT]` | Ladeschwellen temporär setzen |
| `tlp fullcharge [BAT]` | einmalig auf 100 % laden (hebt die Schwellen temporär an) |
| `tlp discharge [BAT] [ziel%]` | erzwungene Entladung am Netzteil |
| `tlp recalibrate [BAT]` | vollständig entladen, dann auf 100 % laden |

Backend ist `natacpi` — seit Kernel 5.17 exportiert `thinkpad_acpi` pro Akku
`charge_control_{start,end}_threshold` und `charge_behaviour` (`auto`,
`inhibit-charge`, `force-discharge`). Weder `tp_smapi` noch `acpi_call` nötig; das galt
für ThinkPads vor Sandy Bridge. Verifiziert auf HAL9000 mit `tlp-stat -b`.

**`/etc/tlp.conf` ist Pflicht, obwohl kein Dienst läuft.** Fehlt die Datei, meldet
`read_config` (in `share/tlp/tlp-func-base`) rc=5 und überspringt das `. "$_conf_tmp"` —
die zusammengeführte Runtime-Config wird dann gar nicht gesourct und die Vendor-Presets
fehlen, auf denen `fullcharge` und `recalibrate` beruhen.

**Und darin muss `TLP_ENABLE=1` stehen.** `check_tlp_enabled` (ebenfalls
`tlp-func-base`) bricht sonst *jedes* Kommando mit *"TLP power save is disabled"* ab —
die Variable steuert nicht nur den Dienststart, sondern gibt die Kommandos überhaupt
erst frei. Scharf geschaltet wird dadurch nichts: ohne `services.tlp.enable` existieren
weder `tlp.service`/`tlp-sleep.service` noch die udev-Regeln aus `lib/udev/rules.d`, die
`tlp start` auslösen würden — verifiziert mit `systemctl list-unit-files | grep tlp`
(leer) auf HAL9000.

**Konflikt mit Plasma beachten:** PowerDevil verwaltet die Ladeschwellen ebenfalls
(Systemeinstellungen → Energieverwaltung, via `org.kde.powerdevil.chargethresholdhelper`)
und setzt sie bei Profilwechseln neu. Über das GUI oder `tlp setcharge` gesetzte Werte
können dadurch wieder überschrieben werden. Vollladen und Kalibrieren kann Plasma nicht —
dafür existiert das Werkzeug.

Das GUI (PySide6, passt zu Plasma) findet die Akkus dynamisch über
`/sys/class/power_supply/BAT*` — HAL9000 hat zwei (intern + Wechselakku), BFG9000 einen.
Lesen läuft ohne Rechte, alle Eingriffe über `pkexec` (`/run/wrappers/bin/pkexec`, der
setuid-Wrapper) und den KDE-Polkit-Agenten.

**Platzbedarf:** PySide6 zieht den Bindings-Stack (shiboken6, qtcharts, qt3d, …) nach —
rund 1 GB, aber nur einmal im Store. Alle Generationen teilen sich dieselben Pfade; ein
zweites Mal belegt wird er erst, wenn ein nixpkgs-Bump den Qt-/PySide6-Stack ändert und
daneben noch Generationen mit dem alten Stand gehalten werden.

Die Kalibrierung läuft als transiente Unit `tlp-recalibrate-<BAT>.service`
(`systemd-run --collect`), überlebt also das Schließen des Fensters; das GUI zeigt sie als
laufend an und bietet Abbruch. Weil ein harter Abbruch `charge_behaviour` auf
`force-discharge` stehen lassen kann, blendet das GUI in dem Fall
„Laden zurücksetzen“ ein — das setzt die Schwellen neu und schreibt `auto` zurück.

### Deklarative Plasma-Konfiguration (`plasmaManager`)

Schaltet `programs.plasma.enable` — plasma-manager verwaltet die Plasma-Konfiguration.
Aktiv **nur auf HAL9000** (nicht in `commonFeatures`).

**plasma-manager an ≠ Controller an.** Das Flag steht bewusst neben `kwinXmonadLite` und
nicht darunter. Vorher setzte allein das Projektmodul `programs.plasma.enable` (unter
seinem eigenen `mkIf`); fiel `kwinXmonadLite`, ging plasma-manager mit aus — und weil
dessen gesamter Schreibvorgang an einem `home.activation`-Skript unter
`mkIf plasmaCfg.enable` hängt, wurde gar nichts mehr geschrieben. Mit
`overrideConfig = false` blieb der alte Stand einfach stehen (`Lock Session=Ctrl+Alt+L`,
`Edit Tiles=none`), `Meta+L` sperrte nie wieder. Es gab also **keinen verwalteten
Aus-Zustand**. Mit dem eigenen Flag läuft plasma-manager unabhängig weiter und kann die
KDE-Vorgaben zurückschreiben, sobald der Controller abgeschaltet wird.

An `plasmaManager` allein hängt auch `programs.plasma.searchPlugins.webSearchKeywords` —
plasma-managers Modul `search-plugins/web-search-keywords.nix` hat keinen `mkIf` und
löscht das eingestellte Standard-Suchkürzel, sobald plasma-manager überhaupt läuft.

### KWin-Layout-Controller (`kwinXmonadLite`)

Feature-Flag, aktiv **nur auf HAL9000** (nicht in `commonFeatures`) und wirksam **nur
zusammen mit `plasmaManager`**. SPIELKISTE bleibt Arbeits- und Entwicklungsmaschine und
lädt `kwin-xmonad-lite` weiterhin von Hand über `nix run` aus dem Projektrepo; BFG9000
bekommt es (noch) nicht.

Der Weg ist vollständig deklarativ und läuft über drei Stellen:

| Stelle | Aufgabe |
|--------|---------|
| `flake.nix` | Inputs `plasma-manager` und `kwin-xmonad-lite`; letzterer folgt `nixpkgs`, `home-manager` **und** `plasma-manager` |
| `lib/default.nix` | `home-manager.sharedModules` — der einzige strukturelle Zusatz; liefert beide Home-Manager-Module an jede HM-Konfiguration |
| `modules/user/muhackel/kwin-xmonad-lite.nix` | `lib.mkMerge` aus drei Zweigen: plasma-manager an (`plasmaManager`), Controller an samt Umlegung der kollidierenden KDE-Kürzel (`plasmaManager && kwinXmonadLite`), Controller aus samt Rückstellung der KDE-Vorgaben (`plasmaManager && !kwinXmonadLite`) |

**Beide plasma-manager-Pins müssen zusammenfallen.** Das Projektflake führt einen eigenen
`plasma-manager`-Input für seinen `checks.home-module`. Ohne das `follows` wertete der
Projektcheck eine andere Version aus als der Host tatsächlich importiert.

**`homeModules`, nicht `homeManagerModules`.** Bei plasma-manager ist der alte Name nur
noch ein `lib.warn`-Wrapper (Deprecation-Warnung bei jeder Auswertung), und Nix 2.34 kennt
ihn gar nicht mehr als Flake-Output. Das Projektflake exportiert `homeModules.default` als
Definition und hält `homeManagerModules.default` nur als Alias.

**KDE-Shortcut-Politik — nur dort, wo das Flag gesetzt ist.** `Meta+L` („Sitzung sperren“)
wird auf `Ctrl+Alt+L` umgelegt, `Meta+T` („Kachelung bearbeiten“) auf keine Taste. Grund
ist ein gemessener Livebefund vom 2026-09-06 auf SPIELKISTE: beim Registrieren der zwölf
`xml-*`-Aktionen standen beide Einträge bereits in `kglobalshortcutsrc`, und in **beiden**
Fällen gewann der vorhandene Eintrag — `Meta+L` sperrte die Sitzung, `Meta+T` öffnete den
Kachel-Editor. `registerShortcut` ruft `KGlobalAccel::setShortcut` ohne `NoAutoloading`
und liefert trotzdem immer `true`, meldet die Kollision also nicht. Die Umlegung ist damit
Voraussetzung dafür, dass `xml-expand` und `xml-sink` ihre Taste überhaupt bekommen; die
zehn konfliktfreien Tasten funktionierten im selben Lauf alle.

Die Umlegung steht bewusst **hier** und nicht im Projektmodul — dessen
`relocateKdeShortcuts` bleibt aus, die Shortcut-Politik gehört in die Host-Konfiguration.

**Der Aus-Zweig stellt beide Kürzel zurück.** Ist `plasmaManager` gesetzt und
`kwinXmonadLite` nicht, schreibt das Modul `Lock Session = [ "Screensaver" "Meta+L" ]` und
`Edit Tiles = [ "Meta+T" ]`. Das sind keine erfundenen Vorgaben, sondern der am 2026-09-06 auf
SPIELKISTE gelesene Ist-Stand aus `kglobalshortcutsrc` **vor** der Registrierung der
`xml-*`-Aktionen. Ohne diesen Zweig gäbe es kein Zurück: `overrideConfig = false` löscht
nicht mehr deklarierte Schlüssel nicht.

Das Projektmodul zieht im selben Zug seinen eigenen Teil zurück: es setzt
`kwin-xmonad-liteEnabled = false` und schreibt die zwölf `xml-*`-Tasten auf `none`.
Die Zeilen bleiben stehen — ein `unregisterShortcut` gibt es nicht —, aber die Taste
ist damit frei, und `Meta+L` sperrt wieder. Ohne dieses Zusammenspiel (Hostflag hält
plasma-manager am Leben, Projektmodul schreibt den Aus-Zustand) bliebe der Controller
faktisch eingeschaltet.

**Live-Abnahme auf HAL9000 (2026-09-06):** Die Fälle 24–24e bestanden gegen den
Projekt-Pin `8f287d9`. Das Skript lief aus dem Store mit zwölf registrierten Kürzeln;
alle zwölf Aktionen wurden per `/dev/uinput` ausgelöst. Die umgelegten KDE-Kürzel,
die sechs gesetzten Einstellungen, das Entfernen von `gapOuter` sowie der Aus-Zustand
mit freigegebenen `xml-*`-Tasten funktionierten wie vorgesehen. Anschließend wurde
HAL9000 vollständig auf Generation 584 zurückgebaut. Der Branch ist damit mergefähig.
Der nachgezogene Branch pinnt den gemergten Re-Audit-Stand; der vollständige
`nix flake check` war grün.

`modules/options.nix` verwirft `kwinXmonadLite = true`, wenn `plasma6` oder
`plasmaManager` fehlt. `checks.x86_64-linux.kwinXmonadLite-disabled` wertet HAL9000
zusätzlich mit abgeschaltetem Controller aus und prüft Plugin-Flag, alle zwölf
freigegebenen `xml-*`-Tasten sowie die zurückgestellten KDE-Kürzel.

**`settings` bleibt bei den Vorgabewerten.** Das Projektmodul schreibt ohnehin immer alle
sechs Schlüssel (`gapOuter`, `gapInner`, `excludes`, `masterRatio`, `defaultLayout`,
`debug`) nach `[Script-kwin-xmonad-lite]` in `kwinrc`, weil plasma-manager mit
`overrideConfig = false` läuft und nicht mehr deklarierte Schlüssel nicht löscht.

Beim Abschalten bleibt `[Script-kwin-xmonad-lite]` mit den zuletzt geschriebenen Werten
in `kwinrc` stehen. Das ist wirkungslos, weil das Plugin deaktiviert ist und seine zwölf
Tasten auf `none` stehen. Beim erneuten Aktivieren überschreibt das Modul alle sechs
Werte.

**Änderungen werden erst nach erneuter Anmeldung wirksam.** `nixos-rebuild switch`
schreibt `kwinrc`, startet den laufenden Controller aber nicht neu, und KWin lädt eine
bereits geladene Plugin-Id nicht erneut.

**Negativnachweis, dass die anderen Hosts unberührt bleiben:** der drvPath von
`system.build.toplevel` ist für SPIELKISTE und BFG9000 bit-identisch zu dem vor der
Einbindung; nur HAL9000 ändert sich. Dazu ergeben sich dort
`programs.kwin-xmonad-lite.enable = false`, `programs.plasma.enable = false`, kein
`configFile.kwinrc`, leere `programs.plasma.shortcuts` und kein Paket in `home.packages`.

### KI-Pakete (`ai`)

Feature-Flag in `commonFeatures`, Modul `modules/software/applications/ai.nix`. Zwei Listen:

| Liste | Inhalt |
|-------|--------|
| `aipkgs` | Agents und ihr direktes Zubehör: `llm-agents.{claude-code,codex,opencode,ccusage}`, `t3code` + `t3code.desktop` (Override, siehe unten), `codexbar-plasma`, `defuddle`, `bun`, `mcpvault`, `better-sqlite3`, `obsidian` |
| `aisupportpkgs` | Werkzeuge, die Agents auf der Shell aufrufen (`jq`, `sqlite`, `sshpass`, `ripgrep`, `shellcheck`, `gh`, `glab`, `mermaid-cli`, `poppler-utils`, …) |

**Agents aus `llm-agents.nix`.** Der Flake-Input `llm-agents` (`github:numtide/llm-agents.nix`)
wird täglich aktualisiert, claude-code teils mehrmals am Tag. So bekommen die Agents neue
Versionen, ohne dass nixpkgs dafür bewegt werden muss. Aktualisieren mit
`nix flake update llm-agents`.

Eingebunden über ein eigenes Overlay in `lib/default.nix`: `pkgs.llm-agents` zeigt direkt
auf `llm-agents.packages.<system>`. Bewusst **nicht** über das `overlays.shared-nixpkgs` des
Projekts und **ohne** `inputs.nixpkgs.follows`: Nur gegen den eigenen nixpkgs-Pin des
Projekts treffen die Pakete den Cache `cache.numtide.com` (in `lib/caches.nix` und
`flake.nix:nixConfig`). Der Preis ist eine zweite nixpkgs-Closure im Store. `t3code`
liefert `t3`, der Output `t3code.desktop` die Desktop-App mit Menüeintrag.

**t3code nur mit den genutzten Providern.** Upstream legt per `makeWrapper --prefix PATH`
alle Provider-CLIs (`codex`, `claude-code`, `cursor-agent`, `grok`, `opencode`) in die
Closure von `t3` und `t3code-desktop`. `ai.nix` überschreibt `providerPackages` auf
`codex`, `claude-code` und `opencode` aus `llm-agents`; `grok` und `cursor-agent` entfallen.
Lokal gebaut wird dadurch nur der dünne Wrapper, `t3code.unwrapped` bleibt derselbe
Store-Pfad und kommt aus dem Cache. Statt `llm-agents.t3code-desktop` (ein `symlinkJoin`
über das nicht überschriebene `t3code.desktop`) wird direkt `t3code.desktop` installiert.

**Doppelungen sind gewollt.** Allgemein nützliche Pakete (`obsidian`, `git`, `gh`, `wget`,
`unzip`, `plantuml`, `nixfmt`, `python3`) stehen zusätzlich in `apppkgs`/`clipkgs`/
`devpackages`, damit ein Host mit `ai = false` sie behält. Identische Store-Pfade
kollidieren in `environment.systemPackages` nicht.

`aisupportpkgs` beruht auf der Auswertung der Claude-Code- und Codex-Transkripte vom
2026-09-14: aufgenommen sind die Pakete, die Agents am häufigsten ad hoc per `nix shell` /
`nix-shell -p` nachluden, sowie die meistgenutzten Befehle ohne Basissystem-Abdeckung.
`ripgrep` und `jq` waren vorher **nicht** systemweit vorhanden — sie standen nur im PATH des
`claude-code`-Wrappers. Projektspezifisches (`biome`, `tsc`, `nginx`, `gcc`) gehört weiter
in die devShells der Projekte.

**`t3code-desktop` ohne eigenen Wrapper.** Seit t3code 0.0.44 liefert Upstream `node-pty`
als Prebuild ohne RPATH aus. Electron hat libstdc++ – anders als `nodejs` – nicht geladen,
der Desktop-Backend-Child stirbt dann mit `code=1` und das Fenster erscheint nie (Diagnose:
`~/.t3/userdata/logs/server-child.log`, `NodePtyModuleLoadError`). Der lokale
`LD_LIBRARY_PATH`-Wrapper in `ai.nix` ist am 2026-10-01 entfallen: `llm-agents.nix` patcht
das Prebuild seit [`ba967e4`](https://github.com/numtide/llm-agents.nix/commit/ba967e4fd9bc9390acd5d02da328665a8a707bae)
selbst per `autoPatchelf` (RUNPATH auf `gcc-lib`, mit `readelf -d` geprüft).

Ein zweiter lokaler Wrapper (Commit `7d65a7b`, 2026-10-05) tauschte das Electron des
llm-agents-Pakets gegen `pkgs.electron_44` aus dem System-nixpkgs: Das llm-agents-Electron
hing damals an einer älteren glibc und konnte das System-Mesa nicht laden (`GLIBC_2.43`
fehlte); ohne Mesa griff glvnd auf Optimus-Hosts zur Nvidia-EGL und t3code-desktop starb
mit einem Wayland-Protokollfehler. Entfallen am 2026-10-18: beide nixpkgs stehen auf
glibc 2.44, und `t3code.unwrapped.desktop` aus `llm-agents` referenziert denselben
Store-Pfad `electron-44.7.2` wie `pkgs.electron_44` (mit `nix-store -q --references`
geprüft). Driftet der llm-agents-nixpkgs wieder hinter das System zurück, kehrt das
Symptom zurück; dann den Wrapper aus `7d65a7b` wiederherstellen.

Der Aktivierungsschritt `claudeJsonSymlink` (`~/.claude.json` → `~/.claude/claude.json`)
liegt in `modules/user/muhackel/default.nix`, weil er den User betrifft, läuft aber nur
unter `local.features.ai`.

### Emacs über Home Manager (Daemon plus `emacs` als Client)

Gilt ohne Feature-Flag für alle Hosts. Das Modul `modules/user/muhackel/emacs.nix` ersetzt
das frühere NixOS-`services.emacs`. Die Konfiguration stammt aus der `~/.emacs` von HAL9000
(Stand 2024-08-08), Theme `abyss`.

| Stelle | Aufgabe |
|--------|---------|
| `emacs.nix` | `programs.emacs` (`emacs-pgtk` plus Pakete aus nixpkgs), `services.emacs`, Wrapper `emacs` |
| `emacs/init.el` | Konfiguration, landet als `~/.emacs` |
| `emacs/early-init.el` | setzt `package-user-dir` auf `~/.emacs.d/elpa-local` |
| `emacs/lisp/` | Cisco-/IOS-Modi, als `trivialBuild` gebaut |

**`emacs-pgtk` statt `emacs-gtk`.** Der X11-Build läuft über XWayland und hängt unter KWin beim
Ziehen am Fensterrand ([GNU-Bug #80322](https://debbugs.gnu.org/cgi/bugreport.cgi?bug=80322)),
Maximieren und Edge-Snapping gehen. Am 2027-01-02 in einem virtuellen KWin 6.8.4 mit Emacs 31.1
gemessen: Beim Ziehen um 300 px wuchs das Fenster mit `emacs-gtk` um 12 px, mit `emacs-pgtk` um
297 px. Emacs-Fenster über `ssh -X` sind mit pgtk nicht vorgesehen, dort `-nw` nutzen.

**Transparenz über `alpha-background`, nicht `alpha`.** pgtk setzt `alpha` erst beim ersten
Fokuswechsel und dann auf jedes verschachtelte Widget einzeln (`set_opacity_recursively` in
`pgtkterm.c`). Aus 80 % werden so 41 % für den Textbereich (gemessen). Mit `alpha-background`
bleiben Text, Menü- und Werkzeugleiste deckend.

**Der Daemon hängt an `graphical-session.target`.** Am `default.target` startet er wegen
`linger` schon beim Boot, ohne `DISPLAY` und `XAUTHORITY` der späteren Sitzung (so gemessen
am alten Dienst auf SPIELKISTE). Beim Abmelden endet er mit der Sitzung.
`X-RestartIfChanged=false` kommt aus dem HM-Modul: Ein `switch` startet den laufenden Daemon
nicht neu, Änderungen greifen nach `systemctl --user restart emacs` oder neuer Anmeldung.

**`emacs` ist ein Wrapper um `emacsclient`** und verdeckt per `lib.hiPrio` das Original. Der
Menüeintrag „Emacs“ ruft `emacs %F` über den PATH auf und landet ebenfalls dort. `-nw` öffnet
einen Terminal-Frame, jede andere Option (`--batch`, `-Q`, …) startet eine echte Instanz. In
einer grafischen Sitzung startet der Wrapper den Dienst bei Bedarf. Ohne Display (SSH) startet
er ihn bewusst nicht, weil dem Daemon sonst die Sitzungsumgebung fehlt. Dort läuft ohne Daemon
eine eigenständige Instanz.

**`~/.emacs` statt `init.el`:** Emacs bevorzugt `~/.emacs`, eine Altdatei würde `init.el`
verdecken. `force = true` überschreibt sie. Customize schreibt nach `~/.emacs.d/custom.el`.

**Altes `~/.emacs.d/elpa` bleibt liegen, wird aber ignoriert.** package.el aktiviert sonst die
jeweils neuere Version und zieht damit alte MELPA-Stände den Nix-Paketen vor.

Nicht übernommen: `paradox` und die Paketarchive (Pakete kommen aus Nix), das GitHub-Token und
das rcirc-Passwort (das Repo ist öffentlich), `docker-compose-mode`, `arc-dark-theme` und
`alpha` (fehlen in nixpkgs, Compose-Dateien öffnet `yaml-mode`).

### ArtCraft Launcher als User-Flatpak (`artcraft`)

Feature-Flag in `commonFeatures`, Home-Manager-Modul `modules/user/muhackel/flatpak.nix`.
Der Launcher kommt aus dem offiziellen Flatpak-Remote von ArtCraft, nicht aus nixpkgs und
nicht als Nix-Paket:

| Stelle | Aufgabe |
|--------|---------|
| `flake.nix` | Input `nix-flatpak` (`github:gmodena/nix-flatpak/v0.8.0`, ohne eigene Inputs) |
| `lib/default.nix` | `nix-flatpak.homeManagerModules.nix-flatpak` in `home-manager.sharedModules` |
| `modules/user/muhackel/flatpak.nix` | Remote `artcraft-oci`, Paket `ai.storyteller.artcraft-launcher`, wöchentlicher Update-Timer |

**Das Remote.** `https://getartcraft.com/artcraft-oci.flatpakrepo` zeigt auf
`oci+https://getartcraft.com`, einen Flatpak-OCI-Index über die Images auf ghcr.io. Er ist
GPG-signiert (`GPGKey` plus `SignatureLookaside=https://getartcraft.com/oci-signatures`) und
listet den Launcher sowie alle *Craft-Apps auf dem Tag `stable-<arch>`. Der Launcher erkennt
genau dieses Remote (`is_artcraft_remote` in `crates/native/src/packages.rs`) und installiert
die Apps darüber per `flatpak-spawn --host` als Host-Flatpaks. Die `.flatpak`-Bundles in den
GitHub-Releases enthalten kein `--repo-url` und bekämen über Flatpak nie Updates. Deshalb
ist das Remote der Weg und nicht das Bundle.

Am 2026-12-21 in einem isolierten `FLATPAK_USER_DIR` mit Flatpak 1.18.6 geprüft: `remote-add`
übernimmt `gpg-verify=true` und `xa.signature-lookaside`, die Installation des Launchers
(0.21.0) läuft mit Signaturprüfung durch, `flatpak update` funktioniert. Nur
`flatpak remote-info` bricht mit HTTP 401 von ghcr.io ab, Installation und Update betrifft das
nicht.

**User-Installation.** Alles landet unter `~/.local/share/flatpak`, die System-Flatpaks
(`flatpak-repo.service` in `modules/software/applications/default.nix`) bleiben unberührt. Die
Runtime `org.freedesktop.Platform` kommt aus dem User-Remote `flathub`, das nix-flatpak per
Default anlegt (deshalb `lib.mkOptionDefault` bei `remotes`). `uninstallUnmanaged` bleibt aus:
Die Apps, die der Launcher installiert, und alles von Hand Installierte fasst nix-flatpak nicht
an.

**`enable` explizit setzen.** Der Default von `services.flatpak.enable` im HM-Modul folgt
`osConfig.services.flatpak.enable`, und das ist auf allen Hosts `true`. Ohne die explizite
Bindung an `local.features.artcraft` liefe nix-flatpak auf jedem Host mit, auch bei
abgeschaltetem Flag.

**Updates.** `update.auto` legt `flatpak-managed-install-timer.timer` (User, wöchentlich) an.
Der Timer läuft `flatpak install --or-update` nur für die deklarierten Pakete. Die *Craft-Apps
aktualisiert der Launcher selbst, Discover zeigt Updates aus dem User-Remote ebenfalls an.
Installiert wird beim HM-Aktivieren über `flatpak-managed-install.service`, der Dienst braucht
Netz.

**Abschalten.** Steht das Flag auf `false`, ist das ganze Modul aus, und nix-flatpak räumt
nichts ab. Remote und Launcher bleiben installiert, bis man sie mit `flatpak --user uninstall`
und `flatpak --user remote-delete artcraft-oci` entfernt. Ein Entfernen nur aus
`packages` bei weiterhin gesetztem Flag deinstalliert dagegen sauber.

**Frühere Nix-Paket-Variante entfallen (2026-12-21).** Vorher stand der Flake-Input
`artcraft-launcher` (`github:storytold/craft-launcher`) samt Overlay im Lock, das Paket in
`apppkgs` war auskommentiert, weil der Upstream-Build scheiterte (Vendoring von `craft-libs`
bzw. `[patch.unused]` bei `importCargoLock`). Input, Overlay und Zeile sind entfernt.

### Apple-Anbindung (`apple`)

Feature-Flag in `commonFeatures`, Modul `modules/software/applications/apple.nix`:

| Baustein | Quelle | Aufgabe |
|----------|--------|---------|
| Tether | Flake-Input `tether` (`github:zackb/tether/v0.3.12`), Modul über `lib/default.nix` | Zwischenablage, Dateien, iMessage/SMS, Mitteilungen |
| UxPlay | nixpkgs, nur Paket | AirPlay-Empfang, Start von Hand mit `uxplay` |
| LibrePods | nixpkgs-Modul `programs.librepods` | AirPods, setcap-Wrapper für die Gruppe `librepods` |

**Tether aus dem Upstream-Flake**, weil nixpkgs nur das Paket ohne Modul hat. Der Input ist auf
ein Release-Tag gepinnt: Für ein Update das Tag in `flake.nix` ändern, `nix flake update` allein
bewegt ihn nicht.

**Bluetooth.** `bluetooth.enable` setzt `General.Experimental = true` (Bearer-API für die
Mitteilungen, muss vor dem Koppeln aktiv sein) und über `tether-btclass@hci0.service` die Class of
Device auf A/V Hands-Free. Ohne diese Klasse bietet iOS „Nachrichtenmitteilungen“ und „Kontakte
synchronisieren“ nicht an. `Enable`/`Disable` in `modules/hardware/bluetooth` kollidieren damit
nicht: BlueZ 5.87 kennt beide Schlüssel nicht und meldet `Unknown key` im Journal.

**AirPods macht LibrePods.** Die Unterstützung in Tether ist ab Werk aus und bleibt es, sonst
konkurrieren zwei Programme um denselben Kanal.

**Avahi.** `wifi.enable` schaltet das Publishing ein (vorher auf allen Hosts aus), UxPlay braucht es
ebenfalls. Der Hostname und seine Adressen werden dadurch in jedem verbundenen Netz angekündigt.

**`tetherd` startet am `default.target`**, wegen `linger` also schon beim Boot. Das ist hier in
Ordnung: Der Daemon findet eine später gestartete Wayland-Sitzung selbst (`docs/HEADLESS.md`).

**Owly (AirDrop) bewusst weggelassen:** Bedingung war, dass es auch mit den Intel-WLAN-Chips der
Notebooks sauber läuft. Laut Upstream ist der Intel 8265 nur über einen ungetesteten Workaround
nutzbar, beim AX201 ist das WLAN währenddessen getrennt.

### Tailscale (`tailscale`)

Feature-Flag in `commonFeatures`, Modul `modules/software/applications/tailscale.nix`. Verbindet nur
die Geräte untereinander, ohne Subnet Router und Exit Node. datengrab ist bewusst nicht dabei.

**Anmeldung von Hand:** einmal je Gerät `sudo tailscale up --operator=muhackel`, nach einer
Neuinstallation erneut. Ohne `--operator` fehlte die Einstellung nach dem Login, bis
`tailscaled-set.service` wieder lief (am 2027-01-02 auf HAL9000 und BFG9000 beobachtet). Ein
Auth-Key gehört nicht in die Flake (Repo öffentlich). Node Keys laufen standardmäßig nach 180 Tagen
ab, dann hilft `sudo tailscale up --force-reauth --operator=muhackel`.

**`services.resolved`** schaltet das Modul für HAL9000 ein, auf SPIELKISTE und BFG9000 lief es
bereits. Ohne resolved überschreiben NetworkManager und `tailscaled` sich gegenseitig
`/etc/resolv.conf` ([Doku](https://tailscale.com/kb/1188/linux-dns)).

**SSH** läuft über den normalen sshd. Tailscale SSH bleibt aus, es würde Port 22 im Tailnet übernehmen.

**Die Firewall ist auf allen Hosts aus.** Jedes Gerät im Tailnet erreicht damit alle Dienste, die
nicht nur auf localhost lauschen. Vor dem Freigeben an andere Personen ändern.

### Lanzaboote und disko über FlakeHub

Beide Inputs zeigen auf `https://flakehub.com/f/nix-community/<projekt>/*`. Damit holt
`nix flake update` immer das neueste Release, nie den Entwicklungsstand. Bei Lanzaboote ist
das Absicht, weil es den Bootloader von SPIELKISTE betrifft.

### Secure Boot über Lanzaboote

`flake.nix` definiert zwei Modullisten für `extraModules`:

| Liste | Host | Inhalt |
|-------|------|--------|
| `secureBoot` | SPIELKISTE | Lanzaboote statt systemd-boot, Schlüssel unter `/var/lib/sbctl` von Hand angelegt |
| `secureBootAutoKeys` | HAL9000, BFG9000 | dazu `autoGenerateKeys` und `autoEnrollKeys` |

Mit `secureBootAutoKeys` entstehen die Schlüssel beim ersten `switch` und liegen danach unter
`/boot/loader/keys/auto`. systemd-boot trägt sie ein, sobald die Firmware im Setup Mode ist.
Es zählt dabei herunter, ein Tastendruck bricht ab.

**Setup Mode auf ThinkPads:** F1, Security → Secure Boot, „Enabled“, dann „Reset to Setup
Mode“, F10. Nicht „Clear All Secure Boot Keys“, das löscht auch die Sperrliste (dbx).

**`includeMicrosoftKeys` nie abschalten** (Default `true`). Auf ThinkPads ist Firmware wie das
Option-ROM der GPU mit Microsoft-Schlüsseln signiert, ohne sie kann das Gerät unbrauchbar
werden ([ArchWiki](https://wiki.archlinux.org/title/Unified_Extensible_Firmware_Interface/Secure_Boot)).

**HAL9000 nur noch mit Lanzaboote bauen.** Eine Generation aus einem Stand davor ist nicht
signiert und startet bei aktivem Secure Boot nicht. Ausweg: Secure Boot im BIOS ausschalten.

**Memtest86+ und netboot.xyz** signiert `modules/hardware/secure-boot`. Die Schalter
`boot.loader.systemd-boot.{memtest86,netbootxyz}.enable` wirken nur mit systemd-boot,
Lanzaboote ignoriert sie. Das Modul hüllt deshalb `boot.lanzaboote.package` (`lzbt`) ein und
legt beide Programme nach jedem Lauf signiert samt Menüeintrag auf die ESP: bei `switch`, beim
ersten Erzeugen der Schlüssel und beim ESP-Resync nach dem GC. Der VM-Test
`nix build .#tests.secure-boot-tools` startet Memtest86+ mit aktivem Secure Boot.
Die EDK2-Shell fehlt mit Absicht: Signiert wäre sie ein Werkzeug für jeden mit Zugang zum
Bootmenü. netboot.xyz selbst startet, die Kernel von dort prüft die Firmware aber ebenfalls,
unsignierte Installer brauchen also weiterhin ausgeschaltetes Secure Boot.

Beim ersten `switch` kann `fwupd-efi.service` scheitern, weil er vor
`generate-sb-keys.service` signieren will. Ein Neustart des Dienstes genügt.

Am 2026-12-31 auf HAL9000 geprüft: `bootctl status` meldet „Secure Boot: enabled (user)“,
die Nvidia- und NFC-Module laden, die dbx blieb erhalten (`20260707`).

### Overlays

Aktive lokale Overlays werden in `configuration.nix` (`usedOverlays`) mit Inline-Kommentar zum
Zweck importiert:

| Overlay | Zweck |
|---------|-------|
| `proxmark3` | Gewünschte HF_COLIN-Firmware mit BlueShark/BTADDON für das „Knopf“-Script |
| `python-metadata-fixes` | Backport der Build-Fixes für `hid-parser` (Solaar), `npm-lockfile-fix` (drawio) und `ranger` aus NixOS/nixpkgs [#607160](https://github.com/NixOS/nixpkgs/pull/607160), [#607248](https://github.com/NixOS/nixpkgs/pull/607248), [#607165](https://github.com/NixOS/nixpkgs/pull/607165). Entfernen, sobald der Lock alle drei enthält (gemergt 2026-12-26); der `hid-parser`-Patch bricht dann den Build ab |

Entfallen:

- `lact-libdisplay-info` (2026-08-02): nixpkgs bietet `libdisplay-info_0_3` selbst an.
- `bubblewrap-setuid` (2026-09-03): nixpkgs erzeugt den Steam-`bwrap`-Wrapper nicht mehr.
- `spamassassin-ssl-test` (2026-09-03): nixpkgs überspringt `spamd_ssl.t` selbst.
- `patool-skip-tests` (2026-09-03): der nixpkgs-Landlock-Fix lässt alle 82 Tests bestehen.
- `libnfc-nci-ldflags` (2026-09-03): der gelockte Maintainer-Fork baut ohne Zusatzflags.
- `osm-gps-map` (2026-09-03): nixpkgs enthält den vollständigen Autotools-Aufbau.
- `openldap-flaky-test` (2026-09-04): der globale Overlay verhinderte Binärcache-Treffer für OpenLDAP und Reverse-Abhängigkeiten wie LibreOffice, GnuPG, SpamAssassin und Evolution.
- `opencode-bun142` (2026-09-19): opencode kommt jetzt aus `llm-agents` als offizielles Upstream-Binary, das den Bun-1.4-Splitting-Crash (NixOS/nixpkgs#563241) nicht hat.
- `pyqt5-abi12` (2026-09-27): bereits deaktiviert; der gelockte nixpkgs-Stand enthält den [SIP-Backport für Legacy-ABIs](https://github.com/NixOS/nixpkgs/blob/e158d9ed9b51c98974c5e66e1ba1c9e0255fecaa/pkgs/development/python-modules/sip/default.nix).
- `ciscoPacketTracer8` (2026-09-27): unbenutztes Overlay samt lokalem Debian-Archiv und auskommentierten Verweisen entfernt.
- `ts3-legacy` (2026-09-27): als eigenes Paket nach `packages/ts3-legacy/` überführt, Pin und Laufzeitabhängigkeiten unverändert.

**Neue Overlay-Verzeichnisse `git add`en** — sonst sieht Nix sie im Flake nicht
(*"Path … is not tracked by Git"*).

### TeamSpeak-3-Legacy-Pin (`packages/ts3-legacy/`)

TeamSpeak 3.6.2 stammt aus dem gepinnten nixos-25.11-Commit
`25f538306313eae3927264466c70d7001dcea1df`. nixpkgs entfernte `teamspeak3` am
2026-04-26 bewusst aus unstable, weil der Client von der nicht mehr regulär gewarteten
Qt5-WebEngine abhängt. Der isolierte Paketbaum erlaubt ausschließlich `teamspeak3` als
unfreies Paket und `qtwebengine-5.15.19` als unsichere Laufzeitabhängigkeit.

`modules/software/applications/default.nix` bindet das Paket per `pkgs.callPackage`
direkt in `communicationpkgs` ein. Es erweitert den globalen Paketbaum nicht.

Der Pin bleibt, solange TeamSpeak 3 benötigt wird. Entfernen, wenn TeamSpeak 3 ohne
Qt5-WebEngine verfügbar ist oder die Paketliste auf `teamspeak6-client` umgestellt wird.

### Proxmark3-Paketvariante (`overlays/proxmark3/`)

Die Variante baut für `PM3RDV4` die Standalone-Firmware `HF_COLIN` und aktiviert
BlueShark über `BTADDON`. Sie wird für das „Knopf“-Script benötigt. Behalten, solange
nixpkgs diese Kombination nicht als Standard oder eigenes Paketattribut liefert.

### NFC-Treiber `nxp-pn5xx` auf HAL9000 über `modules_install`

`hardware.nfc-nci` (in `modules/hardware/lenovo-tp25/nfc.nix`) bringt
`linuxPackages.nxp-pn5xx` mit dem Modul `pn5xx_i2c` in `extraModulePackages`. Seit
[NixOS/nixpkgs#571181](https://github.com/NixOS/nixpkgs/pull/571181) (gemergt 2026-10-19)
signiert Kbuild jedes Modul per `kmodigest` und legt daneben eine `.ko.cer` ab. Der
Modul-Aggregator (`pkgs/os-specific/linux/kmod/aggregator.nix`) hängt die `.ko.cer` aller
externen Module an `modules.cer` an. Das `install`-Target des pn5xx-Makefiles kopiert die
`.ko` nur per `install -m 644`, ohne Signatur. `linux-<ver>-modules` brach deshalb mit
`cat: kernel/drivers/nfc/pn5xx_i2c.ko.cer: No such file or directory` ab.

`nfc.nix` setzt deshalb `boot.kernelPackages = pkgs.linuxPackages.extend (…)` und ersetzt
die `installPhase` von `nxp-pn5xx`: `make -C <kernel.dev>/…/build M=$PWD modules_install`
mit `kernelModuleMakeFlags`, `INSTALL_MOD_PATH=$out`, `INSTALL_MOD_DIR=kernel/drivers/nfc`
und `DEPMOD=true`, nach dem Muster des Upstream-Fixes für `acpi_call` (#575394). Ergebnis:
`pn5xx_i2c.ko.xz` plus `pn5xx_i2c.ko.cer`, udev-Regel aus `postInstall` unverändert. Der
Kernel selbst wird nicht neu gebaut, SPIELKISTE und BFG9000 bleiben bit-identisch.

**Konflikt beachten:** `boot.kernelPackages` ist damit im HAL9000-Hardwaremodul gesetzt.
Wechselt HAL9000 auf einen anderen Kernel (z. B. `linuxPackages_latest` in
`modules/host/HAL9000/default.nix`), muss das `.extend` auf diesen Kernel umziehen.

**Entfernen, sobald [NixOS/nixpkgs#578004](https://github.com/NixOS/nixpkgs/pull/578004)
(`kernelModuleInstallHook`, deckt `nxp-pn5xx` ab) gemergt und im Lock ist.**

### DeepFilterNet: eigener Datenthread auf allen Audio-Hosts

`modules/hardware/sound/default.nix` erzeugt bei aktivem `sound` das PipeWire-Drop-in
`92-deepfilter-loop.conf`. Es definiert den normalen `data-loop.0` für `data.rt` und
`data-loop.deepfilter` für die Filterverarbeitung. `stream.rules` ordnet beide Streams
`capture.deepfilternet_source` und `deepfilternet_source` vor der Node-Erzeugung dem
Filterthread zu. Quantum, Sampleraten und der Avantree-Workaround bleiben unverändert.
Die Einstellung gilt gemeinsam für SPIELKISTE, HAL9000 und BFG9000; bei deaktiviertem
`sound` wird das Drop-in nicht erzeugt.

Anlass sind gemessene Wiedergabefehler bei aktivem DeepFilterNet: Der Filter belegte
den gemeinsamen Thread in Stichproben bis zu 8,3 ms bei 5,33 ms Ausgabeperiode.
Die Threadtrennung ist ein Vergleichstest. Der erste Höreindruck meldet weiterhin
Knacken, gefühlt seltener; ein vollständiger Fix ist sie damit bisher nicht.

**Laufzeittest auf SPIELKISTE vom 27.09.2026:** Zunächst nur im Hostmodul mit
`nixos-rebuild test` aktiviert und die drei
User-Dienste `pipewire`, `pipewire-pulse`, `wireplumber` neu gestartet. `pw-dump`
bestätigt die Loop-Zuordnung, `ps` beide Datenthreads. Nach dem Neustart laufen beide
mit `SCHED_RR`/Priorität 20, während vor dem Test Echtzeitprioritäten fehlten.
Ein besserer Höreindruck wäre deshalb nicht allein der Threadtrennung zuzuordnen.
Der Boot-Standard wurde nicht verändert.
Anschließend wurde die unveränderte Einstellung ins gemeinsame Audiomodul übernommen.
HAL9000 und BFG9000 erhalten sie beim nächsten Rebuild; dort steht der Laufzeittest aus.

Im durchgehenden fünfminütigen Nachlauf entstanden zwei neue Fehler an der internen
Ausgabe, keine bei Chrome, TeamSpeak oder der Aufnahmeseite. Die vorherige
Fünfminutenmessung hatte sechs, elf beziehungsweise zwölf neue Wiedergabefehler.
Einzelne Vergleichsläufe und die zugleich wieder aktive Echtzeitpriorität erlauben
keinen eindeutigen Wirksamkeitsnachweis; die Ausgabe blieb bei 256 Samples.

Quellen: [PipeWire-Konfiguration](https://docs.pipewire.org/page_man_pipewire_conf_5.html),
[Loop-Zuordnung](https://docs.pipewire.org/page_man_pipewire-props_7.html).
Messbefunde: `[[recherche/pipewire-deepfilternet-knistern-quantum]]` im Vault.

### Harte Tonausfälle am USB-Headset: Speicherdruck, nicht Linger

Zwei Ausfälle am 2026-10-24 auf SPIELKISTE (Dota 2 um 18:08, Mechabellum um 23:48), jeweils
am Full-Speed-USB-Headset ATH-M50xSTS mit identischem Fehlerbild: `spa.mixer-dsp: out of
buffers`, `spa.alsa: buffer 0 in use`, dann `snd_pcm_mmap_commit error: Broken pipe`. Keine
Kernel- oder USB-Fehler, keine Disconnects zum Zeitpunkt.

**Der rtkit-Fix aus PR #16 (Polkit-Regel für `linger`) wirkt und bleibt.** Im zweiten Boot
hatte PipeWire ab Start RT-Priorität 20 (rtkit-Journal, PID des Bootstarts), der Ausfall
kam trotzdem. RT war also nie die Ursache; `linger` zu entfernen brächte nichts.

**Gemeinsamer Faktor war Baloo.** In beiden Boots 11,7 GB RAM-Peak und über 1 GB Swap für
`kde-baloo.service`, Hunderte Extractor-Starts pro Stunde, Index 23 GB bei 1,85 Mio Dateien,
`index hidden folders=true` über das ganze Home (Steam, `.cache`, T3-Worktrees). Der
User-Slice erreichte 44,3 GB von 46 GB; PipeWire selbst lag mit 1,3 MB im Swap. Hypothese
mit starken Indizien, ohne Pressure-Messung vom Ausfallzeitpunkt: Der RT-Thread fasst eine
ausgelagerte Seite an, der Page-Fault wartet unter Baloo-I/O auf die NVMe, das Headset läuft
leer. RT-Priorität schützt vor CPU-Konkurrenz, nicht vor Page-Faults.

Zwei Maßnahmen:

| Stelle | Wirkung |
|--------|---------|
| `modules/host/SPIELKISTE/default.nix`: `environment.etc."xdg/baloofilerc"` mit `[Basic Settings] Indexing-Enabled=false` | Baloo startet und beendet sich sofort (`baloo_file` prüft `indexingEnabled()` vor allem anderen). Schlüssel und Gruppe aus `share/config.kcfg/baloosettings.kcfg` des Pakets; `/etc/xdg` steht in `XDG_CONFIG_DIRS`. Einmalig wurden `balooctl6 disable` und `balooctl6 purge` ausgeführt, der Index ist weg. |
| `modules/hardware/sound/default.nix`: `mem.mlock-all = true` für pipewire, pipewire-pulse und wireplumber plus `LimitMEMLOCK=infinity` an den drei User-Units | libpipewire ruft `mlockall(MCL_CURRENT \| MCL_FUTURE)` (`context.c`), der Prozessspeicher ist nicht mehr auslagerbar. Upstream-Unit gibt nur 8 MiB MEMLOCK, deshalb das Limit. Gilt für alle Audio-Hosts. |

Dolphin- und KRunner-Dateisuche laufen auf SPIELKISTE ohne Index. Auf HAL9000 und BFG9000
bleibt Baloo an; bei vergleichbaren Symptomen dort zuerst `balooctl6 status` und
`journalctl --user -u kde-baloo` ansehen.

**Beim nächsten Ausfall nicht sofort neu starten**, sondern erst sichern:
`pw-top -b -n 3`, `cat /proc/pressure/memory`, `grep VmSwap /proc/$(pidof pipewire)/status`,
`free -h`. Ein `systemctl --user restart pipewire …` kappt die Pulse-Verbindung laufender
Steam-Spiele; die bauen sie nicht neu auf und bleiben stumm.

### Plattenlayout und Entsperren auf BFG9000 (LVM, LUKS2, ext4, TPM)

Ersetzt seit der Neuinstallation den ZFS-Stripe. ZFS war auf dem Laptop zu langsam
(vermutlich wegen `primarycache=metadata`, nicht gemessen), Btrfs schied als weiteres
Copy-on-Write-Dateisystem aus.

| Stelle | Aufgabe |
|--------|---------|
| `modules/hardware/lenovo-x1extr-G3/disko.nix` | Layout: 2 GB ESP auf SSD 1, LVM gestript über beide SSDs, darauf ein LUKS2 mit ext4 |
| `modules/hardware/lenovo-x1extr-G3/hibernate.nix` | 64 GB `/swapfile`, Standby geht nach einer Stunde in Hibernate |
| `modules/hardware/disk-unlock/` | `local.diskUnlock` (alle Hosts, ab Werk aus) und der Befehl `disk-unlock-enroll` |
| `flake.nix` | `secureBootAutoKeys`, das disko-Modul und die Entsperrmethode `tpm2-pin` |
| `packages/autosetup/` | `nix run .#autosetup -- HOST`: Neuinstallation vom Stick |
| `tests/disk-unlock.nix`, `tests/autosetup.nix` | VM-Tests (simuliertes TPM, Ablauf von autosetup), Start mit `nix build .#tests.<name>` |

**Fällt eine SSD aus, sind alle Daten weg.** Bewusst akzeptiert, Backup ist Pflicht.

**Swap als Datei im LUKS**, damit es bei einem Container und einer Abfrage bleibt. Den
Speicherort des Abbilds übergibt systemd dem initrd über die EFI-Variable
`HibernateLocation`, `boot.resumeDevice` bleibt leer. Die Datei entsteht beim ersten Start
per `dd`, der dauert deshalb länger.

**`local.diskUnlock.method`** kennt `passphrase`, `tpm2` und `tpm2-pin`. PIN und Passphrase
stehen nie in der Flake (Repo öffentlich, Store für alle lokalen Nutzer lesbar). Nach der
Installation und nach jedem Methodenwechsel einmal `sudo disk-unlock-enroll` ausführen,
`--status` zeigt die Keyslots. Die Passphrase bleibt immer als Notzugang, ohne sie bricht der
Befehl ab. Neue Secure-Boot-Schlüssel und Updates der Sperrliste (dbx) über `fwupdmgr` ändern
PCR 7, ein BIOS-Update kann es ändern: mit Passphrase booten und den Befehl erneut ausführen.

**`tpm2-measure-pcr=yes` nicht entfernen.** Ohne die Option übernimmt das
libcryptsetup-Plugin, und das fragt nach einer falschen PIN endlos weiter. So wechselt
systemd nach fünf Versuchen zur Passphrase (Quelltext von systemd 262.2 und VM-Test).

**Einhängepunkt USB-Stick:** Ein FIDO2-Stick braucht einen weiteren Wert in `method`, die
crypttab-Option `fido2-device=auto` und einen Eintrag in `enrollArgs`.

**Neuinstallation:** Ablauf im README („Host vom Stick neu installieren“). `packages/autosetup`
kennt jeden Host mit disko-Layout automatisch, die Zielplatten kommen aus
`disko.devices.disk`. Weil diese über `by-id` benannt sind, bricht das Skript auf der falschen
Maschine ab. Die Schlüssel für Secure Boot erzeugt der erste Start, eingetragen werden sie
beim zweiten. Erst danach darf `disk-unlock-enroll` laufen, sonst passt PCR 7 nicht.

### Grafik auf BFG9000: nur diskret

Im BIOS steht „Graphics Device“ auf „Discrete Graphics“, die Intel-Grafik ist damit aus. Der
Hybrid-Teil in `modules/hardware/lenovo-x1extr-G3/default.nix` (PRIME-Offload, `finegrained`,
Intel-Videotreiber) ist auskommentiert und mit „Hybrid“ markiert. Wer im BIOS zurückstellt,
kommentiert diese Zeilen wieder ein und entfernt die beiden `nvidia`-Werte für
`LIBVA_DRIVER_NAME` und `VDPAU_DRIVER`. Mit `iHD` gibt es im diskreten Betrieb keine
Videobeschleunigung (`vainfo` bricht ab).

Am 2026-12-31 gemessen:

| | Hybrid | Diskret |
|---|--------|---------|
| glmark2 `terrain`, 4K-Vollbild auf der Nvidia | 133 FPS | 169 FPS |
| glmark2 `desktop`, 4K-Vollbild auf der Nvidia | 233 FPS | 621 FPS |
| Gesamtverbrauch im Leerlauf, Display 100 % | 13,2 W | 17,2 W |

Im Hybrid-Betrieb wird jedes Nvidia-Bild zur Intel-Grafik kopiert, das kostet die FPS. Dafür
schläft die Nvidia dort im Leerlauf. „Total Graphics Memory“ (256 oder 512 MB) ändert nur die
GTT-Aperture und machte in keinem Render-Test einen Unterschied.

**Leistungsmodus beim Spielen:** GameMode startet `nvidia-max-performance.service` (User) über
`custom.start` und stoppt ihn über `custom.end`. Der Dienst setzt per NVML den PowerMizer-Modus 1
und bleibt laufen, weil der Treiber (620.85.02) den Modus zurücksetzt, sobald sich der Prozess
beendet. Der `gpu`-Block von GameMode ist aktiv, reicht allein aber nicht: `gpuclockctl` beendet sich
sofort. Gemessen ohne Last: P0 mit 1035 MHz statt P8 mit 300 MHz, 12 statt 5,5 W.

**Kartennummern unter `/sys/class/drm`:** `simpledrm` belegt beim Booten `card0` und gibt sie wieder
frei. Diskret ist die Nvidia `card1`. Im Hybrid-Betrieb ist Intel `card1`, die Nvidia war auf dem alten
System `card2` (damit lief GameMode) und bei den sechs Hybrid-Starts nach der Neuinstallation `card0`.
Beim Zurückstellen `gpu_device` mit `ls -l /dev/dri/by-path` abgleichen.

**Netzteil:** An 100 W USB-C drosselt der Embedded Controller im Profil „Leistung“ CPU und Intel-Grafik
per PROCHOT (800 und 350 MHz). Mit dem großen Netzteil passiert das nicht.

### Auto-ESP-Resync nach GC (`bootloaderResyncAfterGc`) — UNTESTED

Feature-Flag (`modules/software/maintenance/bootloader-resync.nix`), aktiviert in
`commonFeatures`. `nix.gc` läuft wöchentlich (`--delete-older-than 21d`), räumt aber die ESP
nicht — verwaiste Bootmenü-Einträge bleiben bis zum nächsten `switch`/`boot`.

Lösung: `bootloader-resync.service` (oneshot) hängt per `ExecStartPost` am `nix-gc.service`
und ruft `${config.system.build.installBootLoader} /run/current-system` auf — den
offiziellen, bootloader-agnostischen Install-Schritt (Lanzaboote signiert UKIs neu,
systemd-boot regeneriert Einträge). Greift NUR bei automatischem `nix.gc`, nicht bei
manuellem `nix-collect-garbage` (das wird vom nächsten Timer-Lauf nachgezogen).

**Status:** Eval geprüft (`nix flake check` grün), Laufzeitverhalten noch nicht verifiziert.
Funktionstest: `sudo systemctl start nix-gc.service`, dann `journalctl -u bootloader-resync`
+ `bootctl list` prüfen.

### VM-Tests nicht in `nix flake check`

Die VM-Tests unter `tests/` liegen in `legacyPackages.x86_64-linux.tests` statt in `checks`.
`nix flake check` baut die drei Hosts und soll im Alltag keine VMs starten. Nach Änderungen an
Secure Boot, Entsperren oder `autosetup` und nach Updates von Lanzaboote oder disko den
passenden Test mit `nix build .#tests.<name>` starten. Neue VM-Tests ebenfalls dort eintragen.

### Build-Troubleshooting

Runbook für Diagnose und Fix von Build-Fehlern nach `flake.lock`-Update:
→ Vault-Note: `[[nix/troubleshooting/build-fehler-nach-flake-update]]`

## Build & Deploy

```bash
# Auf dem jeweiligen Host (erkennt Config am Hostnamen):
nixos-rebuild switch --sudo

# Mit expliziter Flake-Angabe (Neuinstallation, anderer Rechnername):
nixos-rebuild switch --sudo --flake .#HOSTNAME

# Remote-Compiling auf SPIELKISTE:
nixos-rebuild switch --sudo --build-host spielkiste
```

## Activation Scripts

- **nvd diff** — Zeigt Paketänderungen nach Rebuild (ab Uptime > 30s)
- **GNS3-Extras** — Symlinks unter `/var/lib/gns3` bei Activation (ab Uptime > 30s)

Kein toter Code — die Uptime-Prüfung verhindert Fehler beim initialen Boot.
