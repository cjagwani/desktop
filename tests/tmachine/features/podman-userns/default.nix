# SPDX-FileCopyrightText: Copyright (c) 2025-2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0

# The Podman gateway's user-namespace mode, for the Podman driver suite in
# ai-openshell/desktop: one layer per mode, published to tests as
# OPENSHELL_TEST_PODMAN_USERNS. Every installer applies the mode through
# /etc/openshell-test/gateway-overrides.d.
#
# Unlike other features it builds no <base>-<feature> environment (`bases` is
# empty): config.nix builds <podman base>-userns-<mode> from `modes` and
# `layersFor`, with the additional-ca feature's layers on top.
{
  pkgs,
  podmanBases,
  tmachineLib,
  ...
}:
let
  settings = {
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
  layer =
    mode:
    tmachineLib.mkLayer {
      name = "feature-podman-userns-${mode}";
      spec = {
        files =
          pkgs.lib.optional (settings.${mode} != null) (
            tmachineLib.gatewayOverrideFile "podman-userns" settings.${mode}
          )
          ++ [
            (tmachineLib.testEnvFile "podman-userns" {
              OPENSHELL_TEST_PODMAN_USERNS = mode;
            })
          ];
      };
    };
in
{
  bases = [ ];
  # The bases the mode environments are built on.
  modeBases = podmanBases;
  modes = builtins.attrNames settings;
  layersFor = mode: _base: [ (layer mode) ];
}
