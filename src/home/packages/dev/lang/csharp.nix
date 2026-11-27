{config, ...}: {
  config.flake.lib.dev.langs.csharp = {
    helix = config.flake.lib.helix.mkLangs {
      name = "c-sharp";
      scope = "source.cs";
      file-types = ["cs"];
      comment-token = "//";
      lsp = "csharp-ls";
      formatter = {
        command = "csharpier";
        args = ["format" "--write-stdout"];
      };
      indent = {
        tab-width = 4;
        unit = "    ";
      };
    };
    extraPackages = pkgs: let
      withRollForward = pkg:
        pkg.overrideAttrs (old: {
          makeWrapperArgs = (old.makeWrapperArgs or []) ++ ["--set" "DOTNET_ROLL_FORWARD" "Major"];
        });

      csharp-ls = withRollForward (pkgs.csharp-ls.override {
        dotnetCorePackages = pkgs.dotnetCorePackages // {sdk_10_0 = pkgs.dotnet-sdk_11;};
      });

      csharpier = withRollForward (pkgs.csharpier.override {
        buildDotnetGlobalTool = args:
          pkgs.buildDotnetGlobalTool ({
              dotnet-sdk = pkgs.dotnet-sdk_11;
              dotnet-runtime = pkgs.dotnet-sdk_11;
            }
            // args);
      });
    in [
      pkgs.dotnet-sdk_11
      csharp-ls
      csharpier
    ];
  };
}
