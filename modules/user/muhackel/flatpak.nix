# Home-Manager-Modul: deklarative User-Flatpaks über nix-flatpak.
#
# Das nix-flatpak-Modul kommt über `home-manager.sharedModules` aus
# `lib/default.nix`. `enable` wird hier explizit gesetzt, weil der Modul-Default
# `osConfig.services.flatpak.enable` folgt und damit auf jedem Host an wäre.
{ lib, osConfig, ... }:

{
  services.flatpak = {
    enable = osConfig.local.features.artcraft;
    remotes = lib.mkOptionDefault [
      { name = "artcraft-oci"; location = "https://getartcraft.com/artcraft-oci.flatpakrepo"; }
    ];
    packages = [
      { appId = "ai.storyteller.artcraft-launcher"; origin = "artcraft-oci"; }
    ];
    update.auto = {
      enable = true;
      onCalendar = "weekly";
    };
  };
}
