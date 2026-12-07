#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/reference/proofs" "$tmp/delivered/images"
printf 'Image draft\n' > "$tmp/reference/proofs/cover.txt"
printf 'Image draft\n' > "$tmp/delivered/images/cover-renamed.txt"
printf 'Print 200 copies\n' > "$tmp/reference/instructions.txt"
printf 'Print 300 copies\n' > "$tmp/delivered/instructions.txt"
printf 'Full citation\n' > "$tmp/reference/credit.txt"
printf 'New color sample\n' > "$tmp/delivered/color.txt"
perl archive-ingest-manifest.pl snapshot "$tmp/reference" > "$tmp/reference.json"
perl archive-ingest-manifest.pl snapshot "$tmp/delivered" > "$tmp/delivered.json"
code=0
perl archive-ingest-manifest.pl compare "$tmp/reference.json" "$tmp/delivered.json" || code=$?
[ "$code" -eq 1 ]
