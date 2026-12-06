#!/bin/bash
# Fa lavorare un'impresa in una cartella clonata senza sorveglianza e la rilancia da sola se si ferma
# (fine crediti o turno chiuso prima del tempo) finché non esiste <cartella>/.cantiere/tmp/FINITO.
# Uso: bash .cantiere/strumenti/impresa.sh <codex|agy|copilot> <cartella> <file-prompt> <id> [giri-max, default 60]
TOOL="$1"; DIR="$2"; PF="$3"; ID="$4"; MAX="${5:-60}"
[ -d "$DIR" ] && [ -f "$PF" ] || { echo "cartella o prompt mancanti"; exit 1; }
cd "$DIR" || exit 1
mkdir -p .cantiere/tmp; LOG=".cantiere/tmp/impresa-$ID.log"; FIN=".cantiere/tmp/FINITO"; rm -f "$FIN"
caffeinate -dimsu -w $$ &
export ANDROID_HOME="$HOME/Library/Android/sdk"
[ -d 03_CODICE/bucktrail-android ] && echo "sdk.dir=$ANDROID_HOME" > 03_CODICE/bucktrail-android/local.properties
RIPARTI=$'\n\nNOTA: sei stato riavviato (fine crediti o turno chiuso prima del tempo). Leggi .cantiere/tmp/AVANZAMENTO.md, git log e git status di questa cartella e riparti dal primo punto non fatto, senza rifare il lavoro già salvato. Quando hai FINITO TUTTO scrivi il cartellino in .cantiere/tmp/FINITO.'
n=0
while [ ! -f "$FIN" ] && [ "$n" -lt "$MAX" ]; do
  n=$((n+1)); T0=$(date +%s); echo "== giro $n $(date '+%F %T')" >> "$LOG"
  P="$(cat "$PF")"; [ "$n" -gt 1 ] && P="$P$RIPARTI"
  case "$TOOL" in
    codex)   codex exec --dangerously-bypass-approvals-and-sandbox -C "$DIR" "$P" >> "$LOG" 2>&1 ;;
    agy)     agy --dangerously-skip-permissions -p "$P" >> "$LOG" 2>&1 ;;
    copilot) copilot --yolo -p "$P" >> "$LOG" 2>&1 ;;
    *) echo "strumento sconosciuto"; exit 1 ;;
  esac
  [ -f "$FIN" ] && break
  EL=$(( $(date +%s) - T0 ))
  # uscita rapida = quasi certamente crediti finiti: aspetta 20 minuti; altrimenti 2 minuti
  if [ "$EL" -lt 180 ]; then echo "== uscita rapida (${EL}s): attendo 20 min" >> "$LOG"; sleep 1200; else sleep 120; fi
done
echo "== fine $(date '+%F %T') finito=$([ -f "$FIN" ] && echo si || echo no)" >> "$LOG"
