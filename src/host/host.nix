{
  lib,
  inputs,
  config,
  ...
}: {
  options.flake.lib.stateVersion = lib.mkOption {
    type = lib.types.str;
    default = "26.05";
    description = "Single source of truth for system & home-manager stateVersion.";
  };

  options.flake.lib.hosts = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = {};
  };

  options.flake.lib.mkHost = lib.mkOption {
    type = lib.types.raw;
    default = null;
  };

  config.flake.lib.mkHost = host: let
    builder = host.builder or inputs.nixpkgs.lib.nixosSystem;
    resolveModule = m:
      if builtins.isString m
      then inputs.self.nixosModules.${m} or (throw "mkHost: unknown nixosModule '${m}' — check host.modules list")
      else m;
    user = config.flake.lib.users.${host.user} or (throw "mkHost: unknown user '${host.user}'");
    unstableOverlay = let
      allUnstable = import ../../unstable.nix;
      selected =
        if host ? unstable
        then lib.getAttrs host.unstable allUnstable
        else allUnstable;
    in
      _final: _prev: let
        unstable = import inputs.nixpkgs-unstable {
          inherit (host) system;
          config.allowUnfree = true;
        };
      in
        lib.mapAttrs (
          name: override:
            if override == null
            then unstable.${name}
            else override unstable.${name}
        )
        selected;
  in
    builder {
      inherit (host) system;
      specialArgs = {inherit inputs user;};
      modules =
        [
          # NOTE: `host` module is implicitly included here. All other modules
          # flow through host.modules as strings. This is intentional — omitting
          # "host" from every host record would be error-prone. Be aware if you
          # ever need to override or replace the host glue module per-machine.
          {_module.args.host = host;}
          {nixpkgs.overlays = [unstableOverlay];}
          inputs.self.nixosModules.host
        ]
        ++ lib.optional (host ? hardwareConfig) host.hardwareConfig
        ++ lib.optional (host ? hardwareModule) host.hardwareModule
        ++ (map resolveModule host.modules);
    };

  config.flake.nixosModules.host = {
    lib,
    pkgs,
    inputs,
    host,
    user,
    ...
  }: let
    homeProfile = host.homeProfile or "default";
    profileModule =
      inputs.self.homeModules.${homeProfile}
      or (throw "mkHost: unknown homeModule '${homeProfile}' — check host.homeProfile");
  in {
    # DANGER: this `imports` line is evaluated during config resolution.
    # `inputs` is safe here (specialArgs). `host` is NOT safe (_module.args).
    # Conditional imports based on host.* belong in a child module, not here.
    imports = [inputs.home-manager.nixosModules.home-manager];

    networking.hostName = host.hostname;

    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    nixpkgs.config.allowUnfree = true;
    system.stateVersion = config.flake.lib.stateVersion;

    users.users.${user.username} = {
      isNormalUser = true;
      description = user.username;
      hashedPassword = user.hashedPassword;
      extraGroups = [
        "wheel"
        "input"
      ];
      shell = pkgs.nushell;
      ignoreShellProgramCheck = true;
    };

    home-manager.backupFileExtension = "backup";
    home-manager.useGlobalPkgs = true;
    home-manager.useUserPackages = true;
    home-manager.extraSpecialArgs = {inherit inputs user host;};
    home-manager.users.${user.username} = {
      imports = [profileModule] ++ lib.optional (host ? homeExtras) host.homeExtras;
    };
  };
}
