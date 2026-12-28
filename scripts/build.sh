#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
sdk=${NIL_SDK:-"$root/.execute/djinn-runtime/nil-sdk/bin"}
if [[ $# -gt 1 || ! -x "$sdk/nilcompiler" || ! -d "$sdk/nilstd" ]]; then
    echo 'Usage: NIL_SDK=/absolute/sdk scripts/build.sh [OUTPUT_PATH]' >&2
    exit 2
fi
output=${1:-"$root/build/covenant-plan.nil"}
mkdir -p -- "$(dirname -- "$output")"
"$sdk/nilcompiler" -q --no-bundle -I "$sdk" -o "$output" "$root/code/main.ny"
