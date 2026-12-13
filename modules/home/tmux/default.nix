{
  config,
  pkgs,
  lib,
  ...
}:
{
  programs.tmux = {
    enable = true;
    aggressiveResize = true;
    clock24 = true;
    focusEvents = true;
    historyLimit = 20000;
    keyMode = "vi";
    mouse = true;
    prefix = "C-a";
    secureSocket = false;
    shell = "${pkgs.zsh}/bin/zsh";
    terminal = "tmux-256color";
    extraConfig = builtins.concatStringsSep "\n" [
      (lib.strings.fileContents ./base.tmux)
      (lib.strings.fileContents ./keys.tmux)
      (lib.strings.fileContents ./theme.tmux)
    ];
  };
}
