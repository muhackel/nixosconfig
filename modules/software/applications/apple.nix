{ config, lib, pkgs, ... }:

{
  config = lib.mkIf config.local.features.apple {
    # iPhone: Zwischenablage, Dateien, iMessage/SMS, Mitteilungen.
    # Die AirPods-Unterstützung von Tether bleibt aus (Default), das macht LibrePods.
    programs.tether = {
      enable = true;
      service.enable = true;
      # Schaltet auch das Avahi-Publishing ein, das UxPlay braucht.
      wifi.enable = true;
      wifi.openFirewall = true;
      # Setzt Experimental=true in bluetoothd und die Class of Device auf
      # A/V Hands-Free, sonst bietet iOS Nachrichten und Kontakte nicht an.
      bluetooth.enable = true;
      # Native-Messaging-Host, gilt auch für Google Chrome.
      extensions = [ "chromium" ];
    };

    programs.librepods.enable = true;
    local.userExtraGroups = [ "librepods" ];

    # AirPlay-Empfänger, bewusst ohne Autostart
    environment.systemPackages = [ pkgs.uxplay ];
  };
}
