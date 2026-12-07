#!/usr/bin/env nu
# diskfetch — fastfetch-styled dynamic disk usage audit with diff tracking

const GIB = 1073741824
const MIB = 1048576
const KIB = 1024

def fmt-size [bytes: int]: nothing -> string {
    let abs_b = ($bytes | math abs)
    if $abs_b >= ($GIB * 1024) {
        $"($bytes / ($GIB * 1024) | math round --precision 2) TiB"
    } else if $abs_b >= ($GIB * 10) {
        $"($bytes / $GIB | math round | into int) GiB"
    } else if $abs_b >= $GIB {
        $"($bytes / $GIB | math round --precision 1) GiB"
    } else if $abs_b >= $MIB {
        $"($bytes / $MIB | math round | into int) MiB"
    } else if $abs_b >= $KIB {
        $"($bytes / $KIB | math round | into int) KiB"
    } else {
        $"($bytes) B"
    }
}

def fmt-short [bytes: int]: nothing -> string {
    let abs_b = ($bytes | math abs)
    if $abs_b >= ($GIB * 10) {
        $"($bytes / $GIB | math round | into int)G"
    } else if $abs_b >= $GIB {
        $"($bytes / $GIB | math round --precision 1)G"
    } else if $abs_b >= $MIB {
        $"($bytes / $MIB | math round | into int)M"
    } else {
        $"($bytes / $KIB | math round | into int)K"
    }
}

def fmt-delta [current: int, prev: any]: nothing -> string {
    if $prev == null {
        return $"(ansi dark_gray)   —   (ansi reset)"
    }
    let diff = ($current - ($prev | into int))
    let abs_d = ($diff | math abs)
    if $abs_d < (100 * $MIB) {
        return $"(ansi dark_gray)   —   (ansi reset)"
    }
    let label = if $diff > 0 { $"+(fmt-short $diff)" } else { $"(fmt-short $diff)" }
    let padded = ($label | fill -a right -w 7)
    if $diff > 0 {
        $"(ansi red)($padded)(ansi reset)"
    } else {
        $"(ansi green)($padded)(ansi reset)"
    }
}

def dua-sizes [paths: list<string>]: nothing -> record {
    let existing = ($paths | uniq | where { |p| ($p | path exists) })
    if ($existing | is-empty) {
        return {}
    }
    let raw = (do -i { ^dua aggregate -f bytes --no-total -x ...$existing } | complete).stdout
    mut out = {}
    for line in ($raw | lines) {
        let trimmed = ($line | str trim)
        if ($trimmed | is-empty) { continue }
        # dua format: "<bytes> b <path>" (may end with "  <N IO Errors>")
        let parsed = ($trimmed | parse --regex '^(?<bytes>\d+)\s+b\s+(?<path>.+?)(?:\s+<\d+\s+IO\s+Errors?>)?$')
        if ($parsed | is-not-empty) {
            let row = ($parsed | first)
            $out = ($out | upsert $row.path ($row.bytes | into int))
        }
    }
    $out
}

def list-children [dir: string]: nothing -> list<string> {
    if not ($dir | path exists) { return [] }
    (do -i { ls -a $dir | where type != symlink | get name } | default [])
}

def top-children-summary [dir: string, limit: int = 3, exclude: list<string> = []]: nothing -> string {
    let kids = (list-children $dir | where { |p| not ($p in $exclude) })
    if ($kids | is-empty) { return "" }
    let sizes = (dua-sizes $kids)
    let top = (
        $sizes
        | transpose path bytes
        | where bytes >= (100 * $MIB)
        | sort-by bytes --reverse
        | first $limit
    )
    if ($top | is-empty) { return "" }
    $top
    | each { |r| $"($r.path | path basename) (fmt-short $r.bytes)" }
    | str join ", "
}

def find-build-dirs [roots: list<string>, pattern: string, prune_parent_names: list<string>]: nothing -> list<string> {
    let valid_roots = ($roots | where { |r| ($r | path exists) })
    if ($valid_roots | is-empty) { return [] }
    let found = (
        do -i { ^fd -HI --type d --prune $pattern ...$valid_roots }
        | complete
        | get stdout
        | lines
        | each { |p| $p | str trim --right --char '/' }
        | where { |p| ($p | is-not-empty) }
    )
    # Filter out matches nested inside another pruned parent (e.g. target inside node_modules or vice versa)
    $found | where { |p|
        let parent = ($p | path dirname)
        let parts = ($parent | path split)
        not ($prune_parent_names | any { |bad| $bad in $parts })
    }
}

def icon-for-sys [path: string, home: string]: nothing -> string {
    let base = ($path | path basename)
    if $path == "/nix" {
        "󱄅"
    } else if $path == "/tmp" {
        "󰪻"
    } else if $path == "/var" {
        "󰒋"
    } else if $base == "Steam" {
        ""
    } else if $base in ["containers", "docker"] {
        "󰡨"
    } else if $base == "Trash" {
        ""
    } else if $base in [".gemini", ".claude", ".codex", ".antigravity-ide"] {
        "󰚩"
    } else if ($path | str starts-with $"($home)/.cache/") {
        "󰃨"
    } else if $base == "JetBrains" {
        ""
    } else {
        "󰉋"
    }
}

def short-label [path: string, home: string]: nothing -> string {
    let base = ($path | path basename)
    if $path == "/nix" {
        "/nix"
    } else if $path == "/tmp" {
        "/tmp"
    } else if $path == "/var" {
        "/var"
    } else if $base == "containers" {
        "Containers"
    } else if ($path | str starts-with $"($home)/Documents/") {
        $"Docs/($base)"
    } else if ($path | str starts-with $"($home)/.cache/") {
        $base
    } else if ($path | str starts-with $"($home)/.local/share/") {
        $base
    } else {
        $base
    }
}

def podman-reclaimable []: nothing -> int {
    if (which podman | is-empty) { return 0 }
    let res = (do -i { ^podman system df --format json } | complete)
    if $res.exit_code != 0 { return 0 }
    let parsed = (try { $res.stdout | from json } catch { [] })
    # podman system df json returns a list of { Type, Reclaimable } or { RawReclaimable }
    mut total = 0
    for row in $parsed {
        let raw = ($row | get -o RawReclaimable)
        if $raw != null {
            $total = $total + ($raw | into int)
        }
    }
    $total
}

def nix-gen-count []: nothing -> int {
    let res = (do -i { glob /nix/var/nix/profiles/system-*-link } | default [])
    ($res | length)
}

# fastfetch-styled dynamic disk usage audit
export def main [
    --min-gb (-m): float = 1.0  # Minimum GiB for individual System & Apps rows
    --no-save                   # Do not update the baseline snapshot
    --reset                     # Reset baseline snapshot (ignore previous diff)
    --no-podman                 # Skip podman reclaimable check
] {
    let home = $env.HOME
    let state_dir = $"($home)/.local/state/diskfetch"
    let state_file = $"($state_dir)/last.json"

    let prev = if (not $reset) and ($state_file | path exists) {
        try { open $state_file } catch { null }
    } else {
        null
    }
    let prev_items = if $prev != null { ($prev | get -o items | default {}) } else { {} }

    # 1. Filesystem overview (df -B1 -T /)
    let df_line = (^df -B1 -T / | lines | skip 1 | first | split row -r '\s+')
    let fs_dev = ($df_line | get 0)
    let fs_type = ($df_line | get 1)
    let fs_total = ($df_line | get 2 | into int)
    let fs_used = ($df_line | get 3 | into int)
    let fs_avail = ($df_line | get 4 | into int)
    let fs_pct = ($df_line | get 5)

    # 2. Discover non-hidden user workspaces for build artifact scanning
    let user_workspaces = (
        ls $home
        | where type == dir
        | get name
        | where { |p| not (($p | path basename) in ["Android", "go"]) }
    )

    # 3. Language ecosystems (toolchains/caches + dynamically discovered build dirs)
    let rust_targets = (find-build-dirs $user_workspaces '^target$' ["target", "node_modules", ".git", "Trash"])
    let node_mods = (find-build-dirs $user_workspaces '^node_modules$' ["node_modules", "target", ".git", "Trash"])
    let py_venvs = (find-build-dirs $user_workspaces '^\.?venv$' ["node_modules", "target", ".venv", "venv", ".git", "Trash"])

    let all_build_dirs = ($rust_targets | append $node_mods | append $py_venvs)

    let eco_defs = [
        {
            key: "lang:rust", name: "Rust", icon: "",
            caches: [$"($home)/.rustup", $"($home)/.cargo"],
            builds: $rust_targets, build_label: "targets"
        },
        {
            key: "lang:js", name: "JS / TS", icon: "",
            caches: [$"($home)/.bun", $"($home)/.npm", $"($home)/.cache/deno", $"($home)/.pnpm-store", $"($home)/.local/share/pnpm", $"($home)/.cache/yarn", $"($home)/.nvm", $"($home)/.fnm"],
            builds: $node_mods, build_label: "node_modules"
        },
        {
            key: "lang:python", name: "Python", icon: "",
            caches: [$"($home)/.cache/uv", $"($home)/.local/share/uv", $"($home)/.cache/pip", $"($home)/.pyenv", $"($home)/.conda", $"($home)/.local/share/virtualenvs"],
            builds: $py_venvs, build_label: ".venv"
        },
        {
            key: "lang:android", name: "Android/JVM", icon: "",
            caches: [$"($home)/Android", $"($home)/.android", $"($home)/.gradle", $"($home)/.m2", $"($home)/.sbt", $"($home)/.java"],
            builds: [], build_label: ""
        },
        {
            key: "lang:go", name: "Go", icon: "",
            caches: [$"($home)/go", $"($home)/.cache/go-build"],
            builds: [], build_label: ""
        },
        {
            key: "lang:dotnet", name: ".NET", icon: "󰪮",
            caches: [$"($home)/.nuget", $"($home)/.dotnet", $"($home)/.local/share/NuGet"],
            builds: [], build_label: ""
        },
        {
            key: "lang:native", name: "C/C++/Zig", icon: "",
            caches: [$"($home)/.cache/zig", $"($home)/.cache/ccache", $"($home)/.conan2"],
            builds: [], build_label: ""
        }
    ]

    let claimed_cache_paths = ($eco_defs | each { |e| $e.caches } | flatten | uniq)

    # Measure all language caches + build dirs in a single parallel dua call
    let lang_sizes = (dua-sizes ($claimed_cache_paths | append $all_build_dirs))

    # Build ecosystem rows
    mut eco_rows = []
    mut lang_total = 0
    mut rust_targets_total = 0
    mut pkg_caches_total = 0

    for eco in $eco_defs {
        mut cache_parts = []
        mut cache_sum = 0
        for c in $eco.caches {
            let b = ($lang_sizes | get -o $c | default 0)
            if $b > 0 {
                $cache_sum = $cache_sum + $b
                if $b >= (100 * $MIB) {
                    $cache_parts = ($cache_parts | append { name: ($c | path basename), bytes: $b })
                }
            }
        }
        $pkg_caches_total = $pkg_caches_total + $cache_sum

        mut build_sum = 0
        mut build_items = []
        for bd in $eco.builds {
            let b = ($lang_sizes | get -o $bd | default 0)
            if $b > 0 {
                $build_sum = $build_sum + $b
                $build_items = ($build_items | append { path: $bd, proj: ($bd | path dirname | path basename), bytes: $b })
            }
        }
        if $eco.key == "lang:rust" {
            $rust_targets_total = $build_sum
        }

        let total = ($cache_sum + $build_sum)
        if $total >= (100 * $MIB) {
            $lang_total = $lang_total + $total
            mut desc_parts = []
            if $build_sum >= (100 * $MIB) {
                let top_b = ($build_items | sort-by bytes --reverse | first 2 | where bytes >= (500 * $MIB))
                let detail = if ($top_b | is-not-empty) {
                    let s = ($top_b | each { |x| $"($x.proj) (fmt-short $x.bytes)" } | str join ", ")
                    $" \(($s)\)"
                } else {
                    $" \(($build_items | length) dirs\)"
                }
                $desc_parts = ($desc_parts | append $"($eco.build_label) (fmt-short $build_sum)($detail)")
            }
            for cp in ($cache_parts | sort-by bytes --reverse) {
                $desc_parts = ($desc_parts | append $"($cp.name) (fmt-short $cp.bytes)")
            }
            $eco_rows = ($eco_rows | append {
                key: $eco.key,
                icon: $eco.icon,
                name: $eco.name,
                bytes: $total,
                desc: ($desc_parts | str join ", ")
            })
        }
    }
    $eco_rows = ($eco_rows | sort-by bytes --reverse)

    # 4. System & Apps dynamic discovery (excluding claimed language caches & subtracting build dirs)
    let root_skip = ["/home", "/proc", "/dev", "/sys", "/run", "/boot", "/lost+found"]
    let root_entries = (
        ls /
        | where type == dir
        | get name
        | where { |p| not ($p in $root_skip) }
    )

    let umbrellas = [$"($home)/.local", $"($home)/.local/share", $"($home)/.cache", $"($home)/Documents"]
    let home_entries = (
        list-children $home
        | where { |p| not ($p in $claimed_cache_paths) and not ($p in $umbrellas) }
    )
    let local_entries = (
        list-children $"($home)/.local"
        | where { |p| $p != $"($home)/.local/share" and not ($p in $claimed_cache_paths) }
    )
    let share_entries = (
        list-children $"($home)/.local/share"
        | where { |p| not ($p in $claimed_cache_paths) }
    )
    let cache_entries = (
        list-children $"($home)/.cache"
        | where { |p| not ($p in $claimed_cache_paths) }
    )
    let docs_entries = (
        list-children $"($home)/Documents"
        | where { |p| not ($p in $claimed_cache_paths) }
    )

    let sys_candidates = (
        $root_entries
        | append $home_entries
        | append $local_entries
        | append $share_entries
        | append $cache_entries
        | append $docs_entries
    )
    let sys_sizes = (dua-sizes $sys_candidates)

    let min_bytes = (($min_gb * $GIB) | math round | into int)
    mut sys_major = []
    mut sys_other_sum = 0
    mut sys_other_top = []
    mut sys_total = 0

    for row in ($sys_sizes | transpose path bytes) {
        let p = $row.path
        mut adj = $row.bytes
        mut subtracted = 0
        # Subtract any discovered build dirs living under this path so we never double-count
        for bd in $all_build_dirs {
            if ($bd | str starts-with $"($p)/") {
                let b = ($lang_sizes | get -o $bd | default 0)
                $subtracted = $subtracted + $b
            }
        }
        $adj = ([0, ($adj - $subtracted)] | math max)
        if $adj <= 0 { continue }

        $sys_total = $sys_total + $adj
        if $adj >= $min_bytes {
            $sys_major = ($sys_major | append {
                key: $"sys:($p)",
                path: $p,
                icon: (icon-for-sys $p $home),
                label: (short-label $p $home),
                bytes: $adj,
                subtracted: $subtracted
            })
        } else if $adj >= (200 * $MIB) {
            $sys_other_sum = $sys_other_sum + $adj
            $sys_other_top = ($sys_other_top | append { label: (short-label $p $home), bytes: $adj })
        } else {
            $sys_other_sum = $sys_other_sum + $adj
        }
    }
    $sys_major = ($sys_major | sort-by bytes --reverse)

    # Keep top 10 major rows; fold any overflow into Other
    let display_limit = 10
    if ($sys_major | length) > $display_limit {
        let overflow = ($sys_major | skip $display_limit)
        for ov in $overflow {
            $sys_other_sum = $sys_other_sum + $ov.bytes
            $sys_other_top = ($sys_other_top | append { label: $ov.label, bytes: $ov.bytes })
        }
        $sys_major = ($sys_major | first $display_limit)
    }

    # Enrich each major System & Apps row with a concise detail string
    let containers_reclaim = if $no_podman { 0 } else { podman-reclaimable }
    let trash_path = $"($home)/.local/share/Trash"
    let trash_bytes = ($sys_sizes | get -o $trash_path | default 0)
    let tmp_bytes = ($sys_sizes | get -o "/tmp" | default 0)

    mut sys_display = []
    for item in $sys_major {
        let detail = if $item.path == "/nix" {
            let gens = (nix-gen-count)
            $"store \(($gens) system gens\)"
        } else if ($item.path | path basename) == "containers" {
            if $containers_reclaim > (100 * $MIB) {
                $"podman/docker \(~(fmt-short $containers_reclaim) reclaimable\)"
            } else {
                "podman/docker storage"
            }
        } else if $item.path == $trash_path {
            let trash_kids = (list-children $"($trash_path)/files")
            let tk_sizes = (dua-sizes $trash_kids)
            let big = ($tk_sizes | transpose path bytes | where bytes >= $GIB | sort-by bytes --reverse)
            if ($big | is-not-empty) {
                let top_s = ($big | first 2 | each { |x| $"($x.path | path basename) (fmt-short $x.bytes)" } | str join ", ")
                $"($big | length) items ≥1G \(($top_s)\)"
            } else {
                "0 items ≥1G"
            }
        } else {
            let sub = (top-children-summary $item.path 3)
            if $item.subtracted > (100 * $MIB) {
                let tag = $"excl. (fmt-short $item.subtracted) build dirs"
                if ($sub | is-not-empty) { $"($sub) \(($tag)\)" } else { $tag }
            } else if ($sub | is-not-empty) {
                $sub
            } else {
                ($item.path | str replace $home "~")
            }
        }
        $sys_display = ($sys_display | append ($item | insert detail $detail))
    }

    # 5. Reclaimable summary
    mut reclaim_rows = []
    if $rust_targets_total >= (500 * $MIB) {
        $reclaim_rows = ($reclaim_rows | append { icon: "", label: "Rust targets", bytes: $rust_targets_total })
    }
    if $containers_reclaim >= (500 * $MIB) {
        $reclaim_rows = ($reclaim_rows | append { icon: "󰡨", label: "Containers", bytes: $containers_reclaim })
    }
    if $trash_bytes >= (500 * $MIB) {
        $reclaim_rows = ($reclaim_rows | append { icon: "", label: "Trash", bytes: $trash_bytes })
    }
    if $tmp_bytes >= (500 * $MIB) {
        $reclaim_rows = ($reclaim_rows | append { icon: "󰪻", label: "/tmp", bytes: $tmp_bytes })
    }
    $reclaim_rows = ($reclaim_rows | sort-by bytes --reverse)
    let reclaim_total = if ($reclaim_rows | is-empty) { 0 } else { ($reclaim_rows | get bytes | math sum) }

    # 6. Render fastfetch-styled output
    let misc_bytes = ([0, ($fs_used - $sys_total - $lang_total)] | math max)
    let sys_pct = if $fs_used > 0 { (($sys_total * 100 / $fs_used) | math round) } else { 0 }
    let lang_pct = if $fs_used > 0 { (($lang_total * 100 / $fs_used) | math round) } else { 0 }
    let misc_pct = ([0, (100 - $sys_pct - $lang_pct)] | math max)

    let g = (ansi green)
    let b = (ansi blue)
    let y = (ansi yellow)
    let c = (ansi cyan)
    let d = (ansi dark_gray)
    let r = (ansi reset)

    print ""
    print $"($g)󰋊 Disk($r): (fmt-size $fs_used) / (fmt-size $fs_total) \(($fs_pct)\) - ($fs_type) ($d)· ($fs_dev) · (fmt-size $fs_avail) free($r)"
    if $prev != null {
        let total_diff = ($fs_used - ($prev.total_used | into int))
        let diff_str = if ($total_diff | math abs) < (100 * $MIB) {
            $"($d)no change($r)"
        } else if $total_diff > 0 {
            $"(ansi red)+(fmt-size $total_diff)($r)"
        } else {
            $"($g)(fmt-size $total_diff)($r)"
        }
        print $"($g)│ ├󰃰($r): vs last run \(($prev.timestamp)\): ($diff_str)"
    } else {
        print $"($g)│ ├󰃰($r): ($d)baseline saved — run again later to see diffs($r)"
    }
    print $"($g)└ └󰓅($r): System ~(fmt-size $sys_total) \(($sys_pct)%\) ($d)·($r) Languages ~(fmt-size $lang_total) \(($lang_pct)%\) ($d)·($r) Misc ~(fmt-size $misc_bytes) \(($misc_pct)%\)"

    # System & Apps section
    print ""
    print $"($b) System & Apps($r): ~(fmt-size $sys_total)"
    let has_other = ($sys_other_sum >= (200 * $MIB))
    let total_sys_lines = (($sys_display | length) + (if $has_other { 1 } else { 0 }))
    mut idx = 0
    for item in $sys_display {
        $idx = $idx + 1
        let branch = if $idx == $total_sys_lines { "└ └" } else { "│ ├" }
        let lbl = ($item.label | fill -a left -w 13)
        let sz = (fmt-size $item.bytes | fill -a right -w 8)
        let dl = (fmt-delta $item.bytes ($prev_items | get -o $item.key))
        print $"($b)($branch)($item.icon) ($lbl)($r) ($sz)  ($d)\(($r)($dl)($d)\)($r)  ($d)($item.detail)($r)"
    }
    if $has_other {
        let other_top_str = (
            $sys_other_top
            | sort-by bytes --reverse
            | first 4
            | each { |x| $"($x.label) (fmt-short $x.bytes)" }
            | str join ", "
        )
        let lbl = ("Other" | fill -a left -w 13)
        let sz = ($"~(fmt-short $sys_other_sum)" | fill -a right -w 8)
        let dl = (fmt-delta $sys_other_sum ($prev_items | get -o "sys:other"))
        print $"($b)└ └󰇘 ($lbl)($r) ($sz)  ($d)\(($r)($dl)($d)\)($r)  ($d)($other_top_str)($r)"
    }

    # Languages & Caches section
    print ""
    print $"($y)󰅩 Languages & Caches($r): ~(fmt-size $lang_total)"
    let total_eco_lines = ($eco_rows | length)
    mut eidx = 0
    for eco in $eco_rows {
        $eidx = $eidx + 1
        let branch = if $eidx == $total_eco_lines { "└ └" } else { "│ ├" }
        let lbl = ($eco.name | fill -a left -w 13)
        let sz = (fmt-size $eco.bytes | fill -a right -w 8)
        let dl = (fmt-delta $eco.bytes ($prev_items | get -o $eco.key))
        print $"($y)($branch)($eco.icon) ($lbl)($r) ($sz)  ($d)\(($r)($dl)($d)\)($r)  ($d)($eco.desc)($r)"
    }

    # Reclaimable section
    if ($reclaim_rows | is-not-empty) {
        print ""
        print $"($c)󰃢 Reclaimable($r): ~(fmt-size $reclaim_total)"
        let total_rec = ($reclaim_rows | length)
        mut ridx = 0
        for rec in $reclaim_rows {
            $ridx = $ridx + 1
            let branch = if $ridx == $total_rec { "└ └" } else { "│ ├" }
            let lbl = ($rec.label | fill -a left -w 13)
            let sz = (fmt-size $rec.bytes | fill -a right -w 8)
            print $"($c)($branch)($rec.icon) ($lbl)($r) ($sz)"
        }
    }
    print ""

    # 7. Save baseline snapshot
    if not $no_save {
        mkdir $state_dir
        mut snap_items = {}
        for item in $sys_display {
            $snap_items = ($snap_items | upsert $item.key $item.bytes)
        }
        if $has_other {
            $snap_items = ($snap_items | upsert "sys:other" $sys_other_sum)
        }
        for eco in $eco_rows {
            $snap_items = ($snap_items | upsert $eco.key $eco.bytes)
        }
        {
            timestamp: (date now | format date "%Y-%m-%d %H:%M"),
            total_used: $fs_used,
            items: $snap_items
        } | to json | save --force $state_file
    }
}
