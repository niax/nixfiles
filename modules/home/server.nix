# home-manager profile for servers
{ pkgs, ... }:

let
  socketName = "ssh-agent-switcher.sock";
in
{
  imports = [ ./core.nix ];

  # See https://jmmv.dev/2023/11/ssh-agent-forwarding-and-tmux-done.html
  # In the user's runtime dir (0700) rather than the default /tmp/ssh-agent.$USER, which
  # another user could create first.
  systemd.user.services.ssh-agent-switcher = {
    Unit.Description = "Stable SSH agent socket proxying to forwarded agents";
    Service = {
      # Left behind if the switcher dies uncleanly; it won't listen over it.
      ExecStartPre = "${pkgs.coreutils}/bin/rm -f %t/${socketName}";
      ExecStart = "${pkgs.ssh-agent-switcher}/bin/ssh-agent-switcher --socket-path %t/${socketName}";
      Restart = "always";
    };
    Install.WantedBy = [ "default.target" ];
  };

  programs.zsh.envExtra = ''
    () {
      local sock="''${XDG_RUNTIME_DIR:-/run/user/$UID}/${socketName}"
      if [[ -S $sock ]]; then
        export SSH_AUTH_SOCK=$sock
      fi
    }
  '';
}
