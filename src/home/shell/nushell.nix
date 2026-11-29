{...}: {
  flake.homeModules.nushell = {
    config,
    lib,
    ...
  }: {
    programs.nushell = {
      enable = true;
      environmentVariables = config.home.sessionVariables;
      # Basic configuration
      extraEnv = ''
        use std/util "path add"
        ${lib.concatMapStringsSep "\n" (p: "path add ${lib.hm.nushell.toNushell {} p}") config.home.sessionPath}
      '';
      extraConfig = ''
        $env.config.show_banner = false
        ${builtins.readFile ./fn.nu}
      '';
      shellAliases = {
        ld = "lazydocker";
        lg = "lazygit";
        lj = "lazyjj";
        lr = "lazyrsync";
      };
    };

    # Integrations for Nushell
    programs.atuin.enableNushellIntegration = true;
    programs.zoxide.enableNushellIntegration = true;
    programs.starship.enableNushellIntegration = true;
    programs.direnv.enableNushellIntegration = true;
  };
}
