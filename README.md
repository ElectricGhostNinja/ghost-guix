# ghost-guix

- `channels.scm`: nonguix, mangowm, midnight
- `config/systems/base-system.scm`: the system
- `config/desktop/keybinds.scm`: Mango and Umbriel keybinds
- `config/home/`: Guix Home
- `config/packages/`: custom packages

From the repo root, after installing:

    mkdir -p ~/.config/guix && cp channels.scm ~/.config/guix/
    guix pull && hash guix
    sudo $(which guix) system reconfigure -L . config/systems/base-system.scm
    guix home reconfigure -L . config/home/home-config.scm
