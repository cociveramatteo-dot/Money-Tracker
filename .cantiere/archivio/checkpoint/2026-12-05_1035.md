# CHECKPOINT — MoneyTracker (Bucktrail)
**Data** 2026-12-05 10:35 · **Tag** `checkpoint-2026-12-05-1035` · **Responsabile** Codex · checkpoint completo

## Siamo qui

- Bucktrail **2.0 COCI build 3** da `5508d01` installata sopra l’app sull’iPhone. Matteo ha confermato Siri, Tocco posteriore, ricezione bancaria e correzione della riga del conto verificato.
- Filtro bancario, Conti collegati, giroconti a riga unica, badge Sentiero e copertura privacy sono integrati su `redesign-sentiero`. Questo checkpoint è il punto di riunione su `main`.
- S-83 resta aperto per notifiche reali e rettifiche del filtro. Il progetto della memoria personale S-83n è salvato nelle §§22–23 della specifica. L’implementazione condivisa con il resto dell’app viene dopo il filtro.

## Fatto dall’ultimo checkpoint

| Quando | Chi | Cosa |
|---|---|---|
| 4 dicembre, pomeriggio | Codex, Matteo | Spesa ed entrata via Siri, Tocco posteriore e saldo «Bilancio Sentiero» verificati. Ricerca e inventario della memoria S-83n in `a8077eb`, `e025797`, `8ed1b2b`. |
| 4 dicembre, sera | Codex | Bozze con conto e direzione espliciti, importi e titoli separati, autorizzazioni e conferme ripetute, valuta e identificativi. Giroconti manuali e da notifica a riga unica e secondo avviso collegabile (`cb082bf` → `9d4d2f7`). |
| 4 dicembre, sera | Antigravity | Badge «Da recuperare» apre i crediti e resta visibile con previsione OFF. Copertura privacy immediata su iOS e Android (`4ee03f0`, `3eac853`, `7ae0eb4`). |
| 5 dicembre, mattina | Codex | Integrati Conti collegati, collaudo privacy e build firmata (`ed1e409`, `375bb52`, `3d42f91`). Due rami di reparto già recepiti tramite commit equivalenti. |
| 5 dicembre, 10:27 | Codex, Matteo | Riga del conto verificato compattata e collaudata su simulatore e su iPhone (`5508d01`, `ac63c91`). |
| 5 dicembre, checkpoint | Codex | Corretto un test iOS rimasto ancorato alla vecchia previsione dei giroconti. Aggiornati verbale, manuale Markdown e PDF, pagella, grafo e catalogo del magazzino. |

## Stato di salute

| Controllo | Esito | Note |
|---|---|---|
| Build iOS | 🟢 | Release personale installata e verificata da CoreDevice, pagamento e giroconto con conto bloccato verificati nel test UI e nelle catture. |
| Test iOS | 🟢 | 623 test superati in 135 suite. Primo giro interrotto su StoreKit nel simulatore. Nel secondo giro escluse la suite StoreKit e le suite di stress banca/E2E. |
| Build, lint e test Android | 🟢 | `assembleDebug`, `lintDebug`, `testDebugUnitTest` riusciti. 634 test superati, 3 saltati, nessun errore lint. Collaudi strumentali del blocco app e della Home documentati in CONSEGNA. |
| Guardiano web | 🟡 | Rapporto 5 dicembre 10:08. Zero errori, due risposte Instagram `429`, nessun cambiamento visivo. |
| Pagella misurata web | 🟡 | 97/100. Lingue web 61/100. Misurazione web separata dal collaudo dell’app nativa. |
| Lingue app | 🟢 | Test delle chiavi banca nelle sette lingue e testi del blocco e del conto verificato nel collaudo mirato. |
| Sicurezza | 🟢 | Copertura sopra i fogli su iOS e `FLAG_SECURE` su Android verificati. Controllo delle credenziali più comuni sui 561 blob in uscita prima di questo checkpoint senza riscontri. |
| Ordine e spazio | 🟡 | 2,6 GB di cantiere, 22 GB liberi sul Mac al controllo. Due file `.DS_Store` rimossi dal banco, `99_DA_SMISTARE` vuota. Nessuna risorsa originale spostata. |
| Grafo | 🟢 | 14.037 nodi, 33.334 relazioni. Copie pre-rilievo, catture e log nel magazzino. |

## Collaudo del lavoro integrato

- **Integrità dei dati e regole.** Associazioni bancarie verificate solo per conti attivi del profilo, conto incerto da selezionare, secondo avviso collegato senza nuova variazione dei saldi. I giroconti programmati rimangono fuori dalla previsione. I conti coinvolti si aggiornano a movimento effettuato.
- **Architettura e prestazioni.** Normalizzazione, risoluzione e conferma separate. Conti collegati, filtro e vista condividono la stessa risoluzione. I vettori del filtro verificano anche il tempo massimo per campione. Nessuna modifica allo schema SwiftData o Room in questo intervallo.
- **Robustezza e UX.** Verificati ammontare, valuta, deduplicazione, autorizzazioni, casi ambigui e ripetizione della conferma. La copertura privacy supera modali e cicli di sblocco sovrapposti. La riga del conto bloccato è compatta sia nel pagamento sia nel giroconto e conserva l’accesso a «Gestisci associazione».
- **Strumenti.** Collaudo statico con zero errori e avvisi preesistenti di cache e sorgenti Supabase. L’analisi raw del magazzino tratta i nomi Swift/Xcode come fuori standard, mentre le regole del progetto li ammettono.

## Struttura e ripresa

- `BankNotificationEngine` elabora la notifica. `BankInboxStore` conserva le bozze. `BankAccountDirectory` e `BankDraftAccounts` associano un identificativo verificato al conto del profilo. `BankTransferDraft` e il servizio di conferma coordinano il giroconto e il collegamento al secondo avviso.
- `ProjectionRules` esclude i giroconti pianificati. `HomeHeroCard` e il corrispondente flusso Android mostrano i crediti residui a prescindere dall’impostazione di previsione.
- `AppLockGate` gestisce la copertura privacy sulle due piattaforme. Grafo e report sono in `graphify-out/`.

## Prossimi lavori

1. S-83 filtro · verificare con notifiche reali disponibili e completare rettifiche e aggiornamenti di operazioni confermate (§23).
2. S-83n memoria personale · partire dall’inventario dei segnali confermati (§22), integrare uno store locale per profilo e il servizio condiviso. La sincronizzazione resta una decisione separata.
3. Tenere le verifiche di COCI sul telefono in `PER-MATTEO.md`. Partire dalle verifiche ancora applicabili per crediti e privacy. I passi già confermati sono in «Fatte».

## Copie e confini

- GitHub ospita codice, documentazione e tag sul ramo `main` oltre al ramo di lavoro. Il magazzino ospita il bundle Git, il catalogo e le evidenze private in `02_RISORSE/lavorate/collaudo-2026-12-05-s83-s80/`. Il bibliotecario segnala sei fonti allineate.
- Nessun worktree aperto. Conservati i rami storici e il lavoro di stress sospeso. Pubblicazione store e social in pausa secondo le decisioni già registrate.
