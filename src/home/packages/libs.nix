{lib, ...}: {
  options.flake.lib.libsets = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = {};
  };
  config.flake.lib.libsets = {
    gui = pkgs:
      with pkgs; [
        wayland
        libxkbcommon
        libxcb
        libglvnd
        vulkan-loader
        alsa-lib
        glib
      ];
    build = pkgs:
      with pkgs; [
        systemd.dev
        alsa-lib.dev
        wayland.dev
        fontconfig.dev
        freetype.dev
      ];
  };
}
