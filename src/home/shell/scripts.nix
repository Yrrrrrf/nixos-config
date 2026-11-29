{
  inputs,
  lib,
  ...
}: {
  options.flake.lib.mkNuScripts = lib.mkOption {
    type = lib.types.raw;
    default = null;
  };

  config = {
    flake.lib.mkNuScripts = dir:
      lib.mapAttrs' (
        fname: _type: let
          isLib = lib.hasPrefix "_" fname;
          installName =
            if isLib
            then fname
            else lib.removeSuffix ".nu" fname;
        in
          lib.nameValuePair ".local/bin/${installName}" {
            source = dir + "/${fname}";
            executable = !isLib;
          }
      ) (lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nu" n) (builtins.readDir dir));

    flake.homeModules.scripts = {...}: {
      home.file = inputs.self.lib.mkNuScripts ./scripts;
    };
  };
}
