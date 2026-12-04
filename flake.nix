# /etc/nixos/flake.nix
{
  description = "yrrrrrf's stable NixOS configuration with select unstable packages";

  # --- Flake Inputs ---
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager/release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Keep nixos-raspberrypi's own nixpkgs so Pi 5 kernel/firmware hit nixos-raspberrypi.cachix.org
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    # agenix.url = "github:ryantm/agenix";
    # agenix.inputs.nixpkgs.follows = "nixpkgs";
    stylix = {
      # release-26.11 is not branched yet; track master until it is cut.
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    elephant.url = "github:abenz1267/elephant";
    walker = {
      url = "github:abenz1267/walker";
      inputs.elephant.follows = "elephant";
      # Keep walker's own nixpkgs input so prebuilt binaries hit walker-git.cachix.org
    };

    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # --- Flake Outputs ---
  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      imports = [
        inputs.home-manager.flakeModules.home-manager
        (inputs.import-tree ./src)
      ];

      perSystem = {pkgs, ...}: {
        devShells.test = pkgs.mkShell {
          buildInputs = with pkgs; [
            nushell
            fio
            memtester
            iw
            iperf3
            iputils
            iwd
            mesa-demos
            pciutils
            smartmontools
          ];
        };
      };
    };

  nixConfig = {
    extra-substituters = [
      "https://walker-git.cachix.org"
      "https://nixos-raspberrypi.cachix.org"
    ];
    extra-trusted-public-keys = [
      "walker-git.cachix.org-1:vmC0ocfPWh0S/vRAQGtChuiZBTAe4wiKDeyyXM0/7pM="
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
    ];
  };
}
