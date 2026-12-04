# src/host/rpi5/disk.nix — Declarative partition layout for the Pi 5 NVMe SSD
{inputs, ...}: let
  installFacts = builtins.fromJSON (builtins.readFile ./install-facts.json);
in {
  flake.nixosModules.rpi5-disk = {...}: {
    imports = [inputs.disko.nixosModules.disko];

    disko.devices.disk.nvme = {
      type = "disk";
      device = installFacts.ssdById;
      content = {
        type = "gpt";
        partitions = {
          FIRMWARE = {
            priority = 1;
            size = "2G";
            type = "0700";
            content = {
              type = "filesystem";
              format = "vfat";
              extraArgs = ["-n" "PI5FIRM"];
              mountpoint = "/boot/firmware";
              mountOptions = ["umask=0077" "noatime"];
            };
          };
          root = {
            priority = 2;
            size = "100%";
            type = "8300";
            content = {
              type = "filesystem";
              format = "ext4";
              extraArgs = ["-L" "PI5ROOT"];
              mountpoint = "/";
              mountOptions = ["noatime"];
            };
          };
        };
      };
    };
  };
}
