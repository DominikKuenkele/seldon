#!/usr/bin/env sh
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
dart_plugin=${DART_PROTOC_PLUGIN:-"$HOME/.pub-cache/bin/protoc-gen-dart"}

if [ ! -x "$dart_plugin" ]; then
  printf '%s\n' "Dart protobuf plugin not found at $dart_plugin" >&2
  exit 1
fi

mkdir -p "$repo_root/frontend/lib/generated"

protoc \
  -I "$repo_root/contracts" \
  --plugin="protoc-gen-dart=$dart_plugin" \
  --dart_out="$repo_root/frontend/lib/generated" \
  "$repo_root/contracts/shopping_sync.proto"