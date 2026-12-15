#!/usr/bin/env bash
# Packages Basic as dist/thanossnap-basic-<version>.tar.gz for the KDE Store.
# The version comes from KPlugin.Version in basic/metadata.json.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

version=$(python3 -c 'import json; print(json.load(open("basic/metadata.json"))["KPlugin"]["Version"])')
[[ -n $version ]] || { echo "No KPlugin.Version in basic/metadata.json" >&2; exit 1; }

# Plasma 6.6 needs the shader with an explicit #version.
shaders=basic/contents/shaders
{ echo '#version 140'; cat "$shaders/snap.frag"; } > "$shaders/snap_core.frag"

out=dist/thanossnap-basic-$version.tar.gz
mkdir -p dist
tar -czf "$out" --transform 's,^basic,thanossnap-basic,' basic
echo "$out"
