# CONSEGNA — MoneyTracker

- **Ultimo turno:** impresa (Antigravity · Gemini) · **2026-11-29 13:04** · ramo `feature-split` (solo file `.cantiere/`, nessun codice toccato)
- **Task:** S-80m · Mockup delle schermate spese divise e crediti da recuperare (D-014)

## Fatto
1. Generati 20 mockup PNG ad alta risoluzione (393×852 @2x = 786×1704 px, stile «Sentiero» con token `DS` reali da `Views/Theme.swift`, font locali Space Grotesk + Inter, cifre tabulari, semantica verde pieno = ricevuto / ambra tratteggiata = da recuperare) in `.cantiere/tmp/s80/mockup/` (10 schermate × chiaro e scuro):
   - `01-form-pari-{light,dark}.png`: form movimento con `Tipo = Diviso con altri`, cena pizzeria 80,00 € in 3 parti uguali (Da ricevere 53,32 €, tua quota 26,68 €, Marco 26,66 €, Anna 26,66 €).
   - `02-form-personalizzata-{light,dark}.png`: quote personalizzate (Marco 30,00 €, Anna 25,00 €, tua quota 25,00 €), pulsante «Parti uguali» e suggerimenti nomi recenti.
   - `03-form-errori-{light,dark}.png`: errori bloccanti («La somma delle quote supera la spesa» 85,00 € su 80,00 €, «Quota non valida» su Persona 3), avviso non bloccante nomi doppi e Salva disabilitato con motivo sotto.
   - `04-movimenti-righe-{light,dark}.png`: righe Movimenti in tutti gli stati (aperta con barretta verde/ambra tratteggiata, rimborso `arrow.uturn.down`, saldata con spunta, archiviata grigia, non valida «Da sistemare»).
   - `05-home-chiusa-{light,dark}.png`: Home con hero «+86,66 € da recuperare» nel saldo atteso a fine mese, Ultimi movimenti con barretta su Cena pizzeria e sezione «Da recuperare» chiusa (totale ambra + freccia).
   - `06-home-aperta-{light,dark}.png`: Home con sezione «Da recuperare» aperta (4 card stile Pianifica con nome, data, barretta e residuo; pulsanti «Per persona» e «Vedi tutti»).
   - `07-dettaglio-credito-{light,dark}.png`: dettaglio credito Cena pizzeria (testata 80,00 € / tua quota 26,68 € / barra / da recuperare 26,66 €, persone Marco saldato + Anna con Registra incasso / Promemoria / Segna saldato, incasso 30,00 € con eccedenza +3,34 €, azioni).
   - `08-foglio-incasso-eccedenza-{light,dark}.png`: foglio «Registra incasso» (Marco 30,00 € su 26,66 €, avviso eccedenza ambra, conto Carta Revolut + «+ Crea conto Contanti», data ≤ oggi, toggle compensato).
   - `09-riepilogo-persona-{light,dark}.png`: riepilogo «Per persona» (Anna espansa 46,66 € su 2 spese, Luca 25,00 €, Persona 1 senza nome non raggruppata 15,00 €, pulsanti condividi e anteprima promemoria).
   - `10-filtro-da-rimborsare-{light,dark}.png`: Movimenti con chip «Da rimborsare» attivo, segmento Aperti · Saldati · Archiviati, barra totale 86,66 € + «Per persona» e lista crediti aperti.
2. Creato `.cantiere/tmp/s80/mockup/LEGGIMI.md` con elenco puntato di una riga per ogni immagine.
3. Aggiunta voce ⏳ `S-80m` in `.cantiere/APPROVAZIONI.md` e segnato `S-80m [~]` in `.cantiere/PIANO.md`.

## Controlli eseguiti
- Verifica visiva diretta su tutti i PNG generati (chiaro e scuro): corretti nel secondo giro il tratteggio ambra della barretta, lo spazio sopra il FAB su `04`/`05`/`06`/`10`, i troncamenti su `tua quota` e `Persona 1`, e l'allineamento su riga singola dei pulsanti in `03` e `07`.
- Verifica coerenza aritmetica su tutte le schermate (cena 80,00 € in 3 → 26,66/26,66/26,68 €; rimborso Marco 30,00 € → 26,66 € applicati + 3,34 € eccedenza; residuo totale 86,66 € coerente su Home, Per persona e Filtro).
- Nessun file toccato in `MoneyTracker/` o `03_CODICE/`. Nota: `.cantiere/tmp/` è in `.gitignore`, quindi i PNG e `LEGGIMI.md` restano in locale in `.cantiere/tmp/s80/mockup/`, mentre il commit registra le modifiche a `.cantiere/{APPROVAZIONI,CONSEGNA,DIARIO,PIANO,STATO}.md`.

## Prossimo
- Matteo: visionare i mockup in `.cantiere/tmp/s80/mockup/` (indice in `LEGGIMI.md`) e approvare `S-80m` in `.cantiere/APPROVAZIONI.md` (o indicare eventuali ritocchi) prima dell'avvio dell'implementazione UI (`S-80i/j/k/n`). Parallelamente si può partire con `S-80a` (logica pura `SplitMath` + `SplitIndex` + vettori) sul ramo `feature-split`.
