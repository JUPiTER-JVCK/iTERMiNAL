#!/usr/bin/env bash
# Builds a source tree under the disposable identity and draws the panes.
#   ui-qa/capture.sh <source-tree> <mirror-dir> <derived-data> <png-dir> [log]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
"$here/mirror.sh" "$1" "$2" >/dev/null
python3 -I "$here/fixture.py" 8799 & fixture=$!
trap 'kill $fixture 2>/dev/null || true' EXIT
cd "$2"
status=0
TEST_RUNNER_UIQA_OUT="$4" xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$3" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
  -only-testing:UIQATests test > "${5:-$2.log}" 2>&1 || status=$?
grep -E "error:|Executed [0-9]+ test|\*\* TEST" "${5:-$2.log}" | head -20
exit $status
