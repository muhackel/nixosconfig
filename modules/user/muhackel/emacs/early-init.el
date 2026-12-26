;;; early-init.el -*- lexical-binding: t -*-

;; Pakete kommen aus Nix. Ein altes ~/.emacs.d/elpa würde package.el sonst
;; mitaktivieren und dabei neuere Versionen den Nix-Paketen vorziehen.
(setq package-user-dir (locate-user-emacs-file "elpa-local"))
