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
    extraPackages = pkgs:
      with pkgs; [
        dotnet-sdk_11
        csharp-ls
        csharpier
      ];
  };
}
