#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
make -s -C ../prototype erase-annotations INPUT="$PWD/test.cj" > "$work/test.cj"
cjc "$work/test.cj" --output-type=exe -o main

