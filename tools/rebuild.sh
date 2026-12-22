#!/bin/sh
# Rebuild using the Z-generated native seed and verify the compiler stages.
set -eu
cd "$(dirname "$0")/.."
sh tools/bootstrap_native.sh
sh tests/verify_native_selfhost.sh
