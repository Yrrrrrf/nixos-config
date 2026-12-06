# src/host/rpi5/apps.nix — Single source of truth for rpi5 infra & GWA apps.
#
# Adding a new GWA app is 1-3 lines in `apps` below. From that single record,
# Nix automatically generates:
#   - services.cloudflared ingress rules (HTTPS + WSS /ws)
#   - services.caddy SPA virtual hosts on 127.0.0.1:8080
#   - systemd.tmpfiles.rules for /srv/www/<app>-<surface> & /srv/apps/<app>
#   - ~/.config/homelab/services.json on g14 (consumed by `homelab`)
#
# Optional per-app overrides (only needed when breaking convention):
#   apiHost      = "custom-api.yrrrrrf.dev";        # default: <app>-api.<domain>
#   surfaceHosts = { main = "custom.yrrrrrf.dev"; }; # default: <app>.<domain> / <app>-<surface>.<domain>
#   surfaces     = [];                              # API-only app (no static SPA)
#   extraRoutes  = { "docs.yrrrrrf.dev" = 8390; };  # extra custom-port Cloudflare routes
{lib, ...}: let
  domain = "yrrrrrf.dev";
  tunnelName = "rpi5";
  tunnelId = "9d4882e5-7305-49f1-a186-5f4ecc31b99a";
  lanIp = "192.168.100.167";
  caddyPort = 8080;

  apps = {
    openhaus = {
      httpPort = 8180;
      dbPort = 8100;
      surfaces = ["main" "vision"];
    };
    yessyfy = {
      httpPort = 8280;
      dbPort = 8200;
      surfaces = ["main" "vision"];
    };
  };

  surfaceHost = name: spec: surface:
    (spec.surfaceHosts or {}).${surface}
    or (
      if surface == "main"
      then "${name}.${domain}"
      else "${name}-${surface}.${domain}"
    );

  expandApp = name: spec: let
    surfaces = spec.surfaces or ["main"];
    apiHost = spec.apiHost or "${name}-api.${domain}";
    extraRoutes = spec.extraRoutes or {};
  in {
    inherit name apiHost extraRoutes;
    httpPort = spec.httpPort;
    dbPort = spec.dbPort or null;
    surfaces = map (s: {
      name = s;
      host = surfaceHost name spec s;
      wwwDir = "/srv/www/${name}-${s}";
    }) surfaces;
    appDir = "/srv/apps/${name}";
  };

  expandedApps = lib.mapAttrsToList expandApp apps;

  mkSpaVhost = rootDir: ''
    bind 127.0.0.1
    root * ${rootDir}
    encode gzip
    try_files {path} /index.html
    file_server
  '';

  appIngress = lib.foldl' (acc: app:
    acc
    // {
      ${app.apiHost} = "http://127.0.0.1:${toString app.httpPort}";
    }
    // (lib.mapAttrs (_: port: "http://127.0.0.1:${toString port}") app.extraRoutes)
    // builtins.listToAttrs (map (s: {
        name = s.host;
        value = "http://127.0.0.1:${toString caddyPort}";
      })
      app.surfaces)) {}
  expandedApps;

  appVhosts = lib.foldl' (acc: app:
    acc
    // builtins.listToAttrs (map (s: {
        name = "http://${s.host}:${toString caddyPort}";
        value.extraConfig = mkSpaVhost s.wwwDir;
      })
      app.surfaces)) {}
  expandedApps;

  landingVhosts = {
    "http://${domain}:${toString caddyPort}".extraConfig = mkSpaVhost "/srv/www/landing";
    "http://page.${domain}:${toString caddyPort}".extraConfig = mkSpaVhost "/srv/www/landing";
  };

  tmpfilesRules =
    [
      "d /srv 0755 root root -"
      "d /srv/apps 0755 yrrrrrf users -"
      "d /srv/www 0755 yrrrrrf users -"
      "d /srv/www/landing 0755 yrrrrrf users -"
    ]
    ++ lib.concatMap (app:
      ["d ${app.appDir} 0755 yrrrrrf users -"]
      ++ map (s: "d ${s.wwwDir} 0755 yrrrrrf users -") app.surfaces)
    expandedApps;

  infraServices = [
    {
      group = "core";
      route = "Tunnel (${tunnelName})";
      role = "Cloudflare edge";
      port = "127.0.0.1:20241";
      unit = "cloudflared-tunnel-${tunnelId}.service";
    }
    {
      group = "core";
      route = "Caddy (SPAs)";
      role = "Static web vhosts";
      port = "127.0.0.1:${toString caddyPort}";
      unit = "caddy.service";
    }
    {
      group = "core";
      route = "admin.${domain}";
      role = "Cockpit";
      port = "*:9090";
      unit = "cockpit.socket";
    }
    {
      group = "core";
      route = "git.${domain}";
      role = "Gitea";
      port = "127.0.0.1:3001";
      unit = "gitea.service";
    }
    {
      group = "core";
      route = "ssh.${domain}";
      role = "SSH daemon";
      port = "*:22";
      unit = "sshd.service";
    }
    {
      group = "services";
      route = "n8n.${domain}";
      role = "n8n (on-demand)";
      port = "127.0.0.1:5678";
      unit = "n8n.service";
    }
    {
      group = "services";
      route = "open-webui.${domain}";
      role = "Open-WebUI (on-demand)";
      port = "127.0.0.1:7777";
      unit = "open-webui.service";
    }
  ];

  appServices = lib.concatMap (app:
    [
      {
        group = "apps";
        route = app.apiHost;
        role = "GWA API (${app.name})";
        port = "127.0.0.1:${toString app.httpPort}";
        unit = "-";
      }
    ]
    ++ lib.mapAttrsToList (host: port: {
      group = "apps";
      route = host;
      role = "Custom (${app.name})";
      port = "127.0.0.1:${toString port}";
      unit = "-";
    }) app.extraRoutes)
  expandedApps;

  dnsHostnames =
    [
      domain
      "page.${domain}"
      "admin.${domain}"
      "git.${domain}"
      "ssh.${domain}"
      "n8n.${domain}"
      "open-webui.${domain}"
    ]
    ++ lib.concatMap (app: [app.apiHost] ++ (builtins.attrNames app.extraRoutes) ++ map (s: s.host) app.surfaces) expandedApps;
in {
  options.flake.lib.rpi5 = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = {};
  };

  config.flake.lib.rpi5 = {
    inherit
      domain
      tunnelName
      tunnelId
      lanIp
      caddyPort
      apps
      expandedApps
      appIngress
      tmpfilesRules
      dnsHostnames
      ;
    caddyVirtualHosts = landingVhosts // appVhosts;
    manifest = {
      inherit domain tunnelName tunnelId lanIp caddyPort;
      services = infraServices ++ appServices;
      apps = expandedApps;
      dns = dnsHostnames;
    };
  };
}
