;; Base operating-system configuration for the Ghost desktop.
;; Target: freshly formatted 512 GB drive (e.g. /dev/sda), UEFI + btrfs.
;; Uses filesystem labels instead of UUIDs so a fresh format needs no edits
;; to this file.  Before installing, format/mount the target disk:
;;
;;   mkfs.vfat -F32 -n GUIXEFI /dev/sda1        ; EFI partition (>= 100 MiB) -> /boot
;;   mkfs.btrfs -L guix-root -f /dev/sda2       ; rest of the disk -> /
;;   mount /dev/sda2 /mnt
;;   btrfs filesystem mkswapfile --size 16g --uuid clear /mnt/swapfile
;;   chmod 600 /mnt/swapfile
;;   umount /mnt
;;
;; Requires the nonguix channel for the non-libre kernel, non-free firmware,
;; CPU microcode, Firefox and Steam -- see channels.scm at the repo root.
(define-module (config systems base-system)
  #:use-modules (gnu)
  #:use-modules (guix)
  #:use-modules (config desktop keybinds)
  #:use-modules (gnu packages)
  #:use-modules (mangowm)
  #:use-modules (midnight packages luciole)
  #:use-modules (midnight packages umbriel)
  #:use-modules (nongnu packages game-client)
  #:use-modules (nongnu packages linux)
  #:use-modules (nongnu packages mozilla)
  #:use-modules (nongnu system linux-initrd)
  #:export (base-system))

(use-package-modules display-managers ssh)
(use-service-modules base desktop sddm ssh xorg)

(define keyboard-layout
  (keyboard-layout "us" "altgr-intl"))

;; Applications installed system-wide.  `foot' (Wayland terminal) and
;; `luciole' (file manager) are here so the keybind commands in
;; (config desktop keybinds) work out of the box.  Removing mangowm-git or
;; umbriel from this list automatically disables that WM's keybind setup.
(define desktop-packages
  (cons* firefox steam heroic protonup
         mangowm-git umbriel xdg-desktop-portal-umbriel luciole foot
         (specifications->packages
          '("fzf" "fd" "jq" "eza" "bat" "ripgrep"
            "micro" "emacs" "qbittorrent"
            "gnome-disk-utility"
            "mesa" "vulkan-loader" "vulkan-tools"
            "mangohud" "gamemode"))
         %base-packages))

(define base-system
  (let-values (((packages keybind-services)
                (with-desktop-keybinds desktop-packages)))
  (operating-system
    (host-name "base-system")
    (timezone "Etc/UTC")
    (locale "en_US.utf8")
    (keyboard-layout keyboard-layout)

    ;; Non-libre kernel + non-free firmware (AMD GPU, Intel Wi-Fi, etc.),
    ;; with early CPU microcode loading via nonguix's microcode-initrd.
    (kernel linux)
    (initrd microcode-initrd)
    (firmware (cons* linux-firmware %base-firmware))

    ;; Initrd modules needed to reach the btrfs root (SATA or NVMe).
    (initrd-modules (cons* "nvme" "btrfs" %base-initrd-modules))

    ;; UEFI GRUB installed into the EFI partition mounted at /boot.
    (bootloader (bootloader-configuration
                 (bootloader grub-efi-bootloader)
                 (targets '("/boot"))
                 (keyboard-layout keyboard-layout)))

    ;; 512 GB disk layout (matched by label, not UUID):
    ;;   sda1  vfat  LABEL=GUIXEFI   -> /boot (EFI system partition)
    ;;   sda2  btrfs LABEL=guix-root -> /   (/home is a directory on /)
    (file-systems
     (cons* (file-system
              (mount-point "/")
              (device (file-system-label "guix-root"))
              (type "btrfs")
              (options "compress=zstd"))
            (file-system
              (mount-point "/boot")
              (device (file-system-label "GUIXEFI"))
              (type "vfat")
              (options "fmask=0077,dmask=0077"))
            %base-file-systems))

    ;; Swap file on the btrfs root; create it during installation as shown
    ;; in the header comment above.
    (swap-devices
     (list (swap-space
             (target "/swapfile")
             (discard? #t))))

    (users (cons (user-account
                  (name "ghost")
                  (comment "Ghost Ninja")
                  ;; Replace this tutorial password with your own, or set it
                  ;; after first boot with `passwd ghost'.
                  (password (crypt "ghost" "$6$abc"))
                  (group "users")
                  (supplementary-groups '("wheel" "netdev"
                                          "audio" "video")))
                 %base-user-accounts))

    ;; System-wide applications, with WM keybinds applied conditionally by
    ;; `with-desktop-keybinds' above.  AMD Radeon support is provided by
    ;; `mesa' (radeonsi/RADV) together with the non-free AMD GPU firmware in
    ;; `linux-firmware' above.
    (packages packages)

    (services
     (cons* keybind-services
            (service plasma-desktop-service-type)
            ;; Wayland login manager: SDDM 0.21 (Qt6) with its Wayland greeter
            ;; and Breeze theme; no GDM.  SDDM reads Wayland sessions from
            ;; /run/current-system/profile/share/wayland-sessions, which gets
            ;; Plasma (Wayland), Umbriel and Mango from the packages above.
            ;; Xorg config is still set for Xwayland and X11 fallback.
            (service sddm-service-type
                     (sddm-configuration
                      (sddm sddm)
                      (display-server "wayland")
                      (theme "breeze")
                      (xorg-configuration
                       (xorg-configuration
                        (keyboard-layout keyboard-layout)))))
            (service openssh-service-type)
            ;; Authorize the nonguix substitute server so linux-firmware and
            ;; the non-libre kernel don't have to be built from source.
            (simple-service 'nonguix-substitutes guix-service-type
                            (guix-extension
                             (substitute-urls
                              '("https://substitutes.nonguix.org"))
                             (authorized-keys
                              (list (plain-file "non-guix.pub"
                                                "(public-key (ecc (curve Ed25519) (q #C1FD53E5D4CE971933EC50C9F307AE2171A2D3B52C804642A7A35F84F3A4EA98#)))")))))
            ;; %desktop-services supplies NetworkManager/wpa-supplicant and
            ;; the rest of the desktop stack; drop its default GDM.
            (modify-services %desktop-services
              (delete gdm-service-type)))))))
