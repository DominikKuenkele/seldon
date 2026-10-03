#!/bin/sh
# Builds and pushes an image with rootless BuildKit, reusing layers cached in the registry.
# Usage: ci/build-image.sh <context> <dockerfile dir> <cache name> <image[,image...]> [ARG=value...]
set -eu

context=$1
dockerfile=$2
cache="$CI_REGISTRY_IMAGE/cache:$3"
images=$4
shift 4

mkdir -p ~/.docker
auth=$(printf '%s:%s' "$CI_REGISTRY_USER" "$CI_REGISTRY_PASSWORD" | base64 | tr -d '\n')
printf '{"auths":{"%s":{"auth":"%s"}}}' "$CI_REGISTRY" "$auth" > ~/.docker/config.json

count=$#
for arg; do set -- "$@" --opt "build-arg:$arg"; done
shift "$count"

buildctl-daemonless.sh build \
  --frontend dockerfile.v0 \
  --local context="$context" \
  --local dockerfile="$dockerfile" \
  --output "type=image,\"name=$images\",push=true" \
  --import-cache "type=registry,ref=$cache" \
  --export-cache "type=registry,ref=$cache,mode=max,image-manifest=true,oci-mediatypes=true" \
  "$@"
