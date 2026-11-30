#!/bin/zsh
# Test di interfaccia iOS su simulatore pulito (S-86e).
# Toglie l'app dal simulatore di prova prima dei test: i rami hanno schemi dati diversi e un archivio
# lasciato da un altro ramo fa fallire l'avvio («Cannot use staged migration with an unknown model version»).
# Uso (dalla cartella del cantiere o di una cartella clonata):
#   .cantiere/strumenti/test-ui-ios.sh                                  → tutti i test (unitari + UI)
#   .cantiere/strumenti/test-ui-ios.sh MoneyTrackerUITests/ImportFlowUITests [altri…] → solo quelli
# Simulatore: SIM_ID (predefinito «iPhone 18 Pro B»; «iPhone 18 Pro» resta di Matteo).
set -e
SIM_ID=${SIM_ID:-0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654}
APP_ID=com.matteo.moneytracker.MoneyTracker
xcrun simctl boot "$SIM_ID" 2>/dev/null || true
xcrun simctl uninstall "$SIM_ID" "$APP_ID" 2>/dev/null || true
args=()
for t in "$@"; do args+=(-only-testing:"$t"); done
xcodebuild test -project MoneyTracker.xcodeproj -scheme MoneyTracker -destination "id=$SIM_ID" "${args[@]}" 2>&1 \
  | grep -E "Test Case .*(passed|failed)|error:|TEST (SUCCEEDED|FAILED)|Executed [0-9]+ test" 
