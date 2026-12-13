# VM test for modules/nixos/host-cert.nix + modules/nixos/rolesanywhere.nix against an emulated TPM.
#   nix build .#checks.x86_64-linux.rolesanywhere -L
#
# There's no AWS in the VM, so the service's ExecStart is swapped for a TPM signing
# test; the socket, permissions and sandbox are the real ones.
{
  pkgs,
  home-manager,
  pki,
}:

pkgs.testers.runNixOSTest {
  name = "rolesanywhere";

  nodes.machine = { lib, ... }: {
    imports = [
      home-manager.nixosModules.home-manager
      ../modules/nixos/rolesanywhere.nix
    ];

    virtualisation.tpm.enable = true;
    networking.hostName = "testhost";

    users.users.alice.isNormalUser = true;
    users.users.bob.isNormalUser = true;
    home-manager.users.alice.home.stateVersion = "25.11";

    niax.hostCert.certificate = "/var/lib/host-cert/testhost.crt";
    niax.rolesanywhere = {
      enable = true;
      users = [ "alice" ];
      manageAwsConfig = true;
      arns = {
        trustAnchor = "arn:test:ta";
        profile = "arn:test:profile";
        role = "arn:test:role";
      };
    };

    systemd.services."rolesanywhere-credentials@".serviceConfig.ExecStart =
      lib.mkForce "${pkgs.aws-signing-helper}/bin/aws_signing_helper sign-string --format text --no-tpm-key-password --private-key handle:0x81000101 --certificate /var/lib/host-cert/testhost.crt";
  };

  testScript = ''
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("rolesanywhere-credentials.socket")

    with subtest("enrollment needs root"):
        machine.fail("su - alice -c 'host-cert-enroll'")
        machine.succeed("host-cert-enroll > /tmp/testhost.csr")
        # Second run reuses the key: no "Created TPM key" message.
        machine.succeed('test -z "$(host-cert-enroll 2>&1 >/dev/null)"')

    with subtest("sign the host cert"):
        machine.succeed("${pki}/bin/pki init /tmp/ca")
        machine.succeed("mkdir -p /var/lib/host-cert")
        machine.fail("${pki}/bin/pki sign /tmp/ca otherhost /tmp/testhost.csr")
        machine.succeed("${pki}/bin/pki sign /tmp/ca testhost /tmp/testhost.csr > /var/lib/host-cert/testhost.crt")
        machine.succeed("chmod 644 /var/lib/host-cert/testhost.crt")

    with subtest("group member gets a TPM signature through the socket"):
        sig = machine.succeed("su - alice -c rolesanywhere-credentials").strip()
        assert len(sig) >= 128 and all(c in "0123456789abcdef" for c in sig), sig

    with subtest("group member has no direct TPM access"):
        machine.fail("su - alice -c 'tpm2_readpublic -c 0x81000101'")

    with subtest("non-member is refused"):
        machine.fail("su - bob -c rolesanywhere-credentials")

    with subtest("aws config points at the client"):
        machine.succeed("su - alice -c 'grep -q rolesanywhere-credentials ~/.aws/config'")
  '';
}
