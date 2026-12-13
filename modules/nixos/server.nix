# NixOS base for servers. They hold no client SSH keys: niax logs in with an endpoint's key
# and sudo authenticates against the agent the endpoint forwards.
{ pkgs, ... }: {
  imports = [
    ./auto-upgrade.nix
    ./niax-user.nix
  ];

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.trusted-users = [ "niax" ];

  environment.systemPackages = with pkgs; [
    git
    vim
  ];
  programs.zsh.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # Allow sudo to authenticate via a forwarded SSH agent
  security.pam.sshAgentAuth.enable = true;
  security.pam.services.sudo.sshAgentAuth = true;

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.niax.imports = [
      ../home/server.nix
      ../home/personal.nix
    ];
  };
}
