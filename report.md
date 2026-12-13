# USB-C display diagnostics for the ROG Zephyrus G14

**Date** 2026-12-10  
**Setup** ASUS ROG Zephyrus G14 (2023, GA402XV) connected directly to a Gigabyte M27Q over USB-C.

## Hardware

Both laptop USB-C ports support DisplayPort video. The **left port next to HDMI** supports USB4 at up to 40 Gbps and USB Power Delivery. The **right port** supports USB 3.2 Gen 2 at up to 10 Gbps. Linux identified the port used in the initial test as the left port. [ASUS specifications](https://rog.asus.com/us/laptops/rog-zephyrus/rog-zephyrus-g14-2023-series/spec/) · [ASUS user manual](https://dlcdnets.asus.com/pub/ASUS/GamingNB/GA402NI/0409_E25287_GA402X_N_EM_V3_A.pdf#page=25)

The laptop runs NixOS 26.11 with kernel `7.4.0-rc5` and BIOS `GA402XV.318`. It has a Ryzen 9 7940HS with Radeon 780M graphics, an RTX 4060 Laptop GPU, and a 2560×1600 internal panel at 165 Hz.

## What the logs showed

- USB Power Delivery was online. The monitor's VIA Labs USB 2.0 hub appeared at 20:32:20, followed by a USB Billboard Device (`2109:8883`) at 20:32:21. Both disappeared at 20:32:31.
- Linux reported zero alternate modes for the USB-C partner and showed only the built-in display as connected. The Billboard device and missing external connector point to DisplayPort Alt Mode failing to establish before Hyprland can apply a display rule. The capture does not isolate which component caused the failure. [USB-IF Billboard behavior](https://www.usb.org/sites/default/files/USB%20Type%20C%20Functional%20Test%20Specification%202024%2003%2003.pdf#page=42)
- The fresh capture recorded no replug, so a controlled cable swap and a comparison with the right port are still pending.

The original recording is in `/tmp/claude-1001/s/377195962214/scratchpad/usbc-run1/`. The fresh snapshot is in `/tmp/g14-usbc.cnscpR/`.

## Cable requirements and test

Use a **USB-C to USB-C cable that explicitly lists DisplayPort Alt Mode or video output**. Gigabyte specifies DisplayPort support and 10 Gbps data capability. A short USB-IF-certified USB4 40 Gbps cable with explicit DP Alt Mode support also fits. A wattage marking such as `100W` or `240W` identifies the charging rating. [Gigabyte cable requirements](https://www.gigabyte.com/WebPage/603/index.html) · [VESA DisplayPort FAQ](https://www.displayport.org/faq/) · [USB-IF cable markings](https://www.usb.org/cable_connector)

1. Select **TYPE-C** on the monitor. Try the original cable and then a cable already confirmed to drive a USB-C display. Keep the monitor input and the G14's left port the same for both attempts.
2. If the known-good cable gives a picture and the original consistently fails, the failure follows the original cable.
3. If both cables fail on the left, move the known-good cable to the right port. If it works there, the failure follows the left port. If both ports fail, test the M27Q's TYPE-C input with another device that can output USB-C video.

## NixOS configuration

The generic external-monitor rule and wallpaper hotplug hook are in [src/home/desktop/hyprland.lua](src/home/desktop/hyprland.lua). The G14 system build completed, and Hyprland returned `config ok` for the generated file. At the time of the check, the installed configuration still contained the old fixed HDMI mode. After `just switch` and `hyprctl reload`, Hyprland can use the new rule when Linux detects an external display.

---

# Hyprland review and follow-up suggestions

**Date** 2026-12-12

## Fixed

- `hypridle.conf` used the removed `hyprctl dispatch dpms on/off`; it now uses `hl.dsp.dpms({action=...})`.
- `powermenu.nu` Logout now runs `uwsm stop` instead of `hyprctl dispatch exit`.
- External monitor now owns a single persistent workspace `Z` (SUPER+Z focus toggle, SUPER+SHIFT+Z move window). Scratchpad and workspaces 1–10 stay on the laptop; Waybar stays laptop-only and hides `Z`.
- New per-output wallpaper `wallpaper-external.jpg`, applied on `monitor.added`; the laptop wallpaper is set only on `eDP-1`.

## Suggestions

1. Commit or resolve the leftover staged files (`flake.lock`, `flake.nix`, `rpi5` files, `TODO.md`); test the `nixos-raspberrypi` `develop` switch on `rpi5` first.
2. Test the wallpaper hotplug path (unplug/replug the monitor); also set it on `config.reloaded` as a fallback.
3. Optionally add a minimal Waybar (clock/media) on the external monitor.
4. Verify `hyprlock` covers both outputs after idle.
5. Rotate or animate the external wallpaper with `awww` transitions.
6. Repeat the USB-C cable/port tests above.
7. Add a health check (`hyprctl configerrors` is `ok`, Waybar running) to `tests/health-ui.nu`.
