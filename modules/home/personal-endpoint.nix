# personal.nix plus the bits only wanted on machines I sit at (not servers).
{ ... }:
{
  imports = [ ./personal.nix ];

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

  programs.awscli = {
    enable = true;
    settings = {
      "sso-session niax" = {
        sso_start_url = "https://niax.awsapps.com/start";
        sso_region = "eu-west-1";
        sso_registration_scopes = "sso:account:access";
      };
      default = {
        sso_session = "niax";
        sso_account_id = "778925373815";
        sso_role_name = "AdministratorAccess";
        region = "us-east-2";
      };
    };
  };
}
