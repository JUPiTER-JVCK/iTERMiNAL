#!/usr/bin/env bash
# Copies a source tree to a scratch directory under a disposable identity, then
# generates its Xcode project. The app's unit tests run inside the app itself,
# so building the real tree would read and write the owner's own preferences,
# notes, history and Keychain items.
#
#   ui-qa/mirror.sh <source-tree> <destination>
set -euo pipefail

src="${1:?usage: mirror.sh <source-tree> <destination>}"
dst="${2:?usage: mirror.sh <source-tree> <destination>}"
case "$dst" in /private/tmp/*|/tmp/*) ;; *) echo "destination must be under /tmp" >&2; exit 2 ;; esac

here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$dst"
rsync -a --delete --exclude ui-qa --exclude '*.xcodeproj' --exclude .DS_Store "$src"/ "$dst"/

cd "$dst"
# Bundle id (preferences domain), Keychain service and data folder.
sed -i '' 's/PRODUCT_BUNDLE_IDENTIFIER: com\.jupiterjvck\.iterminal$/PRODUCT_BUNDLE_IDENTIFIER: com.jupiterjvck.iterminal.uiqa/' project.yml
sed -i '' 's/static let service = "com\.jupiterjvck\.iterminal"/static let service = "com.jupiterjvck.iterminal.uiqa"/' Sources/iTERMiNAL/Security/KeychainStore.swift
grep -rlE 'appendingPathComponent\("iTERMiNAL["/]' Sources | while read -r f; do
  sed -i '' -E 's#appendingPathComponent\("iTERMiNAL(["/])#appendingPathComponent("iTERMiNAL-uiqa\1#g' "$f"
done

# Fail loudly rather than run against real data.
grep -q 'com.jupiterjvck.iterminal.uiqa' project.yml
grep -q 'com.jupiterjvck.iterminal.uiqa' Sources/iTERMiNAL/Security/KeychainStore.swift
if grep -rqE 'appendingPathComponent\("iTERMiNAL["/]' Sources; then
  echo "a data path was not renamed" >&2; exit 1
fi

# The capture harness, as its own test target in the mirror only.
mkdir -p UIQA
cp "$here/Snapshots.swift" UIQA/
python3 - <<'PY'
s = open("project.yml").read()
s = s.replace("        - NetworkingTests\n", "        - NetworkingTests\n        - UIQATests\n", 1)
s = s.replace("  iterminalctl:\n    type: tool", """  UIQATests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - UIQA
    dependencies:
      - target: iTERMiNAL
    settings:
      base:
        GENERATE_INFOPLIST_FILE: YES
        SWIFT_VERSION: "5.0"
        CODE_SIGN_IDENTITY: "-"

  iterminalctl:
    type: tool""", 1)
open("project.yml", "w").write(s)
PY
grep -q UIQATests project.yml
# The source as it was before the work has none of the new pieces to draw.
if [ ! -f Sources/iTERMiNAL/Chrome/PanelMetrics.swift ]; then
  sed -i '' '/^  UIQATests:/,/^  iterminalctl:/ s/        CODE_SIGN_IDENTITY: "-"/&\
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "DEBUG UIQA_BASE"/' project.yml
  grep -q UIQA_BASE project.yml
fi

xcodegen generate >/dev/null
echo "mirrored to $dst"
