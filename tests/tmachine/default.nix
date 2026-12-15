# SPDX-License-Identifier: Apache-2.0

# This repository's tmachine environments and wrappers, built with OpenShell's
# tmachine library (`lib.<system>.tmachine`; see tests/tmachine/README.md in
# ai-openshell/openshell, "Using tmachine from another repository"). The
# bases, installers and testsuites stay in OpenShell; the environments
# tests/suites/ci-matrix.yaml names are defined here, from OpenShell's bases
# and the features under features/.
#
# Every environment here is one OpenShell also defines, built the same way, so
# its derivation is OpenShell's and its pieces come from OpenShell's Cachix.
# `pkgs` must therefore be OpenShell's nixpkgs, which the features build
# their layers with.
{
  pkgs,
  tmachine,
  # For the `openshell-test-runner build` that builds the driver suites'
  # bundles: this repository's Rust toolchain and cross toolchains.
  rustToolchain,
  toolchains,
}:

let
  inherit (pkgs) lib;
  inherit (tmachine) bases tmachineLib mkEnvironment;

  dockerBases = [ "ubuntu-docker-rootful" ];
  podmanBases = [
    "fedora-podman-rootful"
    "fedora-podman-rootless"
  ];

  # A feature is features/<name>.nix, or features/<name>/default.nix when it
  # keeps files beside it. Each is a function of
  # { pkgs, tmachineLib, dockerBases, podmanBases, ... } returning the bases
  # it supports and `layers = base: [ ... ]`, as in OpenShell.
  features = {
    additional-ca = import ./features/additional-ca {
      inherit
        pkgs
        tmachineLib
        dockerBases
        podmanBases
        ;
    };
  };

  # <podman base>-userns-{default,auto,keep-id,private} configure the Podman
  # gateway's user-namespace mode, for the Podman driver suite, and the
  # additional destination CA whose delivery it checks in each mode. Built as
  # OpenShell's config.nix builds them.
  podmanUsernsSettings = {
    default = null;
    auto = ''
      [openshell.drivers.podman]
      userns = "auto"
    '';
    keep-id = ''
      [openshell.drivers.podman]
      userns = "keep-id"
    '';
    private = ''
      [openshell.drivers.podman]
      userns = "private"
      uidmap = ["0:0:1", "1:1:65535"]
      gidmap = ["0:0:1", "1:1:65535"]
    '';
  };
  podmanUsernsLayer =
    mode:
    let
      settings = podmanUsernsSettings.${mode};
    in
    tmachineLib.mkLayer {
      name = "feature-podman-userns-${mode}";
      spec = {
        files =
          lib.optional (settings != null) (tmachineLib.gatewayOverrideFile "podman-userns" settings)
          ++ [
            (tmachineLib.testEnvFile "podman-userns" {
              OPENSHELL_TEST_PODMAN_USERNS = mode;
            })
          ];
      };
    };

  environment =
    name: baseName: layers:
    mkEnvironment {
      inherit name;
      base = bases.${baseName};
      layers = layers bases.${baseName};
    };

  # The conformance rows run on the plain bases.
  baseEnvironments = map (name: environment name name (_: [ ])) (dockerBases ++ podmanBases);

  # <base>-<feature>, for each base the feature supports and a matrix row
  # uses.
  featureEnvironments = [
    (environment "ubuntu-docker-rootful-additional-ca" "ubuntu-docker-rootful" features.additional-ca.layers)
  ];

  podmanUsernsEnvironments = lib.concatMap (
    baseName:
    map (
      mode:
      environment "${baseName}-userns-${mode}" baseName (
        base: [ (podmanUsernsLayer mode) ] ++ features.additional-ca.layers base
      )
    ) (builtins.attrNames podmanUsernsSettings)
  ) podmanBases;

  machines = tmachine.mkTmachine {
    environments = baseEnvironments ++ featureEnvironments ++ podmanUsernsEnvironments;
    installers = with tmachine.installers; [
      binaries
      none
    ];
    testsuites = builtins.attrValues tmachine.testsuites;
  };
in
{
  inherit (machines) tmachine environments;
  # Builds the driver suites' bundles for the guest, so it carries the
  # toolchains.
  testRunner = machines.mkTestRunner {
    runtimeInputs = [ rustToolchain ];
    runtimeEnv = lib.foldl' (env: toolchain: env // toolchain.env) { } (
      builtins.attrValues toolchains
    );
  };
  # Without the toolchains, for runs given `--bundle` or `--program`.
  testRunnerPrebuilt = machines.testRunner;
}
