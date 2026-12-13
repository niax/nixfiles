# ACME (Let's Encrypt) DNS-01 validation through Route53, using the host's Roles Anywhere
# credentials (modules/nixos/rolesanywhere.nix); no AWS secrets on disk.
#
# Every security.acme cert on the host uses Route53 by default, and the host's role is
# granted exactly the _acme-challenge TXT records those certs need in `hostedZoneId`.
# After adding or changing certs: nix run .#rolesanywhere, then deploy the host.
{
  pkgs,
  lib,
  config,
  ...
}:

let
  cfg = config.niax.acmeRoute53;
  zoneArn = "arn:aws:route53:::hostedzone/${cfg.hostedZoneId}";

  # *.a.example.com and a.example.com both validate at _acme-challenge.a.example.com.
  challengeName = domain: "_acme-challenge." + lib.toLower (lib.removePrefix "*." domain);
  challengeNames = lib.unique (
    lib.concatMap (c: map challengeName ([ c.domain ] ++ c.extraDomainNames)) (
      lib.attrValues config.security.acme.certs
    )
  );

  awsConfig = pkgs.writeText "acme-aws-config" ''
    [default]
    credential_process = ${config.niax.rolesanywhere.credentialProcess}
  '';

  legoEnv = pkgs.writeText "acme-route53.env" ''
    AWS_CONFIG_FILE=${awsConfig}
    AWS_REGION=us-east-1
    AWS_HOSTED_ZONE_ID=${cfg.hostedZoneId}
  '';
in
{
  imports = [ ./rolesanywhere.nix ];

  options.niax.acmeRoute53 = {
    enable = lib.mkEnableOption "ACME DNS-01 validation through Route53 with Roles Anywhere credentials";

    hostedZoneId = lib.mkOption {
      type = lib.types.strMatching "Z[A-Z0-9]+";
      description = "Route53 hosted zone containing every name this host gets certificates for.";
    };
  };

  config = lib.mkIf cfg.enable {
    security.acme = {
      acceptTerms = true;
      defaults = {
        dnsProvider = "route53";
        environmentFile = legoEnv;
      };
    };

    # The AWS SDK runs credential_process via `sh -c`, which the ACME units' PATH lacks.
    systemd.services = lib.mapAttrs' (
      cert: _: lib.nameValuePair "acme-order-renew-${cert}" { path = [ pkgs.bash ]; }
    ) config.security.acme.certs;

    niax.rolesanywhere = {
      enable = true;
      users = [ "acme" ];
      policyStatements = [
        {
          Effect = "Allow";
          Action = [ "route53:ChangeResourceRecordSets" ];
          Resource = zoneArn;
          Condition."ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = challengeNames;
            "route53:ChangeResourceRecordSetsRecordTypes" = [ "TXT" ];
          };
        }
        {
          Effect = "Allow";
          Action = [ "route53:ListResourceRecordSets" ];
          Resource = zoneArn;
        }
        {
          Effect = "Allow";
          Action = [ "route53:GetChange" ];
          Resource = "arn:aws:route53:::change/*";
        }
      ];
    };
  };
}
