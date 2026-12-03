#!/bin/sh
# Installa Bucktrail versione «2.0 COCI» (nome app invariato), la build personale di Matteo: Release (niente pagamento/prova),
# firmata col team gratuito. La firma dura al massimo 7 giorni: rilanciare questo script
# SOPRA l'app (senza cancellarla) per rinnovarla senza perdere i dati.
set -e
cd "$(dirname "$0")/../.."
DEV="${1:-00008110-001045DA22EB801E}"
OUT="$(mktemp -d)"
xcodebuild -project MoneyTracker.xcodeproj -scheme MoneyTracker -configuration Release \
  -destination "id=$DEV" -derivedDataPath "$OUT" -allowProvisioningUpdates -quiet \
  CODE_SIGN_ENTITLEMENTS=MoneyTracker/MoneyTrackerDebug.entitlements \
  OTHER_SWIFT_FLAGS='$(inherited) -D COCI' build
xcrun devicectl device install app --device "$DEV" "$OUT/Build/Products/Release-iphoneos/MoneyTracker.app"
rm -rf "$OUT"
