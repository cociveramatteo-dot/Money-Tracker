#!/bin/bash
# Rifà la cartella SOCIAL/screen-app-100/ dalla build di oggi: percorre ogni schermata dell'app sul simulatore di prova
# (iPhone 18 Pro B, ora 9:41, batteria piena, dati demo, niente «modalità demo») e salva le catture con nome ordinato.
# Uso: .cantiere/strumenti/screen-app-100.sh [Classe …]   (senza argomenti: chiaro IT, scuro IT, chiaro EN)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
U=0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654
W="${TMPDIR:-/tmp}/screen-app-100"; OUT="$ROOT/SOCIAL/screen-app-100"
CLASSES=("$@"); [ ${#CLASSES[@]} -gt 0 ] || CLASSES=(AppScreenSweepUITests AppScreenSweepDarkUITests AppScreenSweepEnglishUITests)
xcrun simctl status_bar $U override --time 9:41 --cellularBars 4 --wifiBars 3 --batteryLevel 100 --batteryState charged
mkdir -p "$OUT"
for C in "${CLASSES[@]}"; do
  rm -rf "$W/$C.xcresult" "$W/$C-att"; mkdir -p "$W"
  xcrun simctl uninstall $U com.bucktrail.app || true
  case "$C" in *Dark*) xcrun simctl ui $U appearance dark;; *) xcrun simctl ui $U appearance light;; esac
  xcodebuild test -project MoneyTracker.xcodeproj -scheme MoneyTracker -destination id=$U OTHER_SWIFT_FLAGS='$(inherited) -D COCI' \
    -only-testing:MoneyTrackerUITests/$C -resultBundlePath "$W/$C.xcresult" > "$W/$C.log" 2>&1 || true
  grep -E "Test Case .*(failed|passed)|TEST (SUCC|FAIL)" "$W/$C.log" | cut -c1-200
  xcrun xcresulttool export attachments --path "$W/$C.xcresult" --output-path "$W/$C-att" >/dev/null
  python3 -I - "$W/$C-att" "$OUT" <<'PY'
import json, re, shutil, sys, os
att, out = sys.argv[1], sys.argv[2]
for t in json.load(open(att + '/manifest.json')):
    for a in t['attachments']:
        n = re.sub(r'_\d+_[0-9A-F-]{36}(?=\.\w+$)', '', a['suggestedHumanReadableName'])
        if n.startswith('sweep-') and n.endswith('.png'):
            folder = out + '/' + n.split('__')[0].replace('sweep-', '')
            os.makedirs(folder, exist_ok=True)
            shutil.copy(att + '/' + a['exportedFileName'], folder + '/' + n.split('__', 1)[1])
PY
done
xcrun simctl ui $U appearance light
echo "Catture in $OUT"; find "$OUT" -name '*.png' | wc -l
