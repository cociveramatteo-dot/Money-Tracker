# PER MATTEO — le cose che aspettano te

Le scrivono le IA del cantiere, sempre con istruzioni complete (AGENTS.md §6.13). Quando una è fatta, la spostano
in "Fatte" con la data. `riprendiamo` e il checkpoint te le ricordano, in ordine.

## Da fare

### BUCKTRAIL PERSONALE (2026-12-03)
1. 📍 iPhone. ▶️ Usa Bucktrail «2.0 COCI» (in Impostazioni → Versione deve leggersi «2.0 COCI»). NON premere Run in Xcode. La firma gratuita scade al più tardi il 10/12: entro il 9/12 collega il telefono e chiedi in chat «reinstalla COCI» (senza cancellare l'app, così i dati restano), e poi di nuovo a ogni scadenza. ↩️ cosa non va.
2. 📍 iPhone con iOS 27, Bucktrail → Impostazioni → Automazioni → Notifiche banca. ▶️ Attiva «Ricevi bozze dalle notifiche bancarie», poi apri «Configura con Comandi» → «Aggiungi in Comandi». Aggiungi il modello, seleziona l’app della banca nel riquadro «Quando ricevo una notifica» e sostituisci `BANK_NAME` con il nome della banca in «Registra da notifica». Salva e consenti l’esecuzione automatica se richiesta. Alla prossima notifica di spesa, apri la cassetta dalla Home o dalle Impostazioni. ↩️ Dimmi se appare la bozza e se importo ed esercente sono corretti. Puoi lasciarla in cassetta durante la prova.
3. 📍 In chat. ▶️ Mandami i testi veri delle notifiche delle tue banche (almeno un pagamento con carta e un prelievo), coprendo numeri di conto e dati personali. ↩️ testo o screenshot.

4. 📍 iPhone, prova S-83siri. ▶️ Apri Bucktrail una volta per registrare le scorciatoie aggiornate, poi dì «Ehi Siri, aggiungi spesa su Bucktrail» e «Ehi Siri, aggiungi entrata su Bucktrail». Prova un nome di conto inesistente prima di quello corretto. Per provare la richiesta della categoria, usa una descrizione nuova senza suggerimenti e prova una categoria inesistente prima di quella corretta. ↩️ Controlla in Movimenti che ciascuna registrazione abbia salvato una sola riga con descrizione, importo, conto e categoria corretti. Riporta eventuali domande generiche, salvataggi anticipati o differenze nel saldo e nell’ordine dei conti.

5. 📍 iPhone → Bucktrail → Impostazioni → Automazioni → Siri. ▶️ Accanto a «Saldo conti», il **+** apre il modello **Bilancio Sentiero** in Comandi Rapidi. Chi deve ancora aggiungerlo tocca **Aggiungi comando rapido** nella schermata di Apple. ↩️ Se provi il pulsante, dimmi se compare l’anteprima corretta.

### E2E · Protezione avanzata: promemoria (2026-11-27)
- Nella versione pubblicata (Release) la Protezione avanzata c'è SEMPRE: non c'è niente da «accendere» prima del lancio.
- Nelle build di prova da Xcode (Debug) è nascosta apposta. 📍 Per vederla: Xcode → Product → Scheme → Edit Scheme… → Run → Arguments → «Arguments Passed On Launch» → + → `-E2EEnabled YES` → Close → ▶︎ Run (resta solo sul tuo Mac, non va in git).
- Sul tuo account VERO non è attiva. ▶️ Quando vuoi attivarla: prima Impostazioni → Esporta dati (backup), poi Impostazioni → Protezione avanzata → Attiva, con Bucktrail chiusa su Android; salva frase e chiave di recupero fuori dal telefono. ↩️ Dimmi com'è andata.



## Fatte
- 2026-12-04 15:20 · S-83siri-ui: installata 2.0 COCI con il pulsante di importazione Bilancio Sentiero sull’iPhone.
- 2026-12-04 15:08 · Matteo conferma su iPhone «Ehi Siri, Bilancio Sentiero»: Saldo conti richiama direttamente Bucktrail.
- 2026-12-04 15:01 · S-83siri: installata 2.0 COCI con la frase «Mostra il riepilogo conti di Bucktrail», confermata su iPhone.
- 2026-12-04 14:54 · S-83siri: installata 2.0 COCI con la scheda Saldo conti a righe, verificata su iPhone.
- 2026-12-04 01:30 · S-83siri: installata 2.0 COCI con dialoghi guidati e nuovo Saldo conti sull’iPhone con `installa-coci.sh`.
- 2026-12-03 18:14 · S-83: rifinitura Siri e Tocco posteriore aggiornata sopra Bucktrail sull’iPhone con `installa-coci.sh`.
- 2026-12-03 17:36 · S-83: aggiornata «2.0 COCI» con Automazioni sopra Bucktrail sull’iPhone con `installa-coci.sh`.
- 2026-12-01 17:10 · Decisioni della notte (S-89, S-92, S-83, S-91) approvate in chat: vedi `.cantiere/da-approvare-2026-12-01.md`.

- 2026-11-29 16:50 · S-80d2: SQL spese divise eseguito da Matteo su Supabase, controllo 19 righe ok.

- 2026-11-29 11:56 · Android: Matteo ha aggiornato da solo l'app sul telefono.

- 2026-11-29 11:56 · TikTok: Matteo ha impostato il nome e l'account Business.

- 2026-11-29 11:55 · NotebookLM: Matteo ha aggiunto le 6 fonti (BRIEF_CANTIERE, DESIGN_HANDOFF, licenze font) al notebook «MoneyTracker App».

- 2026-11-27 18:48 · S-50: prova reale della Protezione avanzata con account di prova su iPhone e Android, tutto ok (dopo fix S-53a). Ok anche S-54/55/56 sui telefoni.

- 2026-11-27 16:12 · S-52s: SQL di protezione FK e riparazione applicato da Matteo su Supabase.

- 2026-11-26 18:23 · S-50p e S-50v: testi del sito (FAQ sicurezza it/en, privacy dell'app it/en) approvati da Matteo e pubblicati su Cloudflare Pages.

- 2026-11-26 13:44 · S-30: traduzioni confermate da Matteo (già ✅ in APPROVAZIONI dal 16/11). Post social: li pubblica Matteo giorno per giorno, non ricordarli più. Apple Developer: ricordarlo solo a ridosso del 6/12.

- 2026-11-26 13:40 · S-50o: Matteo approva le schermate della Protezione avanzata (incluse le 8 nuove «protezione rimossa»).

- 2026-11-26 10:40 · S-50q.1: terzo SQL (rollback atomico) eseguito da Matteo su Supabase, controllo 3 righe ok.

- 2026-11-26 · S-50h2: Matteo ha autorizzato le modifiche a `E2EServer.swift` e `E2EGate.swift`.

- 2026-11-26 10:11 · S-50q: secondo SQL eseguito da Matteo su Supabase, controllo finale 4 righe (colonna key_id, funzione mt_e2e_activate, trigger mt_e2e_state_guard e mt_vault_guard). Inerte finché la protezione è spenta.

- 2026-11-24 23:22 · S-50n: SQL della Protezione avanzata eseguito da Matteo su Supabase, controllo finale 13 righe (8 policy + 5 trigger). Inerte finché nessuno attiva l'opzione.

- 2026-11-24 22:28 · Landing ricaricata su Cloudflare con FAQ sicurezza, privacy aggiornata e Web Analytics (verificato online su 5 pagine). Nota: le pagine hanno 2 codici di misura (il nostro, token b8ce…, e uno iniettato in automatico da Cloudflare, token 4f0c…): innocuo; per tenerne uno solo, togliere il nostro dalle 5 pagine al prossimo caricamento.

- 2026-11-24 22:16 · Android: prova reale del login e della sync su Supabase fatta da Matteo, funziona (S-49).

- 2026-11-24 · `main` portato al redesign (fast-forward, push `6d574da..2364d6e`, ok esplicito di Matteo). Bucktrail Android installata e provata su telefono vero via cavo.

- 2026-11-24 · Ripulita la lista dal capocantiere: chiuse in autonomia S-33 (osservazione), S-39 e S-43 (ok di Matteo in chat), SC-6 (diario metriche popolato), decisioni di pulizia 19/11 (tmp e radice già puliti, copie vecchie del carosello già assenti), traduzioni S-19/S-28/S-6/S-7/S-8 (già ✅), segnalazione strumenti CUA (i test ora girano).

- 2026-11-24 · S-39 traduzioni approvate e S-43 test corretto (ok di Matteo in chat).

- 2026-11-18 · SC-4c: privacy approvata e online, contatti di prova cancellati da Brevo.

- 2026-11-18 · SC-4c: lista d'attesa attiva con double opt-in (Brevo, modello ID 1), email `ciao@bucktrailapp.com`, notifica a Gmail, logo nell'email. Promemoria futuri: chiave API Brevo da rigenerare entro 18/11/2027 (e se resta 90 giorni senza uso); dominio Aruba da rinnovare (calendario 10-15/11/2027).

- 2026-11-18 · SC-4b: landing online su Cloudflare Pages (progetto `bucktrailapp`, caricata a mano da `SOCIAL/landing`), dominio `bucktrailapp.com` e `www` attivi con https. Ogni modifica va ricaricata: Pages, Create deployment, cartella `landing`. Nameserver Aruba → Cloudflare (`melissa`/`randy`). Il form non è ancora attivo (SC-4c).

- 2026-11-18 · SC-4a: dominio `bucktrailapp.com` preso su Aruba (1,83 € il primo anno; prezzo di rinnovo da verificare, scade circa il 18/11/2027). Promemoria 10-15/11/2027 nel calendario (file `.ics` importato).

- 2026-11-16 · Ripulita la lista: rimossi S-26 (collaudo già [x]), S-13e (SQL eseguito), collaudo S-13a/b/c (già [x] 2026-11-14) e il controllo manuale S-23 (superato da S-25: il tap normale ora applica Tutte).

- 2026-11-14 · Collaudo S-12 completato dal collaudatore (01:30, [x]); rimossa richiesta già eseguita.

- 2026-11-14 09:29 · Ripresa Codex completata: eseguiti i sei UI rimasti, note di sospensione sostituite con esito e istruzioni di collaudo.

## S-24 — verifica del blocco sul caso reale
- [x] 📍 Sull'iPhone o sul simulatore dove avveniva il blocco, con la versione contenente le modifiche S-24/S-25. ▶️ Aprire Movimenti, tenere premuto il movimento ricorrente che si bloccava, scegliere Elimina (oppure Ricorrenza), poi Tutte e confermare. Verificare che l'app risponda passando alla tab Home. L'eliminazione conserva le copie già effettuate. ✅ Matteo 2026-11-16 21:49: tutto OK
  ↩️ Riportare questo testo compilato, senza dati personali:
```text
Dispositivo: iPhone / simulatore. Avvio: da icona / da Xcode.
Il blocco su Tutte si ripresenta: sì / no.
Copia: pianificata / già effettuata. Data iniziale serie: …
Se sì: app si chiude / resta ferma / Xcode evidenzia una riga (quale: …).
```
- Autorizzazioni Domain S-24/S-25 e test S-15 ricevute il 2026-11-15; nessuna autorizzazione ulteriore pendente. Già effettuato resta della singola copia (D-010).

- [x] (fatta da Matteo, confermato 2026-11-28) 📍 **Prova reale a due dispositivi (iPhone + Android) con un account di prova** — Android B9 è finito e provato SOLO con un server finto: il Supabase vero non è mai stato toccato. Prima di usarlo con i tuoi dati serve una prova controllata. ▶️ (1) Su iPhone, nell'app, esci dall'account e crea un account NUOVO con un'email di prova (es. una tua seconda casella): è il «account di prova». Aggiungi 2 conti, 5 movimenti, 1 budget, 1 obiettivo e una spesa ricorrente mensile (con una occorrenza modificata «solo questa»). (2) Sul Mac, Terminale, cartella del cantiere: `cd 03_CODICE/bucktrail-android && export JAVA_HOME="$(/usr/libexec/java_home -v 17)" ANDROID_HOME="$HOME/Library/Android/sdk" && ./gradlew installDebug` (l'emulatore o il telefono Android collegato devono essere accesi; ATTENZIONE: così punta a un server finto; per il Supabase vero la installa il capocantiere con `-PsupabaseUrl/-PsupabaseKey`). (3) Su Android: Impostazioni → in fondo «Account» → «Accedi o crea un account» → accedi con l'account di prova. Devono comparire gli stessi conti, movimenti, budget, obiettivi e la serie ricorrente (con l'occorrenza modificata). Se compare l'avviso «Dati già presenti nel cloud» è normale solo se su Android avevi già dati: scegli «Annulla». (4) Su Android aggiungi 1 spesa, modifica un movimento e cancellane uno; su iPhone tira giù per aggiornare e controlla che le tre modifiche ci siano. Poi fai l'inverso (modifica su iPhone, tira giù su Android). (5) Prova l'offline: modalità aereo su Android, aggiungi una spesa, vedi il banner «Offline», riattiva la rete: deve partire da sola. (6) Prova «Esci dall'account» su Android: i dati locali spariscono; riaccedi: tornano. NON provare «Elimina account» sull'account vero. ↩️ Riportami: cosa torna uguale, cosa no (con uno screenshot per ogni differenza) e se qualche movimento è comparso doppio o sparito.
- [x] (non più necessario: prova reale già fatta, 2026-11-28) 📍 **(Facoltativo, più sicuro) Progetto Supabase di prova** — se vuoi non toccare mai il progetto vero: su supabase.com crea un progetto gratuito nuovo, poi Dashboard → SQL Editor → incolla lo schema delle 5 tabelle `mt_*` (ti preparo io lo script se lo chiedi: nel repository non c'è il codice SQL) con le regole RLS `user_id = auth.uid()` e la funzione `delete_own_account`. Poi dammi URL e chiave «anon/public» del progetto di prova (la chiave anon è pubblica per design, la «service_role» NON darmela mai): le userò con `./gradlew installDebug -PsupabaseUrl=… -PsupabaseKey=…` senza modificare il codice iOS. ↩️ Riportami URL e chiave anon del progetto di prova.
- [x] (fatta da Matteo, confermato 2026-11-28) 📍 **Prova delle scorciatoie su un telefono Android** — emulatore verificato; sul telefono vero: tieni premuta l'icona di Bucktrail (compaiono «Aggiungi spesa», «Aggiungi entrata», «Saldo conti»); Impostazioni → «Scorciatoie» → «Aggiungi il widget Saldo» e «Aggiungi il riquadro «Aggiungi spesa»». ↩️ Riportami se widget e riquadro compaiono e se con «oscura importi» acceso il widget nasconde le cifre.


- [x] (2026-12-01 fatto) 📍 **S-94 · Pubblicare il sito aggiornato** — dash.cloudflare.com → Workers & Pages → progetto `bucktrailapp` → «Create deployment» / «Upload assets» → trascina la cartella `SOCIAL/landing` (Desktop/APP/MoneyTracker/SOCIAL/landing) → Deploy. Poi apri https://bucktrailapp.com e https://bucktrailapp.com/en.html su telefono: devono essere uguali a prima. ↩️ Riporta «pubblicato» (o uno screenshot se qualcosa è senza colori/stile).

- [x] (2026-12-01 fatto) 📍 **S-95 · Pubblicare il sito con il nuovo sentiero** — dash.cloudflare.com → Workers & Pages → `bucktrailapp` → «Create deployment» → trascina `Desktop/APP/MoneyTracker/SOCIAL/landing` → Deploy. Poi su telefono scorri a «Perché Bucktrail» su bucktrailapp.com e /en.html. ↩️ «pubblicato, ok» oppure cosa cambiare.
