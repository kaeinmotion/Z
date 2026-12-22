#!/bin/sh
# Build the native driver using the Z-generated assembly seed.
set -eu
cd "$(dirname "$0")/.."
make native-tools
