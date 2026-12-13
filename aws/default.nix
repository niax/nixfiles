# CDK apps under aws/<name>/. Each gives a build (`<name>-cdk`) and a runner (`<name>`):
#   nix run .#<name> [-- <cdk command> ...]   (default: deploy)
{ pkgs, nixosConfigurations }:

let
  inherit (pkgs) lib;

  cdkApp =
    name:
    pkgs.callPackage ./cdk-app.nix {
      inherit name;
      root = ./${name};
    };

  runner =
    {
      name,
      setup ? "",
      deployFlags ? "",
    }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        (cdkApp name)
        pkgs.git
      ];
      text = ''
        out=$(mktemp -d)
        trap 'rm -rf "$out"' EXIT
        ${setup}
        cmd=''${1:-deploy}
        shift || true
        extra=()
        if [ "$cmd" = deploy ]; then
          extra=(${deployFlags})
        fi
        cd "$out"
        cdk "$cmd" --app ${name}-app --output "$out/cdk.out" "''${extra[@]}" "$@"
      '';
    };

  # Roles Anywhere: every NixOS host with niax.rolesanywhere.enable becomes a role + profile.
  rolesanywhereConfig = pkgs.writeText "rolesanywhere.json" (
    builtins.toJSON {
      rootCert = builtins.readFile ../pki/root.crt;
      hosts = lib.mapAttrs' (_: c: {
        name = c.config.networking.hostName;
        value = {
          inherit (c.config.niax.rolesanywhere) managedPolicyArns policyStatements sessionDurationSeconds;
        };
      }) (lib.filterAttrs (_: c: c.config.niax.rolesanywhere.enable or false) nixosConfigurations);
    }
  );
in
{
  rolesanywhere-cdk = cdkApp "rolesanywhere";
  rolesanywhere = runner {
    name = "rolesanywhere";
    setup = "export ROLESANYWHERE_CONFIG=${rolesanywhereConfig}";
    deployFlags = ''--outputs-file "$(git rev-parse --show-toplevel)/aws/rolesanywhere/outputs.json"'';
  };

  backup-cdk = cdkApp "backup";
  backup = runner { name = "backup"; };
}
