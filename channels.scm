;; Goes in ~/.config/guix/channels.scm, then run `guix pull'.
;; - nonguix:     non-libre Linux kernel, non-free firmware, microcode,
;;                Firefox, Steam.
;; - mangowm:     Mango Wayland compositor (`mangowm-git').
;; - midnight:    Umbriel Wayland compositor + XDG portal
;;                (`umbriel', `xdg-desktop-portal-umbriel').
(cons* (channel
        (name 'nonguix)
        (url "https://gitlab.com/nonguix/nonguix")
        (introduction
         (make-channel-introduction
          "897c1a470da759236cc11798f4e0a5f7d4d59fbc"
          (openpgp-fingerprint
           "2A39 3FFF 68F4 EF7A 3D29 12AF 6F51 20A0 22FB B2D5"))))
       (channel
        (name 'mangowm)
        (url "https://github.com/mangowm/mango.git")
        (branch "main"))
       (channel
        (name 'midnight)
        (url "https://codeberg.org/stampede/midnight.git")
        (branch "main")
        (introduction
         (make-channel-introduction
          "d97d1568954cfcbf543c9fcdfd5771e2b730ae19"
          (openpgp-fingerprint
           "640A 2C3C E948 22D3 394B 40C3 CAFA EECA 00FF 9B1E"))))
       %default-channels)
