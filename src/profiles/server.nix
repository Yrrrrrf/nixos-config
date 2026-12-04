{...}: {
  flake.homeModules.server = {
    pkgs,
    lib,
    config,
    inputs,
    host ? {},
    ...
  }: let
    cli = inputs.self.lib.pkgsets.cli;
    allLangs = inputs.self.lib.dev.langs;
    resolveLang = name:
      allLangs.${name} or (throw "server: unknown language '${name}' — check host.langs");
    langs =
      if host ? langs
      then map resolveLang host.langs
      else [];
  in {
    imports = [
      inputs.self.homeModules.common
    ];

    # No local nix-index database on headless servers: avoid noisy command-not-found hooks.
    programs.nix-index.enableNushellIntegration = lib.mkForce false;

    # Non-login shells (e.g. Cockpit web terminal) miss NixOS/HM profile dirs.
    programs.nushell.extraEnv = lib.mkAfter ''
      path add --append "/etc/profiles/per-user/${config.home.username}/bin" "/run/current-system/sw/bin" "/run/wrappers/bin"
    '';

    programs.helix.languages = {
      language = lib.concatMap (l: l.helix.language or []) langs;
      language-server = lib.foldl' (a: l: a // (l.helix.language-server or {})) {} langs;
    };

    xdg.configFile = lib.foldl' (a: l: a // (l.helix.queries or {})) {} langs;

    home.sessionPath = map (p: "${config.home.homeDirectory}/${p}") (lib.concatMap (l: l.sessionPath or []) langs);

    home.packages =
      (cli.net pkgs)
      ++ (cli.archive pkgs)
      ++ (cli.bench pkgs)
      ++ (with pkgs; [pkg-config gcc openssl.dev dua openssl])
      ++ (lib.concatMap (l: (l.extraPackages or (_: [])) pkgs) langs);
  };
}
