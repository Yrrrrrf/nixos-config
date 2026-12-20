# Raspberry Pi 5 (`rpi5`) Operations & Reference

**Host:** `rpi5` · `192.168.100.167` · `aarch64-linux` · 8 GB RAM · 1 TB NVMe (`ADATA XPG GAMMIX S70 BLADE`)  
**Role:** 24/7 edge host behind TotalPlay CGNAT via Cloudflare Named Tunnel (`*.yrrrrrf.dev`).  
**NixOS Definition:** [`src/host/rpi5/`](../src/host/rpi5/) (`rpi5.nix`, `apps.nix`, `services.nix`, `disk.nix`, `install-facts.json`).

---

## 1. Domain, Tunnel & Credential Locations

* **Domain:** `yrrrrrf.dev` (Name.com, WHOIS Privacy + Transfer Lock ON, renews Nov 11, 2027).
* **Cloudflare NS:** `dylan.ns.cloudflare.com`, `melina.ns.cloudflare.com`.
* **Named Tunnel:** `rpi5` · UUID `9d4882e5-7305-49f1-a186-5f4ecc31b99a`.
* **Cloudflare Zero Trust Access:** Policy `only-me` (`fer.rezac@outlook.com` OTP) protects `admin`, `git`, `ssh`, `n8n`, and `open-webui`.

| Credential / Key | Host | Path | Perms | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Cloudflare Origin Cert** | `g14` & `rpi5` | `~/.cloudflared/cert.pem` | `0600` | Authorizes `cloudflared tunnel` & DNS commands. Never commit. |
| **SSH Private Key** | `g14` | `~/.ssh/id_ed25519` | `0600` | Key-only SSH to `yrrrrrf@rpi5` and `root@rpi5`. |
| **Tunnel Credentials JSON** | `rpi5` (+ `g14` backup) | `/var/lib/cloudflared/rpi5.json` | `0600` (`root`) | Used by `services.cloudflared` on `rpi5`. Never commit. |

---

## 2. SSH Access (from `g14`)

Configured declaratively via `programs.ssh` in [`src/host/g14/g14.nix`](../src/host/g14/g14.nix):

```nu
ssh rpi5       # Direct home LAN (192.168.100.167)
ssh rpi5-wan   # Remote anywhere via Cloudflare Tunnel (ssh.yrrrrrf.dev)
```

---

## 3. `homelab` CLI Cheat Sheet (on `g14`)

New GWA products use [single-origin manifests](./architecture.md#current-gwa-template).
For `--server`, deploy the extracted server bundle with its shared configuration.
The transfer excludes local credentials, runtime state and dependency directories.

Source: [`src/host/g14/scripts/homelab.nu`](../src/host/g14/scripts/homelab.nu). Reads `~/.config/homelab/services.json`, which Nix generates directly from [`src/host/rpi5/apps.nix`](../src/host/rpi5/apps.nix) (zero drift).

| Command | Purpose |
| :--- | :--- |
| `homelab` | Live dashboard: `rpi5` host card (OS, uptime, RAM, disk, temp, failed units) + **Core Infrastructure** and **GWA Apps** tables. Supports `--host rpi5-wan`, `--json`, `--plain`. |
| `homelab apps` | Lists all registered GWA web surfaces, API endpoints, custom routes, and `/srv/{www,apps}` deploy paths. |
| `homelab deploy <dir> [app] [surface]` | `rsync`s a built SPA directory to `rpi5:/srv/www/<app>-<surface>/` (interactive `gum` picker if omitted). Flags: `--server` (targets `/srv/apps/<app>`), `--dry-run`, `--host`. |
| `homelab sync` | `rsync`s `/etc/nixos` from `g14` → `rpi5` and runs `sudo nixos-rebuild switch --flake path:/etc/nixos#rpi5` (no git push/pull required). Flags: `--test` (safe rollback on reboot), `--build`. |
| `homelab dns [--apply]` | Prints (or runs with `--apply`) `cloudflared tunnel route dns rpi5 <host>` for every registered hostname. |
| `homelab logs [unit]` | Streams `journalctl -u <unit> -f` from `rpi5` (interactive `gum` picker if unit omitted). |

---

## 4. Resource Management & Recovery Notes

* **On-demand heavy services:** `open-webui.service` and `n8n.service` (~0.9 GiB RAM each) have `wantedBy = lib.mkForce []` in [`services.nix`](../src/host/rpi5/services.nix) so idle RAM stays ~1.8 GiB / 7.9 GiB. Start/stop them anytime from Cockpit (`https://admin.yrrrrrf.dev` → Services).
* **Tiered swap:** `zramSwap` (25% RAM, `priority = 100`) takes hot pages first; `/var/lib/swapfile` (8 GiB NVMe, `priority = 10`) prevents OOM during large builds.
* **Cockpit web terminal PATH:** Non-login shells in Cockpit miss NixOS/HM profile dirs, so [`src/profiles/server.nix`](../src/profiles/server.nix) appends `/etc/profiles/per-user/yrrrrrf/bin`, `/run/current-system/sw/bin`, and `/run/wrappers/bin` in `programs.nushell.extraEnv`.
* **Open-WebUI account reset:** Stop `open-webui.service` and move `/var/lib/private/open-webui/data/webui.db` aside.
* **Pre-unification backup:** Original standalone Pi config (and historical `PI5-NIXOS-STATUS-AND-GUIDE.md` / `PI5-CLOUDFLARE-TUNNELS-AND-REMOTE-ACCESS.md`) is preserved at `/etc/nixos.bak-pre-unify` on `rpi5`.
