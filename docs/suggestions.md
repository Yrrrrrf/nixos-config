# Homelab & GWA Infrastructure Suggestions (`g14` ↔ `rpi5`)

Actionable follow-ups surfaced while migrating and deploying **OpenHaus** (`openhaus.yrrrrrf.dev`) and **Yessyfy** (`yessyfy.yrrrrrf.dev`) to the single-origin GWA architecture on `rpi5`.

---

## 1. High Priority (Immediate Friction Removal)

### 1.1 Sync `g14` with `products/{openhaus,yessyfy}.json`
- Run `just switch` in `/etc/nixos` on `g14` so `~/.config/homelab/services.json` reflects the migrated `products/openhaus.json` and `products/yessyfy.json` manifests (and `legacy = {};` in [apps.nix](../src/host/rpi5/apps.nix)).
- Verify with `homelab apps`, and optionally clean up the 4 retired Cloudflare DNS CNAMEs (`{openhaus,yessyfy}-{api,vision}.yrrrrrf.dev`).

### 1.2 Bypass TotalPlay ISP Negative DNS Caching on `g14`
- **Problem:** TotalPlay's router DNS (`fe80::1`) caches negative `NXDOMAIN` responses for 15–30 minutes after creating new Cloudflare Tunnel CNAMEs (blocked Brave, Zen, Deno, and `hurl` even after `1.1.1.1` resolved `yessyfy.yrrrrrf.dev`).
- **Fix:** Configure Cloudflare DNS (`1.1.1.1`, `1.0.0.1`, optional DNS-over-TLS) in `g14.nix` via `networking.nameservers` / `services.resolved.settings.Resolve.FallbackDNS` (or `DNS = "1.1.1.1 1.0.0.1"`).

### 1.3 Fix `rpi5` LAN IP Drift & Auto-Fallback in `homelab.nu`
- **Problem:** `rpi5.nix` uses DHCP without a static reservation, so `192.168.100.167` can fail ARP on LAN, requiring manual `--host rpi5-wan` flags on every `homelab` command.
- **Fix:**
  1. Reserve `192.168.100.167` for `rpi5`'s MAC on the router (or configure a static IP / Tailscale).
  2. In [homelab.nu](../src/host/g14/scripts/homelab.nu), add a fast 2-second SSH probe on `rpi5` and automatically fall back to `rpi5-wan` when LAN is unreachable (unless `--host` was explicitly passed).

---

## 2. Production Reliability on `rpi5`

### 2.1 Rootless Podman Quadlets (Reboot Auto-Start)
- **Problem:** `restart: unless-stopped` inside `podman-compose` handles container crashes, but rootless Compose stacks do not reliably start after a full `rpi5` reboot without `systemd` supervision.
- **Fix:** Generate declarative `systemd --user` Quadlet units (`~/.config/containers/systemd/<product>-{db,engine}.container`) for each product in `products/*.json` (`linger = true` is already enabled for `yrrrrrf` in [rpi5.nix](../src/host/rpi5/rpi5.nix#L91)).

### 2.2 Automated Volume Backups & Restore Drills
- Add a `systemd` timer on `rpi5` (or `just server::backup` / `restore`) that snapshots `*-prod-database` and `*-prod-artifacts` volumes via `podman volume export` (with retention pruning) before `just deploy upgrade` or `reset`.
- Verify a full restore onto a disposable volume at least once before onboarding real users.

### 2.3 `homelab check` (One-Command Fleet Health Check)
- Add a `homelab check` subcommand in [homelab.nu](../src/host/g14/scripts/homelab.nu) that reads `~/.config/homelab/services.json` and runs a single `hurl` pass against every registered product:
  - `GET https://<host>/` → `308 → /<first-surface>/`
  - `GET https://<host>/api/health` → `200 {"alive":true}`
  - `GET https://<host>/api/ready` → `200 {"ready":true}`
  - `GET https://<host>/<surface>/` & `/version.json` → `200` for every surface
  - Optional `--resolve <ip>` flag for testing before ISP DNS updates.

---

## 3. Faster Deploys (`g14` → `rpi5`)

### 3.1 Cross-Compile ARM64 Rust Binaries on `g14`
- **Problem:** Native `cargo build --locked --release` on `rpi5` takes ~4m25s per product and uses heavy CPU/RAM on an 8 GB Pi; long foreground SSH builds over Cloudflare Tunnel can also drop on keepalive timeouts.
- **Fix:** Cross-compile `aarch64-unknown-linux-gnu` on `g14` (via `cargo-zigbuild` or Nix `pkgsCross.aarch64-multiplatform`) in ~25 seconds and ship a prebuilt `aarch64` container image (`podman save | ssh rpi5-wan podman load`) or binary to `rpi5`.
- Until cross-compilation is wired up, always run remote `rpi5` builds detached (`nohup ... >/tmp/<app>-deploy.log 2>&1 </dev/null &`) and transfer bundles/secrets *before* `homelab sync` (since `nixos-rebuild switch` restarts `cloudflared-tunnel`).

---

## 4. Product Launch Housekeeping

- **OpenHaus (`openhaus.yrrrrrf.dev`):**
  - Fill in real `OH_SMTP_{HOST,USER,PASSWORD}` in `rpi5:/srv/apps/openhaus/server/.env`.
  - When moving from demo/staging to real production, run `just deploy reset` on `rpi5` to clear the `development` seed dataset and initialize with `seed = "none"`.
- **Yessyfy (`yessyfy.yrrrrrf.dev`):**
  - Deploy the Vision surface (`just deploy-web vision` from `apps/yessyfy`).
  - Replace placeholder `YESSYFY_{OTP,FINANCE,FISCAL}_WEBHOOK` URLs in `rpi5:/srv/apps/yessyfy/server/.env` with real provider endpoints.
