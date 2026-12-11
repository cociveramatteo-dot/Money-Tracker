#!/bin/bash
# Matrice di schermate: ogni dispositivo × (chiaro/scuro × testo piccolo/normale/gigante). Uso: QA/matrix.sh
cd "$(dirname "$0")/.."
mkdir -p QA/log QA/shots
for spec in "pro:0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654" "se:ECB1CD0E-418F-4B4B-8D0F-DF7C78F3B2E6" "promax:3FF97411-B9B9-48BA-8511-73DE784D9C75" "ipad:233E290B-332B-4977-97BF-CB32B7BF5568"; do
  name=${spec%%:*}; id=${spec##*:}
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl uninstall "$id" com.bucktrail.app 2>/dev/null || true
  rm -rf "QA/log/matrix-$name.xcresult" "QA/shots/$name"
  xcodebuild test -project MoneyTracker.xcodeproj -scheme MoneyTracker -destination "id=$id" \
    -only-testing:MoneyTrackerUITests/ScreenshotMatrixUITests -resultBundlePath "QA/log/matrix-$name.xcresult" > "QA/log/matrix-$name.log" 2>&1
  xcrun xcresulttool export attachments --path "QA/log/matrix-$name.xcresult" --output-path "QA/shots/$name" > /dev/null 2>&1
  echo "$name: $(grep -E 'TEST (SUCCEEDED|FAILED)' QA/log/matrix-$name.log | tail -1)" >> QA/log/matrix-summary.log
done
echo FINITO >> QA/log/matrix-summary.log
