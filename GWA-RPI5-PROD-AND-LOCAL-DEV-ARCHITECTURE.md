# GWA Multi-App Architecture: `g14` Local Dev vs. `rpi5` Production (`*.yrrrrrf.dev`)

**Date**: 4 December 2026  
**Hosts**:
- **`g14`** (`192.168.100.197`, `x86_64-linux`, NixOS `26.11`) — **Local Dev Workstation, Cross-Builder & Client Release Machine**
- **`rpi5`** (`192.168.100.167`, `aarch64-linux`, 8 GB RAM, 1 TB NVMe, NixOS) — **24/7 Edge, API & SurrealDB Production Host**

**Canonical Template**: `/home/yrrrrrf/Documents/lab/tek/packages/gwa/template`  
**Target Products**: **OpenHaus**, **Yessyfy**, and all future apps instantiated from the `gwa` template.  
**Related Docs**:
- [PI5-SERVER-ARCHITECTURE-AND-ROADMAP.md](./PI5-SERVER-ARCHITECTURE-AND-ROADMAP.md) — Cloudflare Named Tunnel (`rpi5`), CGNAT bypass & hybrid GPU split
- [ROUTES.md](./ROUTES.md) — Active `*.yrrrrrf.dev` subdomain & port registry

---

## 1. End-State Goal

Every product built on the **GWA** architecture (**OpenHaus**, **Yessyfy**, etc.) shares the exact same 3-tier topology:

1. **Two Static Client Surfaces (`src/client/web`)**:
   - **`apps/main`** — Customer-facing app (web SPA + optional Tauri desktop/Android build)
   - **`apps/vision`** — Agent / Colab / Operations studio (web SPA + optional Tauri build)
   - Both compile via `@sveltejs/adapter-static` (`ssr = false`) over the shared `@sdk/{core,api,state,ui}` workspace. **No Node/Vite server runs in production.**
2. **One Rust Engine (`src/server/engine`)**:
   - Compiled `Axum` + `Tonic` binary (~15–30 MiB idle RAM) serving HTTP operations, authenticated `/ws` WebSockets, artifacts/uploads/Typst PDFs, and strict CORS + contract validation.
3. **One SurrealDB `4.0.1` Datastore (`src/server/db`)**:
   - SurrealKV persistent storage on NVMe (`<app>/main` namespace/database), managed via deterministic `.surql` bootstrap, migrations, and lock ledger.

### Core Principle: Zero Code Fork Between Local Dev and Production
Application components, Svelte 5 stores, DTO schemas, SurrealQL definitions, and Rust business logic **never** change between `g14` local development and `rpi5` production. Switching environments is strictly a **configuration & build-profile projection** across 5 boundaries:

1. **Client Endpoint Resolution** (`src/client/web/sdk/api/src/endpoints.ts` + root `envDir` in `config/app.config.ts`)
2. **Tauri Native Release CSP** (`src/client/web/native/host/tauri.conf.json`)
3. **Server Origin & CORS Allowlist** (`src/server/config/server.toml`, `profiles/{dev,prod}.toml`, `engine/src/api/http.rs`)
4. **Loopback Port Allocation on `rpi5`** (`127.0.0.1:<port>` per app stack)
5. **Cloudflare Named Tunnel Ingress (`*.yrrrrrf.dev`)** on `rpi5` NixOS (`services.cloudflared`)

---

## 2. Topology Comparison: Local Dev (`g14`) vs. Production (`rpi5`)

```mermaid
flowchart TB
    subgraph DEV["Local Development (All on g14 · Loopback Only)"]
        D_MAIN["Vite Dev · apps/main\nhttp://localhost:5173"]
        D_VIS["Vite Dev · apps/vision\nhttp://localhost:5174"]
        D_ENG["Podman · <app>-dev-engine\nhttp://127.0.0.1:8080 · ws://127.0.0.1:8080/ws"]
        D_DB["Podman · <app>-dev-db (SurrealDB)\n127.0.0.1:8000 · surrealkv:/data"]
        D_MAIN & D_VIS -->|"HTTP + WS (dev token/auth)"| D_ENG
        D_ENG -->|"Internal Podman net"| D_DB
    end

    subgraph PROD["Production (Built on g14 · Hosted 24/7 on rpi5 behind Cloudflare)"]
        CLIENTS["Web SPAs (*.yrrrrrf.dev)\n+ Tauri Desktop / Android Clients"]
        CF["Cloudflare Edge + Zero Trust\nTLS Termination + WSS Upgrade"]
        TUN["rpi5 · cloudflared (QUIC Tunnel)"]
        P_ENG["rpi5 · <app>-prod-engine\n127.0.0.1:8081 / :8082"]
        P_DB["rpi5 · SurrealDB 4.0.1\n127.0.0.1:8001 / :8002 (NVMe)"]
        P_STATIC["rpi5 · Caddy / Static Server (or CF Pages)\n127.0.0.1:8090"]

        CLIENTS -->|"HTTPS + WSS"| CF --> TUN
        TUN -->|"<app>-api.yrrrrrf.dev"| P_ENG
        TUN -->|"<app>.yrrrrrf.dev / <app>-vision.yrrrrrf.dev"| P_STATIC
        P_ENG -->|"Private Podman net / loopback"| P_DB
    end
```

| Concern | Local Dev (`g14` — `profile = "dev"`) | Production (`rpi5` — `profile = "prod"`) |
| :--- | :--- | :--- |
| **Client Runtime** | `vite dev` (`http://localhost:5173` & `:5174`) or `tauri dev` | Static bundle (`build/`) served via HTTPS or packaged into Tauri binary/APK |
| **API & WS Protocol** | `http://127.0.0.1:8080` + `ws://127.0.0.1:8080/ws` | `https://<app>-api.yrrrrrf.dev` + `wss://<app>-api.yrrrrrf.dev/ws` |
| **Tauri Security Policy** | `devCsp` (`http: https: ws: wss:` open) | `csp` locked to `'self'`, `ipc:`, `https://*.yrrrrrf.dev`, `wss://*.yrrrrrf.dev` |
| **CORS Allowlist** | `localhost:5173`, `localhost:5174`, `127.0.0.1:*`, `tauri://localhost` | `https://<app>.yrrrrrf.dev`, `https://<app>-vision.yrrrrrf.dev`, `tauri://localhost`, `http://tauri.localhost` |
| **Credentials** | Fallback `dev_api_token` / `dev_db_password` allowed | Explicit `>= 24`-char secrets required via `.env` / NixOS secret file |
| **Database Seeding** | Seeds `development.surql` on first empty init | `seed = ""` (schema + append-only migrations only; never auto-seeds dev fixtures) |
| **Restart Policy** | `no` (foreground `just run` session; Ctrl-C stops pods) | `unless-stopped` (detached pods / systemd-supervised on `rpi5` boot) |
| **Log Format** | `pretty` | `json` |

---

## 3. Subdomain & Port Standard on `rpi5` (`*.yrrrrrf.dev`)

> [!IMPORTANT]
> **Cloudflare Free Universal SSL Rule**: Always use **single-level** subdomains (`<app>-api.yrrrrrf.dev`, **not** `<app>.api.yrrrrrf.dev`). Cloudflare's free wildcard certificate covers `*.yrrrrrf.dev` (one label deep); multi-level subdomains (`*.*.yrrrrrf.dev`) fail TLS handshakes unless Advanced Certificate Manager is paid for.

### Canonical `rpi5` Port & Subdomain Allocation Plan

Ports on `rpi5` bind strictly to `127.0.0.1` (`GWA_HOST=127.0.0.1`) so nothing is exposed on the LAN except SSH (`:22`)—all public traffic enters through `services.cloudflared`:

| App / Stack | Public Hostname (`*.yrrrrrf.dev`) | `rpi5` Loopback Target | Internal Ports (DB / HTTP / gRPC) | Access Policy |
| :--- | :--- | :--- | :--- | :--- |
| **Infra** | `admin.yrrrrrf.dev` | `http://127.0.0.1:9090` | Cockpit (`cockpit.socket`) | Cloudflare Access (`only-me`) |
| **Infra** | `git.yrrrrrf.dev` | `http://127.0.0.1:3001` | Gitea (`gitea.service`) | Cloudflare Access (`only-me`) |
| **Infra** | `ssh.yrrrrrf.dev` | `ssh://127.0.0.1:22` | OpenSSH (`sshd.service`) | Cloudflare Access + Ed25519 |
| **Infra (On-Demand)** | `n8n.yrrrrrf.dev` | `http://127.0.0.1:5678` | `n8n.service` (`wantedBy = []`) | Cloudflare Access (`only-me`) |
| **Infra (On-Demand)** | `open-webui.yrrrrrf.dev` | `http://127.0.0.1:7777` | `open-webui.service` → `g14:11434` | Cloudflare Access (`only-me`) |
| **Landing / Static** | `yrrrrrf.dev`, `page.yrrrrrf.dev` | `http://127.0.0.1:8080` | Caddy / Nginx static file server | Public |
| **OpenHaus** | `openhaus-api.yrrrrrf.dev` | `http://127.0.0.1:8180` | DB `:8100` · HTTP `:8180` · gRPC `:51051` | Public API + Bearer JWT |
| **OpenHaus Web** | `openhaus.yrrrrrf.dev` | `http://127.0.0.1:8080` (vhost) | Static SPA (`apps/main/build`) | Public |
| **OpenHaus Vision** | `openhaus-vision.yrrrrrf.dev` | `http://127.0.0.1:8080` (vhost) | Static SPA (`apps/vision/build`) | Public or CF Access |
| **Yessyfy** | `yessyfy-api.yrrrrrf.dev` | `http://127.0.0.1:8280` | DB `:8200` · HTTP `:8280` · gRPC `:52051` | Public API + Bearer Token |
| **Yessyfy Web** | `yessyfy.yrrrrrf.dev` | `http://127.0.0.1:8080` (vhost) | Static SPA (`apps/main/build`) | Public |
| **Yessyfy Vision** | `yessyfy-vision.yrrrrrf.dev` | `http://127.0.0.1:8080` (vhost) | Static SPA (`apps/vision/build`) | Public or CF Access |

> [!TIP]
> **Serving Multiple Static SPAs cleanly**: A single lightweight **Caddy** (or **Nginx**) instance on `127.0.0.1:8080` on `rpi5` (~15 MiB RAM) can host `yrrrrrf.dev`, `openhaus.yrrrrrf.dev`, `openhaus-vision.yrrrrrf.dev`, `yessyfy.yrrrrrf.dev`, and `yessyfy-vision.yrrrrrf.dev` via `Host`-header virtual hosts (`try_files {path} /index.html` for SvelteKit `adapter-static` SPA fallback), **and** serve custom "Service Sleeping" pages when `open-webui` or `n8n` are stopped!

---

## 4. What Was Implemented in the GWA Template

### A. Client Web (`src/client/web`)

1. **Workspace-Root `.env` Resolution (`config/app.config.ts`)**:
   - `defineGWA()` sets `envDir` to `src/client/web/` (`new URL("..", import.meta.url).pathname`).
   - All apps (`apps/main`, `apps/vision`, `apps/svelte`, etc.) read `.env`, `.env.local`, and `.env.production` from one place instead of duplicating env files per app directory.

2. **Typed Deployment & Endpoint Resolver (`sdk/api/src/endpoints.ts`)**:
   - Reads `VITE_GWA_*` at bundle/runtime (with safe fallback for pure `deno test` / `deno check` without Vite ambient shims):
     - `VITE_GWA_ENV` (`"dev" | "prod" | "demo"`, defaults to `"dev"`)
     - `VITE_GWA_API_ORIGIN` (defaults to `http://127.0.0.1:8080`)
     - `VITE_GWA_WS_URL` (auto-derived from `VITE_GWA_API_ORIGIN`: `http://` → `ws://.../ws`, `https://` → `wss://.../ws` so mixed-content bugs cannot happen)
     - `VITE_GWA_DB_ENDPOINT` (optional `null` by default for engine-only apps like **Yessyfy**; set only when an app uses direct SurrealDB `/rpc` auth like **OpenHaus**)
     - `VITE_GWA_DB_NAMESPACE` / `VITE_GWA_DB_NAME`
     - `VITE_GWA_MAIN_ORIGIN` / `VITE_GWA_VISION_ORIGIN`
   - **Production Guard**: When `environment === "prod"`, `resolveEndpoints()` rejects plain `http://` / `ws://` or loopback (`localhost` / `127.0.0.1`) URLs so a misconfigured release build fails fast during startup/tests.

3. **Transport Client (`sdk/api/src/client.ts` & `sdk/api/src/mod.ts`)**:
   - `createClient()` binds directly to `resolveEndpoints()` for `health()`, `ready()`, `operations()`, `invoke()`, `rpc()`, `artifactUrl()`, and authenticated WebSocket (`connectSocket()`).
   - Exported through `@sdk/api` and root `@sdk`.

4. **Environment Templates (`.env.example` & `.env.production.example`)**:
   - Ready-to-copy templates documenting local `g14` dev defaults vs. `*.yrrrrrf.dev` production builds.

5. **Tauri Production CSP (`native/host/tauri.conf.json`)**:
   - Updated `app.security.csp` to allow `https://*.yrrrrrf.dev` and `wss://*.yrrrrrf.dev` in `connect-src` and `https://*.yrrrrrf.dev` + `blob:` in `img-src`, ensuring desktop binaries and Android APKs built via `gwa-native-runner` can reach the `rpi5` backend in release mode.

### B. Server (`src/server`)

1. **Public Origin & CORS Configuration (`config/server.toml`, `config/profiles/prod.toml`, `engine/src/shared/config.rs`)**:
   - Added `public_origin` and `cors_origins` under `[server]`:
     - **`dev` defaults (`config/server.toml`)**: `public_origin = "http://127.0.0.1:8080"`, `cors_origins` allowing `localhost:5173`, `localhost:5174`, `127.0.0.1:5173`, `127.0.0.1:5174`, and Tauri WebView origins (`tauri://localhost`, `http://tauri.localhost`, `https://tauri.localhost`).
     - **`prod` defaults (`config/profiles/prod.toml`)**: `public_origin = "https://gwa-api.yrrrrrf.dev"`, `cors_origins` allowing `https://gwa.yrrrrrf.dev`, `https://gwa-vision.yrrrrrf.dev`, and Tauri origins.
     - **Environment overrides (`scripts/_shared.just` & `config/env.example`)**: `GWA_PUBLIC_ORIGIN` and comma-separated `GWA_CORS_ORIGINS` override TOML defaults during `just _environment` projection without dirtying tracked config files.
   - **Strict Rust Validation (`config.rs`)**:
     - Rejects wildcard `"*"` origins, malformed URLs, path/query fragments in origins, and non-HTTPS HTTP origins when `profile.name == "prod"` (while permitting `tauri://localhost` and `http(s)://tauri.localhost` for native Tauri clients).

2. **Zero-Dependency Axum CORS Middleware (`engine/src/api/http.rs`)**:
   - Handles browser `OPTIONS` preflight requests (`204 No Content` with `Access-Control-Allow-Origin`, `Access-Control-Allow-Methods`, `Access-Control-Allow-Headers: authorization, content-type`, `Access-Control-Max-Age: 600`, `Vary: Origin`) **before** bearer token checks (since browsers never attach `Authorization` headers to CORS preflights).
   - Rejects preflights from unlisted origins with `403 Forbidden` and attaches `Access-Control-Allow-Origin` + `Vary: Origin` to actual cross-origin responses.
   - Requires **zero changes** to `Cargo.toml` / `Cargo.lock`, preserving `--locked` offline builds and `cargo audit`.

3. **WebSocket Origin Enforcement (`engine/src/api/websocket.rs`)**:
   - When a browser/WebView sends an `Origin` header during `GET /ws` upgrade (note: browsers do not use CORS preflight for WebSockets!), `upgrade` verifies the `Origin` against `config.server.cors_origins` and rejects untrusted browser origins with `403 Forbidden` (preventing Cross-Site WebSocket Hijacking), while still allowing non-browser CLI/test clients without an `Origin` header.

---

## 5. Security Note: SurrealDB Exposure (Yessyfy vs. OpenHaus)

- **Recommended Standard (Yessyfy & GWA Template)**:
  - Keep SurrealDB **100% private** on `rpi5` (`127.0.0.1:<db_port>` and internal Podman network).
  - Leave `VITE_GWA_DB_ENDPOINT` unset (`""`). Clients talk exclusively to `https://<app>-api.yrrrrrf.dev` (`HTTP` + `WSS /ws`).
- **OpenHaus Direct Record Auth (`user_auth`)**:
  - OpenHaus currently calls SurrealDB `/signin` and `ws://.../rpc` directly from the browser (`VITE_OPENHAUS_DATABASE_ENDPOINT`).
  - **Never** map a Cloudflare Tunnel hostname straight to raw SurrealDB `127.0.0.1:8100` without path filtering (that would expose `/sql` and root login attempts to the public internet).
  - Instead, pick one of two safe patterns on `rpi5`:
    1. **Best**: Proxy `/signin` + token refresh through two thin endpoints on the OpenHaus Rust engine so SurrealDB stays completely private like Yessyfy.
    2. **Fastest Zero-Code Fallback**: Put Caddy on `rpi5` in front of SurrealDB (`openhaus-db.yrrrrrf.dev`) with a strict route matcher allowing **only** `/rpc` and `/signin` and returning `403` on `/sql`, `/import`, `/export`, and `/version`.

---

## 6. End-to-End Workflow (`g14` Dev → `rpi5` Production)

### 1. Daily Local Development on `g14` (Unchanged!)
```bash
# Terminal 1 — Start SurrealDB + Rust Engine pods locally on 127.0.0.1:8000 & :8080
cd src/server && just run

# Terminal 2 — Start SvelteKit / Web client against local dev defaults
cd src/client/web && just run
```

### 2. Deploying / Updating a Backend Stack on `rpi5`
> [!TIP]
> **Why cross-build or pre-build images on `g14` (or use Nix)**: Compiling Rust + `tonic` + `typst` on `rpi5`'s 4 Cortex-A76 cores + 8 GB RAM works thanks to the 8 GiB NVMe swapfile, but building `aarch64-linux` images/binaries on `g14` (or caching via Nix / Gitea Actions) keeps `rpi5` near 0% CPU and ~1.9 GiB RAM.

On `rpi5` (e.g. `/srv/apps/<app>/server` with `.env` chmod `0600`):
```ini
# /srv/apps/yessyfy/server/.env
GWA_API_TOKEN=<32+ char random secret>
GWA_DB_PASSWORD=<32+ char random secret>
GWA_DB_PORT=8200
GWA_HTTP_PORT=8280
GWA_GRPC_PORT=52051
GWA_PUBLIC_ORIGIN=https://yessyfy-api.yrrrrrf.dev
GWA_CORS_ORIGINS=https://yessyfy.yrrrrrf.dev,https://yessyfy-vision.yrrrrrf.dev,tauri://localhost,http://tauri.localhost,https://tauri.localhost
```
Run first-time initialization or rolling migration:
```bash
just deploy initialize   # First deploy on empty NVMe volume
just deploy upgrade      # Subsequent deploys (runs checksummed migrations, restarts engine)
```

### 3. Adding the App to `rpi5` NixOS (`frontier-hosting.nix` + Cloudflare DNS)
1. **Route DNS once from `g14`**:
   ```bash
   cloudflared tunnel route dns rpi5 yessyfy-api.yrrrrrf.dev
   cloudflared tunnel route dns rpi5 yessyfy.yrrrrrf.dev
   cloudflared tunnel route dns rpi5 yessyfy-vision.yrrrrrf.dev
   ```
2. **Add ingress rules in `rpi5:/etc/nixos/src/system/frontier-hosting.nix`**:
   ```nix
   services.cloudflared.tunnels."9d4882e5-7305-49f1-a186-5f4ecc31b99a".ingress = {
     "yessyfy-api.yrrrrrf.dev"    = "http://127.0.0.1:8280"; # HTTP + WSS /ws handled automatically by cloudflared
     "yessyfy.yrrrrrf.dev"        = "http://127.0.0.1:8080"; # Caddy static vhost -> /srv/www/yessyfy-main
     "yessyfy-vision.yrrrrrf.dev" = "http://127.0.0.1:8080"; # Caddy static vhost -> /srv/www/yessyfy-vision
     # ...existing routes...
   };
   ```
   *(Note: `cloudflared` automatically upgrades `wss://yessyfy-api.yrrrrrf.dev/ws` over the existing `http://127.0.0.1:8280` ingress—no separate `ws://` ingress entry is needed!)*

### 4. Building Production Clients on `g14`
With `src/client/web/.env.production` configured for the app's `*.yrrrrrf.dev` URLs:
```bash
# Build static web SPAs (apps/main/build & apps/vision/build) -> rsync to rpi5:/srv/www/<app>-*
cd src/client/web && just build

# Or build native Desktop binary + Android APK bound to https://<app>-api.yrrrrrf.dev
cargo run --manifest-path native/runner/Cargo.toml -- build main --target both
```

---

## 7. Next NixOS Enhancements on `rpi5` & `g14` (Roadmap Context)

When polishing the NixOS configuration next, use this checklist to turn `rpi5` into a declarative multi-app appliance:

1. **Put `rpi5:/etc/nixos` under Git** (push to `git.yrrrrrf.dev` and/or unify into `g14`'s dendritic flake with `systems = ["x86_64-linux" "aarch64-linux"]`).
2. **Declarative App Helper Module on `rpi5` (`mkGwaApp` / `frontier-hosting.nix`)**:
   - Add **Caddy** (`services.caddy`) on `127.0.0.1:8080` to serve:
     - Static SPA directories (`/srv/www/<app>-main`, `/srv/www/<app>-vision`, `/srv/www/landing`) with `try_files {path} /index.html`,
     - Styled "Service Sleeping" fallback pages when `open-webui` (`:7777`) or `n8n` (`:5678`) are stopped,
     - Scoped `/rpc` + `/signin` reverse proxy if OpenHaus keeps direct SurrealDB record auth.
   - Register each GWA app's `:8180` / `:8280` health endpoint in `/etc/nixos/src/home/shell/scripts/live.nu` so `live` on `g14` shows live status for OpenHaus and Yessyfy alongside Gitea and Cockpit.
3. **Fix `g14` NixOS Pending Items**:
   - Fix `wlan0` vs `wlp2s0` `dhcpcd.denyInterfaces` race in `src/system/networking.nix`.
   - Unignore `flake.lock` (`!flake.lock` in `.gitignore`).
   - Re-enable `llms.nix` on `g14` with `systemd.services.ollama.wantedBy = lib.mkForce [];` so CUDA inference is available on-demand for `rpi5`'s Open-WebUI with zero idle battery drain.
   - Add declarative `programs.ssh` host aliases (`rpi5`, `rpi5-wan`) and remote `just` deploy recipes.
