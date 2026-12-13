# home-manager profile deployed on end-user hosts
{ pkgs, ... }:
{

  imports = [ ./core.nix ];

  niax.nvim.ide = true;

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
