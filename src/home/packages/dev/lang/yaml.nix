# src/home/packages/dev/lang/yaml.nix
{config, ...}: {
  config.flake.lib.dev.langs.yaml = {
    helix = config.flake.lib.helix.mkLangs {
      name = "yaml";
      scope = "source.yaml";
      file-types = [
        "yml"
        "yaml"
      ];
      comment-token = "#";
      lsp = {
        name = "yaml-language-server";
        args = ["--stdio"];
      };
      formatter = {
        command = "yamlfmt";
        args = ["-in"];
      };
    };
    extraPackages = pkgs: with pkgs; [yaml-language-server yamlfmt];
  };
}
