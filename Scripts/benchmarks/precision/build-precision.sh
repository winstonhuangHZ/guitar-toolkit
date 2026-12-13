#!/usr/bin/env bash
# bash build-precision.sh CHECKOUT OUTPUT v0.9.0|september
set -euo pipefail
[[ $# == 3 ]] || exit 2
here="$(cd "$(dirname "$0")" && pwd)"
kit="$1/Sources/GuitarTunerKit"
cache=$(mktemp -d)
trap 'rm -rf "$cache"' EXIT
flags=(-module-cache-path "$cache")
case "$3" in
    v0.9.0) ;;
    september) flags+=(-D SEPTEMBER) ;;
    *) exit 2 ;;
esac
if [[ "$(uname)" == Linux ]]; then flags+=(-use-ld=lld); fi
swiftc -swift-version 6 -O -whole-module-optimization "${flags[@]}" \
    "$kit"/Analysis/*.swift "$kit"/Audio/AudioInputMode.swift "$here/PrecisionReplay.swift" -o "$2"
