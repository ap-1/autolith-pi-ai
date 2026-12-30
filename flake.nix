{
  description = "Anthropic OAuth subscription provider for Autolith";

  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) { overrides = args.tackOverrides or { }; };
      inherit (inputs) nixpkgs treefmt-nix;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      forSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f rec {
            pkgs = nixpkgs.legacyPackages.${system};
            bun2nix = inputs.bun2nix.packages.${system}.default;
            treefmt = treefmt-nix.lib.evalModule pkgs {
              programs.nixfmt.enable = true;
              programs.oxfmt.enable = true;
              settings.global.excludes = [
                ".tack/*"
                "helper/bun.nix"
              ];
            };
          }
        );
    in
    {
      packages = forSystems (
        { pkgs, bun2nix, ... }:
        {
          default = pkgs.callPackage ./package.nix { inherit bun2nix; };
        }
      );

      devShells = forSystems (
        {
          pkgs,
          bun2nix,
          treefmt,
        }:
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.bun
              bun2nix
              treefmt.config.build.wrapper
            ];
          };
        }
      );

      formatter = forSystems ({ treefmt, ... }: treefmt.config.build.wrapper);

      checks = forSystems (
        { treefmt, ... }:
        {
          formatting = treefmt.config.build.check self;
        }
      );
    };
}
