# services.mova-local: the add-on as a NixOS service, without a Supervisor.
# The code expects the add-on's fixed paths (/data, /media, /ssl, /share/mova-voices); systemd
# bind-mounts subdirectories of stateDir onto them inside the service's mount namespace.
# options.json is rendered at start into /run/mova-local from `settings` (in the store, never
# secret) and `secretFiles` (passed as systemd credentials, so agenix files can stay root 0400).
{ config, lib, pkgs, ... }:

let
  cfg = config.services.mova-local;
  json = pkgs.formats.json { };
  settingsFile = json.generate "mova-local-settings.json" cfg.settings;
  render = pkgs.callPackage ./render-options.nix { };
  s = name: default: cfg.settings.${name} or default;
  hub = s "hub" false;
in
{
  options.services.mova-local = {
    enable = lib.mkEnableOption "mova-local, the local stand-in for the MOVA robot vacuum cloud";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "The mova-local package.";
    };

    settings = lib.mkOption {
      type = json.type;
      default = { };
      example = { advertise_host = "192.168.1.10"; dns = "on"; mqtt_host = "127.0.0.1"; };
      description = ''
        Add-on options (addon/config.yaml), written to the Nix store as JSON: never put a secret
        here, use secretFiles. Unset options take the add-on's defaults.
      '';
    };

    secretFiles = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      example = { mqtt_password = "/run/agenix/mova-local-mqtt"; };
      description = ''
        Option name -> file whose contents (minus one trailing newline) become that option's
        value at start, e.g. mqtt_password, ha_token, camera_pin, album_iv, tx_device_secret.
        Read through systemd LoadCredential; a missing or empty file stops the service from starting.
      '';
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/mova-local";
      readOnly = true;
      description = ''
        State, from systemd's StateDirectory: data (/data), media (/media),
        ssl (/ssl, read-only) and voices (/share/mova-voices, read-only).
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Open the robot-facing ports from settings: broker_port, upload_http_port, api_port (with
        integration_api), 8883/tcp and 20002/udp (with hub), 80/tcp (hub_gateway on) and
        53/udp (dns on). The web port stays on loopback.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = lib.all (n: builtins.match "[a-z_][a-z0-9_]*" n != null) (lib.attrNames cfg.secretFiles);
      message = "services.mova-local.secretFiles: names must be add-on option names";
    }];

    users.users.mova-local = { isSystemUser = true; group = "mova-local"; };
    users.groups.mova-local = { };

    networking.firewall = lib.mkIf cfg.openFirewall {
      allowedTCPPorts = [ (s "broker_port" 19974) (s "upload_http_port" 19980) ]
        ++ lib.optional (s "integration_api" false) (s "api_port" 13267)
        ++ lib.optional hub 8883
        ++ lib.optional (s "hub_gateway" "off" == "on") 80;
      allowedUDPPorts = lib.optional hub 20002
        ++ lib.optional (s "dns" "off" == "on") 53;
    };

    systemd.services.mova-local = {
      description = "mova-local, local stand-in for the MOVA robot vacuum cloud";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      # No SUPERVISOR_TOKEN and no MOVA_LOCAL_STANDALONE: the setup page trusts only ingress_peers.
      serviceConfig = {
        User = "mova-local";
        Group = "mova-local";
        StateDirectory = [ "mova-local" "mova-local/data" "mova-local/media" "mova-local/ssl" "mova-local/voices" ];
        StateDirectoryMode = "0700";
        RuntimeDirectory = "mova-local";
        RuntimeDirectoryMode = "0700";
        BindPaths = [ "${cfg.stateDir}/data:/data" "${cfg.stateDir}/media:/media" ];
        BindReadOnlyPaths = [ "${cfg.stateDir}/ssl:/ssl" "${cfg.stateDir}/voices:/share/mova-voices" ];
        LoadCredential = lib.mapAttrsToList (name: path: "${name}:${path}") cfg.secretFiles;
        ExecStartPre = "${lib.getExe render} ${settingsFile} /run/mova-local/options.json ${lib.escapeShellArgs (lib.attrNames cfg.secretFiles)}";
        ExecStart = "${lib.getExe cfg.package} /run/mova-local/options.json /data";
        Restart = "always";
        RestartSec = 5;
        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
        PrivateTmp = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        UMask = "0077";
      };
    };
  };
}
