# Language Module Notes

## Intentional Setup & Future Watchlist

- **`surql.nix`**:
  - `surrealql-language-server` (`0.6.4`) is pinned manually via `fetchurl` + `autoPatchelfHook` (not in `nixpkgs`), so it won't auto-update with `just update`. SurrealDB itself is run via Podman.
- **`csharp.nix`**:
  - Intentionally overrides `csharp-ls` and `csharpier` to use `dotnet-sdk_11` with `DOTNET_ROLL_FORWARD=Major` so only a single `.NET` SDK/runtime is kept in `/nix/store`.
