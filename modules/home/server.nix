# Home-manager profile for servers: ./core.nix, plus agent forwarding that survives tmux.
#
# sshd gives each connection its own forwarded agent socket and deletes it on disconnect, so
# a tmux session started from one connection keeps a dead SSH_AUTH_SOCK after you reconnect.
# Instead, SSH_AUTH_SOCK always points at a fixed socket served by ssh-agent-switcher, which
# passes each request to whichever forwarded agent currently works.
# See https://jmmv.dev/2023/11/ssh-agent-forwarding-and-tmux-done.html
{
  config,
  pkgs,
  lib,
  ...
}:

let
  socketName = "ssh-agent-switcher.sock";
in
{
  imports = [ ./core.nix ];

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

  # In .zshenv, so every zsh (non-interactive `ssh host cmd` included) picks it up, and sudo's
  # sshAgentAuth sees it. Only when the switcher is listening: otherwise keep the socket sshd
  # forwarded, since niax has no password and sudo depends on reaching an agent.
  programs.zsh.envExtra = ''
    () {
      local sock="''${XDG_RUNTIME_DIR:-/run/user/$UID}/${socketName}"
      if [[ -S $sock ]]; then
        export SSH_AUTH_SOCK=$sock
      fi
    }
  '';
}
