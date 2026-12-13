{ sops-nix, ... }:
{
  imports = [ ../modules/macos/yabai ];

  networking.hostName = "lightcycle";
  system.stateVersion = 5;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true; # Touch ID prompt inside tmux
  };

  system.primaryUser = "niax";
  users.users.niax.home = "/Users/niax";

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    sharedModules = [
      sops-nix.homeManagerModules.sops
      { sops.age.keyFile = "/Users/niax/.config/sops/age/keys.txt"; }
    ];
    users.niax = {
      imports = [
        ../modules/home/endpoint.nix
        ../modules/home/personal-endpoint.nix
        ../modules/home/blue-team.nix
        ({ ... }: {
          home.username = "niax";
          home.homeDirectory = "/Users/niax";

          programs.zsh.profileExtra = ''
            if [[ -x /opt/homebrew/bin/brew ]]; then
              eval "$(/opt/homebrew/bin/brew shellenv)"
            fi
          '';
        })
      ];
    };
  };
}
