# Evaluates a minimal NixOS system with the module and checks the unit it produces.
{ nixpkgs, system }:

let
  pkgs = nixpkgs.legacyPackages.${system};
  lib = nixpkgs.lib;
  eval = lib.nixosSystem {
    inherit system;
    modules = [
      ../module.nix
      {
        boot.loader.grub.enable = false;
        fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
        system.stateVersion = "26.05";
        services.mova-local = {
          enable = true;
          openFirewall = true;
          # setup mode: no tls_cert_file / tls_key_file
          settings = { dns = "on"; advertise_host = "192.0.2.10"; };
          secretFiles.mqtt_password = "/run/secret-placeholder";
        };
      }
    ];
  };
  c = eval.config;
  sc = c.systemd.services.mova-local.serviceConfig;
  env = c.systemd.services.mova-local.environment;
  checks = {
    "ExecStart runs the rendered options with /data" = lib.hasSuffix "/run/mova-local/options.json /data" sc.ExecStart;
    "ExecStartPre renders mqtt_password" = lib.hasSuffix "/run/mova-local/options.json mqtt_password" sc.ExecStartPre;
    "data is bound to /data" = builtins.elem "/var/lib/mova-local/data:/data" sc.BindPaths;
    "media is bound to /media" = builtins.elem "/var/lib/mova-local/media:/media" sc.BindPaths;
    "voices are read-only" = builtins.elem "/var/lib/mova-local/voices:/share/mova-voices" sc.BindReadOnlyPaths;
    "credential passed" = sc.LoadCredential == [ "mqtt_password:/run/secret-placeholder" ];
    "dns opens 53/udp" = builtins.elem 53 c.networking.firewall.allowedUDPPorts;
    "robot ports open" = lib.all (p: builtins.elem p c.networking.firewall.allowedTCPPorts) [ 19974 19980 ];
    "integration api closed by default" = !(builtins.elem 13267 c.networking.firewall.allowedTCPPorts);
    "no hub ports by default" = !(builtins.elem 8883 c.networking.firewall.allowedTCPPorts);
    "no Supervisor token" = !(env ? SUPERVISOR_TOKEN);
    "not standalone" = !(env ? MOVA_LOCAL_STANDALONE);
    "settings carry no secret" = !(lib.hasInfix "mqtt_password" (builtins.readFile (builtins.head (lib.filter (lib.hasSuffix "mova-local-settings.json") (lib.splitString " " sc.ExecStartPre)))));
  };
  failed = lib.attrNames (lib.filterAttrs (_: ok: !ok) checks);
in
assert lib.assertMsg (failed == [ ]) "mova-local module: failed: ${lib.concatStringsSep ", " failed}";
pkgs.runCommand "mova-local-module-check" { } ''
  echo ${toString (lib.length (lib.attrNames checks))} module checks passed > $out
''
