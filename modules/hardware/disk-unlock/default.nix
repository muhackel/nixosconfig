{ config, lib, pkgs, ... }:
let
  cfg = config.local.diskUnlock;
  usesTpm = lib.hasPrefix "tpm2" cfg.method;
  pcrs = lib.concatMapStringsSep "+" toString cfg.pcrs;

  # Weitere Methoden (FIDO2-Stick, TPM plus FIDO2) brauchen einen Wert im enum von
  # `method`, die crypttab-Option unten und einen Eintrag hier.
  enrollArgs = {
    tpm2 = [ "--tpm2-device=auto" "--tpm2-pcrs=${pcrs}" "--tpm2-with-pin=no" ];
    tpm2-pin = [ "--tpm2-device=auto" "--tpm2-pcrs=${pcrs}" "--tpm2-with-pin=yes" ];
    passphrase = [ ];
  }.${cfg.method};

  enroll = pkgs.writeShellApplication {
    name = "disk-unlock-enroll";
    runtimeInputs = [ config.systemd.package pkgs.gnugrep pkgs.coreutils ];
    text = ''
      log_info() { printf '\033[34m[info]\033[0m %s\n' "$*"; }
      log_ok()   { printf '\033[32m[ ok ]\033[0m %s\n' "$*"; }
      log_warn() { printf '\033[33m[warn]\033[0m %s\n' "$*"; }
      log_err()  { printf '\033[31m[fehl]\033[0m %s\n' "$*" >&2; }

      device=${lib.escapeShellArg cfg.device}
      method=${lib.escapeShellArg cfg.method}
      force=0

      case "''${1:-}" in
        "") ;;
        --force) force=1 ;;
        --status) systemd-cryptenroll "$device"; exit 0 ;;
        *) log_err "Aufruf: disk-unlock-enroll [--status|--force]"; exit 2 ;;
      esac

      [ "$(id -u)" -eq 0 ] || { log_err "Bitte mit sudo starten."; exit 1; }
      [ -b "$device" ] || { log_err "$device gibt es nicht."; exit 1; }

      # Ohne Passphrase oder Recovery-Key gäbe es bei gesperrtem TPM keinen Zugang mehr.
      if ! systemd-cryptenroll "$device" | grep -qwE 'password|recovery'; then
        log_err "Kein Notzugang (Passphrase oder Recovery-Key) auf $device, Abbruch."
        exit 1
      fi

      ${if usesTpm then ''
        # PCR 7 hält den Secure-Boot-Zustand fest. Vor dessen Einrichtung gebunden,
        # würde das TPM danach nicht mehr öffnen.
        if [ "$force" -eq 0 ] && ! systemd-analyze condition 'ConditionSecurity=uefi-secureboot' >/dev/null 2>&1; then
          log_err "Secure Boot ist nicht aktiv. Erst einrichten, dann erneut starten (oder --force)."
          exit 1
        fi
        log_info "Richte '$method' auf $device ein (PCR ${pcrs})."
        systemd-cryptenroll --wipe-slot=tpm2 ${lib.escapeShellArgs enrollArgs} "$device"
      '' else ''
        [ "$force" -eq 0 ] || log_warn "--force hat bei '$method' keine Wirkung."
        log_info "Entferne die TPM-Einträge von $device, die Passphrase bleibt."
        systemd-cryptenroll --wipe-slot=tpm2 "$device"
      ''}
      log_ok "Fertig. Eingerichtet sind jetzt:"
      systemd-cryptenroll "$device"
    '';
  };
in
{
  options.local.diskUnlock = {
    enable = lib.mkEnableOption "Entsperren der LUKS-Systemplatte nach deklarierter Methode";

    name = lib.mkOption {
      type = lib.types.str;
      default = "cryptroot";
      description = "Name des Eintrags unter boot.initrd.luks.devices.";
    };

    device = lib.mkOption {
      type = lib.types.str;
      default = config.boot.initrd.luks.devices.${cfg.name}.device;
      defaultText = lib.literalExpression "config.boot.initrd.luks.devices.\${name}.device";
      description = "Blockgerät mit dem LUKS2-Header.";
    };

    method = lib.mkOption {
      type = lib.types.enum [ "passphrase" "tpm2" "tpm2-pin" ];
      default = "tpm2-pin";
      description = ''
        Womit die Platte beim Booten entsperrt wird. Eine Passphrase bleibt immer als
        Notzugang. Nach einem Wechsel einmal `sudo disk-unlock-enroll` ausführen.
      '';
    };

    pcrs = lib.mkOption {
      type = lib.types.listOf (lib.types.ints.between 0 23);
      default = [ 7 ];
      description = "PCRs, an die der TPM-Schlüssel gebunden wird. 7 ist der Secure-Boot-Zustand.";
    };
  };

  config = lib.mkIf cfg.enable {
    # tpm2-measure-pcr umgeht das libcryptsetup-Plugin. Das fragt bei falscher PIN endlos
    # weiter, systemd selbst wechselt nach fünf Versuchen zur Passphrase.
    boot.initrd.luks.devices.${cfg.name}.crypttabExtraOpts =
      lib.mkIf usesTpm [ "tpm2-device=auto" "tpm2-measure-pcr=yes" ];
    environment.systemPackages = [ enroll ];
  };
}
