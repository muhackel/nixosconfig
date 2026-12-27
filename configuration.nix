{ config, lib, pkgs, ... }:

let
  usedOverlays = [
    (import overlays/proxmark3)           # HF_COLIN-Firmware mit BlueShark/BTADDON
    (import overlays/python-metadata-fixes) # Backport: hid-parser (Solaar), npm-lockfile-fix (drawio), ranger
  ];
  usedPermittedInsecurePackages = [
      "ventoy-1.1.18"
      # winboat-0.9.0 baut und läuft gegen electron_40; nixpkgs vom 2026-07-19
      # markiert electron-40.10.5 als insecure/EOL. Anders als der pnpm-Fall unten
      # ist das eine Laufzeit-Runtime (GUI), keine reine Build-Zeit-Abhängigkeit.
      # Entfernen, sobald nixpkgs winboat auf ein nicht-EOL-Electron zieht
      # (dann bricht der Build ohnehin nicht mehr an diesem Eval-Guard).
      "electron-40.10.5"
      # Build-Zeit-Tool von claude-desktop (inputs.nixpkgs.follows = "nixpkgs"); nixpkgs
      # vom 2026-06-28 markiert pnpm 10.29.2 als insecure (CVE-2026-48995/-50014/-50015/
      # -50016/-50017/-50573/-55699). pnpm wird nur zur Build-Zeit der Electron-App genutzt.
      # Entfernen, sobald nixpkgs ein gepatchtes pnpm liefert bzw. der claude-desktop-Rev nachzieht.
      # Stillgelegt zusammen mit dem claude-desktop-Input (kein pnpm-Konsument mehr).
      #"pnpm-10.29.2"
    ];
in
{
  hardware.enableAllFirmware = true;
  nixpkgs.config = {
    allowUnfree = true;
    allowBroken = true;
    permittedInsecurePackages = usedPermittedInsecurePackages;
  };
  nixpkgs.overlays = usedOverlays;
  environment.variables.NIXPKGS_ALLOW_UNFREE = "1";
  environment.variables.NIXPKGS_ALLOW_BROKEN = "1";
  nix.settings = (import ./lib/caches.nix) // {
    auto-optimise-store = true;
    experimental-features = [ "nix-command" "flakes" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 21d";
  };
  services.openssh.enable = true;
  security.sudo.wheelNeedsPassword = false;
  # Pipewire/Wireplumber brauchen rtkit-daemon für Realtime-Scheduling.
  security.rtkit.enable = true;
  # Durch linger startet PipeWire beim Boot vor der grafischen Session. Ohne
  # Display-Session lehnt polkit die rtkit-Anfragen ab (allow_any = no); PipeWire
  # schickt sie fire-and-forget, merkt die Ablehnung nicht und läuft dann ohne
  # Echtzeitpriorität bis zum nächsten Neustart der User-Dienste.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id.indexOf("org.freedesktop.RealtimeKit1.") === 0 &&
          subject.user === "muhackel") {
        return polkit.Result.YES;
      }
    });
  '';
  programs.zsh.enable = true;
  services.fstrim.enable = true;
  services.fwupd.enable = true;
  services.udisks2 = {
    enable = true;
    mountOnMedia = true;
  };
  system.activationScripts.z_diff = {
    supportsDryActivation = true;
    text = ''
      export PATH="${pkgs.nix}/bin:$PATH"
      if [ $(cat /proc/uptime | cut -d. -f1) -ge 30 ]; then
        if [ -e /run/current-system ]; then
          echo "--- PAKET-ÄNDERUNGEN (nvd) ---"
          ${pkgs.nvd}/bin/nvd diff /run/current-system "$systemConfig"
          echo "------------------------------"
        else
          echo "Kein Referenzsystem (/run/current-system) gefunden."
        fi
      else
        echo "nvd diff skipped due to uptime < 30s"
      fi
    '';
  };
  #system.stateVersion = config.system.stateVersion;
}
