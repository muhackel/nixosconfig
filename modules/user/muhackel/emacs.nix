# Home-Manager-Modul: Emacs mit Paketen aus nixpkgs, Daemon ab grafischem Login
# und einem `emacs`-Befehl, der sich mit dem Daemon verbindet.
{ config, lib, pkgs, ... }:
let
  emacs = config.programs.emacs.finalPackage;

  # Verdeckt bin/emacs aus finalPackage. Die Desktop-Datei von Emacs ruft `emacs %F`
  # über den PATH auf und landet damit ebenfalls hier. Die systemd-Unit nutzt den
  # absoluten Store-Pfad und ist nicht betroffen.
  emacsConnect = pkgs.writeShellApplication {
    name = "emacs";
    text = ''
      real=${emacs}/bin/emacs
      client=${emacs}/bin/emacsclient

      frame=--create-frame
      files=()
      for arg in "$@"; do
        case "$arg" in
          -nw | --no-window-system) frame=--tty ;;
          # Alles andere (--batch, -Q, --daemon, -f …) braucht eine echte Instanz.
          -*) exec "$real" "$@" ;;
          *) files+=("$arg") ;;
        esac
      done

      if [[ -n "''${WAYLAND_DISPLAY:-}''${DISPLAY:-}" ]]; then
        systemctl --user start emacs.service 2>/dev/null || true
      else
        frame=--tty
      fi

      if "$client" --alternate-editor=false --eval t >/dev/null 2>&1; then
        exec "$client" "$frame" "''${files[@]}"
      fi
      exec "$real" "$@"
    '';
  };
in
{
  programs.emacs = {
    enable = true;
    # Nicht emacs-gtk: der X11-Build hängt unter XWayland/KWin beim Ziehen am
    # Fensterrand (GNU-Bug #80322).
    package = pkgs.emacs-pgtk;
    extraPackages = epkgs: with epkgs; [
      abyss-theme
      ahungry-theme
      async
      auctex
      dockerfile-mode
      haskell-mode
      json-mode
      latex-preview-pane
      ledger-mode
      nix-mode
      nixos-options
      org-bullets
      org-edit-latex
      org-kanban
      pdf-tools
      plantuml-mode
      powerline
      yaml-mode
      (trivialBuild {
        pname = "cisco-config-modes";
        version = "2004";
        src = ./emacs/lisp;
      })
    ];
  };

  services.emacs = {
    enable = true;
    # Nicht default.target: durch `linger` liefe der Daemon ab dem Boot, ohne
    # DISPLAY und XAUTHORITY der späteren Sitzung.
    startWithUserSession = "graphical";
  };

  home.packages = [ (lib.hiPrio emacsConnect) ];

  # ~/.emacs statt ~/.emacs.d/init.el: Emacs bevorzugt ~/.emacs, eine vorhandene
  # Altdatei würde init.el sonst stillschweigend verdecken.
  home.file.".emacs" = {
    source = ./emacs/init.el;
    force = true;
  };
  home.file.".emacs.d/early-init.el".source = ./emacs/early-init.el;
}
