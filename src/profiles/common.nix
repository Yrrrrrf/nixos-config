{...}: {
  flake.homeModules.common = {
    pkgs,
    lib,
    config,
    inputs,
    user,
    ...
  }: let
    cli = inputs.self.lib.pkgsets.cli;
  in {
    home.username = user.username;
    home.homeDirectory = user.homeDirectory;
    home.stateVersion = inputs.self.lib.stateVersion;
    home.sessionPath = ["${config.home.homeDirectory}/.local/bin"];

    # Forward home.sessionVariables to systemd --user (UWSM / Hyprland / GUI apps).
    # Keep values as plain Nix strings (no POSIX shell syntax like $HOME or ${VAR:-...}):
    # environment.d and Nushell's env.nu do not evaluate POSIX expansions.
    systemd.user.sessionVariables =
      lib.mapAttrs (_: lib.mkDefault) (builtins.removeAttrs config.home.sessionVariables ["LD_LIBRARY_PATH"]);

    programs.git = {
      enable = true;
      settings = {
        user.name = user.fullName;
        user.email = user.email;
        init.defaultBranch = "main";
      };
    };

    imports = [
      inputs.self.homeModules.desktop
      inputs.self.homeModules.shell
    ];

    home.packages = cli.core pkgs;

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
