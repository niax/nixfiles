# Home-manager profile for endpoints: the machines you sit at, which hold client SSH keys.
# Servers get ./server.nix instead, and reach your keys through the agent you forward (ssh -A).
{ config, pkgs, lib, ... }: {

  imports = [ ./core.nix ];

  niax.nvim.ide = true;

  home.packages = with pkgs; [
    claude-code

    # Programming languages
    go
    python3
  ];

  programs.keychain = {
    enable = true;
    keys = [ "id_ed25519" ];
  };
}
