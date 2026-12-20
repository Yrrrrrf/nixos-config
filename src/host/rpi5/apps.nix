# src/host/rpi5/apps.nix — Single source of truth for rpi5 infra & GWA apps.
#
# Add products/<name>.json from the template’s `just pi-manifest`. From that record,
# Nix automatically generates:
#   - services.cloudflared ingress rules (HTTPS + WSS /ws)
#   - services.caddy SPA virtual hosts on 127.0.0.1:8080
#   - systemd.tmpfiles.rules for /srv/www/<app>-<surface> & /srv/apps/<app>
#   - ~/.config/homelab/services.json on g14 (consumed by `homelab`)
#
# Legacy per-app overrides (only needed when breaking convention):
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

  # New single-origin products come from "just pi-manifest". Keep existing
  # host-per-surface products working until each one is explicitly migrated.
  productsDir = ./products;
  files =
    if builtins.pathExists productsDir
    then builtins.readDir productsDir
    else {};
  products = builtins.listToAttrs (map (file: let
    spec = builtins.fromJSON (builtins.readFile (productsDir + "/${file}"));
    label = s: builtins.match "[a-z]([a-z0-9-]*[a-z0-9])?" s != null;
  in
    assert lib.assertMsg (file
      == "${spec.name}.json"
      && label spec.name
      && spec.host == "${spec.name}.${domain}"
      && spec.apiPrefix == "/api"
      && spec.surfaces != []
      && lib.all label spec.surfaces
      && lib.allUnique spec.surfaces
      && !(builtins.elem "api" spec.surfaces))
    "Invalid GWA product ${file}";
      lib.nameValuePair spec.name spec)
  (builtins.filter (f: files.${f} == "regular" && lib.hasSuffix ".json" f) (builtins.attrNames files)));
  legacy = {};

  apps = assert lib.assertMsg (lib.intersectLists (builtins.attrNames legacy) (builtins.attrNames products) == [])
  "Remove the old app entry when migrating a product";
    legacy // products;

  surfaceHost = name: spec: surface:
    (spec.surfaceHosts or {
      }).${
      surface
    }
    or (
      if surface == "main"
      then "${name}.${domain}"
      else "${name}-${surface}.${domain}"
    );

  expandApp = name: spec: let
    surfaces = spec.surfaces or ["main"];
    apiPrefix = spec.apiPrefix or "";
    apiHost = spec.host or (spec.apiHost or "${name}-api.${domain}");
    extraRoutes = spec.extraRoutes or {};
  in {
    inherit name apiHost apiPrefix extraRoutes;
    grpcPort = spec.grpcPort or null;
    httpPort = spec.httpPort;
    dbPort = spec.dbPort or null;
    surfaces =
      map (s: {
        name = s;
        host = spec.host or (surfaceHost name spec s);
        path =
          if apiPrefix == ""
          then ""
          else "/${s}/";
        wwwDir = "/srv/www/${name}-${s}";
      })
      surfaces;
    appDir = "/srv/apps/${name}";
  };

  expanded = lib.mapAttrsToList expandApp apps;
  ports =
    [caddyPort 22 3000 3001 5678 7777 9090 20241]
    ++ lib.concatMap
    (a: lib.filter (p: p != null) ([a.httpPort a.dbPort a.grpcPort] ++ builtins.attrValues a.extraRoutes))
    expanded;
  hosts = a:
    [a.apiHost]
    ++ builtins.attrNames a.extraRoutes
    ++ lib.optionals (a.apiPrefix == "") (map (s: s.host) a.surfaces);
  expandedApps = assert lib.assertMsg (lib.allUnique (lib.concatMap (a: map (s: s.wwwDir) a.surfaces) expanded))
  "GWA static deployment directory conflict";
  assert lib.assertMsg (lib.allUnique ports && lib.all (p: builtins.isInt p && p > 0 && p <= 65535) ports)
  "GWA loopback port conflict or invalid port";
  assert lib.assertMsg (lib.allUnique (["api.${domain}"] ++ dnsHostnames)) "GWA hostname conflict"; expanded;

  mkProductVhost = app: ''
    bind 127.0.0.1
    encode gzip
    redir / ${(builtins.head app.surfaces).path} 308
    @backend path ${app.apiPrefix} ${app.apiPrefix}/*
    handle @backend {
      uri strip_prefix ${app.apiPrefix}
      reverse_proxy 127.0.0.1:${toString app.httpPort}
    }
    ${lib.concatMapStringsSep "\n" (s: ''
        redir /${s.name} ${s.path} 308
        handle_path ${s.path}* {
          root * ${s.wwwDir}
          @navigation {
            not path /assets/* /_app/* /version.json
            header Accept *text/html*
            not file {path}
          }
          rewrite @navigation /index.html
          file_server
        }
      '')
      app.surfaces}
    handle {
      respond 404
    }
  '';

  mkSpaVhost = rootDir: ''
    bind 127.0.0.1
    root * ${rootDir}
    encode gzip
    try_files {path} /index.html
    file_server
  '';

  appIngress = lib.foldl' (acc: app:
    acc
    // (
      if app.apiPrefix != ""
      then
        {
          ${app.apiHost} = "http://127.0.0.1:${toString caddyPort}";
        }
        // (lib.mapAttrs (_: port: "http://127.0.0.1:${toString port}") app.extraRoutes)
      else
        {
          ${app.apiHost} = "http://127.0.0.1:${toString app.httpPort}";
        }
        // (lib.mapAttrs (_: port: "http://127.0.0.1:${toString port}") app.extraRoutes)
        // builtins.listToAttrs (map (s: {
            name = s.host;
            value = "http://127.0.0.1:${toString caddyPort}";
          })
          app.surfaces)
    )) {}
  expandedApps;

  appVhosts = lib.foldl' (acc: app:
    acc
    // (
      if app.apiPrefix != ""
      then {
        "http://${app.apiHost}:${toString caddyPort}".extraConfig = mkProductVhost app;
      }
      else
        builtins.listToAttrs (map (s: {
            name = "http://${s.host}:${toString caddyPort}";
            value.extraConfig = mkSpaVhost s.wwwDir;
          })
          app.surfaces)
    )) {}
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
        route = app.apiHost + app.apiPrefix;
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
    })
    app.extraRoutes)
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
    ++ lib.concatMap hosts expanded;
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
