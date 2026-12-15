# PER MATTEO — le cose che aspettano te

Le scrivono le IA del cantiere, sempre con istruzioni complete (AGENTS.md §6.13). Quando una è fatta, la spostano
in "Fatte" con la data. `riprendiamo` e il checkpoint te le ricordano, in ordine.

## Da fare

### 1. Installare la 2.0 COCI con la rifinitura del 15 dicembre
📍 Collega l'iPhone al Mac con il cavo e sbloccalo. ▶️ Scrivi in chat «reinstalla COCI» (va sopra l'app, senza cancellarla: i dati restano). La firma dura 7 giorni. ↩️ «si apre» o il messaggio che compare.

### 2. Provare le novità sull'iPhone (dopo l'installazione)
📍 iPhone, app Bucktrail. ▶️ 1) Statistiche: tocca un mese, poi tocca un punto qualsiasi: si chiude; 2) Home: tocca il sentiero, poi fuori: la nuvoletta sparisce; 3) tieni premuta un'icona in basso: lo scuro copre tutto lo schermo; 4) passa a un'altra app: nell'elenco delle app la schermata è sfocata; 5) apri un foglio, scorri e trascina giù la tastiera. ↩️ «va bene» o cosa non va (con uno screenshot).

### 3. Sito sulla 2.0 COCI: guardarlo e caricarlo
📍 Finder, cartella `Desktop/APP/MoneyTracker/SOCIAL/landing`. ▶️ Apri `index.html`, `en.html`, `privacy.html` e `termini.html` (testi aggiornati, datati 15/12). Poi dash.cloudflare.com → Workers & Pages → `bucktrailapp` → «Create deployment» → trascina la cartella `landing` → Deploy. ↩️ «pubblicato» o cosa cambiare.

### 4. Comando Siri «Bilancio Sentiero» (nome vecchio, quando vuoi)
Il nome è quello del comando rapido salvato su iCloud, non un testo dell'app. 📍 iPhone, app Comandi. ▶️ Rinomina il comando (es. «Saldo Bucktrail») → Condividi → Copia link iCloud. ↩️ Mandami nome e link: aggiorno app (7 lingue), sito e documento.

### Bucktrail sull'iPhone di Marta (installata il 2026-12-12 10:14)
1. 📍 iPhone di Marta. ▶️ Impostazioni → Generali → VPN e gestione dispositivi → profilo di Marta → Autorizza, poi apri Bucktrail. ↩️ «si apre» o il messaggio che compare.
2. La firma dura 7 giorni. ▶️ Collega quel telefono e scrivi «reinstalla COCI a Marta» (l'account di Marta deve essere ancora in Xcode). Sopra l'app, senza cancellarla.

### DECISIONE: accesso con Apple e Google (S-89)
Oggi l'app si usa con account email e password; il sito non promette più Apple e Google. ▶️ Quando vuoi accenderli dimmelo: preparo il lavoro e rimetto i due capitoli in privacy e termini. ↩️ La data o «dopo il lancio».


### MAIL DI CONFERMA E RESET PASSWORD — ✅ provata dal vivo il 2026-12-10 20:59
Reset password: mail arrivata, pagina aperta, nuova password scelta, «Fatto» (Matteo). Pagine caricate su Cloudflare, Site URL e due modelli salvati su Supabase.
✅ Password di `cociveramatteo@gmail.com` già cambiata da Matteo (2026-12-10).
Restano:
1. 📍 **Posta in uscita con Brevo** (prima del lancio): Supabase → Authentication → SMTP Settings → Custom SMTP, mittente `ciao@bucktrailapp.com`. Oggi le mail partono dal mittente standard di Supabase (poche all'ora, rischio spam). ▶️ Chiedimi «prepara SMTP» e ti guido. ↩️ fatto.
2. ✅ 2026-12-10 provata da Matteo su Android (reset e registrazione funzionano) — ~~Prova della conferma registrazione~~: serve creare un account nuovo (es. con l'indirizzo `cociveramatteo+prova1@gmail.com`, arriva nella tua posta). ▶️ Dimmi «provo la registrazione».
3. **Apple «Nascondi la mia email»**: registrare `bucktrailapp.com` nel portale Apple Developer («Sign in with Apple for Email Communication») quando accendi il login. Schema Google in Info.plist ancora `DA-COMPLETARE`.
4. ✅ 2026-12-10: COCI con «Cambia password» e nuova registrazione installata su iPhone di matthew e su 2 Android. Android: per aggiornare usa `.cantiere/strumenti/installa-coci-android.sh` (chiedi «reinstalla COCI Android»). L'iPhone di Matteo non serve (deciso da Matteo il 2026-12-10).

### ANDROID: card Sentiero compatta — in pausa (Matteo, 2026-12-11: ora non gli importa)

### BUCKTRAIL PERSONALE (2026-12-03)
1. 📍 iPhone. ▶️ Usa Bucktrail «2.0 COCI» (in Impostazioni → Versione deve leggersi «2.0 COCI»). NON premere Run in Xcode. ✅ 2026-12-11 reinstallata dal checkpoint (scade entro ~18/12); prima 2026-12-07 da d67c821, dati verificati da Matteo: ora la firma scade intorno al 14/12 (rinnovare prima con «reinstalla COCI»). Regola generale: La firma gratuita scade al più tardi ogni 7 giorni: collega il telefono e chiedi in chat «reinstalla COCI» (senza cancellare l'app, così i dati restano), e poi di nuovo a ogni scadenza. ↩️ cosa non va.

### S-83 · Prove delle novità del 7 dicembre — ✅ 2026-12-11 confermate da Matteo (tutto funziona; le aveva già date)

### S-83 · Collaudo dei Conti collegati dopo l’aggiornamento COCI

✅ 2026-12-05: provati da Matteo i casi 1–3 e 11–14. Gli altri (4–10, 15–17) sono casi limite, non confermati.

**Dove.** In Bucktrail attiva la **Modalità Demo**, verifica **Impostazioni → Automazioni → Notifiche banca → Ricevi bozze** e apri **Conti collegati**. Devono esserci i conti digitali impilati; «Contanti» resta fuori. Indichiamo con **A** il conto corrente demo e con **B** un altro conto digitale demo. In **Comandi** riusa «Prova banca» con l’azione Bucktrail **Registra da notifica**, campo **Testo** impostato su «Chiedi ogni volta». Lascia **Titolo** e **Data** vuoti. Usa una riga di testo per esecuzione. Imposta il campo **App** come indicato; gli esempi usano EUR.

| # | App | Testo da incollare / azione | Risultato atteso |
|---|---|---|---|
| 1 | Banco collaudo link | `Pagamento carta ***7554 12,40 EUR presso CAFFE ROMA` | Prima bozza con conto vuoto. Scegli A, lascia attivo «Conserva l’identificativo…» e conferma. In Conti collegati → A compare una carta **7554 da verificare**. |
| 2 | Banco collaudo link | `Pagamento carta ***7554 8,30 EUR presso CAFFE ROMA` | Prima di verificare la regola, la bozza resta da assegnare. In Conti collegati → A apri 7554 e premi **Verifica e salva**. Riapri la stessa bozza: A compare con il lucchetto. |
| 3 | Banco collaudo link | Sulla bozza precedente, apri **Gestisci associazione**, modifica il collegamento 7554 da A a B e verifica/salva. | Tornando alla bozza compare B con il lucchetto. Il movimento da €12,40 già registrato rimane su A. Per proseguire puoi riportare la regola su A. |
| 4 | Banco collaudo link | `Pagamento carta ***8899 7,60 EUR presso PANETTERIA ROMA` | Conto vuoto anche se la sorgente è la stessa. Per provare l’uso una tantum, scegli A e disattiva «Conserva l’identificativo» prima di confermare. Nessuna osservazione 8899 per questo test. |
| 5 | Banco collaudo link B | `Pagamento carta ***7554 9,40 EUR presso CAFFE ROMA` | Stesse ultime cifre, sorgente diversa: conto vuoto. |
| 6 | Banco collaudo link | Aggiungi manualmente **Conto o IBAN 7554 → B** per la stessa App. Invia `Bonifico ricevuto 15,00 EUR sul tuo conto ••••7554 da LUCA ROSSI`. | Entrata, conto B bloccato. Un pagamento con **carta 7554** continua a indicare A. |
| 7 | Banco collaudo link | `Bonifico inviato 20,00 EUR verso LUCA ROSSI, IBAN ••••7554, causale giroconto` | Uscita ordinaria verso altri. L’IBAN di Luca e «giroconto» in causale lasciano il conto da scegliere e non creano un collegamento. |
| 8 | Banco collaudo link | `Bonifico inviato 21,00 EUR dal tuo conto ••••7554 verso IBAN ••••9876` | Il proprio conto B è bloccato. Il suffisso del beneficiario resta fuori dalle associazioni del proprio conto. |
| 9 | Banco collaudo link | Crea una seconda regola verificata **carta 7554 → B** per la stessa sorgente. Invia `Pagamento carta ***7554 11,20 EUR presso CAFFE ROMA`. | Con due destinazioni verificate entrambe le regole sono da rivedere e la bozza ha il conto vuoto. Disattiva la regola duplicata e riapri la bozza: torna A con il lucchetto. |
| 10 | Banco collaudo link | `Pagamento 10,00 EUR carta ***7554 oppure carta ***8899 presso BAR` | Identificativi incompatibili nella stessa notifica. Il campo resta vuoto e il messaggio chiede revisione. |
| 11 | Banco collaudo link | Aggiungi **Conto o IBAN 6344 → A**. Invia `Giroconto 25,00 EUR dal tuo conto ••••6344 al tuo conto ••••7788`. | Giroconto con «Da» = A bloccato e «A» ancora da scegliere. Aggiungi **Conto o IBAN 7788 → B** e riapri: entrambi bloccati. Conferma solo in Demo. In Movimenti una sola riga da €25, nessun segno né categoria, saldi −25/+25. |
| 12 | Banco collaudo link | `Bonifico inviato 26,00 EUR. Giroconto. TRN: AB12345678977. Dal tuo conto ••••6344 al tuo conto ••••7788` e poi `Bonifico ricevuto 26,00 EUR. Giroconto. TRN: AB12345678977. Dal tuo conto ••••6344 al tuo conto ••••7788` | Conferma il primo dalla cassetta. Nel secondo premi **Collega avviso**: una sola riga e nessuna nuova variazione dei saldi. Cambia il TRN in entrambi i testi se ripeti il test. |
| 13 | Banco collaudo fonte unica | In A aggiungi «Sorgente dedicata a una carta», inserisci esattamente questo nome App, conferma il perimetro e salva. Invia `Pagamento carta 8,10 EUR presso BAR`. | Perimetro esplicito, pagamento carta senza suffisso: A con lucchetto. |
| 14 | Banco collaudo fonte unica | `Pagamento carta di credito **** 12 EUR presso BAR`, poi `Pagamento carta 9,10 EUR presso BAR`. | La carta illeggibile non applica la regola. La regola passa a **Da rivedere** e anche il successivo pagamento senza suffisso resta vuoto. Riattivala solo dopo aver verificato il perimetro. |
| 15 | Banco collaudo fonte unica | `Bonifico ricevuto 18,00 EUR da LUCA ROSSI` | Una sorgente dichiarata per una sola carta non assegna il conto su un bonifico e va a revisione. |
| 16 | Banco collaudo link | `Addebito mensile carta 150,00 EUR`, poi `Pagamento PayPal con carta 7,00 EUR presso CAFFE ROMA`. | L’addebito cumulativo richiede revisione e segnala il possibile giroconto di regolamento. Un wallet senza strumento di addebito certo lascia da scegliere il conto. |
| 17 | Banco collaudo link | Crea un conto demo temporaneo, associa **carta 7711** a quel conto, poi archivialo. Invia `Pagamento carta ***7711 6,10 EUR presso BAR`. | Il conto archiviato resta consultabile a parte nel catalogo. Il suo collegamento non blocca un conto in bozza. |

**Sul telefono.** Prova per primi 1–3 e 11–14. Usa il resto per i casi limite. Riporta il numero della prova e se il conto era vuoto, bloccato o errato, e se in Movimenti c’è la riga attesa. Scarta le bozze sintetiche rimaste prima di uscire dalla Demo. Per gli avvisi veri maschera numeri completi e codici autentici.

### S-83 · Casi del filtro bancario base

**Preparazione.** In Bucktrail apri Impostazioni → Automazioni → Notifiche banca e verifica che «Ricevi bozze dalle notifiche bancarie» sia attivo. Per confermare esempi fittizi usa la modalità Demo, con due conti demo e senza spostare soldi veri. La «Cassetta bozze» è nella stessa schermata delle notifiche.

**Invio.** Nell’app Comandi crea un nuovo comando rapido chiamato «Prova banca». Aggiungi l’azione Bucktrail «Registra da notifica». Per «Testo» scegli «Chiedi ogni volta», nel campo «App» scrivi «Banco prova A» e lascia vuoti Titolo e Data. Per la sola seconda notifica del giroconto cambia App in «Banco prova B». Incolla una riga di esempio per esecuzione, poi apri «Cassetta bozze».

| Prova | Testo da incollare | Risultato da verificare |
|---|---|---|
| 1. Pagamento e associazione carta | `Saldo disponibile 90,00 EUR. Pagamento 12,40 EUR carta ***6344 presso CAFFE ROMA` | Uscita di €12,40, nome breve, nessun Portafoglio implicito. In modifica scegli un conto demo, lascia «Conserva l’identificativo» e conferma. Verifica la nuova associazione in Conti collegati prima della prova 2. |
| 2. Stessa carta, importo diverso | `Pagamento 8,30 EUR carta ***6344 presso CAFFE ROMA` | Nella nuova bozza è proposto il conto scelto al punto 1. Se hai corretto nome o categoria e lasciato attivo il promemoria esercente, verifica anche la proposta di quei campi. |
| 3. Bonifico a un’altra persona | `Bonifico inviato 40,00 EUR verso LUCA ROSSI` | Uscita ordinaria. Il nome resta breve e il conto va scelto se manca un’associazione. |
| 4. Bonifico da un’altra persona | `Bonifico ricevuto 15,00 EUR da LUCA ROSSI` | Entrata ordinaria. Nessun abbinamento automatico a un credito esistente in questa fase. |
| 5a. Giroconto in uscita | `Bonifico inviato 25,00 EUR. Giroconto. TRN: AB12345678977` | In modifica «Trasferimento tra conti». Imposta due conti demo distinti, annota i loro saldi e conferma. In Movimenti compare una sola riga «Trasferimento» da €25, senza segno né categoria. I saldi cambiano di −25/+25. |
| 5b. Secondo avviso dello stesso giroconto | `Bonifico ricevuto 25,00 EUR. Giroconto. TRN: AB12345678977` | Usa «Banco prova B», apri la bozza e verifica «Giroconto già registrato» con i conti già selezionati. Premi «Collega avviso». Rimane una sola riga e i saldi non cambiano una seconda volta. Se ripeti il test con un giroconto nuovo, cambia il TRN in entrambe le righe. |
| 6. Importo mancante e valuta estera | `Pagamento carta presso NEGOZIO; saldo disponibile (importo: EUR 321,50); commissione (importo: EUR 4,75)` oppure `Pagamento 20,00 USD presso CAFFE ROMA` con app in EUR | Nel primo avviso saldo e commissione non diventano l’importo. Nel secondo la valuta estera richiede l’importo equivalente nella valuta dell’app. |
| 7. Preautorizzazione e contabilizzazione | `Preautorizzazione pagamento 100,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345` poi `Pagamento contabilizzato 83,00 EUR presso HOTEL ROSSI; ID operazione ABC-12345` | Stesso nome App per entrambi. Prima «In attesa di contabilizzazione». Poi una sola bozza confermabile da €83. |
| 8. Rimborso e OTP | `Rimborso 17,00 EUR presso HOTEL ROSSI` e, a parte, `Il tuo codice OTP è 482913. Non condividerlo` | Rimborso come entrata di €17. Nessuna bozza di movimento per l’OTP. |
| 9. Pagamenti simili | Invia due volte la stessa notifica sintetica di pagamento a breve distanza e controlla prima di confermare. | Possibile doppione da rivedere. Questa prova usa Comandi e non identifica la riconsegna del medesimo evento di sistema. |

**Movimenti e Home.** Sempre in Demo, crea da Movimenti → + → Trasferimento tra conti un giroconto con titolo «Fondo viaggio», importo €37 e «Già effettuato» disattivato. In Movimenti appare una sola riga, senza segno né categoria. Saldi correnti, saldo futuro, statistiche, spese fisse e budget non variano. Poi apri Home. Nella card Sentiero vedi il badge «Da recuperare» su due righe se ci sono crediti inclusi, senza il riepilogo dei pianificati. Il saldo atteso continua a comparire quando applicabile.

**Prova reale.** Esci da Demo dopo aver chiuso o scartato gli esempi di prova. Usa l’automazione già funzionante con i prossimi avvisi della tua banca. Puoi lasciarli in cassetta. Riporta tipo, conto proposto, importo, titolo e cosa ti aspettavi. Maschera IBAN, numeri completi e codici autentici.

### S-80hero · Crediti nella card Sentiero

1. **Home in Demo, con un credito aperto.** Tocca il badge «Da recuperare», anche sull’icona. Verifica l’apertura di **Movimenti → Da rimborsare → Aperti** e confronta l’importo con la riga del credito.
2. **Impostazioni → Crediti da recuperare → Includi nelle previsioni.** Ripeti con ON e OFF. Con OFF il badge resta visibile e cliccabile, mentre l’importo del credito è escluso da «Saldo atteso a fine mese» e da «A conti fatti» in Conti. Se non ci sono altri pianificati, il badge resta senza una riga di saldo atteso superflua.
3. **Crediti azzerati.** Con tutti i crediti Demo saldati, il badge sparisce. Con saldi nascosti, la cifra del badge è oscurata e il collegamento continua a funzionare. Con caratteri di accessibilità, titolo e importo del badge devono restare leggibili.

### S-80lock · Schermata di privacy

1. **Blocco app ON, con Face ID/Touch ID o codice attivo.** Apri un foglio modale con un importo, per esempio «Aggiungi spesa». Fai lo swoosh e fermati nell’app switcher. Nella scheda Bucktrail devono vedersi solo simbolo e nome, anche se il foglio era aperto.
2. **Rientro e annullamento.** Torna in Bucktrail e annulla lo sblocco. La copertura rimane. Deve apparire «Sblocca», leggibile anche in tema scuro. Non deve ripartire da solo il prompt. Tocca «Sblocca» e autenticati: ritorna al foglio aperto.
3. **Centro Notifiche senza uscire dall’app.** Apri e chiudi il Centro Notifiche. Al ritorno, se Bucktrail non è andata in background, il foglio torna visibile senza una nuova richiesta.
4. **Secondo giro rapido e VoiceOver.** Ripeti swoosh e rientro due volte, anche a prompt aperto. Il ritorno non deve mostrare i dati prima dello sblocco del ciclo corrente. Se usi VoiceOver, mentre la copertura è attiva scorri tra gli elementi e verifica che non legga importi o pulsanti della schermata sotto.
5. **Blocco OFF.** Disattivalo nelle impostazioni e ripeti il passaggio all’app switcher e il rientro. L’app non deve mostrare una schermata di blocco né richiedere lo sblocco locale.

### E2E · Protezione avanzata: promemoria (2026-11-27)
- Nella versione pubblicata (Release) la Protezione avanzata c'è SEMPRE: non c'è niente da «accendere» prima del lancio.
- Nelle build di prova da Xcode (Debug) è nascosta apposta. 📍 Per vederla: Xcode → Product → Scheme → Edit Scheme… → Run → Arguments → «Arguments Passed On Launch» → + → `-E2EEnabled YES` → Close → ▶︎ Run (resta solo sul tuo Mac, non va in git).
- Sul tuo account VERO non è attiva. ▶️ Quando vuoi attivarla: prima Impostazioni → Esporta dati (backup), poi Impostazioni → Protezione avanzata → Attiva, con Bucktrail chiusa su Android; salva frase e chiave di recupero fuori dal telefono. ↩️ Dimmi com'è andata.



## Fatte
- 2026-12-05 · Matteo conferma su iPhone che la riga con il conto verificato in «Modifica bozza» funziona nella COCI da `5508d01`.
- 2026-12-04 16:07 · Matteo conferma su iPhone spesa ed entrata via Siri e Tocco posteriore.
- 2026-12-04 15:54 · Matteo conferma su iPhone il pulsante + di «Bilancio Sentiero» nella riga Saldo conti.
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
