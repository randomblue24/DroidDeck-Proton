#!/usr/bin/env bash
# Fixes from Armada Proton (armada-os/armada, packages/armada-proton) that DroidDeck-Proton does not carry.
# Run by banner-proton/apply-deferred-game-patches.sh after every other patch.
# Each directory is named after the source tree it patches; patches apply in file name order.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
dir=$root/patches/armada

apply_dir() {
  local sub=$1 tree=$2 p
  for p in "$dir/$sub"/*.patch; do
    echo "Armada patch: $sub/$(basename "$p")"
    patch -d "$tree" -Np1 --fuzz=0 --forward --no-backup-if-mismatch < "$p"
  done
}

stage_fex_created() {
  local fex_rel="" p upstream rel
  if [ -f "$root/patches/fex/release" ]; then
    fex_rel=$(cat "$root/patches/fex/release")
    fex_rel=${fex_rel#FEX-}
    fex_rel=${fex_rel%%[.-]*}
  fi
  for p in "$root/patches/fex"/*.patch "$dir/FEX"/*.patch; do
    [ -f "$p" ] || continue
    if [ -n "$fex_rel" ]; then
      upstream=$(sed -n 's/^Fixed-upstream: FEX-\([0-9]\{4\}\)$/\1/p' "$p")
      if [ -n "$upstream" ] && [ "$fex_rel" -ge "$upstream" ]; then
        continue
      fi
    fi
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      case "$rel" in
        External|External/*) continue ;;
      esac
      [ -e "$root/FEX/$rel" ] && git -C "$root/FEX" add -- "$rel"
    done < <(awk '/^--- \/dev\/null([[:space:]]|$)/ { n=1; next } n && /^\+\+\+ b\// { sub(/^\+\+\+ b\//, ""); sub(/\t.*$/, ""); print } { n=0 }' "$p")
  done
}

if [ -f "$root/FEX/CMakeLists.txt" ] && ! git -C "$root/FEX" diff --cached --quiet -- . ':!External'; then
  echo "FEX index has staged changes; refusing to commit them with the Armada patches" >&2
  exit 1
fi

[ -f "$root/wine/configure.ac" ] && apply_dir wine "$root/wine"
[ -f "$root/dxvk/meson.build" ] && apply_dir dxvk "$root/dxvk"
[ -f "$root/vkd3d-proton/meson.build" ] && apply_dir vkd3d-proton "$root/vkd3d-proton"
[ -d "$root/protonfixes/gamefixes-steam" ] && apply_dir protonfixes "$root/protonfixes"

if [ -f "$root/FEX/CMakeLists.txt" ]; then
  apply_dir FEX "$root/FEX"
  # FEX keys its code caches on its commit (patches/armada/FEX/0009), so patched code must change the commit:
  # code cached by an older build would otherwise keep the bugs these patches fix.
  # Stage tracked edits plus files created by the applied FEX patches, leaving unrelated untracked files out.
  git -C "$root/FEX" add -u -- . ':!External'
  stage_fex_created
  GIT_AUTHOR_DATE='@0 +0000' GIT_COMMITTER_DATE='@0 +0000' \
    git -C "$root/FEX" -c user.name=DroidDeck-Proton -c user.email=noreply@droiddeck commit -q -m "DroidDeck-Proton patches"
  echo "FEX: $(git -C "$root/FEX" describe --tags --long --abbrev=7 2>/dev/null || git -C "$root/FEX" rev-parse --short=7 HEAD)"
fi
