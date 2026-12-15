# SPDX-License-Identifier: Apache-2.0

# The build environment for the desktop drivers, taken from ai-openshell/openshell's flake: the
# development shell with its cross toolchains (gnu and musl for x86_64 and aarch64, native on
# macOS). The CI builds the drivers in this shell, as OpenShell
# builds its release binaries. Keep nixpkgs and rust-overlay in step with OpenShell's flake.lock
# so its Cachix cache applies.
{
  description = "OpenShell desktop drivers build environment";

  nixConfig = {
    extra-substituters = [ "https://openshell.cachix.org" ];
    extra-trusted-public-keys = [
      "openshell.cachix.org-1:OAr5MunsfH5PZvUsfD08OtGx5RtcwdNZGJdU5FqLm5w="
    ];
  };

  inputs = {
    flake-utils.url = "github:numtide/flake-utils";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # OpenShell's tmachine library, which tests/tmachine builds this repository's
    # environments and wrappers with. Pinned to the commit the Cargo.toml dependencies
    # are (hack/openshell-rev.sh checks both). It keeps its own inputs, so the
    # environments' derivations are OpenShell's and its Cachix has their pieces.
    openshell.url = "github:ai-openshell/openshell/4fa038dea76676df462a3a7dd1f9a4f11f847a35";
  };

  outputs =
    {
      flake-utils,
      nixpkgs,
      openshell,
      rust-overlay,
      ...
    }:
    flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ (import rust-overlay) ];
        };
        devShellPackages = with pkgs; [
          cargo-auditable
          # Build and inspect ext4 images in VM driver tests.
          e2fsprogs
          gh
          git
          # Required to find packages.
          pkg-config
          cmakeMinimal
          zlib
          openssl_3_5
          xz
          syft
          zstd
        ];
        rustToolchain =
          ((pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml).override {
            targets = map (toolchain: toolchain.target) (builtins.attrValues toolchains);
          }).overrideAttrs
            {
              propagatedBuildInputs = [ ];
              depsHostHostPropagated = [ ];
              depsTargetTargetPropagated = [ ];
            };
        # openshelld bundles the gateway, so it needs what OpenShell's flake gives the gateway:
        # z3 for the prover, and AWS-LC (through openshell-crypto).
        buildInputs = { pkgs, stdenv }: [
          (pkgs.callPackage ./nix/pkgs/z3.nix { inherit stdenv; })
          (pkgs.callPackage ./nix/pkgs/aws-lc.nix { inherit stdenv; })
        ];
        inherit (import ./nix/toolchain) mkToolchain;
        toolchains = {
          x86_64-gnu = mkToolchain {
            pkgs = pkgs.pkgsCross.gnu64;
            inherit buildInputs;
          };
          x86_64-musl = mkToolchain {
            pkgs = pkgs.pkgsCross.musl64;
            inherit buildInputs;
          };
          aarch64-gnu = mkToolchain {
            pkgs = pkgs.pkgsCross.aarch64-multiplatform;
            inherit buildInputs;
          };
          aarch64-musl = mkToolchain {
            pkgs = pkgs.pkgsCross.aarch64-multiplatform-musl;
            inherit buildInputs;
          };
        }
        // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          aarch64-darwin = mkToolchain {
            inherit pkgs buildInputs;
          };
        };
        tmachine = import ./tests/tmachine {
          pkgs = openshell.inputs.nixpkgs.legacyPackages.${system};
          tmachine = openshell.lib.${system}.tmachine;
          inherit rustToolchain toolchains;
        };
      in
      {
        packages = {
          tmachine = tmachine.tmachine;
          openshell-test-runner = tmachine.testRunner;
          openshell-test-runner-prebuilt = tmachine.testRunnerPrebuilt;
          # Only reads the matrix file, without the VM tools.
          openshell-test-matrix = openshell.packages.${system}.openshell-test-matrix;
        };

        # Each environment's boot files, which the wrappers build on demand
        # (`nix build .#tmachine-envs.<environment>`).
        legacyPackages.tmachine-envs = tmachine.environments;

        devShells.default = pkgs.mkShellNoCC {
          packages = [ rustToolchain ] ++ devShellPackages;
          env = pkgs.lib.foldl' (env: toolchain: env // toolchain.env) { } (builtins.attrValues toolchains);
        };
      }
    );
}
