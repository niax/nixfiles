# Host identity: a non-exportable key in the host's TPM, plus a certificate for it
# signed by the offline root in pki/.
#
# Only root and dedicated services touch the TPM; users never get the tss group.
# Consumers (e.g. modules/nixos/rolesanywhere.nix) run a sandboxed service with
# SupplementaryGroups = tss and expose a narrow interface to users.
#
# One-time setup per host:
#   1. Deploy, then on the host:     sudo host-cert-enroll > <host>.csr
#   2. Where the offline root lives: nix run .#pki -- sign ~/ca <host> <host>.csr > pki/certs/<host>.crt
#   3. Commit the cert and deploy the host again.
# Renew by repeating step 2 before the cert expires (the TPM key is reused).
{
  pkgs,
  lib,
  config,
  ...
}:

let
  cfg = config.niax.hostCert;
  hostName = config.networking.hostName;
  certFile = ../../pki/certs + "/${hostName}.crt";

  enroll = pkgs.writeShellApplication {
    name = "host-cert-enroll";
    runtimeInputs = [
      pkgs.tpm2-tools
      pkgs.openssl
    ];
    text = ''
      if [ ! -w /dev/tpmrm0 ]; then
        echo "host-cert-enroll needs TPM access; run it with sudo" >&2
        exit 1
      fi
      export TPM2TOOLS_TCTI=device:/dev/tpmrm0

      # Create the key once and persist it; re-running just emits a fresh CSR.
      # (Any TPM error here aborts rather than being mistaken for "no key yet".)
      handles=$(tpm2_getcap handles-persistent)
      if ! grep -qix -- "- ${cfg.keyHandle}" <<<"$handles"; then
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        tpm2_createprimary -Q -C o -g sha256 -G ecc256 -c "$tmp/primary.ctx"
        tpm2_create -Q -C "$tmp/primary.ctx" -g sha256 -G ecc256:ecdsa-sha256 \
          -a 'fixedtpm|fixedparent|sensitivedataorigin|userwithauth|sign' \
          -u "$tmp/key.pub" -r "$tmp/key.priv"
        tpm2_load -Q -C "$tmp/primary.ctx" -u "$tmp/key.pub" -r "$tmp/key.priv" -c "$tmp/key.ctx"
        tpm2_evictcontrol -Q -C o -c "$tmp/key.ctx" ${cfg.keyHandle}
        echo "Created TPM key at ${cfg.keyHandle}" >&2
      fi

      openssl req -new \
        -provider-path ${pkgs.tpm2-openssl}/lib/ossl-modules \
        -provider tpm2 -provider default -propquery '?provider=tpm2' \
        -key handle:${cfg.keyHandle} -subj "/CN=${hostName}"
    '';
  };
in
{
  options.niax.hostCert = {
    enable = lib.mkEnableOption "a TPM-bound host key and certificate";

    keyHandle = lib.mkOption {
      type = lib.types.strMatching "0x81[0-9a-fA-F]{6}";
      default = "0x81000101";
      description = "Persistent TPM handle holding the host key.";
    };

    certificate = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = if builtins.pathExists certFile then certFile else null;
      defaultText = lib.literalExpression "pki/certs/\${hostName}.crt, or null before enrollment";
      description = "The host certificate. Defaults to the committed one; null until it exists.";
    };

    privateKey = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "handle:${cfg.keyHandle}";
      description = "TPM reference to the host key, as understood by tpm2-openssl and aws_signing_helper.";
    };

    caCertificate = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = ../../pki/root.crt;
      description = "The root CA that issues host certificates.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Gives /dev/tpmrm0 to root:tss 0660. Keep users out of tss.
    security.tpm2 = {
      enable = true;
      tctiEnvironment.enable = true;
    };

    environment.systemPackages = [
      enroll
      pkgs.tpm2-tools
    ];
  };
}
