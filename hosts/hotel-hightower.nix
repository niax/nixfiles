{ ... }: {
  imports = [ ../modules/nixos/wsl-endpoint.nix ];

  system.stateVersion = "25.11"; # NO TOUCH ME!

  networking.hostName = "hotel-hightower";

  home-manager.users.niax = {
    imports = [
      ../modules/home/endpoint.nix
      ../modules/home/personal-endpoint.nix
      ../modules/home/blue-team.nix
    ];
  };
}
