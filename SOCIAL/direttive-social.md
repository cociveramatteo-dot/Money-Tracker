# Direttive social Bucktrail

**Lettura obbligatoria all’inizio di ogni lavoro social.** Questo è il riferimento operativo. Il [manuale strategico](Bucktrail_Manuale_Strategico_v2.pdf) resta la fonte per idee, format, hook, metriche e cautele (§1.3, §4, §6, §9, §12). Per le funzioni verificare il [documento prodotto](../docs/MoneyTracker.md) e la build corrente. Il [calendario](calendario-v1.md) contiene proposte, approvazioni e storico.

## Regole dal 25/11/2026 (prevalgono su tutto quanto segue)

Perché: sui post 1–8 la visione media è 2–4 s, solo l’1–4% arriva all’ultima slide, 0 salvataggi e 0 condivisioni. Funziona il problema riconoscibile, non il nome della funzione.
- **Slide 1 = situazione concreta o domanda con un numero**, leggibile in meno di un secondo (modello: «App: 13.120 €. Banca: 13.099 €.»). Vietato aprire con il nome di una funzione. Nasce dalla vita di uno studente o giovane lavoratore italiano.
- **Struttura 7–8 slide:** gancio → problema in numeri → 2–4 slide di soluzione con l’app → **slide «Da salvare»** (regola, calcolo o checklist) → chiusura. Le slide 2–3 aprono una curiosità che si chiude solo alla fine.
- **Almeno 1 post su 2 educativo**, con l’app come strumento. Mai investimenti.
- **Didascalia: 2–3 righe**, gancio riformulato + domanda per commentare + invito a salvare o mandare il post. La frase su lista d’attesa e uscita solo in 1 post su 3 («Link in bio» su Instagram, bucktrailapp.com su TikTok).
- **Hashtag sempre gli stessi, massimo 5, identici su TikTok e Instagram:** `#finanzapersonale #risparmio #budget #educazionefinanziaria #gestionespese`. Niente tag inglesi, generici enormi o specifici del post. Questo sostituisce ogni indicazione sul numero di hashtag più sotto.
- **Niente date né orari** in LEGGIMI, istruzioni e calendari: quando pubblicare lo decide Matteo. Conta solo l’ordine (numero progressivo).
- **Musica:** carosello con un suono di tendenza scelto da Matteo in app (lo si segnala nel LEGGIMI).
- **Griglia: 3 post per colore.** 1–3 verde/ambra, 4–6 cobalto, 7–9 terracotta, 10–12 prugna, 13–15 petrolio, 16–18 fucsia, 19–21 ocra, 22–24 lime. Dal 16 si usano colori mai usati prima (palette 6–8 in `caroselli/v2/lib.py`).
- **Serie nuova:** contenuti in `caroselli/v2/posts_s.py` (post 10–24), testi in `meta.py`. Esporta con `python3 SOCIAL/caroselli/v2/esporta.py N` (mai sui post 5–9, già usciti).
- **Misura:** `diario-metriche.csv`. Obiettivi: visione media sopra 5 s, almeno 8% fino all’ultima slide, salvataggi e condivisioni maggiori di 0. Dopo 7 giorni confronto con i post 1–8.

## Prima di preparare ogni nuovo post

1. Aprire e guardare **tutte le slide e tutti i video dei post precedenti**, incluse copertine, chiusure e varianti per canale. Usare i file finali in `clip-social/post-N/pronto/` o recuperare gli export/storico. Registrare nella lavorazione del nuovo post quali numeri e varianti si sono visti, eventuali file mancanti e correzioni emerse. Una lettura dei testi o del codice di generazione da sola non vale come controllo visivo.
2. Confrontare tema, esempio, hook, inquadrature e invito all’azione con lo storico. Correggere gli asset precedenti ancora in lavorazione o destinati al riuso e applicare tutte le correzioni permanenti alla nuova esportazione. Registrare i difetti dei post già usciti e mantenere una copia storica dell’export pubblicato. Eventuali interventi su post online li decide Matteo.
3. Consultare [screen-app-100](screen-app-100/README.md) (unica fonte di screenshot dell'app; le vecchie sono state cancellate il 15/12) e verificare sulla build il percorso e il risultato promesso. **Per ogni post e ogni altro materiale social, se serve una schermata, un importo, uno stato o un’inquadratura diversi, aprire il simulatore, preparare i dati fittizi nell’app e catturare direttamente quello che serve.** Vale anche quando Matteo ha già fornito screenshot. Usare dati coerenti fra le slide, lasciare intatti gli originali e salvare le nuove catture nell’archivio condiviso o nel materiale del post. Coinvolgere Matteo solo se il materiale richiede davvero un dispositivo fisico o il simulatore non permette di produrlo.

## Stile v2 (dal 23/11/2026, Post-5 in poi)

Perché: Matteo ha giudicato la prima serie (Post 5–42) troppo lunga e povera di contenuto per post, e la grafica da migliorare.
- **Meno post, più pieni.** Ogni post unisce più argomenti affini (6–8 slide); niente post «da una sola cosa». Nuovo elenco e mappa dei vecchi post: [calendario-v2](calendario-v2.md). I file v1 stanno in `archivio-v1/` (e in Drive `Da postare/_archivio-v1/`), non si cancellano.
- **Un solo set 1080×1350** per Instagram e TikTok, in italiano, testi nelle zone sicure di entrambi (margini 84/110 px, niente testo importante negli ultimi ~150 px). Niente varianti per piattaforma.
- **Grafica:** si tengono esattamente i fondi secondari delle palette v1 (stessi gradienti, un gruppo ogni tre post). Tutto il resto è nuovo: barra di avanzamento in alto, titoli enormi con parola chiave evidenziata, slide 1 scura con telefono che spunta dal basso e invito «Scorri», teaser («Poi: …») tra le slide, ritmo alternato scuro/chiaro, schemi essenziali (barre, equazioni, carte) solo per 1–2 slide concettuali. Il resto si spiega SUL TELEFONO con catture reali.
- **Chiusura di ogni post (stesso schema):** telefono + laptop con la landing, «Presto su iOS e Android», bucktrailapp.com, invito a iscriversi alla lista d’attesa, seguire, mettere mi piace, condividere, salvare. Nessun claim nuovo.
- **Come si produce:** `SOCIAL/caroselli/v2/` (`lib.py` componenti, `layouts.py` layout, `posts.py` contenuti, `meta.py` titoli/hashtag, `build.py` per renderizzare con Chrome, `esporta.py` per copiare in Drive e scrivere `titolo-e-hashtag.txt` e `LEGGIMI.txt`). Esempio: `python3 SOCIAL/caroselli/v2/build.py 5 && python3 SOCIAL/caroselli/v2/esporta.py 5`.
- **Catture:** dal simulatore iOS con barra di stato forzata (`xcrun simctl status_bar … override --time 9:41 …`), chiaro e scuro (`simctl ui … appearance`), salvate in `screen-app-100/`; il badge demo si cancella in `lib.py`. Si controllano a vista tutte le slide prima di consegnare.

## Tre rubriche

- **Guida alle schermate.** Copertina ricorrente «Guida: HOME», «Guida: MOVIMENTI», ecc. Mostrare dove si trovano i comandi e a cosa serve la schermata. Raccogliere le guide in [guida](guida/README.md).
- **Tutorial di una funzione.** Mostrare partenza, tocchi e risultato. Dedicare un post ai flussi articolati. Raggruppare le funzioni brevi quando risolvono lo stesso problema, come lingue disponibili e percorso per cambiarle.
- **Educazione finanziaria.** Partire da una situazione concreta di gestione di entrate, spese o budget. Chiudere mostrando la schermata o l’azione utile in Bucktrail. Dichiarare gli esempi. Evitare investimenti, consigli personalizzati e promesse di risparmio.

## Grafica e controllo prima della consegna

- **Ogni telefono raffigurato nei post deve essere lo stesso iPhone del Post-2**, con Dynamic Island nera centrata, cornice nera sottile e angoli arrotondati. Uniformare la barra di stato a 9:41, segnale, 5G e batteria al 59%. Vale per entrambe le piattaforme, le copertine e tutti i telefoni nelle slide di confronto. Usare le schermate reali nelle cornici.
- Prendere la composizione dal Post-1 e la varietà delle slide di spiegazione dal Post-2. **Due sole inquadrature per ogni telefono.** L’iPhone intero, sempre in verticale, può stare al centro, di lato o in basso. L’iPhone che spunta da sotto deve essere tagliato soltanto dal bordo inferiore della slide. Vietati strisce, zoom che isolano frammenti e ritagli ai lati o in alto. Mostrare la schermata senza riquadri aggiunti, contorni, frecce, zoom sostitutivi o altri segni che evidenziano parti dell’interfaccia.
- **Più dell’80% delle slide di ogni lotto deve mostrare Bucktrail**, con catture reali di Matteo o del simulatore. Mostrare direttamente sul telefono il campo, il tocco o il risultato. Per un calcolo o un percorso che richiede uno schema a sé, usare una slide senza telefono e tornare all’app nella slide successiva. Identificare le schermate di contesto e gli esempi se l’asset non mostra esattamente il passaggio illustrato.
- **Contare i gruppi di tre dal Post-1**, per dare ritmo alla griglia. I Post-1–3 condividono la base scura con sfumatura verde e ambra e i fondi avorio dei primi due post pubblicati. Cambiare palette dai Post-4–6 e poi ogni tre, con sfumature più vive e contrasto sufficiente per leggere i testi. Si possono riprendere palette già usate. Tenere tipografia e logo coerenti. Variare posizione e scala del telefono, sfondi chiari e scuri e slide di confronto quando aiutano a raccontare il passaggio. La copertina è ricorrente per le guide e facoltativa per gli altri post. Nei video mostrare mani e iPhone. La musica viene scelta da Matteo in piattaforma.
- **Aprire con un problema, una decisione o una sorpresa riconoscibile.** Usare una situazione concreta, far vedere l’azione nell’app e chiudere con il risultato: quanto resta nel budget, quale pagamento è già previsto o quanto manca a un obiettivo. Spiegare attraverso l’esempio che cosa rende Bucktrail utile. Usare un solo invito all’azione principale adatto alla fase del lancio. Quando pertinente, dire solo «Gratis al lancio» (vedi regola prezzo più sotto).
- Rimuovere ogni icona, banner o badge «MODALITÀ DEMO» visibile nelle catture pubblicate. Mantenere il logo Bucktrail. Usare solo dati di esempio, eliminare notifiche, nomi, email e altri dati personali. Scrivere «Dati di esempio» anche in copertina quando si vedono importi dimostrativi dell’app. Conservare intatti gli screenshot sorgente.
- Controllare che la tab bar sia al fondo dell’iPhone intero con il solo margine di sicurezza e che i ritagli siano intenzionali. Usare la stessa schermata solo se serve a dimostrare un passaggio diverso.
- Aprire ogni export sul formato di destinazione. Controllare ordine, testi e importi leggibili, margini, ritaglio della griglia Instagram, CTA e link di ciascun canale. Le schermate devono rispecchiare la build reale. «Cambio valuta» va spiegato secondo il comportamento verificato, senza implicare conversioni automatiche.
- Posizionamento Bucktrail: conti e movimenti personali in un’unica app, design Sentiero, sezioni chiare, tutto in un’app sola al posto di tanti strumenti. **Prezzo: si dice solo «Gratis al lancio» (EN: «Free at launch»).** Vietato scrivere o far intendere «senza abbonamento», «nessun abbonamento», «4,99», «una tantum», «si paga una volta», «gratis per sempre», qualsiasi cifra di prezzo futuro o la promessa che chi scarica gratis resterà gratis. Evitare «definitiva», concorrenti per nome e affermazioni non verificate su cloud, privacy o IA. Adeguare la CTA alla disponibilità effettiva dell’app e al link attivo sul canale.

## Comunicazione sul lancio

- **Nota 11/12/2026 (decisione di Matteo, in `.cantiere/DECISIONI.md`):** Bucktrail è gratis al lancio per tutti, Wallet incluso; un abbonamento potrebbe arrivare in futuro, senza prezzo né tempi decisi. Per questo i vecchi claim su prezzo e abbonamento sono ritirati da landing, direttive e materiali ancora da pubblicare: si comunica solo ciò che è vero oggi.

- Nelle caption e nelle chiusure dei prossimi post di lancio usare «In arrivo su iPhone e Android. Iscriviti alla lista d’attesa.». Identificare le catture come anteprima iPhone quando la piattaforma è rilevante. Verificare il link della lista d’attesa su ciascun profilo.
- Il collegamento bancario è una funzione prevista dopo il lancio, facoltativa per conto e limitata alle banche supportate. Sui social si può proporre un sondaggio sulle banche da valutare. La versione web resta fuori dalla comunicazione corrente.

## Calendario, approvazione e consegna

- Alternare guide, tutorial ed educazione. Pianificare 1–2 post per giorno di pubblicazione. Quando ce ne sono due, usare rubriche e argomenti diversi. Un post extra entra solo su richiesta di Matteo.
- Il 20/11 Matteo ha approvato il piano in blocco a condizione che copra tutta l’app. Preparare le scalette e i materiali senza chiedere un nuovo ok per ogni post. Usare la mappa di copertura del calendario, verificare funzioni e catture sulla build e registrare lo stato. Concordare con Matteo date, slot e pubblicazione.
- Preparare `istruzioni-post/post-N.txt` con ordine, titolo per TikTok, caption, i 5 hashtag fissi, link e passi di pubblicazione (senza date né orari: vedi le regole dal 25/11/2026). Omettere la musica dalle istruzioni: ci pensa Matteo. Esportare con `python3 SOCIAL/esporta-post.py N` in «Il mio Drive/Da postare/post-N/». Verificare che contenga solo i file da pubblicare e il LEGGIMI. Matteo pubblica. Registrare link e metriche nel diario.
