{...}: {
  flake.nixosModules.specialisations-dev = {...}: {
    specialisation.dev.configuration = {
      system.nixos.tags = ["dev"];
    };
  };

  flake.homeModules.dev = {
    pkgs,
    lib,
    config,
    inputs,
    host ? {},
    ...
  }: let
    cli = inputs.self.lib.pkgsets.cli;
    desktop = inputs.self.lib.pkgsets.desktop;
    libs = inputs.self.lib.libsets;
    dev = inputs.self.lib.pkgsets.dev;
    allLangs = inputs.self.lib.dev.langs;
    resolveLang = name:
      allLangs.${name} or (throw "dev: unknown language '${name}' — check host.langs");
    langs =
      if host ? langs
      then map resolveLang host.langs
      else builtins.attrValues allLangs;
  in {
    imports = [
      inputs.self.homeModules.common
      inputs.self.homeModules.desktop
    ];

    programs.helix.languages = {
      language = lib.concatMap (l: l.helix.language or []) langs;
      language-server = lib.foldl' (a: l: a // (l.helix.language-server or {})) {} langs;
    };

    xdg.configFile = lib.foldl' (a: l: a // (l.helix.queries or {})) {} langs;

    home.sessionPath = map (p: "${config.home.homeDirectory}/${p}") (lib.concatMap (l: l.sessionPath or []) langs);

    home.sessionVariables = {
      AQ_DRM_DEVICES = "/dev/dri/igpu:/dev/dri/dgpu";
      PKG_CONFIG_PATH = lib.makeSearchPath "lib/pkgconfig" ((libs.build pkgs) ++ (dev.build pkgs));
      LIBRARY_PATH = lib.makeLibraryPath (libs.gui pkgs);
      RUSTFLAGS = "-C link-arg=-Wl,-rpath,${lib.makeLibraryPath (libs.gui pkgs)}";
    };

    home.packages =
      (cli.net pkgs)
      ++ (cli.archive pkgs)
      ++ (cli.bench pkgs)
      ++ (cli.rust-dev pkgs)
      ++ (cli.misc pkgs)
      ++ (desktop.apps pkgs)
      ++ (desktop.creative pkgs)
      ++ (desktop.office pkgs)
      ++ (dev.build pkgs)
      ++ (dev.ides pkgs)
      ++ (lib.concatMap (l: (l.extraPackages or (_: [])) pkgs) langs);
  };
}
