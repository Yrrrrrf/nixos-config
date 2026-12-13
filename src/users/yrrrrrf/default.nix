{lib, ...}: {
  options.flake.lib.users = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = {};
  };
  config.flake.lib.users.yrrrrrf = {
    username = "yrrrrrf";
    homeDirectory = "/home/yrrrrrf";
    fullName = "Fernando Bryan Reza Campos";
    email = "fer.rezac@outlook.com";
    wallpaper = ./wallpaper.jpg;
    wallpaperExternal = ./wallpaper-external.jpg;
    profileImage = ./profile.png;
    hashedPassword = "$6$oTkf6aDfW8YUyPil$e8Un95cKBYpyeA45obKTGhbvfb2fPHZWjA.43u72nzhMkI/NoLBmSV4auk09q9hhPCuwP8kPD/vcz/MX2qvQL.";
  };
}
