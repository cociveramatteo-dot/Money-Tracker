#!/bin/bash
# Installa Bucktrail «2.0 COCI» sull'Android collegato: build Release (R8, niente Apple/Google, niente paywall),
# Supabase vero, firmata con la chiave di debug (così aggiorna SOPRA l'app già presente senza cancellare i dati).
# Uso: .cantiere/strumenti/installa-coci-android.sh [numero-seriale]   (senza argomento: l'unico telefono collegato)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export JAVA_HOME="$(/usr/libexec/java_home -v 17)" ANDROID_HOME="$HOME/Library/Android/sdk"
ADB="$ANDROID_HOME/platform-tools/adb"
SERIAL="${1:-$("$ADB" devices | awk '/\tdevice$/ && $1 !~ /^emulator/ {print $1; exit}')}"
[ -n "$SERIAL" ] || { echo "Nessun telefono Android collegato (sblocca lo schermo e accetta il debug USB)"; exit 1; }
cd "$ROOT/03_CODICE/bucktrail-android"
./gradlew assembleRelease -Pcoci=true -q
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
OUT=app/build/outputs/apk/release
"$BT/zipalign" -f 4 "$OUT/app-release-unsigned.apk" "$OUT/coci-aligned.apk"
"$BT/apksigner" sign --ks "$HOME/.android/debug.keystore" --ks-pass pass:android --key-pass pass:android --out "$OUT/coci.apk" "$OUT/coci-aligned.apk"
"$ADB" -s "$SERIAL" install -r "$OUT/coci.apk"
echo "✅ Bucktrail 2.0 COCI installata su $SERIAL"
