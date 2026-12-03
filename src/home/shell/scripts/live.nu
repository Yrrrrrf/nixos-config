#!/usr/bin/env nu
# live — live diagnostic dashboard for rpi5 (192.168.100.167) + g14 (yrrrrrf.dev)

const RPI5_HOST = "yrrrrrf@192.168.100.167"
const SSH_KEY = "~/.ssh/id_ed25519"
const TUNNEL_UNIT = "cloudflared-tunnel-9d4882e5-7305-49f1-a186-5f4ecc31b99a.service"

const SERVICE_SPEC = [
  [route role port unit];
  ["Tunnel (rpi5)"          "Cloudflare edge"   "127.0.0.1:20241" $TUNNEL_UNIT]
  ["admin.yrrrrrf.dev"      "Cockpit"           "*:9090"          "cockpit.socket"]
  ["git.yrrrrrf.dev"        "Gitea"             "127.0.0.1:3001"  "gitea.service"]
  ["ssh.yrrrrrf.dev"        "SSH daemon"        "*:22"            "sshd.service"]
  ["n8n.yrrrrrf.dev"        "n8n (on-demand)"   "127.0.0.1:5678"  "n8n.service"]
  ["open-webui.yrrrrrf.dev" "Open-WebUI"        "127.0.0.1:7777"  "open-webui.service"]
  ["yrrrrrf.dev / page."    "Landing / docs"    "127.0.0.1:8080"  "-"]
  ["api.yrrrrrf.dev"        "Custom API"        "127.0.0.1:3000"  "-"]
]

def remote-probe-script []: nothing -> string {
  let units = ($SERVICE_SPEC | get unit | where {|u| $u != "-" } | str join " ")
  [
    r#'uptime | awk -F'up |, *[0-9]+ user' '{gsub(/^[ \t]+|[ \t]+$/, "", $2); print "UPTIME|up " $2}' '#
    'echo "LOAD|$(cut -d" " -f1-3 /proc/loadavg)"'
    r#'free -h | awk '/^Mem:/ {print "MEM|" $3 " / " $2 " (avail " $7 ")"}''#
    r#'free -h | awk '/^Swap:/ {print "SWAP|" $3 " / " $2}''#
    r#'df -h / | awk 'NR==2 {print "DISK|" $3 " / " $2 " (" $5 ")"}''#
    'echo "FAILED|$(systemctl --failed --no-legend | wc -l)"'
    ($"for u in ($units); do " + 'st=$(systemctl is-active "$u" 2>/dev/null); echo "UNIT|$u|$st"; done')
    r#'ss -tlnH | awk '{print "PORT|" $4}''#
  ] | str join "\n"
}

def fetch-rpi5-raw [host: string, key: string]: nothing -> record {
  let expanded_key = ($key | path expand)
  let script = (remote-probe-script)
  let res = (
    do {
      $script | ^ssh -i $expanded_key -o BatchMode=yes -o ConnectTimeout=5 $host "bash -s"
    } | complete
  )
  {
    ok: ($res.exit_code == 0)
    stdout: $res.stdout
    stderr: ($res.stderr | str trim)
  }
}

def parse-rpi5 [raw: record]: nothing -> record {
  if not $raw.ok {
    return {
      reachable: false
      error: ($raw.stderr | default "SSH connection failed")
      uptime: "n/a"
      load: "n/a"
      mem: "n/a"
      swap: "n/a"
      disk: "n/a"
      failed: -1
      units: {}
      ports: []
    }
  }

  let rows = ($raw.stdout | lines | where {|l| ($l | str trim) != "" } | each {|l| $l | split row "|" })
  let kv = (
    $rows
    | where {|r| ($r.0 in ["UPTIME" "LOAD" "MEM" "SWAP" "DISK" "FAILED"]) and (($r | length) >= 2) }
    | reduce -f {} {|r, acc| $acc | upsert ($r.0 | str downcase) ($r.1 | str trim) }
  )
  let units = (
    $rows
    | where {|r| $r.0 == "UNIT" and (($r | length) >= 3) }
    | reduce -f {} {|r, acc| $acc | upsert ($r.1 | str trim) ($r.2 | str trim) }
  )
  let ports = (
    $rows
    | where {|r| $r.0 == "PORT" and (($r | length) >= 2) }
    | each {|r| $r.1 | str trim }
  )

  {
    reachable: true
    error: ""
    uptime: ($kv.uptime? | default "n/a")
    load: ($kv.load? | default "n/a")
    mem: ($kv.mem? | default "n/a")
    swap: ($kv.swap? | default "n/a")
    disk: ($kv.disk? | default "n/a")
    failed: (($kv.failed? | default "0") | into int)
    units: $units
    ports: $ports
  }
}

def probe-g14-ollama []: nothing -> record {
  let state_res = (do { ^systemctl is-active ollama.service } | complete)
  let state = ($state_res.stdout | str trim | default "unknown")
  let port_res = (do { ^ss -tlnH } | complete)
  let listening = (
    if $port_res.exit_code == 0 {
      $port_res.stdout | lines | any {|l| $l | str contains ":11434" }
    } else {
      false
    }
  )
  {
    host: "g14"
    route: "LAN Ollama (sm_89)"
    role: "CUDA inference"
    port: "*:11434"
    unit: "ollama.service"
    state: $state
    listening: $listening
  }
}

def port-is-listening [target: string, ports: list<string>]: nothing -> bool {
  let port_num = ($target | split row ":" | last)
  $ports | any {|p| $p | str ends-with $":($port_num)" }
}

def build-service-table [rpi5: record, g14: record]: nothing -> table {
  let rpi_rows = (
    $SERVICE_SPEC | each {|s|
      let state = (
        if not $rpi5.reachable {
          "unreachable"
        } else if $s.unit == "-" {
          "unbound"
        } else {
          $rpi5.units | get -o $s.unit | default "unknown"
        }
      )
      let listening = (
        if $rpi5.reachable {
          port-is-listening $s.port $rpi5.ports
        } else {
          false
        }
      )
      {
        host: "rpi5"
        route: $s.route
        role: $s.role
        port: $s.port
        state: $state
        listening: $listening
      }
    }
  )
  $rpi_rows | append ($g14 | select host route role port state listening)
}

def badge-state [state: string, plain: bool]: nothing -> string {
  if $plain { return $state }
  match $state {
    "active" => $"(ansi green_bold)● active(ansi reset)"
    "inactive" => $"(ansi white_dimmed)○ inactive(ansi reset)"
    "unbound" => $"(ansi yellow)◌ unbound(ansi reset)"
    "unreachable" => $"(ansi red_bold)✖ unreachable(ansi reset)"
    _ => $"(ansi red)▲ ($state)(ansi reset)"
  }
}

def badge-listen [listening: bool, plain: bool]: nothing -> string {
  if $plain { return (if $listening { "yes" } else { "no" }) }
  if $listening { $"(ansi green)yes(ansi reset)" } else { $"(ansi white_dimmed)no(ansi reset)" }
}

def render-dashboard [rpi5: record, rows: table, plain: bool]: nothing -> nothing {
  let has_gum = ((which gum | length) > 0) and (not $plain)

  if $has_gum {
    ^gum style --border rounded --border-foreground 212 --padding "0 2" --margin "0 0 1 0" --bold "yrrrrrf.dev · rpi5 + g14 Live Diagnostics" | print
  } else {
    print "=== yrrrrrf.dev · rpi5 + g14 Live Diagnostics ==="
  }

  if $rpi5.reachable {
    let summary = $"rpi5: ($rpi5.uptime) | load ($rpi5.load) | RAM ($rpi5.mem) | Swap ($rpi5.swap) | Disk ($rpi5.disk) | Failed: ($rpi5.failed)"
    if $has_gum {
      ^gum style --foreground 117 $summary | print
    } else {
      print $summary
    }
  } else {
    let err_msg = $"rpi5 unreachable: ($rpi5.error)"
    if $has_gum {
      ^gum style --foreground 196 --bold $err_msg | print
    } else {
      print $err_msg
    }
  }

  print ""
  let display = (
    $rows | each {|r|
      {
        Host: $r.host
        Route: $r.route
        Service: $r.role
        Port: $r.port
        State: (badge-state $r.state $plain)
        Listening: (badge-listen $r.listening $plain)
      }
    }
  )
  let width = ([110 ((term size).columns? | default 120)] | math max)
  print ($display | table -w $width -i false)
}

# Live diagnostic table for rpi5 (192.168.100.167) and g14
export def main [
  --host: string = $RPI5_HOST  # SSH target for rpi5
  --key: string = $SSH_KEY     # SSH private key path
  --json                       # Output raw JSON instead of styled table
  --plain                      # Disable gum styling and ANSI colors
]: nothing -> any {
  let has_gum = ((which gum | length) > 0) and (not $plain) and (not $json)

  let raw = (
    if $has_gum {
      # Show spinner only to stderr while capturing stdout cleanly
      print -n ""
      fetch-rpi5-raw $host $key
    } else {
      fetch-rpi5-raw $host $key
    }
  )

  let rpi5 = (parse-rpi5 $raw)
  let g14 = (probe-g14-ollama)
  let rows = (build-service-table $rpi5 $g14)

  if $json {
    print ({ rpi5: $rpi5, g14: $g14, services: $rows } | to json)
    return
  }

  render-dashboard $rpi5 $rows $plain
}
