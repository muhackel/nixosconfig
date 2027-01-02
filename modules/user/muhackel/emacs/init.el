;;; init.el -*- lexical-binding: t -*-

;; Verwaltet über Home Manager (nixosconfig, modules/user/muhackel/emacs/).
;; Pakete stehen in modules/user/muhackel/emacs.nix.

;; Diese Datei ist schreibgeschützt, Customize speichert deshalb separat.
(setq custom-file (locate-user-emacs-file "custom.el"))

;;; Darstellung

(load-theme 'abyss t)
(custom-set-faces
 '(default ((t (:family "Hack Nerd Font" :foundry "SRC" :slant normal
                :weight normal :height 114 :width normal)))))
;; Nicht `alpha': pgtk wendet es erst beim ersten Fokuswechsel an und dann
;; mehrfach auf verschachtelte Widgets.
(add-to-list 'default-frame-alist '(alpha-background . 80))
(setopt inhibit-startup-screen t
        font-use-system-font t
        column-number-mode t
        visible-bell t)
(require 'powerline)
(powerline-default-theme)

;;; Bedienung

(setopt focus-follows-mouse t
        mouse-autoselect-window t
        xterm-mouse-mode t
        mouse-wheel-progressive-speed nil
        mouse-wheel-scroll-amount '(3 ((shift) . 3) ((control) . nil))
        history-length 1000
        doc-view-continuous t
        browse-url-browser-function #'browse-url-xdg-open
        send-mail-function #'mailclient-send-it
        warning-suppress-types '((comp) (comp)))
(put 'downcase-region 'disabled nil)
(put 'upcase-region 'disabled nil)
(put 'dired-find-alternate-file 'disabled nil)
(add-hook 'text-mode-hook #'turn-on-visual-line-mode)

(setq ido-enable-flex-matching t
      ido-everywhere t)
(ido-mode 1)

;;; TRAMP

(setq tramp-default-method "ssh"
      tramp-allow-unsafe-temporary-files t)
(with-eval-after-load 'tramp
  (add-to-list 'tramp-remote-path "/run/current-system/sw/bin"))

;;; Dateitypen

;; Beide Modi beanspruchen *.cfg, der zuletzt geladene gewinnt.
(require 'ios-config-mode)
(require 'cisco-router-mode)
(add-to-list 'auto-mode-alist '("\\.nix\\'" . nix-mode))
(pdf-tools-install :no-query)

;;; Org

(defvar org-log-done)
(defvar org-log-states)
(declare-function org-todo "org")

(defun org-summary-todo (_n-done n-not-done)
  "Switch entry to DONE when all subentries are done, to TODO otherwise."
  (let (org-log-done org-log-states)
    (org-todo (if (= n-not-done 0) "DONE" "TODO"))))

(setq org-todo-keywords
      '((sequence "TODO" "FEEDBACK" "VERIFY" "DELEGATED" "|" "DONE"))
      org-enforce-todo-dependencies nil
      org-hierarchical-todo-statistics nil
      org-startup-shrink-all-tables t
      org-startup-folded nil
      org-adapt-indentation nil
      org-plantuml-exec-mode 'plantuml
      plantuml-default-exec-mode 'executable)
(global-set-key (kbd "C-c a") #'org-agenda)
(add-hook 'org-after-todo-statistics-hook #'org-summary-todo)
(add-hook 'org-mode-hook #'org-bullets-mode)
(with-eval-after-load 'org
  (setf (alist-get "\\.pdf\\'" org-file-apps nil nil #'equal) "okular %s")
  (org-babel-do-load-languages 'org-babel-load-languages '((plantuml . t))))

(load custom-file 'noerror 'nomessage)
