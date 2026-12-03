# CONSEGNA — 2026-12-03 21:22 · seconda impresa (Codex · GPT-6)

- **S-83siri:** dialoghi Siri per spese ed entrate con richieste naturali di descrizione, importo e conto. La categoria viene chiesta quando per quella descrizione non c’è un riscontro nello storico o un suggerimento. Conto o categoria non riconosciuti richiedono un nuovo tentativo prima del salvataggio.
- **Saldo conti:** introduzione e righe puntate con nome, saldo e valuta, in ordine decrescente di saldo e alfabetico a parità. Conti esclusi dal totale inclusi e conti archiviati omessi.
- **Collaudo:** 605 unitari superati e 4 saltati secondo configurazione. Il test di integrazione StoreKit si è fermato nella suite completa ed è stato escluso dal rilancio. Due test UI di Automazioni superati (italiano e tedesco AX-XL). Localizzazioni verificate in tutte le 7 lingue. Il simulatore ha mostrato la frase di avvio in Siri, senza arrivare al dialogo.
- **Release:** 2.0 COCI (build 3) compilata e firmata con il profilo che include l’iPhone usato per COCI. Verificati firma, profilo e metadati delle quattro scorciatoie. Il telefono non era disponibile durante il turno. Restano l’installazione al via di Matteo con `installa-coci.sh` e la prova vocale su iPhone.

## Ultima installazione e checkpoint

- **2.0 COCI aggiornata sull’iPhone** sopra Bucktrail con `installa-coci.sh`, da `redesign-sentiero` (`4da4f06`). Il dispositivo conferma `com.bucktrail.app` 2.0 build 3. Schema dati invariato.
- **Rifinitura S-83:** titolo «Automazioni Siri», pulsante Comandi tolto e nuove immagini nei passaggi 5–6 di Comando rapido. Test UI italiano e Release COCI verdi.
- **Aperto:** verifica visiva su iPhone e prove reali del tocco posteriore e della notifica bancaria. Nessun push.

- **Checkpoint locale 2026-12-03 18:19:** `checkpoint-2026-12-03-1819`. Leggere `CHECKPOINT.md` alla ripresa e attendere le nuove indicazioni di Matteo. Il master e il PDF sono aggiornati alla v3.34.
