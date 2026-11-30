#!/bin/sh
set -e
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
dst=${USERFONTS:-"$HOME/Library/Fonts"}
mode=install
if [ "$1" = "--check" ]; then
  mode=check
fi
rc=0
for f in "$src"/*.otf; do
  name=${f##*/}
  if cmp -s "$f" "$dst/$name" 2>/dev/null; then
    continue
  fi
  if [ "$mode" = check ]; then
    printf '%s\n' "$name: installed copy differs from $f"
    rc=1
  else
    install -m 0644 "$f" "$dst/$name"
  fi
done
if [ "$mode" = check ]; then
  exit "$rc"
fi
printf '%s\n' "fonts installed to $dst"
