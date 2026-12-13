# Home-manager profile for every host, servers included. Holds no credentials:
# client keys, agents and dev tooling belong in ./endpoint.nix.
{
  config,
  pkgs,
  lib,
  ...
}:
{

  imports = [
    ./tmux
    ./vim
    ./shell.nix
  ];

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  # This value determines the Home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new Home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update Home Manager without changing this value. See
  # the Home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "21.11";

  home.packages =
    with pkgs;
    [
      # Terminal things
      jq
      ripgrep
      htop
      jless

      # Network things
      nmap
      mtr

      # Dev tools
      tig
    ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [
      inotify-tools
    ];

  programs.git = {
    enable = true;
    ignores = [
      "*.swp"
    ];
  };
}
