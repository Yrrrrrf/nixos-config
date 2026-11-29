{...}: {
  flake.nixosModules.podman = {
    config,
    pkgs,
    lib,
    user,
    ...
  }: {
    options.services.podman.enable = lib.mkEnableOption "Enable Podman services" // {default = true;};

    config = lib.mkIf config.services.podman.enable {
      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        dockerSocket.enable = true;
        defaultNetwork.settings.dns_enabled = true;
        autoPrune = {
          enable = true;
          dates = "weekly";
        };
      };

      users.users.${user.username}.extraGroups = ["podman"];

      environment.systemPackages = with pkgs; [
        podman-compose
        podman-tui
        kubectl
        traefik
        lazydocker
      ];
    };
  };
}
