# Alternative non-PSD2 per importare i movimenti bancari (iOS + Android, sviluppatore singolo in Italia, stato 2026)

> Note di ricerca, 2026-11-30. 15 ricerche e letture web. Dove un'informazione viene da una sola fonte di terze parti o da un forum, è segnalato. Le informazioni da conoscenza pregressa (non verificata online in questa sessione) stanno solo in "Inferences" o "Gaps", indicate come tali.

## 1. Android NotificationListenerService (notifiche di banca e pagamenti) e lettura SMS

### Takeaway
È tecnicamente la via più potente su Android ed è usata da app di finanza pubblicate su Play (es. Wallet di BudgetBakers, solo per le notifiche di Google Pay). Però porta più controlli in revisione su Play (bisogna giustificarla, secondo i report anche con un video), è bloccata per le app installate fuori dagli store («impostazioni con restrizioni» da Android 13) e, da Android 15, nasconde le notifiche con OTP ai listener non «fidati». READ_SMS è di fatto vietato alle app di budget.

### Cited Findings
- Per estendere il servizio bisogna dichiararlo nel manifest con il permesso BIND_NOTIFICATION_LISTENER_SERVICE; l'utente concede l'accesso a mano nelle impostazioni di sistema — [Android Developers: NotificationListenerService](https://developer.android.com/reference/android/service/notification/NotificationListenerService)
- Un resoconto di uno sviluppatore Flutter (expense tracker): Google «rifiuta attivamente» le app che non giustificano questo uso speciale, e all'invio serve un video che mostri perché il servizio è necessario. Indica anche READ_SMS come «fortemente limitato», motivo per cui gli expense tracker leggono le notifiche invece degli SMS — [Medium, Owino Jumah](https://medium.com/@owinojumahjerome/how-i-built-a-privacy-first-auto-expense-tracker-in-flutter-without-the-read-sms-api-6c7c66d56af5) (fonte singola, non è testo ufficiale delle regole)
- Un altro progetto open source segnala che i notification listener ricevono «più controlli» su Google Play e prevede un audit dedicato prima della pubblicazione — [GitHub qoody issue #28](https://github.com/theprinceraj/qoody/issues/28)
- Regola generale Play: si possono chiedere solo i permessi e le API sensibili necessari alle funzioni principali promosse nella scheda dello store; l'app deve funzionare anche se l'utente rifiuta un permesso limitato — [Play Console Help, Permissions policy](https://support.google.com/googleplay/android-developer/answer/9888170?authuser=6); esempio di rifiuto per la policy SMS/Registro chiamate — [MIT App Inventor community](https://community.appinventor.mit.edu/t/google-play-console-rejected-again-my-trapon/120868)
- Le app con funzioni finanziarie devono compilare in Play Console il modulo «Financial features declaration» — [Play Console Help 13986130 / Financial Services](https://support.google.com/googleplay/android-developer/answer/13986130)
- Una dichiarazione privacy che non corrisponde al comportamento dell'app e al modulo Data safety è causa di rifiuto o sospensione — [GitHub tomich78/notification-listener PR #1](https://github.com/tomich78/notification-listener/pull/1)
- Esempio su Play: Wallet di BudgetBakers usa l'accesso alle notifiche solo per registrare i pagamenti dalle notifiche di Google Pay (legge commerciante, importo e valuta e crea la transazione). Funzione disattivata di default, contenuto delle notifiche mai caricato fuori dal dispositivo — [BudgetBakers support](https://support.budgetbakers.com/hc/en-us/articles/27357560590098-Notification-Access-Permission)
- Android 13 «Restricted Settings»: alle app installate senza l'API di installazione dei negozi viene negato l'accesso ad Accessibilità e Notification Listener. L'utente può sbloccarlo da Info app → ⋮ → «Consenti impostazioni con restrizioni» — [Kaspersky](https://kaspersky.com/blog/android-restricted-settings/49991); [CleanBrowsing](https://cleanbrowsing.org/support/mobile/disable-restricted-settings-android)
- Android 15 «Enhanced Confirmation Mode» (allowlist precaricata in fabbrica): le fonti non concordano se sia attivo. Android Authority (set. 2024) dice «non ancora distribuito», CleanBrowsing lo dà per introdotto — [Android Authority](https://androidauthority.com/android-15-restricted-settings-sideloading-3481098); [CleanBrowsing](https://cleanbrowsing.org/support/mobile/disable-restricted-settings-android)
- Android 15: le notifiche con codici 2FA/OTP sono classificate come «sensibili» da Android System Intelligence; ai listener «non fidati» arriva «Sensitive notification content hidden». Il permesso necessario (RECEIVE_SENSITIVE_NOTIFICATIONS) è di livello sistema — [Android Authority](https://androidauthority.com/android-15-two-factor-authentication-codes-3492585); [KDE bug 495146](https://bugs.kde.org/show_bug.cgi?id=495146); [KDE bug 497676](https://bugs.kde.org/show_bug.cgi?id=497676)
- Android 16 toglie in automatico le notifiche con OTP dalla schermata di blocco (osservato nella Developer Preview 1) — [Android Authority](https://www.androidauthority.com/android-16-sensitive-notifications-lock-screen-3501564)

### Inferences
- Le notifiche di pagamento ordinarie (es. «Pagamento di 12,50 € presso X») normalmente non contengono OTP, quindi la redazione di Android 15 dovrebbe colpirle poco. Il classificatore però è euristico: possono esserci falsi positivi con notifiche che includono codici numerici. Va provato con le app delle banche italiane.
- Non risulta un modulo di dichiarazione dedicato al Notification Listener (diverso da SMS/Registro chiamate o All files access). In pratica il controllo passa per la policy generale sui permessi, la Data safety, la Financial features declaration e la revisione umana. Da verificare nella policy Play corrente, perché la pagina ufficiale non è emersa nelle ricerche.
- Copertura in Italia: la funzione dipende da quanto è ricco il testo delle notifiche push di ogni banca (Intesa, UniCredit, Fineco, Revolut, N26, Hype, PayPal, Satispay, Google Wallet). Serve un parser per ogni app (pattern regex o LLM sul dispositivo) e il formato cambia senza preavviso.
- UX: buona, quasi in tempo reale. Mancano però le operazioni senza notifica (addebiti diretti SDD, bonifici in entrata se la banca non li notifica). Va abbinata alla riconciliazione con un export periodico.
- Per MoneyTracker (oggi solo iOS) vale solo se e quando si farà una versione Android.

### Gaps
- Testo ufficiale aggiornato della policy Play 2025-2026 sul Notification Listener: non trovato, solo resoconti di sviluppatori.
- Cashew, Money Lover, Walnut e axio: nessuna fonte trovata su come leggono notifiche o SMS nel 2025-2026. Prima dei cambi di policy del 2019 Walnut e axio erano noti per leggere gli SMS (conoscenza pregressa, non verificata).
- Stato reale di Enhanced Confirmation Mode su Android 15/16/17 nel 2026.

## 2. iOS: notifiche di altre app, automazione «Transazione» di Comandi, trigger SMS, App Intents

### Takeaway
Su iOS un'app non può leggere le notifiche di altre app. La strada ufficiale è l'automazione personale di Comandi «Transazione» (Wallet): passa importo, commerciante, carta e nome a un App Intent della tua app. È usata da molte app (Wallet di BudgetBakers, Spent, TravelSpend, WalletPal), ma l'utente deve configurarla a mano ed è a volte inaffidabile. Una guida di terze parti dice che iOS 27 aggiunge un trigger «Notifica» generico, con titolo, sottotitolo e corpo di qualsiasi app: se confermato, è la novità più importante del 2026.

### Cited Findings
- Configurazione: Comandi → Automazione → Wallet/Transazione. I campi Importo e Commerciante si mappano su «Input comando». Così fa Wallet di BudgetBakers — [BudgetBakers support](https://support.budgetbakers.com/hc/en-us/articles/26593713953554)
- I campi disponibili da «Input comando» sono solo Transaction, Card, Merchant, Amount e Name — [Apple Discussions](https://discussions.apple.com/thread/256252606)
- Affidabilità: sviluppatori segnalano timeout del trigger in attesa della notifica Wallet — [Apple Developer Forums 765516](https://developer.apple.com/forums/thread/765516); automazioni che non partono — [Forum 773745](https://developer.apple.com/forums/thread/773745); Commerciante/Importo che arrivano vuoti o a 0.0 con App Intent — [Forum 797233](https://developer.apple.com/forums/thread/797233)
- Non si può provare nel Simulatore; senza una carta configurata il pulsante «Avanti» resta disattivato — [Forum 746889](https://developer.apple.com/forums/thread/746889)
- Altre app che lo usano: Spent ([guida](https://ripwallet.notion.site/How-to-connect-Spent-and-Apple-Pay-English-26db26e639ea805b9557f6812f87f576)); TravelSpend, che richiede i dati cellulare attivi per Wallet ([help](https://help.travel-spend.com/shortcuts--automation/ignQHsp85RQDsig2QwVcdX/set-up-apple-pay-automation/7tL8XfjBceg4D7mQeiSK2V)); il trigger esiste da iOS 17 ([iDrop News](https://www.idropnews.com/ios-17/this-new-ios-17-shortcut-will-help-you-keep-track-of-your-spending/197589/))
- Nuovo trigger «Notifica» in iOS 27 (fonte singola di terze parti): si sceglie l'app sorgente (anche Wallet, «any app»), e titolo, sottotitolo e corpo arrivano come Input comando a un'app compatibile — [WalletPal guide](https://walletpalapp.github.io/apple-shortcuts-notification-trigger.html). Non verificato su documenti Apple.
- La cronologia in Wallet, secondo la banca o l'emittente, può mostrare solo le operazioni fatte con il dispositivo in uso — [Macitynet](https://www.macitynet.it/come-visualizzare-la-cronologia-delle-transazioni-con-apple-pay-su-iphone-e-apple-watch/)

### Inferences
- Il trigger «Transazione» si attiva solo per i pagamenti Apple Pay contactless/in-app fatti con le carte in Wallet. Non vede bonifici, addebiti diretti, prelievi o pagamenti con la carta fisica. Copre quindi una parte delle spese quotidiane, non tutto il conto.
- In Italia Apple Pay è supportato da quasi tutte le banche citate (Intesa, UniCredit, Fineco, N26, Revolut, Hype, Poste, ING). Il trigger dipende da Wallet, non dalla banca, quindi dovrebbe funzionare in Italia. Nessuna fonte però lo conferma esplicitamente per l'Italia.
- Da conoscenza pregressa (non verificata in questa sessione): le automazioni personali dei trigger «Transazione» e «Messaggio» si possono impostare per partire subito, senza conferma (opzione «Esegui immediatamente» da iOS 17). Il trigger «Messaggio» filtra per mittente o testo contenuto, e passa il contenuto del messaggio: utile per le banche che mandano SMS di avviso movimenti.
- Per MoneyTracker (SwiftUI) serve un AppIntent «Aggiungi transazione» con parametri importo (stringa da convertire in Decimal, attenzione a virgola e simbolo €), commerciante, carta e nome, più una schermata guida per configurare l'automazione. Costo zero, nessuna approvazione Apple.
- Da conoscenza pregressa: iOS non offre API per leggere notifiche di altre app (sandbox). L'unica eccezione è ANCS per accessori Bluetooth, non utilizzabile da un'app iPhone su sé stessa.

### Gaps
- Conferma ufficiale Apple del trigger «Notifica» in iOS 27 (dati passati, conferma, privacy).
- Formato dell'importo passato in locale italiano (es. «12,50 €» vs numero) e comportamento con valute estere.

## 3. Apple FinanceKit

### Takeaway
Non disponibile in Italia/UE al 2026: solo Stati Uniti (Apple Card, Apple Cash, Savings) e Regno Unito (open banking tramite Wallet, iOS 18.4+). Richiede un entitlement concesso per bundle ID a un'app nella categoria Finanza distribuita su App Store USA o UK. Oggi è inutile per utenti italiani.

### Cited Findings
- USA: iOS 17.4+, dati da «Apple Card (escluso Apple Card Family)», «Apple Cash» e «Savings» — [Apple Developer FinanceKit](https://developer.apple.com/financekit)
- UK: iOS 18.4+, «usa l'open banking per accedere ai dati finanziari nel Regno Unito» da Barclays, Barclaycard, First Direct, Halifax, HSBC, Lloyds, M&S Bank, MBNA, Monzo, Nationwide, NatWest, RBS, Santander — [Apple Developer FinanceKit](https://developer.apple.com/financekit)
- Requisiti: entitlement richiesto dall'Account Holder, concesso per bundle ID. L'app deve stare nella categoria Finanza, essere distribuita su App Store per iPhone in USA o UK e offrire strumenti di gestione finanziaria (patrimonio netto, andamento spese, budget) — [Apple Developer FinanceKit](https://developer.apple.com/financekit)
- La pagina non menziona UE né Italia, né le Wallet Orders — [Apple Developer FinanceKit](https://developer.apple.com/financekit)

### Inferences
- La pagina non distingue tra account individuale e organizzazione: uno sviluppatore indipendente con app in categoria Finanza su store USA/UK dovrebbe poter fare richiesta. Gli utenti italiani però non avrebbero dati.
- Se Apple estendesse il modello UK (open banking dentro Wallet) all'UE, FinanceKit diventerebbe l'opzione migliore a costo zero per un'app iOS. Va controllato a ogni WWDC.

### Gaps
- Nessun annuncio trovato di espansione UE/Italia nel 2025-2026.

## 4. Google Wallet: API dei dati di transazione per app di terzi

### Takeaway
Non è emersa nessuna API pubblica di Google Wallet o Google Pay che dia a terzi le transazioni dell'utente. L'unica via osservata è leggere le notifiche di Google Pay con il Notification Listener, come fa BudgetBakers.

### Cited Findings
- Wallet di BudgetBakers registra le transazioni leggendo le notifiche di pagamento di Google Pay, non tramite API — [BudgetBakers support](https://support.budgetbakers.com/hc/en-us/articles/27357560590098-Notification-Access-Permission)

### Inferences
- Le API Google Wallet note (Passes API per biglietti e tessere, Google Pay API per incassare) servono a emettere o incassare, non a leggere lo storico. È conoscenza pregressa, non riverificata.

### Gaps
- Non ho trovato una dichiarazione ufficiale di Google che escluda un'API per lo storico.

## 5. Export dalle banche italiane, estratti conto via email, parsing delle email (Gmail API)

### Takeaway
Molte banche permettono l'export manuale dei movimenti da web: UniCredit in XLS, CSV, QIF e PDF; Poste in Excel e PDF. È la base più solida per un importatore CSV/XLS/QIF con profili per banca, a costo zero e legale. La lettura automatica delle caselle Gmail via OAuth invece richiede scope «restricted» e una valutazione CASA annuale a pagamento (circa 540 $/anno per il Tier 2, dato da forum): poco sostenibile per uno sviluppatore singolo. Meglio un indirizzo di inoltro dedicato o il foglio di condivisione.

### Cited Findings
- UniCredit (area web): pulsanti EXPORT XLS, EXPORT CSV, EXPORT QIF IT, EXPORT QIF EN, EXPORT PDF per la lista movimenti — [Aranzulla](https://www.aranzulla.it/come-scaricare-lista-movimenti-unicredit-1549884.html)
- Poste Italiane/BancoPosta (sito web): elenco movimenti esportabile in Excel («Scarica Excel») o PDF. Dall'app secondo la fonte non si scarica la lista in PDF — [Aranzulla](https://www.aranzulla.it/come-scaricare-estratto-conto-poste-italiane-1871982.html)
- Intesa Sanpaolo: le FAQ trovate parlano dell'archivio degli estratti conto, non di un export CSV. Esiste un'API «Lista Movimenti» (fino a 18 mesi), ma è nel portale PSD2/sviluppatori, quindi fuori perimetro — [Intesa FAQ conti](https://www.intesasanpaolo.com/content/internetbanking/it/faq/common/faqHome/conti.privati.html); [Intesa API Lista Movimenti](https://psd2.intesasanpaolo.com/content/connect/it/homepage/documenti-sviluppo/api-lista-movimenti-.html)
- Revolut (personale): export CSV dall'app, con lamentele perché mancano descrizioni, categorie e orari esatti, la data è quella di contabilizzazione e dal 2021 manca il cambio — [Revolut Community 2045](https://community.revolut.com/t/export-transaction-list-with-more-information/2045); [Revolut Community 210423](https://community.revolut.com/t/since-october-2021-csv-exports-stopped-including-exchange-rate-information/210423); [Revolut Community 4158](https://community.revolut.com/t/exporting-transactions-uses-wrong-date/4158)
- Gmail API: gli scope restricted richiedono una valutazione di sicurezza annuale (CASA) da un ente approvato quando i dati passano da un server di terzi. Il tier dipende da numero di utenti e scope, e può solo salire — [Google restricted scope verification](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification); [Google Cloud Help, Security Assessment](https://support.google.com/cloud/answer/13465431?hl=en)
- Costo (forum, non verificato): il self-scan per il Tier 2 non sarebbe più possibile; tariffa scontata con TAC Security di 540 $ per il Tier 2, all'anno — [Google Groups, Apps Script community](https://groups.google.com/g/google-apps-script-community/c/XgsHT2Fr7u8); discussione per sviluppatori indipendenti — [Latenode community](https://community.latenode.com/t/is-casa-tier-2-assessment-necessary-for-all-gmail-api-apps-options-for-indie-developers/22861)

### Inferences
- Dal testo di Google («accesso ai dati da o attraverso un server di terzi»), un'app che legge Gmail solo sul dispositivo, senza server, potrebbe evitare la CASA, ma resta la verifica OAuth degli scope restricted. Da confermare con Google prima di investire.
- Alternativa senza OAuth: l'utente imposta nella banca gli avvisi movimenti via email e un filtro di inoltro automatico verso un indirizzo dell'app (servizio di inbound parse). Questo però richiede un backend e porta dati finanziari su un server: implicazioni GDPR. Su iOS, in alternativa, l'utente condivide l'email o il PDF con l'app dal foglio di condivisione, tutto in locale.
- Importatore file: CSV, XLS e QIF (UniCredit), Excel (Poste), CSV (Revolut, N26 e altri) coprono gran parte dei conti italiani con un importatore «a profili». Il più utile resta OFX/CAMT.053, ma le banche retail italiane raramente lo offrono ai privati (non verificato).

### Gaps
- Formati di export non verificati in questa sessione per Fineco, Hype, ING, N26, Trade Republic, PayPal (PayPal offre i «report attività» CSV da web secondo conoscenza pregressa, non verificata).
- Quali banche italiane mandano avvisi movimenti per email con dettagli (oggi la tendenza è push in app o SMS a pagamento): nessuna fonte trovata.
- Prezzo CASA ufficiale 2026.

## 6. API o webhook personali di Revolut, N26, Wise, PayPal e Trade Republic

### Takeaway
Nessuna fintech offre ai privati in UE un'API ufficiale per leggere i propri movimenti. Wise ha i token personali, ma in UE/UK per PSD2 non danno estratti conto né saldi. Revolut ha l'API solo per Business. PayPal Transaction Search è pensata per account business. Trade Republic e N26 hanno solo librerie non ufficiali (pytr), fragili e a rischio di violare i termini: non adatte a un'app pubblica.

### Cited Findings
- Wise: i token personali valgono per il proprio account business, limitati a quote, destinatari, trasferimenti e batch. «EU/UK: per PSD2 non si possono finanziare trasferimenti né vedere gli estratti conto via API con un token personale» — [Wise docs, Personal API tokens](https://docs.wise.com/guides/developer/auth-and-security/personal-api-token)
- Revolut Business API: lettura delle transazioni (massimo 1.000 per richiesta) — [Revolut Developer, retrieve transactions](https://developer.revolut.com/docs/guides/manage-accounts/accounts-and-transactions/retrieve-transactions). Per i conti personali l'accesso API è limitato (guida di terze parti che suggerisce l'automazione del browser) — [Anchor Browser](https://anchorbrowser.io/hub/revolut-data-export-automation-api)
- PayPal Transaction Search API: restituisce lo storico del proprio account. Per usarla per conto di terzi bisogna far parte del partner network. Si attiva nelle impostazioni della REST app — [PayPal Developer](https://developer.paypal.com/docs/integration/direct/transaction-search/). Secondo una guida di terze parti PayPal non rilascia più credenziali REST per conti personali (aggirabile passando a business) — [Streams Manager guide](https://streamsmanager.gitbook.io/streams-manager/configuration/settings/payment-gateways/paypal-settings/generating-paypal-rest-credentials)
- Trade Republic: pytr è una libreria per l'API privata, non affiliata. Comando `export_transactions` (CSV) e download dei documenti PDF; login con telefono e PIN; può rompersi quando TR cambia la piattaforma — [GitHub pytr-org/pytr](https://github.com/pytr-org/pytr); [PyPI pytr](https://pypi.org/project/pytr/)

### Inferences
- Per un'app consumer queste API non scalano: ogni utente dovrebbe creare credenziali sviluppatore (PayPal), avere un conto business (Revolut) o fidarsi di un client non ufficiale (pytr, N26). Le librerie non ufficiali richiedono di gestire le credenziali bancarie dell'utente: grave rischio di sicurezza, di violazione dei termini e di rifiuto in revisione App Store. Da scartare per MoneyTracker.
- Se mai, sono utili come funzioni avanzate opzionali per utenti esperti: incollare un token Wise o PayPal per il proprio account.

### Gaps
- N26: non trovate fonti 2025-2026 sulle API non ufficiali né sui rischi (blocco account, 2FA). Da conoscenza pregressa N26 ha da tempo un'API privata usata da progetti GitHub, spesso rotta da SCA.
- Satispay: non verificato se esista un'API per privati (la Satispay Business API è per esercenti, conoscenza pregressa).

## 7. OCR di screenshot, Live Text, foglio di condivisione, altre vie creative

### Takeaway
Piano B universale e a costo zero: l'utente condivide con l'app uno screenshot della lista movimenti, un PDF di estratto conto o una notifica, e l'app estrae le righe con l'OCR sul dispositivo. Funziona con ogni banca, ma è semi-manuale e richiede un controllo dell'utente prima di salvare.

### Cited Findings
- Nessuna fonte specifica trovata in questa sessione su app di budget con OCR di screenshot bancari o sui dati del 730 precompilato.

### Inferences
- iOS: il framework Vision (VNRecognizeTextRequest, OCR sul dispositivo, italiano supportato) e la Share Extension permettono «Condividi → MoneyTracker» da Foto, PDF e Mail, senza server né costi (conoscenza pregressa della piattaforma). Il PDF dell'estratto conto mensile, scaricabile da tutte le banche, è la fonte più completa e stabile per riconciliare.
- 730 precompilato e area riservata dell'Agenzia delle Entrate: contengono solo spese detraibili e dati fiscali annuali, non i movimenti. Non adatti al tracciamento.
- Satispay, PayPal e Google Pay mandano notifiche e ricevute email: rientrano nelle vie notifiche (Android) e condivisione/inoltro email.

### Gaps
- Precisione dell'OCR sulle liste movimenti delle app bancarie italiane (date relative come «Ieri», segni +/−, importi con virgola) da misurare con un prototipo.

---

### Classifica operativa per MoneyTracker (sintesi delle inferenze, da validare)
| Via | Piattaforma | Costo | Copertura IT | UX | Rischio |
|---|---|---|---|---|---|
| Automazione Comandi «Transazione» + AppIntent | iOS | 0 | Tutte le carte in Apple Pay, solo pagamenti Apple Pay | Configurazione una tantum, poi automatica | Basso (affidabilità variabile) |
| Trigger «Notifica» iOS 27 (se confermato) | iOS | 0 | Qualsiasi app bancaria con push | Come sopra | Da verificare |
| Import CSV/XLS/QIF/PDF a profili + Share Extension | iOS/Android | 0 | Alta (export manuale web) | Manuale, periodico | Basso |
| OCR screenshot/PDF sul dispositivo | iOS/Android | 0 | Universale | Semi-manuale | Basso |
| Notification Listener | Android | 0 | Alta (push banche) | Automatica | Medio (revisione Play, parser fragili) |
| Gmail OAuth | entrambe | ~540 $/anno CASA (forum) | Dipende dalle email della banca | Automatica | Alto (costo, verifica) |
| FinanceKit | iOS | 0 | Nessuna in IT (2026) | — | — |
| API non ufficiali (pytr, N26) | — | 0 | Singole fintech | — | Alto (ToS, credenziali) |
