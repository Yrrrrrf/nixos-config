{inputs, ...}: {
  config.flake.lib.hosts.g14 = {
    hostname = "g14";
    system = "x86_64-linux";
    user = "yrrrrrf";

    hardwareConfig = ./hardware-configuration.nix;
    hardwareModule = inputs.nixos-hardware.nixosModules.asus-zephyrus-ga402x-nvidia;

    modules = [
      # G14-specific bootloader, kernel, and ASUS shutdown fix.
      (
        {pkgs, ...}: {
          boot.loader.systemd-boot.enable = true;
          boot.loader.systemd-boot.memtest86.enable = true;
          boot.loader.efi.canTouchEfiVariables = true;
          boot.loader.systemd-boot.configurationLimit = 10;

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
    homeExtras = {...}: let
      rpi5 = inputs.self.lib.rpi5;
    in {
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        matchBlocks = {
          "*" = {
            addKeysToAgent = "no";
            compression = false;
            serverAliveInterval = 60;
            serverAliveCountMax = 3;
          };
          rpi5 = {
            hostname = rpi5.lanIp;
            user = "yrrrrrf";
            identityFile = "~/.ssh/id_ed25519";
          };
          rpi5-wan = {
            hostname = "ssh.${rpi5.domain}";
            user = "yrrrrrf";
            identityFile = "~/.ssh/id_ed25519";
            proxyCommand = "cloudflared access ssh --hostname %h";
          };
        };
      };

      xdg.configFile."homelab/services.json".text = builtins.toJSON rpi5.manifest;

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
