{...}: {
  flake.nixosModules.nvidia = {config, ...}: {
    hardware = {
      graphics.enable = true;

      nvidia = {
        open = true;
        package = config.boot.kernelPackages.nvidiaPackages.stable;
        powerManagement = {
          enable = true;
          finegrained = true;
        };
      };
    };

    services.udev.extraRules = ''
      SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:65:00.0", SYMLINK+="dri/igpu"
      SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:01:00.0", SYMLINK+="dri/dgpu"
    '';
  };
}
