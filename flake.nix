{
  description = "niax nixfiles";

  inputs = {
    claude-code.url = "github:sadjow/claude-code-nix";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixos-wsl,
      home-manager,
      nix-darwin,
      claude-code,
      sops-nix,
      ...
    }:
    let
      # Read by the guard in modules/nixos/auto-upgrade.nix.
      revisionModule = {
        system.configurationRevision = self.rev or self.dirtyRev or null;
      };
      mkDarwinOs =
        system: modules:
        nix-darwin.lib.darwinSystem {
          specialArgs = { inherit sops-nix; };
          modules = [
            { nixpkgs.hostPlatform = system; }
            home-manager.darwinModules.home-manager
            {
              nixpkgs.overlays = [ claude-code.overlays.default ];
              nixpkgs.config.allowUnfree = true;
            }
          ]
          ++ modules;
        };
      mkWslOs =
        modules:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit sops-nix; };
          modules = [
            revisionModule
            nixos-wsl.nixosModules.default
            home-manager.nixosModules.home-manager
            sops-nix.nixosModules.sops
            ({
              nixpkgs.overlays = [ claude-code.overlays.default ];
              nixpkgs.config.allowUnfree = true;
            })
            {
              home-manager.sharedModules = [
                sops-nix.homeManagerModules.sops
                { sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ]; }
              ];
            }
          ]
          ++ modules;
        };
      mkNixOs =
        modules:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit sops-nix; };
          modules = [
            revisionModule
            home-manager.nixosModules.home-manager
            sops-nix.nixosModules.sops
          ]
          ++ modules;
        };

      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-darwin"
      ];
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        import ./aws {
          inherit pkgs;
          inherit (self) nixosConfigurations;
        }
        // {
          # Offline root CA: nix run .#pki -- init|sign ...
          pki = pkgs.writeShellApplication {
            name = "pki";
            runtimeInputs = [ pkgs.openssl ];
            text = builtins.readFile ./pki/ca.sh;
          };
        }
      );

      # nix fmt
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      checks.x86_64-linux =
        let
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
        in
        {
          rolesanywhere = import ./checks/rolesanywhere.nix {
            inherit pkgs home-manager;
            pki = self.packages.x86_64-linux.pki;
          };

          # Unused bindings and arguments; fix with: nix run nixpkgs#deadnix -- --edit .
          deadnix = pkgs.runCommand "deadnix" { } ''
            ${pkgs.lib.getExe pkgs.deadnix} --fail ${self}
            touch $out
          '';
        };

      homeManagerModules = {
        core = ./modules/home/core.nix;
        endpoint = ./modules/home/endpoint.nix;
        server = ./modules/home/server.nix;
        shell = ./modules/home/shell.nix;
        vim = ./modules/home/vim;
        tmux = ./modules/home/tmux;
      };

      darwinModules = {
        macos-yabai = ./modules/macos/yabai;
      };

      darwinConfigurations = {
        "lightcycle" = mkDarwinOs "aarch64-darwin" [ ./hosts/lightcycle.nix ];
      };

      nixosConfigurations = {
        "big-thunder" = mkWslOs [ ./hosts/big-thunder.nix ];
        "hotel-hightower" = mkWslOs [ ./hosts/hotel-hightower.nix ];
        "soarin" = mkNixOs [ ./hosts/soarin ];
      };
    };
}
