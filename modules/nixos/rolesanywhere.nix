# IAM Roles Anywhere credentials from the host certificate (modules/nixos/host-cert.nix).
#
# A socket-activated service owns the TPM interaction: each connection to
# /run/rolesanywhere-credentials.sock runs aws_signing_helper with fixed arguments as a
# sandboxed dynamic user in the tss group, and writes the credential_process JSON back.
# Only members of `group` can connect; nobody gets direct TPM access.
#
# Enabling this on a host also adds a role + profile for it to the CDK stack.
# Setup, once the host has a certificate:
#   1. nix run .#rolesanywhere      (deploys; writes aws/rolesanywhere/outputs.json)
#   2. Commit outputs.json and deploy the host again.
{
  pkgs,
  lib,
  config,
  ...
}:

let
  cfg = config.niax.rolesanywhere;
  cert = config.niax.hostCert;
  hostName = config.networking.hostName;
  socketPath = "/run/rolesanywhere-credentials.sock";

  outputsFile = ../../aws/rolesanywhere/outputs.json;
  # CloudFormation output keys are alphanumeric only; matches outputKey in the CDK stack.
  outputKey = lib.concatStrings (
    builtins.filter (c: builtins.match "[A-Za-z0-9]" c != null) (lib.stringToCharacters hostName)
  );
  outputs =
    (lib.optionalAttrs (builtins.pathExists outputsFile) (lib.importJSON outputsFile)).RolesAnywhere
      or { };

  ready = cert.certificate != null && lib.all (a: a != null) (lib.attrValues cfg.arns);

  # Runs inside the service; takes no input from the caller.
  signer = pkgs.writeShellApplication {
    name = "rolesanywhere-signer";
    runtimeInputs = [ pkgs.aws-signing-helper ];
    text = ''
      exec aws_signing_helper credential-process \
        --certificate ${cert.certificate} \
        --private-key ${cert.privateKey} --no-tpm-key-password \
        --trust-anchor-arn ${toString cfg.arns.trustAnchor} \
        --profile-arn ${toString cfg.arns.profile} \
        --role-arn ${toString cfg.arns.role}
    '';
  };

  # What users run (credential_process); just reads the socket.
  client = pkgs.writeShellApplication {
    name = "rolesanywhere-credentials";
    runtimeInputs = [ pkgs.socat ];
    text = ''
      out=$(socat -u UNIX-CONNECT:${socketPath} STDOUT)
      if [ -z "$out" ]; then
        echo "rolesanywhere: no credentials returned; see journalctl -u 'rolesanywhere-credentials@*'" >&2
        exit 1
      fi
      printf '%s\n' "$out"
    '';
  };
in
{
  imports = [ ./host-cert.nix ];

  options.niax.rolesanywhere = {
    enable = lib.mkEnableOption "IAM Roles Anywhere credentials from the host certificate";

    group = lib.mkOption {
      type = lib.types.str;
      default = "rolesanywhere";
      description = "Group allowed to request credentials.";
    };

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "niax" ];
      description = "Users allowed to request credentials (added to `group`).";
    };

    manageAwsConfig = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Replace each user's ~/.aws/config (via home-manager) with a [default] profile that
        uses these credentials. Off by default; otherwise add a profile yourself:
          credential_process = rolesanywhere-credentials
      '';
    };

    arns =
      lib.mapAttrs
        (
          _: key:
          lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = outputs.${key} or null;
            defaultText = lib.literalMD "from `aws/rolesanywhere/outputs.json`";
          }
        )
        {
          trustAnchor = "TrustAnchorArn";
          profile = "${outputKey}ProfileArn";
          role = "${outputKey}RoleArn";
        };

    policyStatements = lib.mkOption {
      type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
      default = [ ];
      example = [
        {
          Effect = "Allow";
          Action = [ "s3:GetObject" ];
          Resource = "arn:aws:s3:::bucket/*";
        }
      ];
      description = "IAM policy statements (JSON shape) granted to this host's role (applied by the CDK stack).";
    };

    credentialProcess = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "${client}/bin/rolesanywhere-credentials";
      description = "Command for `credential_process` in an AWS config file. Callers must be in `group`.";
    };

    managedPolicyArns = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "arn:aws:iam::aws:policy/ReadOnlyAccess" ];
      description = "Managed policies attached to this host's role (applied by the CDK stack).";
    };

    sessionDurationSeconds = lib.mkOption {
      type = lib.types.ints.between 900 43200;
      default = 3600;
      description = "Session length for this host's profile (applied by the CDK stack).";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        niax.hostCert.enable = true;

        assertions = map (u: {
          assertion = config.users.users.${u}.isNormalUser || config.users.users.${u}.isSystemUser;
          message = "niax.rolesanywhere.users: user '${u}' isn't defined on this host";
        }) cfg.users;

        users.groups.${cfg.group} = { };
        users.users = lib.genAttrs cfg.users (_: {
          extraGroups = [ cfg.group ];
        });
      }

      (lib.mkIf ready {
        environment.systemPackages = [ client ];

        systemd.sockets.rolesanywhere-credentials = {
          description = "IAM Roles Anywhere credentials";
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = socketPath;
            Accept = true;
            SocketUser = "root";
            SocketGroup = cfg.group;
            SocketMode = "0660";
            MaxConnections = 8;
          };
        };

        systemd.services."rolesanywhere-credentials@" = {
          description = "IAM Roles Anywhere credentials (per request)";
          environment.TPM_DEVICE = "/dev/tpmrm0";
          serviceConfig = {
            ExecStart = "${signer}/bin/rolesanywhere-signer";
            StandardInput = "socket";
            StandardOutput = "socket";
            StandardError = "journal";
            RuntimeMaxSec = 60;

            DynamicUser = true;
            SupplementaryGroups = [ config.security.tpm2.tssGroup ];
            DevicePolicy = "closed";
            DeviceAllow = [ "/dev/tpmrm0 rw" ];

            CapabilityBoundingSet = "";
            NoNewPrivileges = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectControlGroups = true;
            ProtectClock = true;
            ProtectHostname = true;
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
              "AF_UNIX"
            ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
            UMask = "0077";
          };
        };

        home-manager.users = lib.mkIf cfg.manageAwsConfig (
          lib.genAttrs cfg.users (_: {
            home.file.".aws/config".text = ''
              [default]
              credential_process = ${cfg.credentialProcess}
            '';
          })
        );
      })
    ]
  );
}
