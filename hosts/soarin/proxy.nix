# HTTPS for services on soarin: one *.soarin.niax.uk cert (DNS-01 via Route53, see
# modules/nixos/acme-route53.nix) served by traefik.
{ config, ... }:

let
  domain = "soarin.niax.uk";
  certName = domain;
  certDir = config.security.acme.certs.${certName}.directory;
  certFiles = {
    certFile = "${certDir}/fullchain.pem";
    keyFile = "${certDir}/key.pem";
  };

  # name -> backend URL; served at https://<name>.soarin.niax.uk
  services = {
    grafana = "http://127.0.0.1:${toString config.services.grafana.settings.server.http_port}";
  };
in
{
  niax.acmeRoute53 = {
    enable = true;
    hostedZoneId = "Z07942971CJQC1YHKD690";
  };

  security.acme.certs.${certName} = {
    domain = "*.${domain}";
    group = config.services.traefik.group;
    reloadServices = [ "traefik.service" ];
  };

  services.traefik = {
    enable = true;
    staticConfigOptions = {
      entryPoints = {
        web = {
          address = ":80";
          http.redirections.entryPoint = {
            to = "websecure";
            scheme = "https";
          };
        };
        websecure.address = ":443";
      };
    };
    dynamicConfigOptions = {
      tls.stores.default.defaultCertificate = certFiles;
      tls.certificates = [ certFiles ];
      http.routers = builtins.mapAttrs (name: _: {
        rule = "Host(`${name}.${domain}`)";
        entryPoints = [ "websecure" ];
        service = name;
        tls = { };
      }) services;
      http.services = builtins.mapAttrs (_: url: {
        loadBalancer.servers = [ { inherit url; } ];
      }) services;
    };
  };

  # Same ordering NixOS uses for nginx: start on the self-signed placeholder, then
  # reloadServices restarts traefik once the real cert is issued or renewed.
  systemd.services.traefik = {
    wants = [ "acme-${certName}.service" ];
    after = [ "acme-${certName}.service" ];
    before = [ "acme-order-renew-${certName}.service" ];
  };

  services.grafana.settings.server = {
    domain = "grafana.${domain}";
    root_url = "https://grafana.${domain}/";
  };

  networking.firewall.interfaces.enp87s0.allowedTCPPorts = [
    80
    443
  ];
}
