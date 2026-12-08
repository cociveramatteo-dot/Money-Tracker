#!/bin/bash
# Riavvia l'impresa se si pianta: log fermo da oltre 20 minuti e nessuna build/test in corso.
# Uso: bash .cantiere/strumenti/guardia-impresa.sh <file-log> [minuti, default 20]
LOG="$1"; MIN="${2:-20}"
while [ ! -f "$(dirname "$LOG")/FINITO" ]; do
  sleep 120
  [ -f "$LOG" ] || continue
  ETA=$(( ($(date +%s) - $(stat -f %m "$LOG")) / 60 ))
  if [ "$ETA" -ge "$MIN" ] && ! pgrep -f 'xcodebuild|gradlew|GradleWrapperMain|xctest' >/dev/null; then
    pkill -f 'agy --dangerously-skip-permissions' && echo "== guardia: impresa ferma da ${ETA} min, riavviata $(date '+%F %T')" >> "$LOG"
    sleep 300
  fi
done
