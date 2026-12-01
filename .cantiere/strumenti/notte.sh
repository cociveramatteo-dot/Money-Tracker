#!/bin/bash
# Lavoro notturno senza sorveglianza: avvia Claude Code in modalità yolo sul prompt indicato e,
# se si ferma (fine crediti o turno chiuso prima del tempo), lo riavvia ogni 10 minuti finché
# non trova .cantiere/tmp/notte-FATTO oppure non arriva l'ora limite. caffeinate tiene sveglio il Mac.
# Uso: bash .cantiere/strumenti/notte.sh .cantiere/tmp/prompt-notte-AAAA-MM-GG.md [ora-limite HHMM, default 0930]
cd "$(dirname "$0")/../.." || exit 1
PROMPT_FILE="$1"; LIMITE="${2:-0930}"
LOG=".cantiere/tmp/notte-log.txt"
[ -f "$PROMPT_FILE" ] || { echo "Prompt non trovato: $PROMPT_FILE"; exit 1; }
rm -f .cantiere/tmp/notte-FATTO

caffeinate -dimsu -w $$ &

echo "🌙 Lavoro notturno AVVIATO ($(date '+%H:%M')). Lo schermo resta fermo: è normale, lavora in silenzio."
echo "   NON chiudere questa finestra. Per seguirlo, in un'altra scheda: tail -f $(pwd)/$LOG"

echo "== avvio $(date '+%F %T')" >> "$LOG"
claude -p --dangerously-skip-permissions "$(cat "$PROMPT_FILE")" >> "$LOG" 2>&1

while [ ! -f .cantiere/tmp/notte-FATTO ] && [ "$(date +%H%M)" -lt "$LIMITE" -o "$(date +%H)" -ge 20 ]; do
  echo "== in pausa 10 minuti, poi riprendo ($(date '+%F %T'))" >> "$LOG"
  sleep 600
  echo "== ripresa $(date '+%F %T')" >> "$LOG"
  claude -p --dangerously-skip-permissions --continue \
    "Riprendi il lavoro notturno: leggi .cantiere/tmp/notte-stato.md e continua dal primo passo non fatto, seguendo $PROMPT_FILE. Se è tutto fatto, completa la «Fine» e crea .cantiere/tmp/notte-FATTO." \
    >> "$LOG" 2>&1
done
echo "== fine $(date '+%F %T')" >> "$LOG"
