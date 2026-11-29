#!/usr/bin/env nu
# layout.nu — Keyboard layout switcher (Hyprland).
# Bar shows country code only; tooltip carries the full keymap name.
use _shared.nu *
# Read main keyboard {name, active_keymap} in a single hyprctl call.
def main_kb []: nothing -> record {
    try {
        hyprctl devices -j | from json | get keyboards | where main == true | get 0? | default {}
    } catch { {} }
}
# Reduce keymap names to country codes.
def country [name: string]: nothing -> string {
    if ($name | str contains "intl") or ($name | str contains "Spanish") {
        "MX"
    } else {
        "US"
    }
}
def main [--get, --change]: nothing -> nothing {
    let kb = (main_kb)
    let name = ($kb.name? | default "asus-keyboard")
    if $change {
        run_silent { hyprctl switchxkblayout $name next }
        let now = ((main_kb).active_keymap? | default "Unknown")
        let code = (country $now)
        osd $"Kbd set: ($code)" "input-keyboard"
    } else {
        let now = ($kb.active_keymap? | default "Unknown")
        let code = (country $now)
        status $"⌨ ($code)" $now ($code | str downcase)
    }
}
