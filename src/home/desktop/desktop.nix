{inputs, ...}: {
  flake.nixosModules.desktop = {pkgs, ...}: {
    programs.hyprland = {
      enable = true;
      xwayland.enable = true;
      withUWSM = true;
    };

    programs.steam.enable = true;

    xdg.portal = {
      enable = true;
      extraPortals = [pkgs.xdg-desktop-portal-gtk];
      config.common.default = [
        "hyprland"
        "gtk"
      ];
    };

    security.pam.services.hyprlock = {};
    security.pam.services.login.enableGnomeKeyring = true;
    services.gnome.gnome-keyring.enable = true;
    services.dbus.packages = [pkgs.gcr_4];

    services.udisks2.enable = true;
    services.pipewire.enable = true;
    security.rtkit.enable = true;

    programs.nix-ld.libraries = (inputs.self.lib.libsets.gui pkgs) ++ [pkgs.systemd pkgs.fontconfig];
  };

  flake.homeModules.desktop = {
    pkgs,
    lib,
    theme,
    user,
    ...
  }: {
    imports = [
      inputs.self.homeModules.stylix
      inputs.walker.homeManagerModules.default
    ];

    services.swayosd.enable = true;

    home.sessionVariables.NIXOS_OZONE_WL = "1";

    wayland.windowManager.hyprland = {
      enable = true;
      extraConfig = theme.apply (builtins.readFile ./hyprland.lua);
    };

    home.file =
      (inputs.self.lib.mkNuScripts ./scripts)
      // {
        ".config/hypr/hyprlock.conf".text = theme.apply (builtins.readFile ./hyprlock.conf);
        ".config/hypr/hypridle.conf".text = builtins.readFile ./hypridle.conf;
        ".config/waybar/config.jsonc".text = theme.apply (builtins.readFile ./waybar.jsonc);
        ".config/waybar/style.css".text = theme.apply (builtins.readFile ./waybar-style.css);
        ".config/dunst/dunstrc".text = lib.mkForce (theme.apply (builtins.readFile ./dunst.conf));
        ".config/swayosd/style.css".text = theme.apply (builtins.readFile ./swayosd-style.css);
      };

    home.packages = with pkgs; [
      playerctl
      wl-clipboard
      awww
      pavucontrol
      brightnessctl
      libnotify
      cosmic-files
      cosmic-icons
      waybar
      hypridle
      hyprlock
      dunst
      hyprshot
      seahorse
      herdr-desktop
    ];

    programs.walker = {
      enable = true;
      runAsService = true;
      config = {
        theme = user.username;
        close_when_open = true;
        click_to_close = true;
        single_click_activation = true;
        selection_wrap = true;
        placeholders = {
          default = {
            input = "Search...";
            list = "No Results";
          };
          clipboard = {
            input = "Clipboard:";
            list = "Clipboard is empty";
          };
        };
        providers = {
          default = [
            "desktopapplications"
            "calc"
            "runner"
            "symbols"
            "websearch"
          ];
          empty = ["desktopapplications"];
          max_results = 50;
          clipboard.time_format = "relative";
        };
      };
      themes.${user.username}.style = theme.apply (builtins.readFile ./walker-style.css);
    };

    programs.wezterm = {
      enable = true;
      extraConfig = ''
        config.hide_tab_bar_if_only_one_tab = true
        config.scrollback_lines = 10000
      '';
    };

    xdg.desktopEntries = {
      "brave-browser" = {
        name = "Brave Web Browser";
        genericName = "Web Browser";
        exec = "brave --enable-features=TouchpadOverscrollHistoryNavigation --ozone-platform-hint=auto %U";
        terminal = false;
        type = "Application";
        icon = "brave-browser";
        categories = [
          "Network"
          "WebBrowser"
        ];
      };
      "obsidian" = {
        name = "Obsidian";
        exec = "obsidian --enable-features=UseOzonePlatform --ozone-platform=wayland %U";
        terminal = false;
        type = "Application";
      };
    };
  };
}
