{
  description = "mova-local: local stand-in for the MOVA robot vacuum cloud (fork with a NixOS module)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "aarch64-linux" "x86_64-linux" "aarch64-darwin" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      nixosModules.default = import ./nix/module.nix;

      overlays.default = final: _: { mova-local = final.callPackage ./nix/package.nix { }; };

      packages = forAll (pkgs: rec {
        mova-local = pkgs.callPackage ./nix/package.nix { };
        default = mova-local;
      });

      checks = forAll (pkgs: {
        tests = pkgs.callPackage ./nix/tests.nix { };
        render = pkgs.runCommand "mova-local-render-check" { nativeBuildInputs = [ pkgs.jq ]; } ''
          bash ${./nix/tests/render.sh} ${pkgs.lib.getExe (pkgs.callPackage ./nix/render-options.nix { })} && touch $out
        '';
      } // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        module = import ./nix/tests/module.nix { inherit nixpkgs; inherit (pkgs.stdenv.hostPlatform) system; };
      });
    };
}
