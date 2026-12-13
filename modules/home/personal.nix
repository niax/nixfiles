{ ... }:
{
  programs.git = {
    settings = {
      user = {
        name = "Nicholas Hollett";
        email = "niax@niax.co.uk";
      };
      init = {
        defaultBranch = "main";
      };
    };
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # Hand-written, per-machine hosts.
    includes = [ "~/.ssh/config.local" ];
    settings.soarin = {
      HostName = "soarin.niax.uk";
      ForwardAgent = true;
    };
  };
}
