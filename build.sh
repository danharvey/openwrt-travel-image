#!/bin/sh
# Build an OpenWrt travel router image using the official ImageBuilder
# container. Requires docker. Output: bin/targets/mediatek/filogic/.
set -eu

# Renovate keeps this pinned to the latest stable release (docker datasource).
IMAGEBUILDER="openwrt/imagebuilder:mediatek-filogic-25.12.6@sha256:02190a477f99634eadf49fd6e2ab21c8e4667a605897260d9dc5c4afb9f9b0ea"

PROFILE="glinet_gl-mt3000"
EXTRA_IMAGE_NAME="travel"

PACKAGES="$(grep -v '^#' packages.txt | xargs)"

TAG="${IMAGEBUILDER#*:}"
TAG="${TAG%%@*}"
VERSION="${TAG#mediatek-filogic-}"

rm -rf bin
mkdir -p bin
# The imagebuilder container runs as its own 'buildbot' user (uid 1000), which
# must be able to write the mounted output dir regardless of the host uid.
chmod 777 bin

docker run --rm -u 1000 \
  -v "$(pwd)/bin:/builder/bin" \
  -v "$(pwd)/files:/builder/files:ro" \
  "$IMAGEBUILDER" \
  make image \
  PROFILE="$PROFILE" \
  EXTRA_IMAGE_NAME="$EXTRA_IMAGE_NAME" \
  FILES="files" \
  PACKAGES="$PACKAGES"

OUTDIR="bin/targets/mediatek/filogic"
IMAGE="$OUTDIR/openwrt-$VERSION-$EXTRA_IMAGE_NAME-mediatek-filogic-$PROFILE-squashfs-sysupgrade.bin"
test -f "$IMAGE"
# Written outside bin/ — the container user owns the output tree.
(cd "$OUTDIR" && sha256sum "$(basename "$IMAGE")") > sha256sums.txt

echo "Built $IMAGE"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "version=$VERSION" >> "$GITHUB_OUTPUT"
  echo "image=$IMAGE" >> "$GITHUB_OUTPUT"
fi
