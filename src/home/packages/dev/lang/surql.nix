{config, ...}: {
  config.flake.lib.dev.langs.surql = {
    helix = config.flake.lib.helix.mkLangs {
      name = "surrealql";
      grammar = "sql";
      scope = "source.sql";
      file-types = ["surql" "surrealql"];
      comment-token = "--";
      block-comment-tokens = {
        start = "/*";
        end = "*/";
      };
      highlights = ''
        ; inherits: sql

        ((identifier) @keyword
          (#match? @keyword "(?i)^(DEFINE|SCHEMAFULL|SCHEMALESS|RELATE|TYPE|FLEXIBLE|PERMISSIONS|EVENT|OVERWRITE|UPSERT)$"))

        ((identifier) @function.builtin
          (#match? @function.builtin "(?i)^(count|rand|time::|crypto::|string::|array::|math::)"))
      '';
      lsp = {
        name = "surrealql-language-server";
        command = "surrealql-language-server";
        args = ["--stdio"];
      };
    };
    extraPackages = pkgs: let
      surrealql-ls = pkgs.stdenv.mkDerivation {
        pname = "surrealql-language-server";
        version = "0.6.4";
        src = pkgs.fetchurl {
          url = "https://github.com/surrealdb/surrealql-language-server/releases/download/v0.6.4/surrealql-language-server-linux-amd64";
          hash = "sha256-MBC5Uq3szIwj8O2IKC/vzwQeOycfAoo3D7NykFuS4Jo=";
        };
        nativeBuildInputs = [pkgs.autoPatchelfHook];
        buildInputs = [pkgs.stdenv.cc.cc.lib];
        dontUnpack = true;
        installPhase = ''
          install -D -m 755 $src $out/bin/surrealql-language-server
        '';
      };
    in [
      surrealql-ls
    ];
  };
}
