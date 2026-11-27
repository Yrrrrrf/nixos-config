# Language Module Notes

## Potential Cleanups & Enhancements

- **`kotlin.nix`**:
  - `tomcat` is installed globally in `extraPackages` — consider moving it to per-project `devShell` / `devenv` environments if not needed system-wide.
  - `gradle`, `kotlin-language-server`, and `ktlint` may pull in additional JDK closures alongside `openjdk21` (similar to how `csharp-ls`/`csharpier` originally pulled `.NET 8`/`.NET 10`).
- **`yaml.nix` & `sql.nix`**:
  - `yaml` has `yamlfmt` configured without an LSP (`yaml-language-server`).
  - `sql` has `sqls` configured without a formatter (e.g. `sleek` or `sqlfluff`).
- **`surql.nix`**:
  - `surrealdb` (`3.3.0`) and `surrealql-language-server` (`0.6.0`) are pinned manually via `fetchurl` + `autoPatchelfHook`, so they won't auto-update with `just update`.
- **`csharp.nix`**:
  - `csharp-ls` and `csharpier` are overridden to use `dotnet-sdk_11` with `DOTNET_ROLL_FORWARD=Major` so only `.NET 11` is kept in `/nix/store`.
