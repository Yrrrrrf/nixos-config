# NixOS Dendritic Configuration

Multi-host, dendritic NixOS flake managing both my daily workstation (**`g14`**) and my 24/7 Raspberry Pi 5 edge/app server (**`rpi5`**) from a single shared codebase.

## Hosts

| Host | Arch | Role | Profile |
| :--- | :--- | :--- | :--- |
| **`g14`** | `x86_64-linux` | ASUS ROG Zephyrus G14 (`GA402XV`) — Hyprland desktop + dev workstation | `dev` (`common` + `desktop` + host-selected `langs`) |
| **`rpi5`** | `aarch64-linux` | Raspberry Pi 5 (8 GB / 1 TB NVMe) — 24/7 Cloudflare Tunnel, Caddy SPA host, GWA APIs, Cockpit, Gitea | `server` (`common` + headless `langs`) |

## Architecture: Dendritic Pattern

Every `.nix` file under `src/` is a self-contained `flake-parts` module auto-discovered via `import-tree`:

- **`src/host/`** — `mkHost` factory (`host.nix`) + per-machine definitions (`g14/`, `rpi5/`).
- **`src/profiles/`** — Home Manager compositions (`common`, `dev`, `server`, `minimal`).
- **`src/system/`** — Shared NixOS capabilities (`core`, `podman`, `fonts`, `nvidia`, `networking`, `llms`).
- **`src/home/`** — Shared Home Manager aspects (`shell`, `desktop`, `packages/cli.nix`, `packages/dev/lang/`).
- **`src/users/`** — User definitions (`yrrrrrf`).
- **`scripts/`** — Modular `just` recipes (`nix.just`, `dev.just`, `tests.just`, `repo.just`).
- **`tests/`** — Nushell health audits & hardware benchmarks.

### Conventions
- **`_` prefix:** Skipped by `import-tree` for `.nix` files, and treated as a non-executable library module by `flake.lib.mkNuScripts` for `.nu` files (e.g., `_shared.nu`).
- **Host-selectable languages:** Every file in `src/home/packages/dev/lang/` registers into `flake.lib.dev.langs.<name>`; each host selects only what it needs via `langs = [ ... ];`.
- **Single-source-of-truth GWA apps:** [`src/host/rpi5/apps.nix`](src/host/rpi5/apps.nix) generates `cloudflared` ingress, Caddy SPA virtual hosts, `/srv/{www,apps}` `tmpfiles`, and `g14`'s `~/.config/homelab/services.json`.

## Management

```nu
just build          # Build config for current host (or `just build rpi5`)
just switch         # Rebuild and activate current host (auto-detects hostname)
just update         # Update flake inputs and switch
just clean          # Garbage collect old generations (keeps last 5 / 7d)
just check          # Evaluate & lint flake
just fmt            # Format Nix files (alejandra)

homelab             # Live rpi5 status + Core Infrastructure / GWA Apps tables (g14)
homelab apps        # Registered GWA endpoints & deploy directories
homelab deploy ...  # Rsync a built SPA (or --server) straight to rpi5
homelab sync        # Rsync /etc/nixos to rpi5 and rebuild remotely (no git push/pull)
homelab dns         # Print or --apply Cloudflare Tunnel DNS CNAMEs
homelab logs        # Stream live journalctl logs from rpi5
```

## Documentation (`docs/`)

- **[docs/architecture.md](docs/architecture.md)** — GWA multi-app topology (`g14` dev vs. `rpi5` prod), SSL/CORS/SurrealDB rules & deploy flow.
- **[docs/rpi5.md](docs/rpi5.md)** — Pi 5 operations, Cloudflare tunnel & credential paths, `homelab` CLI reference, recovery notes.
- **[docs/g14.md](docs/g14.md)** — `g14` intentional design invariants & open polish backlog.
- **[docs/nushell.md](docs/nushell.md)** — Nushell scripting standards & gotchas.
- **[docs/secretspec.md](docs/secretspec.md)** & **[docs/secretspec-devenv.md](docs/secretspec-devenv.md)** — `secretspec` CLI reference & `devenv` keyring guide.
