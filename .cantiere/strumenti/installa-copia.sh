#!/bin/sh
# Installa «Bucktrail COPIA» (la 2.0 COPIA, ramo copia-2-0) ACCANTO a «Bucktrail» COCI sul telefono di Matteo.
# Identificativo diverso (com.bucktrail.app.copia) + nessun App Group: dati completamente separati da COCI,
# che non viene toccata (mai cancellare, mai sovrascrivere). Parte vuota: i dati di COCI non si copiano da soli.
# Firma gratuita: dura 7 giorni, si rinnova rilanciando lo script sopra la COPIA.
set -e
cd "$(dirname "$0")/../.."
DEV="${1:-00008110-001045DA22EB801E}"
OUT="$(mktemp -d)"
xcodebuild -project MoneyTracker.xcodeproj -scheme MoneyTracker -configuration Release \
  -destination "id=$DEV" -derivedDataPath "$OUT" -allowProvisioningUpdates -quiet \
  CODE_SIGN_ENTITLEMENTS="$PWD/.cantiere/strumenti/copia.entitlements" \
  PRODUCT_BUNDLE_IDENTIFIER=com.bucktrail.app.copia \
  INFOPLIST_KEY_CFBundleDisplayName="Bucktrail COPIA" \
  OTHER_SWIFT_FLAGS='$(inherited) -D COCI' build
xcrun devicectl device install app --device "$DEV" "$OUT/Build/Products/Release-iphoneos/MoneyTracker.app"
rm -rf "$OUT"
