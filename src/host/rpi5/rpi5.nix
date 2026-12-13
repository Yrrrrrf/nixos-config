{inputs, ...}: let
  installFacts = builtins.fromJSON (builtins.readFile ./install-facts.json);
in {
  config.flake.lib.hosts.rpi5 = {
    hostname = installFacts.hostName;
    system = "aarch64-linux";
    user = installFacts.adminUser;
    builder = inputs.nixos-raspberrypi.lib.nixosSystem;
    homeProfile = "server";

    # Only pull server-relevant unstable packages on aarch64.
    unstable = [
      "deno"
      "bun"
      "lazyrsync"
    ];

    # Dev languages from the dendritic registry (src/home/packages/dev/lang/).
    langs = [
      "nix"
      "nu"
      "just"
      "toml"
      "yaml"
      "shell"
      "markdown"
      "python"
      "rust"
      "web"
    ];

    modules = [
      inputs.nixos-raspberrypi.nixosModules.raspberry-pi-5.base

      # Pi 5 hardware, NVMe boot, headless networking/SSH, and tiered swap.
      (
        {
          lib,
          pkgs,
          ...
        }: {
          assertions = [
            {
              assertion = lib.hasPrefix "/dev/disk/by-id/" installFacts.ssdById;
              message = "The Pi target must use its confirmed NVMe whole-disk by-id link.";
            }
          ];

          boot.loader.grub.enable = false;
          boot.loader.systemd-boot.enable = false;
          boot.loader.raspberry-pi = {
            bootloader = "kernel";
            firmwarePath = "/boot/firmware";
          };
          hardware.raspberry-pi.config.all.base-dt-params.pciex1 = {
            enable = true;
            value = "on";
          };
          boot.initrd.availableKernelModules = [
            "nvme"
            "pcie_brcmstb"
          ];

          specialisation.linux-7.configuration = {
            boot.kernelPackages = pkgs.linuxPackages_latest;
            # The mainline BCM2712 device tree routes PCIe MSI through MIP.
            boot.initrd.kernelModules = ["irq-bcm2712-mip"];
            # The mainline kernel does not ship this Raspberry Pi vendor overlay.
            hardware.raspberry-pi.config.all.dt-overlays.vc4-kms-v3d.enable = false;
          };

          # Wired headless networking + key-only SSH.
          networking.useDHCP = lib.mkDefault true;
          networking.networkmanager.enable = false;
          networking.wireless.enable = false;
          networking.firewall.enable = true;

          services.openssh = {
            enable = true;
            openFirewall = true;
            settings = {
              PermitRootLogin = "prohibit-password";
              PasswordAuthentication = false;
              KbdInteractiveAuthentication = false;
            };
          };

          users.users.root.openssh.authorizedKeys.keys = [installFacts.adminKey];
          users.users.${installFacts.adminUser} = {
            openssh.authorizedKeys.keys = [installFacts.adminKey];
            linger = true;
          };
          security.sudo.wheelNeedsPassword = false;

          environment.systemPackages = with pkgs; [
            nvme-cli
            pciutils
            usbutils
            jq
            curl
            python3
          ];

          services.fstrim.enable = true;
          # Keep compressed zram higher priority than NVMe swapfile.
          zramSwap = {
            enable = true;
            memoryPercent = 25;
            priority = 100;
          };
          swapDevices = [
            {
              device = "/var/lib/swapfile";
              size = 8 * 1024;
              priority = 10;
            }
          ];
        }
      )

      # Named modules from the dendritic registry.
      "core"
      "podman"
      "rpi5-services"
      "rpi5-disk"
    ];
  };

  config.flake.nixosConfigurations.rpi5 = inputs.self.lib.mkHost inputs.self.lib.hosts.rpi5;
}
