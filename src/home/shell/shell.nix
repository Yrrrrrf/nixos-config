{inputs, ...}: {
  flake.homeModules.shell = {pkgs, ...}: {
    imports = [
      # inputs.agenix.homeManagerModules.default
      # Add nu shell module as default shell
      inputs.self.homeModules.nushell
      inputs.self.homeModules.scripts
    ];

    home.packages = [pkgs.libsecret];

    programs = {
      # Enable companion tools for the shell
      atuin.enable = true;
      zoxide.enable = true;
      starship.enable = true;

      # Enable common shell tools
      direnv = {
        enable = true;
        nix-direnv.enable = true;
      };

      nix-index.enable = true;

      difftastic = {
        enable = true;
        git.enable = true;
      };

      fastfetch.enable = true;
      helix = {
        enable = true;
        extraConfig = builtins.readFile ./helix.toml;
      };
      yazi = {
        enable = true;
        enableNushellIntegration = true;
      };
      bat = {
        enable = true;
        config = {
          theme = "Catppuccin Mocha";
          map-syntax = [
            "*.just:Makefile"
            "justfile:Makefile"
            "*.surql:SQL"
            "*.surrealql:SQL"
            "*.hurl:HTTP Request and Response"
          ];
        };
      };
    };

    # External config files
    xdg.configFile."fastfetch/config.jsonc".source = ./fastfetch.jsonc;
    xdg.configFile."yazi/yazi.toml".source = ./yazi.toml;
    xdg.configFile."yazi/plugins/bat.yazi".source = ./plugins/bat.yazi;
  };
}
