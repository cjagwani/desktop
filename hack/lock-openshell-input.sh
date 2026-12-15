#!/usr/bin/env bash
# SPDX-FileCopyrightText: Copyright (c) 2025-2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0

# lock-openshell-input.sh: point the flake's openshell input (the tmachine library) at another
# ai-openshell/openshell commit in this checkout, for one CI run.
#
# Usage: lock-openshell-input.sh [<sha>]
#
# With no commit, or the commit flake.nix pins already, does nothing. Otherwise rewrites the
# input's URL in flake.nix and re-locks it with `nix flake lock` (only that input moves), so the
# wrappers and the environments they build come from <sha>. Leaves the Cargo pins alone, so
# openshell-rev.sh fails afterwards; commit nothing it changes (use openshell-bump.sh to move the
# pin).
set -euo pipefail

sha=${1:-}
if [ $# -gt 1 ] || { [ -n "$sha" ] && ! [[ $sha =~ ^[0-9a-f]{40}$ ]]; }; then
  echo "usage: ${0##*/} [<full 40-character lowercase commit SHA>]" >&2
  exit 2
fi

cd "$(git rev-parse --show-toplevel)"

input='^[[:space:]]*(inputs\.)?openshell\.url[[:space:]]*='
if [ -z "$sha" ] || grep -E "$input" flake.nix | grep -q "github:ai-openshell/openshell/$sha\""; then
  echo "The flake's openshell input is the pinned commit."
  exit 0
fi

sed -i.bak -E "/$input/s|github:ai-openshell/openshell/[0-9a-f]{40}\"|github:ai-openshell/openshell/$sha\"|" flake.nix
rm -f flake.nix.bak
grep -E "$input" flake.nix | grep -q "github:ai-openshell/openshell/$sha\"" || {
  echo "error: flake.nix has no openshell input pinned to a commit" >&2
  exit 1
}
nix flake lock
echo "Locked the flake's openshell input to $sha for this run."
