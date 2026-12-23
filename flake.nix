{
  description = "agentgateway: Nix package and NixOS module";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      overlays.default = final: _prev: {
        agentgateway = final.callPackage ./pkgs/agentgateway.nix { };
        agctl = final.callPackage ./pkgs/agctl.nix { };
      };

      packages = forAllSystems (pkgs: {
        agentgateway = pkgs.callPackage ./pkgs/agentgateway.nix { };
        agctl = pkgs.callPackage ./pkgs/agctl.nix { };
        default = pkgs.callPackage ./pkgs/agentgateway.nix { };
      });

      nixosModules = {
        agentgateway = import ./modules/agentgateway.nix;
        default = self.nixosModules.agentgateway;
      };

      formatter = forAllSystems (pkgs: pkgs.nixfmt);

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.nix
            pkgs.nixfmt
          ];
        };
      });
    };
}
