{...}: {
  flake.nixosModules.core = {...}: {
    # --- Timezone and Internationalisation Settings ---
    time.timeZone = "America/Mexico_City";
    i18n.defaultLocale = "en_US.UTF-8";

    # --- Nix and System Management ---
    nix.settings = {
      auto-optimise-store = true;
      extra-substituters = [
        "https://walker-git.cachix.org"
        "https://nixos-raspberrypi.cachix.org"
      ];
      extra-trusted-public-keys = [
        "walker-git.cachix.org-1:vmC0ocfPWh0S/vRAQGtChuiZBTAe4wiKDeyyXM0/7pM="
        "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
      ];
    };

    programs.nh = {
      enable = true;
      flake = "/etc/nixos";
      clean.enable = true;
      clean.dates = "weekly";
      clean.extraArgs = "--keep 5 --keep-since 7d";
    };

    # --- Foreign Binary Support ---
    programs.nix-ld.enable = true;
  };
}
