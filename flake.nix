{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # nixos-* channels only gate on Linux builds; nixpkgs-* channels also wait
    # for the darwin binary cache to catch up, so macOS hosts don't build from
    # source. Since 26.11 there's no separate -darwin channel for this.
    # @see: https://github.com/NixOS/nixpkgs/pull/574420
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    # unstable's darwin-friendly branch, same reasoning as nixpkgs-darwin
    nixpkgs-unstable-darwin.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    home-manager.url = "github:nix-community/home-manager/release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    vpn-confinement.url = "github:Maroka-chan/VPN-Confinement";

    rex.url = "https://pkgs.superlogical.com/rex/nix/snapshot.tar.gz";
    rex.inputs.nixpkgs.follows = "nixpkgs-unstable";
  };

  outputs = { self, nixpkgs, nixpkgs-darwin, nixpkgs-unstable, nixpkgs-unstable-darwin, nixos-hardware, home-manager, disko, sops-nix, vpn-confinement, rex, ... }@inputs:
    let
      username = "jack";

      # Systems this config supports
      mySystems = [ "x86_64-linux" "x86_64-darwin" "aarch64-linux" "aarch64-darwin" ];

      # Helper to build attrset for each system (used for formatter)
      eachMySystem = mkConfig: (nixpkgs.lib.lists.fold
        (system: accum: accum // { ${system} = mkConfig system; })
        { }
        mySystems);

      # Import unstable once per system (no overlay needed!)
      pkgsUnstable = {
        "x86_64-linux" = import nixpkgs-unstable {
          system = "x86_64-linux";
          config.allowUnfree = true;
        };
        "aarch64-linux" = import nixpkgs-unstable {
          system = "aarch64-linux";
          config.allowUnfree = true;
        };
        "aarch64-darwin" = import nixpkgs-unstable-darwin {
          system = "aarch64-darwin";
          config.allowUnfree = true;
        };
      };
    in
    {
      formatter = eachMySystem (system: nixpkgs.legacyPackages.${system}.nixpkgs-fmt);

      # work laptop (macOS)
      homeConfigurations."jack.rose@jrose-04LCLG" = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs-darwin {
          system = "aarch64-darwin";
          config = { allowUnfree = true; };
        };
        extraSpecialArgs = {
          pkgs-unstable = pkgsUnstable."aarch64-darwin";
        };
        modules = [
          ./users/jack/home.nix
          ./modules/home-manager
          {
            nix.registry.nixpkgs.flake = inputs.nixpkgs-darwin;
            modules.devtools.enable = true;
            modules.cli-utils.enable = true;
            modules.syncthing.enable = true;
            modules.rex.enable = true;
            modules.ssh.enable = true;
            modules.ssh.groups = [ "common" ];
            home = {
              username = "jack.rose";
              stateVersion = "26.05";
              homeDirectory = "/Users/jack.rose";
              sessionVariables.PI_CACHE_RETENTION = "long";
            };
          }
        ];
      };

      # kea: personal laptop (macOS)
      homeConfigurations."${username}@kea" = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs-darwin {
          system = "aarch64-darwin";
          config = { allowUnfree = true; };
        };
        extraSpecialArgs = {
          pkgs-unstable = pkgsUnstable."aarch64-darwin";
        };
        modules = [
          ./users/jack/home.nix
          ./modules/home-manager
          ({ pkgs, ... }: {
            nix.registry.nixpkgs.flake = inputs.nixpkgs-darwin;
            modules.devtools.enable = true;
            modules.cli-utils.enable = true;
            modules.syncthing.enable = true;
            modules.rex.enable = true;
            modules.ssh.enable = true;
            modules.ssh.groups = [ "common" "personal" ];
            home.packages = [
              # wrangler bundles its own typescript, which collides with typescript in devtools.nix
              (pkgs.writeShellScriptBin "wrangler" ''exec ${pkgs.wrangler}/bin/wrangler "$@"'')
            ];
            home = {
              username = "jack";
              stateVersion = "25.11";
              homeDirectory = "/Users/jack";
            };
          })
        ];
      };

      # weka: home server (bare metal)
      nixosConfigurations.weka = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          pkgs-unstable = pkgsUnstable."x86_64-linux";
        };
        modules = [
          { nixpkgs.config.allowUnfree = true; }
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          vpn-confinement.nixosModules.default
          rex.nixosModules.default
          ./hosts/weka
          ./modules/nixos
          {
            modules.cli-utils.enable = true;
            modules.common.autoUpgrade = true;
          }
        ];
      };

      # pipit: Raspberry Pi 5 for an agent
      nixosConfigurations.pipit = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        specialArgs = {
          inherit inputs;
          pkgs-unstable = pkgsUnstable."aarch64-linux";
        };
        modules = [
          { nixpkgs.config.allowUnfree = true; }
          ./hosts/pipit
          ./modules/nixos
          {
            modules.cli-utils.enable = true;
          }
        ];
      };

      # SD card image to install pipit from
      packages.aarch64-linux.pipit-image =
        (self.nixosConfigurations.pipit.extendModules {
          modules = [ ./hosts/pipit/image.nix ];
        }).config.system.build.sdImage;

      # home laptop (NixOS)
      nixosConfigurations.tui = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          pkgs-unstable = pkgsUnstable."x86_64-linux";
        };
        modules = [
          { nixpkgs.config.allowUnfree = true; }
          nixos-hardware.nixosModules.lenovo-thinkpad-x1-6th-gen
          ./hosts/tui
          ./modules/nixos
          {
            modules.cli-utils.enable = true;
            modules.firefox.enable = true;
            modules.fonts.enable = true;
            modules.games.enable = true;
            modules.gui-utils.enable = true;
            modules.key-remapping.enable = true;
            modules.sway-desktop.enable = true;
            modules.common.autoGc = false; # annoying on a laptop
          }
          home-manager.nixosModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              extraSpecialArgs = {
                pkgs-unstable = pkgsUnstable."x86_64-linux";
              };
              users.jack = {
                imports = [
                  ./users/jack/home.nix
                  ./users/jack/sway
                  ./modules/home-manager
                ];
                modules.devtools.enable = true;
                modules.syncthing.enable = true;
                modules.ssh.enable = true;
                modules.ssh.groups = [ "common" "personal" ];
                home.username = "jack";
                home.stateVersion = "22.05";
                home.homeDirectory = "/home/jack";
              };
            };
          }
        ];
      };

    };
}
