{ config, lib, pkgs, ... }:
let
  ts3-legacy = pkgs.callPackage ../../../packages/ts3-legacy { };
  jnlpApp = pkgs.adoptopenjdk-icedtea-web;
  javawsWrapper = pkgs.writeScriptBin "javaws" ''
    #!${pkgs.bash}/bin/bash
    export JAVAWS_BIN="${jnlpApp}/bin/javaws"
    export PATH="${pkgs.jdk8}/bin:$PATH"
    export JAVA_HOME="${pkgs.jdk8}"
    echo "DEBUG: Verwende Java: $(${pkgs.jdk8}/bin/java -version 2>&1 | head -n 1)"
    exec "$JAVAWS_BIN" "$@"
  '';
  apppkgs = with pkgs; [
    # BROKEN CMAKE bambu-studio
    # BROKEN cura
    audacity
    alacritty
    camunda-modeler
    # darktable
    #eagle
    freefilesync
    inkscape
    # BROKEN CMAKE rclone-browser
    libreoffice-stable
    qdirstat
    drawio
    github-desktop
    google-chrome
    kitty
    #kicad  # via Flathub
    mpv
    meld
    #freecad  # via Flatpak (zog pdal/vtk/patool, die gegen gdal 3.13 in unstable brechen)
    gpu-viewer
    gparted
    vscode
    #mcp-nixos BROKEN
    gimp3
    yed
    virt-manager
    virt-viewer
    remmina
    #rpi-imager
    transmission_4-qt
    obsidian
    veracrypt
    vlc
    #claude-desktop-fhs # Claude Desktop App (aaddrick/claude-desktop-debian)
    # qutebrowser
  ];
  clipkgs = with pkgs; [
    alsa-utils
    aspell
    aspellDicts.de
    aspellDicts.en
    hunspell
    hunspellDicts.de_DE
    hunspellDicts.en_US
    broot
    plantuml
    dysk
    #minicom depency lrzsz is broken
    fwupd
    git
    git-lfs
    mesa-demos
    nvd
    htop
    nvtop
    oh-my-posh
    i7z
    killall
    nixfmt
    nixos-generators
    pciutils
    ranger
    #glances BROKEN
    rclone
    hexyl
    unzip
    usbutils
    wget
    texliveFull
    yt-dlp
    yewtube
    ventoy-full
    testdisk
    exfatprogs
    witr # Why is this runneng?
    gh
    nh
    copyparty
  ];

  communicationpkgs = with pkgs; [
    signal-desktop
    element-desktop
    ferdium
    discord
    #teamspeak6-client
    ts3-legacy # TS3-Client aus nixos-25.11 (Qt5-Stack), siehe packages/ts3-legacy
  ];
  devpackages = with pkgs; [ cmake automake python3 ghc ];
in
{
  imports = [
    ./ai.nix
    ./apple.nix
    ./tailscale.nix
    ./hamradio.nix
    ./networking.nix
    ./nfc.nix
    ./ptls.nix
    ./games.nix
    ./thinkpad-battery.nix
  ];
  environment.systemPackages = apppkgs ++ clipkgs ++ communicationpkgs ++ devpackages ++ [ javawsWrapper ];
  programs.nix-ld = {
    enable = true;
  };
  # Bewusst aus, VS Code kommt als pkgs.vscode aus apppkgs: Das Modul verpackt das Paket
  # immer in vscode-with-extensions und setzt --extensions-dir auf den Store. Von Hand
  # installierte Erweiterungen unter ~/.vscode/extensions würden damit nicht geladen.
  #programs.vscode = {
  #  enable = true;
  #};
  programs.java = {
    enable = true;
  };
  programs.ausweisapp = {
    enable = true;
    openFirewall = true;
  };
  programs.git = {
    enable = true;
  };
  # Google-Chrome-Policy: ssh://-Links ohne Bestätigungsdialog direkt starten.
  # programs.chromium bedient laut nixpkgs (mkEnableOption) auch Google Chrome und Brave;
  # extraOpts wird nach /etc/opt/chrome/policies/managed/extra.json geschrieben.
  programs.chromium = {
    enable = true;
    extraOpts = {
      AutoLaunchProtocolsFromOrigins = [
        {
          protocol = "ssh";
          allowed_origins = [ "*" ];
        }
      ];
    };
  };
  programs.evolution = {
    enable = true;
  };
  programs.gnupg = {
    agent.enable = true;
    package = pkgs.gnupg;
  };
  programs.direnv = {
    enable = true;
  };
  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true;
    plugins = with pkgs.obs-studio-plugins; [ 
      obs-backgroundremoval 
    ];
  };

  # disable syncthing ... switch to homemanager config
  #services.syncthing = {
  #    enable = true;
  #    user = "muhackel";
  #    group = "users";
  #    #systemService = false;
  #    openDefaultPorts = true;
  #    configDir = "/home/muhackel/.config/syncthing";
  #    dataDir = "/home/muhackel";
  #};

  services.flatpak.enable = true;
  systemd.services.flatpak-repo = {
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = [ pkgs.flatpak ];
    script = ''
      flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    '';
  };
}
