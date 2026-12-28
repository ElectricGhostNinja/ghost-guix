;;; Keybinds for Umbriel and Mango, ported from Ghostnix2.
;;;
;;; Load this from a Guix OS config with:
;;;
;;;   (use-modules (config desktop keybinds))
;;;   ...
;;;   (let-values (((desktop-packages keybind-services)
;;;                 (with-desktop-keybinds desktop-packages)))
;;;     (operating-system
;;;       (packages desktop-packages)
;;;       (services (cons* ... keybind-services))))
;;;
;;; `with-desktop-keybinds' only touches the WMs actually present in
;;; DESKTOP-PACKAGES, so you can install either or both and activate the
;;; matching keybinds automatically:
;;;
;;;   * Umbriel: /etc/xdg/umbriel/config.toml includes the packaged stock
;;;     config and overlays [keybinds].  A user config at
;;;     ~/.config/umbriel/config.toml still takes precedence.
;;;   * Mango: the `mangowm' package is rebuilt so its compiled-in
;;;     SYSCONFDIR config (/etc/mango/config.toml inside its store dir)
;;;     contains the stock bindings plus these overrides, with conflicting
;;;     stock chords removed.  No root-owned ~/.config/mango file is needed,
;;;     and a personal ~/.config/mango/config.toml still wins.
;;;
;;; Edit %default-app-commands to change the commands bound to keys.

(define-module (config desktop keybinds)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (gnu packages)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (%default-app-commands
            app-command
            %umbriel-keybinds
            %mango-keybinds
            toml-string
            umbriel-keybinds-toml
            mango-keybinds-toml
            umbriel-config-file
            mango-with-keybinds
            with-desktop-keybinds))

;;;
;;; Default applications
;;;

;; Ported from Ghostnix2/modules/desktop/default-apps.nix.  The Nix commands
;; are kept in comments; the values below are packages available in Guix and
;; the midnight channel.  Set `spotlight' to a launcher command (for example
;; "rofi -show drun" or "fuzzel") to enable the Super+Space launcher.
(define %default-app-commands
  '((terminal . "foot")                 ; Nix: "ghostty"
    (browser . "firefox")
    (fileManager . "luciole")
    (editor . "emacs")                  ; Nix: "neomacs"
    (editor2 . "foot -e micro")         ; Nix: "ghostty -e micro"
    (spotlight . #f)))                  ; Nix: "dms ipc call spotlight toggle"

(define* (app-command app #:optional (commands %default-app-commands))
  "Return the command string for APP in COMMANDS, or #f."
  (assq-ref commands app))

;;;
;;; Keybind data
;;;

(define (resolve-action spec commands)
  "Resolve a keybind action SPEC using COMMANDS.
SPEC is a literal action string, a '(spawn APP) form, or #f to unbind."
  (cond
   ((not spec) #f)
   ((string? spec) spec)
   ((and (pair? spec) (eq? (car spec) 'spawn))
    (let ((command (app-command (cadr spec) commands)))
      (and command (string-append "spawn " command))))
   (else (error "invalid keybind action" spec))))

;; Ported from Ghostnix2/modules/desktop/keybinds.nix.
;; Each entry is (CHORD ACTION REPEAT?).  ACTION may be a literal Umbriel
;; action, '(spawn APP), or #f for "unbind".  Launch and window-state actions
;; keep the Nix `repeat = false'.
(define %umbriel-keybinds
  '(("Mod+Space" #f #f)                          ; Nix: dms spotlight toggle
    ("Mod" "unbind" #f)                          ; disable stock tap-Super launcher
    ("Mod+S" "scratchpad-toggle" #t)             ; was Mod+Space
    ("Mod+Return" (spawn terminal) #f)
    ("Mod+B" (spawn browser) #f)
    ("Mod+F" (spawn fileManager) #f)
    ("Mod+T" (spawn editor) #f)
    ("Mod+Shift+T" (spawn editor2) #f)
    ;; Stock actions moved off Mod+T, Mod+Shift+T and Mod+F.
    ("Mod+Shift+V" "window-focus-switch-floating" #f)
    ("Mod+V" "window-toggle-floating" #f)
    ("Mod+Shift+F" "window-toggle-fullscreen" #f)))

;; The same chords translated to Mango's [bind.default] syntax
;; ([global]/[bind.default] in Mango's config.toml).  Mango's `focuslast'
;; stands in for Umbriel's `window-focus-switch-floating'.
(define %mango-keybinds
  '(("SUPER+space" (spawn spotlight))
    ("SUPER+s" "toggle_scratchpad")
    ("SUPER+Return" (spawn terminal))
    ("SUPER+b" (spawn browser))
    ("SUPER+f" (spawn fileManager))
    ("SUPER+t" (spawn editor))
    ("SUPER+SHIFT+t" (spawn editor2))
    ("SUPER+SHIFT+v" "focuslast")
    ("SUPER+v" "togglefloating,")
    ("SUPER+SHIFT+f" "togglefullscreen,")))

;;;
;;; TOML rendering
;;;

(define (toml-string str)
  "Return STR as a quoted TOML basic string."
  (call-with-output-string
    (lambda (port)
      (display "\"" port)
      (string-for-each
       (lambda (ch)
         (case ch
           ((#\") (display "\\\"" port))
           ((#\\) (display "\\\\" port))
           (else (display ch port))))
       str)
      (display "\"" port))))

(define (lines->string lines)
  (call-with-output-string
    (lambda (port)
      (for-each (lambda (line)
                  (display line port)
                  (newline port))
                lines))))

(define* (umbriel-keybinds-toml #:optional (commands %default-app-commands)
                                (binds %umbriel-keybinds))
  "Render BINDS as an Umbriel [keybinds] TOML section."
  (lines->string
   (cons "[keybinds]"
         (filter-map
          (lambda (bind)
            (match bind
              ((chord action repeat?)
               (let ((resolved (resolve-action action commands)))
                 (cond
                  ((not resolved)
                   (string-append (toml-string chord) " = \"unbind\""))
                  (repeat?
                   (string-append (toml-string chord) " = "
                                  (toml-string resolved)))
                  (else
                   (string-append (toml-string chord)
                                  " = { action = "
                                  (toml-string resolved)
                                  ", repeat = false }")))))))
          binds))))

(define (mango-action spec commands)
  "Translate a resolved Mango action into Mango's comma-separated form."
  (let ((resolved (resolve-action spec commands)))
    (and resolved
         (if (string-prefix? "spawn " resolved)
             (string-append "spawn," (substring resolved 6))
             resolved))))

(define* (mango-keybinds-toml #:optional (commands %default-app-commands)
                              (binds %mango-keybinds))
  "Render BINDS as a Mango [bind.default] TOML section."
  (lines->string
   (cons "[bind.default]"
         (filter-map
          (lambda (bind)
            (match bind
              ((chord action)
               (let ((resolved (mango-action action commands)))
                 (and resolved
                      (string-append (toml-string chord) " = "
                                     (toml-string resolved)))))))
          binds))))

;;;
;;; WM-specific activation
;;;

(define* (umbriel-config-file umbriel
                              #:optional (commands %default-app-commands)
                              (binds %umbriel-keybinds))
  "Return a config file that includes UMBRIEL's stock config and overlays
[keybinds].  Umbriel reads /etc/xdg/umbriel/config.toml when the user has no
~/.config/umbriel/config.toml; deepMerge lets our keybinds override the stock
ones while keeping every other stock setting."
  (mixed-text-file
   "umbriel-config.toml"
   "# Generated by (config desktop keybinds).\n"
   "# A personal ~/.config/umbriel/config.toml takes precedence.\n"
   "[include]\n"
   "files = [\"" (file-append umbriel "/share/umbriel/config.toml") "\"]\n\n"
   (umbriel-keybinds-toml commands binds)))

(define* (mango-with-keybinds mango
                              #:optional (commands %default-app-commands)
                              (binds %mango-keybinds))
  "Return a variant of MANGO whose built-in system config has these keybinds
merged into [bind.default].  Mango's nonguix package compiles SYSCONFDIR to
its own store /etc directory, so patching that file avoids creating a
root-owned ~/.config/mango/config.toml."
  (let* ((chords (map car binds))
         (merged (mango-keybinds-toml commands binds)))
    (package
      (inherit mango)
      (name "mango-with-keybinds")
      (arguments
       (substitute-keyword-arguments (package-arguments mango)
         ((#:phases phases)
          #~(begin
              (modify-phases #$phases
                (add-after 'install 'install-keybinds
                  (lambda* (#:key outputs #:allow-other-keys)
                    (let* ((out (assoc-ref outputs "out"))
                           (config (string-append out "/etc/mango/config.toml"))
                           (chords '#$chords)
                           (merged #$merged)
                           (result '()))
                      (define (line-chord line)
                        (let ((len (string-length line)))
                          (and (> len 1) (char=? (string-ref line 0) #\")
                               (let loop ((i 1))
                                 (cond
                                  ((>= i len) #f)
                                  ((char=? (string-ref line i) #\")
                                   (substring line 1 i))
                                  (else (loop (+ i 1))))))))
                      ;; Mango prefers config.conf, so remove it to use
                      ;; the patched config.toml.
                      (delete-file (string-append out "/etc/mango/config.conf"))
                      (call-with-input-file config
                        (lambda (port)
                          (let loop ((line ((@ (ice-9 rdelim) read-line) port))
                                     (in-binds? #f))
                            (cond
                             ((eof-object? line) #t)
                             ((and in-binds? (string-prefix? "[" line))
                              (set! in-binds? #f)
                              (set! result (cons line result))
                              (loop ((@ (ice-9 rdelim) read-line) port) in-binds?))
                             ((string=? line "[bind.default]")
                              (set! in-binds? #t)
                              (set! result (cons merged result))
                              (loop ((@ (ice-9 rdelim) read-line) port) in-binds?))
                             ;; Drop stock binds whose chord we override to
                             ;; avoid Mango's duplicate-binding conflict error.
                             ((and in-binds? (member (line-chord line) chords))
                              (loop ((@ (ice-9 rdelim) read-line) port) in-binds?))
                             (else
                              (set! result (cons line result))
                              (loop ((@ (ice-9 rdelim) read-line) port) in-binds?))))))
                      (call-with-output-file config
                        (lambda (port)
                          (for-each (lambda (line)
                                      (display line port)
                                      (newline port))
                                    (reverse result)))))))))))))))

(define* (with-desktop-keybinds packages
                                #:optional (commands %default-app-commands))
  "Return two values: PACKAGES with Mango's keybinds enabled if a `mangowm'
package is present, and a list of services enabling Umbriel's keybinds if an
`umbriel' package is present.  Composing both in one call lets you install or
remove either WM in PACKAGES and get only its keybinds."
  (let* ((patched (map (lambda (pkg)
                         (if (and (package? pkg)
                                  (string=? (package-name pkg) "mangowm"))
                             (mango-with-keybinds pkg commands %mango-keybinds)
                             pkg))
                       packages))
         (umbriel-pkg (find (lambda (pkg)
                              (and (package? pkg)
                                   (string=? (package-name pkg) "umbriel")))
                            packages)))
    (values patched
            (if umbriel-pkg
                (list (service etc-service-type
                               `(("xdg/umbriel/config.toml"
                                  ,(umbriel-config-file umbriel-pkg commands
                                                        %umbriel-keybinds)))))
                '()))))
