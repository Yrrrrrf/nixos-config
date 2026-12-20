# GWA Multi-App Architecture: `g14` Local Dev vs. `rpi5` Production (`*.yrrrrrf.dev`)

**Hosts:**
- **`g14`** (`192.168.100.197`, `x86_64-linux`, NixOS `26.11`) — Local dev workstation, client release builder, and `homelab` control plane.
- **`rpi5`** (`192.168.100.167`, `aarch64-linux`, 8 GB RAM, 1 TB NVMe, NixOS) — 24/7 edge, static SPA host (Caddy), API & SurrealDB production host behind Cloudflare Tunnel.

**Canonical Template:** `/home/yrrrrrf/Documents/lab/tek/packages/gwa/template`  
**Target Products:** **OpenHaus**, **Yessyfy**, and any future app instantiated from the `gwa` template.  
**Related Docs:** [rpi5.md](./rpi5.md) · [g14.md](./g14.md)

---

## Current GWA template

The template's `src/deploy.toml` owns the product hostname, ordered surfaces,
service switches and published ports. The g14 builds static apps, runs integration
tests and exports the nonsecret Pi registry record. Production uses one origin
per product (both OpenHaus and Yessyfy are now migrated to `products/*.json`).

| Request | Development | Pi |
| --- | --- | --- |
| `/<name>/` | Vite on the app's port | Caddy serves `/srv/www/<host>-<name>/` |
| `/api/health`, `/api/ready` | Vite to dev HTTP | Caddy to prod HTTP |
| `/api/ws` | Vite WS upgrade | Cloudflare and Caddy WS upgrade |
| `/` | Open an app's dev URL | Redirect to first listed surface |

The tunnel points the product hostname to Caddy on loopback. Both proxies
strip the API prefix. Database and gRPC listeners remain private on the Pi.
Caddy serves browser navigation from the app index and returns 404 for missing
assets. The server still uses a machine credential. Keep it out of browser builds.

### Register and stage a product

1. From the template root, run `just pi-manifest`. Save the output as
   `/etc/nixos/src/host/rpi5/products/<host>.json`. Create the directory when
   needed and include new records in Git for flake evaluation. Regenerate on
   changes and review the diff. Remove a matching `legacy` entry in the same change.
2. Evaluate both systems, review `homelab apps` after updating g14, then use
   `homelab sync --test` to test the Pi before activation. Review DNS changes.
3. Use `just client::build` and deploy each `src/client/web/build/<name>/<version>/spa/`
   to its registered surface. Use `just server-bundle` and extract the archive
   into a fresh local directory before `homelab deploy <directory> <host> --server`.
   The target contains `deploy.toml`, `config/` and `server/`. Run the server
   recipes from `/srv/apps/<host>/server`. Provision credentials on the Pi.
4. Verify the deployed app base, deep links, API health and socket upgrade.
   The source bundle still requires an ARM64 build and production activation.
   Back up data before upgrading. A transfer alone does not restart the engine.

## Legacy separate-host deployments

The sections below describe the earlier target and the existing legacy records.
Their API hostnames, paths and client settings do not apply to new manifests.

### 1. End-State Topology

Every GWA product shares the same 3-tier topology:

1. **Static Client Surfaces (`src/client/web` + optional Tauri / Dioxus / GPUI):**
   - `apps/main` (customer-facing) and `apps/vision` (operations/studio).
   - Web surfaces compile via `@sveltejs/adapter-static` (`ssr = false`) — **no Node/Vite server runs in production**.
2. **One Rust Engine (`src/server/engine`):**
   - Compiled `Axum` + `Tonic` binary (~15–30 MiB idle RAM) serving HTTP operations, authenticated `/ws` WebSockets, artifacts/PDFs, and strict CORS + Origin validation.
3. **One SurrealDB Datastore (`src/server/db`):**
   - SurrealKV persistent storage on NVMe (`<app>/main`), managed via deterministic `.surql` bootstrap and append-only migrations.

### Zero Code Fork Principle
Application components, stores, DTO schemas, SurrealQL definitions, and Rust logic never fork between `g14` dev and `rpi5` prod. Environment switching is strictly configuration projection across 5 boundaries:

1. **Client endpoint resolution** (`src/client/web/sdk/api/src/endpoints.ts` + root `envDir`)
2. **Tauri release CSP** (`src/client/web/native/host/tauri.conf.json`)
3. **Server origin & CORS allowlist** (`src/server/config/server.toml`, `profiles/{dev,prod}.toml`)
4. **Loopback port allocation on `rpi5`** (`127.0.0.1:<port>` per app)
5. **Declarative `rpi5` ingress & Caddy vhosts** ([`src/host/rpi5/apps.nix`](../src/host/rpi5/apps.nix))

---

### 2. Local Dev (`g14`) vs. Production (`rpi5`)

```mermaid
flowchart TB
    subgraph DEV["Local Development (All on g14 · Loopback Only)"]
        D_MAIN["Vite Dev · apps/main\nhttp://localhost:5173"]
        D_VIS["Vite Dev · apps/vision\nhttp://localhost:5174"]
        D_ENG["Podman · <app>-dev-engine\nhttp://127.0.0.1:8080 · ws://127.0.0.1:8080/ws"]
        D_DB["Podman · <app>-dev-db (SurrealDB)\n127.0.0.1:8000 · surrealkv:/data"]
        D_MAIN & D_VIS -->|"HTTP + WS"| D_ENG
        D_ENG -->|"Internal Podman net"| D_DB
    end

    subgraph PROD["Production (Built on g14 · Hosted 24/7 on rpi5 behind Cloudflare)"]
        CLIENTS["Web SPAs (*.yrrrrrf.dev)\n+ Tauri / Dioxus / GPUI Clients"]
        CF["Cloudflare Edge + Zero Trust\nTLS Termination + WSS Upgrade"]
        TUN["rpi5 · cloudflared (QUIC Tunnel)"]
        P_ENG["rpi5 · <app>-prod-engine\n127.0.0.1:8180 / :8280"]
        P_DB["rpi5 · SurrealDB\n127.0.0.1:8100 / :8200 (NVMe)"]
        P_STATIC["rpi5 · Caddy (auto_https off)\n127.0.0.1:8080 · /srv/www/<app>-*"]

        CLIENTS -->|"HTTPS + WSS"| CF --> TUN
        TUN -->|"<app>-api.yrrrrrf.dev"| P_ENG
        TUN -->|"<app>.yrrrrrf.dev / <app>-vision.yrrrrrf.dev"| P_STATIC
        P_ENG -->|"Private Podman net / loopback"| P_DB
    end
```

| Concern | Local Dev (`g14` · `dev`) | Production (`rpi5` · `prod`) |
| :--- | :--- | :--- |
| **Client runtime** | `vite dev` (`:5173`, `:5174`) or `tauri dev` | Static bundle served by Caddy (`:8080`) or native binary/APK |
| **API & WS** | `http://127.0.0.1:8080` + `ws://.../ws` | `https://<app>-api.yrrrrrf.dev` + `wss://<app>-api.yrrrrrf.dev/ws` |
| **Tauri CSP** | `devCsp` (`http: https: ws: wss:` open) | Locked to `'self'`, `ipc:`, `https://*.yrrrrrf.dev`, `wss://*.yrrrrrf.dev` |
| **CORS allowlist** | `localhost:5173/5174`, `127.0.0.1:*`, `tauri://localhost` | `https://<app>.yrrrrrf.dev`, `https://<app>-vision.yrrrrrf.dev`, Tauri origins |
| **Credentials** | Dev fallback tokens allowed | Explicit `>= 24`-char secrets via `.env` (`0600`) |
| **Seeding** | `development.surql` on empty init | `seed = ""` (schema + append-only migrations only) |
| **Restart / logs** | `no` · `pretty` | `unless-stopped` · `json` |

---

### 3. Subdomain, Port & Security Rules

> [!IMPORTANT]
> **Cloudflare Free Universal SSL Rule:** Always use **single-level** subdomains (`<app>-api.yrrrrrf.dev`, **never** `<app>.api.yrrrrrf.dev`). Cloudflare's free wildcard cert only covers `*.yrrrrrf.dev`.

* **Loopback-only binding:** Every app on `rpi5` binds to `127.0.0.1` (`GWA_HOST=127.0.0.1`). Only SSH (`:22`) is open on the LAN; all public traffic enters through `services.cloudflared`.
* **SurrealDB exposure:**
  * **Recommended (Yessyfy & GWA template):** Keep SurrealDB 100% private on `127.0.0.1:<db_port>` and leave `VITE_GWA_DB_ENDPOINT` unset. Clients talk exclusively to `https://<app>-api.yrrrrrf.dev`.
  * **OpenHaus direct record auth:** Never expose raw SurrealDB directly through a tunnel (exposes `/sql` and root signin). Either proxy `/signin` + refresh through the Rust engine, or put Caddy in front allowing **only** `/rpc` and `/signin` (`403` on everything else).
* **Live route registry:** Defined declaratively in [`src/host/rpi5/apps.nix`](../src/host/rpi5/apps.nix) and inspectable anytime via `homelab` and `homelab apps`.

---

### 4. Legacy deploy workflow (`g14` → `rpi5`)

### Adding a new GWA app
1. Add 1–4 lines to `apps` in [`src/host/rpi5/apps.nix`](../src/host/rpi5/apps.nix) (with optional `apiHost`, `surfaceHosts`, `surfaces = []`, or `extraRoutes` for custom ports).
2. Apply NixOS changes to both hosts:
   ```nu
   just switch            # updates g14's ~/.config/homelab/services.json
   homelab sync --test    # safe live test on rpi5 (then `homelab sync` to switch)
   homelab dns --apply    # creates Cloudflare Tunnel DNS CNAMEs
   ```

### Deploying a static SPA build
```nu
# Inside your GWA project's src/client/web:
just build
homelab deploy ./apps/main/build openhaus main   # or omit app/surface for gum picker
```
Caddy serves `/srv/www/<app>-<surface>` immediately with `try_files {path} /index.html`.

### Deploying a backend stack
```nu
homelab deploy ./src/server openhaus --server    # syncs to rpi5:/srv/apps/openhaus
ssh rpi5                                         # run `just deploy initialize` / `upgrade`
```
