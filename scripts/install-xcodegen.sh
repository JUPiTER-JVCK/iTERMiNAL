#!/usr/bin/env bash
# Install the pinned XcodeGen release and add its binary to the Actions PATH.
set -euo pipefail

. scripts/tools.env
dir=$(mktemp -d "$RUNNER_TEMP/xcodegen.XXXXXX")
gh release download "$XCODEGEN_VERSION" --repo yonaskolb/XcodeGen \
  --pattern 'xcodegen.zip' --dir "$dir"

got=$(shasum -a 256 "$dir/xcodegen.zip" | awk '{print $1}')
if [ "$got" != "$XCODEGEN_SHA256" ]; then
  echo "::error::xcodegen.zip $XCODEGEN_VERSION hash mismatch: expected $XCODEGEN_SHA256, got $got"
  exit 1
fi

unzip -q "$dir/xcodegen.zip" -d "$dir"
binary=$(find "$dir" -type f -name xcodegen -perm -u+x | sed -n '1p')
if [ -z "$binary" ]; then
  echo "::error::no xcodegen binary in the XcodeGen release archive"
  exit 1
fi
"$binary" --version
echo "$(dirname "$binary")" >> "$GITHUB_PATH"
