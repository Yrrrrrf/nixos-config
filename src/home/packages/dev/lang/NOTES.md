# Language Module Notes

## Intentional Setup & Future Watchlist

- **`surql.nix`**:
  - `surrealdb` (`3.3.0`) and `surrealql-language-server` (`0.6.0`) are pinned manually via `fetchurl` + `autoPatchelfHook`, so they won't auto-update with `just update`. Revisit `surrealdb` once `nixpkgs` catches up past `3.0.0`.
- **`csharp.nix`**:
  - Intentionally overrides `csharp-ls` and `csharpier` to use `dotnet-sdk_11` with `DOTNET_ROLL_FORWARD=Major` so only a single `.NET` SDK/runtime is kept in `/nix/store`.
