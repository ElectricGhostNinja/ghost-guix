(define-module (config home home-config)
  #:use-module (gnu)
  #:use-module (gnu home)
  #:use-module (gnu packages version-control)
  #:use-module (config home services emacs-config))

(home-environment
  (packages (list git))
  (services (list (service home-emacs-config-service-type))))
