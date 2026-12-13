# TODO — Next Sync & GWA Publish

Quick checklist for applying the latest changes and publishing GWA apps:

- [ ] **Push latest commits:** `git push`
- [ ] **Switch `g14`:** `just switch` (applies NVIDIA D3cold power management, `auto-optimise-store`, `NIXOS_OZONE_WL=1`, `libsecret`, `hyprland.lua` & `volume.nu` fixes, and `diskfetch`)
- [ ] **Sync `rpi5`:** `homelab sync --test` → verify → `homelab sync` (adds `auto-optimise-store` & `diskfetch` on `rpi5`)
- [ ] **Create Cloudflare DNS CNAMEs:** `homelab dns --apply` (routes `openhaus*` and `yessyfy*`)
- [ ] **Publish GWA SPAs:** `homelab deploy ./apps/main/build` (interactive `gum` picker)
- [ ] **Verify `rpi5` health:** `homelab`
