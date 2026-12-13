# Home-manager profile for endpoints: the machines you sit at, which hold client SSH keys.
# Servers get ./server.nix instead, and reach your keys through the agent you forward (ssh -A).
{
  config,
  pkgs,
  lib,
  ...
}:
{

  imports = [ ./core.nix ];

  niax.nvim.ide = true;

  # Claude Code plugin nudging toward the smallest change that works; its hooks need node.
  # Linked straight to the source rather than via programs.claude-code.plugins: that builds a
  # directory of per-entry symlinks, and Claude Code rejects the plugin's hooks because they
  # resolve outside the plugin directory.
  home.file.".claude/skills/ponytail".source = pkgs.fetchFromGitHub {
    owner = "DietrichGebert";
    repo = "ponytail";
    rev = "4b36f09c2754e7663f93afe1ee8b79b684e59356"; # v5.4.0
    hash = "sha256-kNRJM+H0I8UQxFu32lFKUZIgwU7jwZzi5vlVH7XzuAg=";
  };

  home.packages = with pkgs; [
    claude-code
    nodejs

    # Programming languages
    go
    python3
  ];

  programs.keychain = {
    enable = true;
    keys = [ "id_ed25519" ];
  };
}
