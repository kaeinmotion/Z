#!/bin/sh
# Package the native compiler and its platform linker wrapper.
set -eu
cd "$(dirname "$0")/.."
destination=${1:?provide an output directory}
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "Unsupported native target" >&2; exit 1 ;;
esac
if [ ! -x ".z-native/driver-$arch" ] || [ ! -x .z-native/zexport ] || [ ! -x .z-native/zdiagnostic ]; then
    sh tools/bootstrap_native.sh
fi
mkdir -p "$destination"
cp ".z-native/driver-$arch" .z-native/zexport .z-native/zdiagnostic tools/z_native.sh tools/link_native.sh "$destination/"
cp -R stdlib "$destination/"
