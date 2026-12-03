{inputs, ...}: {
  config.flake.lib.hosts.g14 = {
    hostname = "g14";
    system = "x86_64-linux";
    user = "yrrrrrf";

    hardwareConfig = ./hardware-configuration.nix;
    hardwareModule = inputs.nixos-hardware.nixosModules.asus-zephyrus-ga402x-nvidia;

    modules = [
      # Inline unstable overlay — stays host-local for now.
      {
        nixpkgs.overlays = [
          (
            _final: _prev: let
              unstable = import inputs.nixpkgs-unstable {
                system = "x86_64-linux";
                config = {
                  allowUnfree = true;
                  # permittedInsecurePackages = ["libxml2-2.13.9"];
                };
              };
              unstablePackages = import ../../../unstable.nix;
            in
              inputs.nixpkgs.lib.mapAttrs (
                name: override:
                  if override == null
                  then unstable.${name}
                  else override unstable.${name}
              )
              unstablePackages
          )
        ];
      }

      # G14-specific extras: asusctl userland package + asusd service.
      (
        {pkgs, ...}: {
          boot.kernelPackages = pkgs.linuxPackages_testing;
          systemd.services.asus-shutdown = {
            overrideStrategy = "asDropin";
            serviceConfig.SendSIGKILL = true;
          };
        }
      )

      # Named modules from the dendritic registry.
      "networking"
      "core"
      "fonts"
      "desktop"
      "podman"
      "nvidia"
      # "llms"
      "g14-disk"
      # "specialisations-dev"
      # "specialisations-minimal"
    ];

    # Dev languages from the dendritic registry (src/home/packages/dev/lang/).
    # Comment out any language to exclude its LSP, formatter, and toolchain.
    langs = [
      # Core / config / scripting
      "nix"
      "nu"
      "shell"
      "just"
      "lua"
      "markdown"
      "toml"
      "yaml"
      "hurl"
      "sql"
      "surql"
      "typst"
      # Application / systems toolchains
      "rust"
      "web"
      "python"
      "go"
      "c-based"
      "asm"
      "csharp"
      "kotlin"
      "iot"
    ];

    # Host-specific home-manager content. Imported by flake.nixosModules.host
    # via `lib.optional (host ? homeExtras) host.homeExtras`. Hosts that omit
    # this field cause no error.
    homeExtras = {...}: {
      home.file =
        (inputs.self.lib.mkNuScripts ./scripts)
        // {
          # Lua version — loaded by hyprland.lua via pcall(require, "host-extras")
          ".config/hypr/host-extras.lua".text = ''
            -- G14-specific Hyprland 0.55+ binds
            hl.bind("XF86KbdBrightnessUp",   hl.dsp.exec_cmd("kbd-backlight --up"),   { locked = true, repeating = true })
            hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("kbd-backlight --down"), { locked = true, repeating = true })
            hl.bind("XF86Launch4",           hl.dsp.exec_cmd("gpu-mode --change"))
          '';
        };
    };
  };

  config.flake.nixosConfigurations.g14 = inputs.self.lib.mkHost inputs.self.lib.hosts.g14;
}
