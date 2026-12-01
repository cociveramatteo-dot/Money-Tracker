# Decisioni da approvare — lavoro notturno 2026-12-01

> ✅ **Risposte di Matteo 2026-12-01** (lette una per una in chat con il capocantiere), colonna «Tua scelta».

> Scelte fatte di notte dove due opzioni si equivalevano: ho applicato (o proposto) quella consigliata.
> Matteo: per ciascuna scrivi ✅ (va bene il consiglio) oppure la lettera che preferisci.

## S-89 · Login con Apple e Google
Progetto: `.cantiere/progetto-s89-login.md` (§18). In breve:

| # | Domanda | Opzioni | Pro / contro | Consiglio | Tua scelta |
|---|---|---|---|---|---|
| D1 | Apple anche su Android? | a) sì, via pagina web · b) no | a: chi si iscrive con Apple su iPhone entra anche su Android, ma un codice va rinnovato ogni 6 mesi · b: più semplice, ma chi usa l'email nascosta di Apple non potrà mai usare Android | **a** || **b** (no Apple su Android) |
| D2 | Pulsante «Collega Apple/Google» nelle Impostazioni? | a) no in v1 (collegamento solo automatico con la stessa email) · b) sì subito | b: su questa funzione di Supabase c'è stato un problema di sicurezza noto, correzione non verificata | **a** || ✅ a |
| D3 | Quali dati chiediamo? | a) solo email · b) anche il nome | a: meno dati personali, privacy label più semplice | **a** || ✅ a |
| D4 | Link «Termini» | a) pagina Termini nostra · b) solo Privacy · c) termini standard Apple | a: serve una bozza (redattore) e per le clausole legali un professionista | **a** (b come ripiego) || ✅ a |
| D5 | Account Apple Developer non ancora pagato a codice pronto | a) aspettare e uscire insieme iOS + Android · b) prima Google su Android | a: niente due versioni da spiegare | **a** || ✅ a |
| D6 | Identificativo app `com.matteo.moneytracker.MoneyTracker` | a) tenerlo · b) cambiarlo ora in uno «Bucktrail» | va deciso PRIMA di configurare Apple e Google; dopo la pubblicazione non si cambia più | decidi tu || **b** (cambiarlo in uno «Bucktrail») |
| S-89c | Colori della schermata di accesso | 3 varianti nel mockup | Apple solo bianco/nero, Google solo bianco/scuro/grigio (regole dei marchi) | dopo il mockup | |

## S-92 · 7 giorni di prova, poi 4,99 € una tantum
Progetto: `.cantiere/progetto-s92-prova-acquisto.md` (§20). In breve:

| # | Domanda | Opzioni | Pro / contro | Consiglio | Tua scelta |
|---|---|---|---|---|---|
| D1 | Come si fa la prova | a) iPhone: «acquisto» gratuito «Prova di 7 giorni» (via prevista da Apple 3.1.1); Android: prova sul telefono; con account vale la data d'inizio più vecchia · b) prova solo sul telefono ovunque · c) solo con account | b rischia il rifiuto Apple; c obbliga al login su Android | **a** || ✅ a |
| D2 | L'acquisto vale tra iPhone e Android con lo stesso account? | a) sì · b) no, si paga per piattaforma | a: ≈ 12 h in più (server + service account Google), ma mantiene la promessa «paghi una volta» | **a** || ✅ a |
| D3 | Dopo la prova senza acquisto | a) sola lettura (vedi, esporti, sincronizzi, cancelli l'account; Siri compreso) · b) blocco totale salvo export | a: i dati non si perdono mai e l'utente non si sente in ostaggio | **a** || ✅ a |
| D4 | Condivisione in famiglia Apple | a) spenta al lancio · b) accesa | una volta accesa non si spegne più | **a** || ✅ a |
| D5 | Tu e i tester prima del lancio (e utenti già esistenti) | a) codici regalo per i tester + sblocco dal server solo per i tuoi account · b) sblocco per tutti gli account esistenti | oggi non ci sono utenti paganti; b regalerebbe l'app a chiunque abbia un account | **a** || ✅ a |
| D6 | Prezzo | a) 4,99 € IT, altri paesi automatici, Small Business Program Apple + quota ridotta Google (netto ≈ 3,48 €) · b) altro | — | **a** || ✅ a |
| D7 | Aprire le zone di codice necessarie (Intents solo controllo iniziale, avvio app, Impostazioni, server) | a) sì · b) no | b lascerebbe Siri libero dopo la prova | **a** || ✅ a |
| D8 | Contatti pubblici UE (DSA) per chi vende | a) i tuoi dati personali · b) prima chiedere al commercialista indirizzo/telefono dedicati | privacy tua | **b** || **a** (i miei dati personali) |
| D9 | Avviso giorni rimasti in Home | a) solo negli ultimi 2 giorni · b) tutti i giorni | b è insistente | **a** || ✅ a |
| S-92c | Colori del paywall | 3 varianti nel mockup S-92m | — | dopo il mockup | |

## S-83 · Movimenti dalle notifiche delle banche
Progetto: `.cantiere/progetto-s83-notifiche-banca.md` (§20) · Ricerca: `.cantiere/ricerca-s83-banche.md`.
Fatto chiave della ricerca: online non esistono quasi testi veri delle notifiche (solo i tuoi 2 UniCredit, 1 SMS Fineco e pochi altri della ricerca del 30/11) → prima si raccolgono notifiche vere, poi si scrivono le regole.

| # | Domanda | Opzioni | Pro / contro | Consiglio | Tua scelta |
|---|---|---|---|---|---|
| D1 | Come leggere le notifiche | a) ibrido: lettore generico + modelli dedicati solo per le banche con testi veri + regole che impari tu correggendo · b) solo generico · c) un modello per banca | c oggi andrebbe inventato; b sbaglia su Revolut/Wise (due importi nello stesso testo) | **a** || ✅ a |
| D2 | Registrare da solo o chiedere conferma | a) bozze da confermare con «Conferma tutti» · b) da solo · c) da solo solo per banche note | a: benzinaio, doppioni e notifiche false non finiscono nei saldi | **a** || ✅ a |
| D3 | Incluso nei 4,99 €? | a) sì (dopo la prova le bozze si accumulano e si confermano dopo l'acquisto) · b) acquisto a parte | a mantiene «paghi una volta» | **a** || ✅ a (PSD2/Enable Banking, se arriva, sarà un abbonamento a parte) |
| D4 | Zone di codice da aprire (2 nuove azioni Comandi in cartella nuova, `Intents/` non si tocca; banner Home; Impostazioni; svuotamento al logout; Android manifest e ViewModel) | a) sì · b) no | — | **a** || ✅ a |
| D5 | Tenere 7 giorni sul telefono il testo mascherato dei messaggi non capiti, per «insegnarli» | a) sì, mai fuori dal telefono · b) no | a serve all'apprendimento | **a** || ✅ a |
| D6 | Al lancio | a) incluso come «Beta» · b) dopo il lancio | a solo se arrivano almeno carta e prelievo UniCredit | **a** || ✅ a |
| D7 | Automazione Wallet (Apple Pay) in v1 | a) sì, facoltativa · b) no | dà campi già separati, ma solo Apple Pay | **a** || ✅ a |
| D8 | Android con lettura notifiche al lancio | a) sì (avviso evidente + dichiarazioni Play) · b) solo «Incolla» | b solo se la revisione Play blocca | **a** || ✅ a |
| S-83c | Colori della cassetta delle bozze | 3 varianti nel mockup | — | dopo il mockup | |

## S-91 · Tour della demo (DA APPROVARE PRIMA DI PROCEDERE)
Progetto: `.cantiere/progetto-s91-tour.md` (opzioni §5, argomenti §6, decisioni §9).
I dati della ricerca: un giro lungo all'avvio viene abbandonato (oltre 4–5 passi il completamento crolla); se lo avvia l'utente si completa al 69%, se parte da solo al 23%.

| # | Domanda | Opzioni | Pro / contro | Consiglio | Tua scelta |
|---|---|---|---|---|---|
| D1 | Forma del tour | A) la tua preferenza alla lettera: 7 schermate all'avvio + 16 suggerimenti (~50 h) · B) 4 schermate di benvenuto + giro nella demo in 4 capitoli da 3–4 tappe, avviato dall'utente, + 12 suggerimenti man mano + Guida in Impostazioni (~68 h) · C) solo suggerimenti man mano (~33 h) | A: 7 schermate superano la soglia oltre la quale la gente abbandona · B: tiene «infarinatura + man mano», a blocchi brevi · C: costa meno, ma niente infarinatura | **B** || ✅ B |
| D2 | Benvenuto prima o dopo la schermata di accesso | prima · dopo | prima: mostra il valore prima di chiedere l'account | **prima** || ✅ prima |
| D3 | Quante schermate iniziali | 4 · altro | — | **4** || ✅ 4 |
| D4–D5 | Capitoli del giro e i 12 suggerimenti (testi bozza §6) | approvare · modificare | — | **approvare come sono scritti** | ✅ approvati come scritti |
| D6 | «Già visto» sincronizzato tra dispositivi | sì · no | no: più semplice, ogni telefono la sua | **no** || ✅ no |
| D7 | Swipe dei Conti al contrario rispetto ai Movimenti | lasciarli e spiegarli · uniformarli (lavoro a parte) | — | **lasciarli e spiegarli** || **uniformarli** (lavoro a parte) |
| D8 | Permesso di toccare `MoneyTrackerApp.swift` (una riga + ordine delle schermate iniziali) | sì · no | — | **sì** || ✅ sì |
| D9 | Android uguale a iPhone | sì · no | — | **sì** || ✅ sì |
| D10 | Usare il giro nei post social | decidere dopo la grafica | — | dopo || dopo la grafica |
