{inputs, ...}: {
  flake.nixosModules.rpi5-services = {
    pkgs,
    lib,
    ...
  }: let
    rpi5 = inputs.self.lib.rpi5;
  in {
    environment.systemPackages = with pkgs; [
      cloudflared
      gitea
    ];

    # Cloudflare Named Tunnel ("rpi5") -> *.yrrrrrf.dev
    services.cloudflared = {
      enable = true;
      tunnels.${rpi5.tunnelId} = {
        credentialsFile = "/var/lib/cloudflared/rpi5.json";
        default = "http_status:404";
        ingress =
          {
            "${rpi5.domain}" = "http://127.0.0.1:${toString rpi5.caddyPort}";
            "page.${rpi5.domain}" = "http://127.0.0.1:${toString rpi5.caddyPort}";
            "api.${rpi5.domain}" = "http://127.0.0.1:3000";
            "n8n.${rpi5.domain}" = "http://127.0.0.1:5678";
            "open-webui.${rpi5.domain}" = "http://127.0.0.1:7777";
            "git.${rpi5.domain}" = "http://127.0.0.1:3001";
            "admin.${rpi5.domain}" = "http://127.0.0.1:9090";
            "ssh.${rpi5.domain}" = "ssh://127.0.0.1:22";
          }
          // rpi5.appIngress;
      };
    };

    # Local static SPA virtual hosts (127.0.0.1:8080, TLS terminated by Cloudflare).
    services.caddy = {
      enable = true;
      globalConfig = ''
        auto_https off
      '';
      virtualHosts = rpi5.caddyVirtualHosts;
    };

    # Ensure /srv/www/<app>-<surface> and /srv/apps/<app> exist for rsync/deploy.
    systemd.tmpfiles.rules = rpi5.tmpfilesRules;

    # On-demand Open-WebUI pointing to G14 RTX 4060 Ollama over LAN
    # services.open-webui = {
    # enable = true;
    # host = "127.0.0.1";
    # port = 7777;
    # environment = {
    # OLLAMA_BASE_URL = "http://192.168.100.197:11434";
    # WEBUI_URL = "https://open-webui.yrrrrrf.dev";
    # };
    # };

    # On-demand n8n workflow automation (n8n.yrrrrrf.dev -> :5678)
    # services.n8n = {
    # enable = true;
    # environment.WEBHOOK_URL = "https://n8n.yrrrrrf.dev/";
    # };

    # Gitea (git.yrrrrrf.dev -> :3001). Web UI only through the tunnel;
    # git over SSH uses the system sshd (LAN), registration disabled.
    services.gitea = {
      enable = true;
      appName = "yrrrrrf git";
      database.type = "sqlite3";
      settings = {
        server = {
          DOMAIN = "git.yrrrrrf.dev";
          ROOT_URL = "https://git.yrrrrrf.dev/";
          HTTP_ADDR = "127.0.0.1";
          HTTP_PORT = 3001;
          SSH_DOMAIN = "192.168.100.167";
          START_SSH_SERVER = false;
        };
        service.DISABLE_REGISTRATION = true;
      };
    };

    # Cockpit admin panel (admin.yrrrrrf.dev -> :9090), reached only via the
    # tunnel (firewall keeps :9090 closed on the LAN).
    services.cockpit = {
      enable = true;
      port = 9090;
      openFirewall = false;
      allowed-origins = [
        "https://admin.yrrrrrf.dev"
        "wss://admin.yrrrrrf.dev"
      ];
      settings.WebService = {
        AllowUnencrypted = true;
        ProtocolHeader = "X-Forwarded-Proto";
        ForwardedForHeader = "X-Forwarded-For";
      };
    };

    # Heavy services (~0.9 GiB each) do not start at boot or after rebuilds.
    # Start/stop them on demand from Cockpit (admin.yrrrrrf.dev -> Services).
    systemd.services.open-webui.wantedBy = lib.mkForce [];
    systemd.services.n8n.wantedBy = lib.mkForce [];
  };
}
