# Neuinstallation eines Hosts vom NixOS-Stick: formatieren, mounten, installieren.
# `hosts` ordnet jedem Host mit disko-Layout seine Zielplatten zu.
{ lib, writeShellApplication, coreutils, gnugrep, util-linux, nixos-install, disko, flake, hosts }:
writeShellApplication {
  name = "autosetup";
  runtimeInputs = [ coreutils gnugrep util-linux nixos-install disko ];
  text = ''
    log_info() { printf '\033[34m[info]\033[0m %s\n' "$*"; }
    log_ok()   { printf '\033[32m[ ok ]\033[0m %s\n' "$*"; }
    log_warn() { printf '\033[33m[warn]\033[0m %s\n' "$*"; }
    log_err()  { printf '\033[31m[fehl]\033[0m %s\n' "$*" >&2; }

    usage() {
      cat <<'EOF'
    Aufruf: autosetup [--check] HOSTNAME
      --check   nur prüfen, nichts verändern
    Hosts mit Plattenlayout: ${lib.concatStringsSep ", " (lib.attrNames hosts)}
    EOF
    }

    check=0
    host=
    for arg in "$@"; do
      case "$arg" in
        --check) check=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) log_err "Unbekannte Option: $arg"; usage >&2; exit 2 ;;
        *) [ -z "$host" ] || { usage >&2; exit 2; }; host=$arg ;;
      esac
    done

    case "$host" in
      ${lib.concatStrings (lib.mapAttrsToList (name: disks: ''
        ${name}) disks=(${lib.escapeShellArgs disks}) ;;
      '') hosts)}
      "") usage >&2; exit 2 ;;
      *) log_err "$host hat kein Plattenlayout."; usage >&2; exit 2 ;;
    esac

    flake=${flake}

    # Ohne ?lfs=1 lädt Nix nur die LFS-Verweise, und der Bau scheitert erst nach dem Löschen.
    if grep -rlIm1 '^version https://git-lfs' "$flake/packages" >/dev/null; then
      log_err "LFS-Dateien fehlen. Bitte so starten:"
      log_err "  sudo nix run 'git+https://github.com/muhackel/nixosconfig?lfs=1#autosetup' -- $host"
      exit 1
    fi

    # Die Platten sind über ihre Seriennummer benannt: Auf der falschen Maschine fehlen sie.
    for disk in "''${disks[@]}"; do
      [ -b "$disk" ] || { log_err "$disk fehlt. Ist das wirklich $host?"; exit 1; }
      if lsblk -nro MOUNTPOINTS "$disk" | grep -q '[^[:space:]]'; then
        log_err "$disk ist in Benutzung (gemountet oder Swap). Bitte vom Stick starten."
        exit 1
      fi
    done
    ! mountpoint -q /mnt || { log_err "/mnt ist schon belegt."; exit 1; }
    [ -d /sys/firmware/efi ] || { log_err "Nicht im UEFI-Modus gestartet."; exit 1; }

    setup_mode=$(od -An -t u1 -j 4 -N 1 /sys/firmware/efi/efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c 2>/dev/null | tr -d ' ' || true)
    if [ "$setup_mode" = 1 ]; then
      log_ok "Secure Boot ist im Setup Mode."
    else
      log_warn "Secure Boot ist nicht im Setup Mode. Das lässt sich auch später im BIOS nachholen."
    fi

    log_info "Diese Platten werden für $host vollständig gelöscht:"
    lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,LABEL "''${disks[@]}"

    if [ "$check" -eq 1 ]; then
      log_ok "Prüfung bestanden, nichts verändert."
      exit 0
    fi
    [ "$(id -u)" -eq 0 ] || { log_err "Bitte mit sudo starten."; exit 1; }

    read -r -p "Zum Löschen den Hostnamen eintippen: " answer
    [ "$answer" = "$host" ] || { log_err "Abgebrochen, nichts verändert."; exit 1; }

    export NIX_CONFIG="experimental-features = nix-command flakes
    accept-flake-config = true"

    log_info "Platten einrichten. Gleich wird die neue Passphrase abgefragt."
    disko --mode destroy,format,mount --yes-wipe-all-disks --flake "$flake#$host"

    log_info "System installieren."
    if ! nixos-install --flake "$flake#$host" --no-root-passwd; then
      log_err "Installation fehlgeschlagen. Die Platten sind eingerichtet und unter /mnt gemountet."
      log_err "Nur diesen Schritt wiederholen: nixos-install --flake $flake#$host --no-root-passwd"
      exit 1
    fi

    log_ok "$host ist installiert. Weiter geht es so:"
    cat <<'EOF'
      1. Neu starten und die Passphrase eingeben. Der erste Start dauert länger.
      2. Noch einmal neu starten. Im Setup Mode werden dabei die Secure-Boot-Schlüssel eingetragen.
      3. Mit `bootctl status` prüfen, dass Secure Boot aktiv ist.
      4. `sudo disk-unlock-enroll` ausführen und die PIN festlegen.
    EOF
  '';
}
