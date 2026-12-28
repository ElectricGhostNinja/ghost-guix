(define-module (config home services emacs-config)
  #:use-module (gnu services)
  #:use-module (gnu home services)
  #:use-module (gnu packages emacs)
  #:use-module (config packages emacs)
  #:export (home-emacs-config-service-type))

(define (home-emacs-config-profile-service config)
  (list emacs emacs-super-save))

(define home-emacs-config-service-type
  (service-type (name 'home-emacs-config)
                (description "A service for configuring Emacs.")
                (extensions
                 (list (service-extension
                        home-profile-service-type
                        home-emacs-config-profile-service)))
                (default-value #f)))
