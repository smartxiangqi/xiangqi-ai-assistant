#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/ios/ThirdParty/Pikafish"
REVISION="4c17cee11f888ae1d48a9494f2e2239f019f0a1f"

if [[ -d "$DEST/.git" ]]; then
  git -C "$DEST" fetch --depth 1 origin "$REVISION"
  git -C "$DEST" checkout --detach "$REVISION"
else
  mkdir -p "$(dirname "$DEST")"
  git clone --filter=blob:none --no-checkout https://github.com/official-pikafish/Pikafish.git "$DEST"
  git -C "$DEST" checkout --detach "$REVISION"
fi

test -f "$DEST/src/uci.cpp"
test -f "$DEST/src/uci.h"
test -f "$DEST/Copying.txt"
echo "Pinned Pikafish source ready at $REVISION"
