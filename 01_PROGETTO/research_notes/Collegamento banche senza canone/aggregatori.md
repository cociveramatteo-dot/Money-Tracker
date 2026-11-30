# Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026)

> Ricerca del 2026-11-30. Molte fonti sono blog/comparatori di terze parti (alcuni con interessi commerciali): indicato caso per caso. Nessun listino ufficiale è stato trovato per Tink, TrueLayer, Yapily, Powens, Enable Banking (produzione), Salt Edge, Fabrick, CBI Globe. Limite: diversi siti (openbankingtracker.com) hanno risposto 429 e non sono stati letti.

## Quali provider offrono oggi un piano gratuito o a consumo, senza canone fisso, adatto a qualche centinaio di collegamenti?

### Takeaway
Per un'app multi-utente (centinaia di utenti diversi) **nessun** provider verificato offre oggi un piano gratuito o pay-as-you-go senza contratto: GoCardless/Nordigen ha chiuso le nuove iscrizioni (luglio 2025), Enable Banking è gratis solo in "restricted mode" per i propri conti personali, e Tink/TrueLayer/Yapily/Powens/Salt Edge sono a preventivo con minimi mensili. L'unica offerta self-service a consumo trovata è **open-banking.io** (€3/mese il primo conto + €1/mese per conto aggiuntivo), ma è un prodotto piccolo, con fonte di parte, e la copertura italiana non è verificata.

### Cited Findings
**GoCardless Bank Account Data (ex Nordigen)**
- La pagina ufficiale dice: "New signups for Bank Account Data are currently disabled." — [GoCardless](https://bankaccountdata.gocardless.com/new-signups-disabled)
- "From July 2025 onwards, GoCardless has stopped accepting new Bank Account Data accounts… if you are an existing user, your account should continue to work." — [Actual Budget docs](https://actualbudget.org/docs/advanced/bank-sync/gocardless/)
- Alcune guide parlano di prodotto "in dismissione", ma non esiste una dichiarazione ufficiale di chiusura: non verificato — [riepilogo ricerca su openbankingtracker/banksync](https://banksync.io/alternatives/gocardless-bank-account-data)
- Al momento dell'acquisizione (luglio 2022) Nordigen dava accesso gratuito a oltre 2.300 banche in 31 paesi; pagina BankSync aggiornata il 22/11/2026 conferma iscrizioni chiuse — [BankSync](https://banksync.io/alternatives/gocardless-bank-account-data)
- Il blog dev.to (agosto 2026) dice che il vecchio piano gratuito è stato tolto e che non esiste un listino pubblico per Bank Account Data (prezzo a trattativa) — [dev.to, J. Frandsen](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab) (l'autore è fondatore di open-banking.io, conflitto d'interesse dichiarato)

**Enable Banking**
- Changelog ufficiale ottobre 2026: "Restricted applications let anyone build with Enable Banking using their own bank accounts for personal use." Da fine ottobre 2026 le app restricted per uso personale sono assistite solo da un assistente AI; i partner e le aziende in prova hanno supporto umano — [Enable Banking changelog ott. 2026](https://enablebanking.com/blog/2026/16/11/changelog-october-2026-675wa)
- La modalità restricted si attiva collegando i propri conti nel Control Panel; l'API restituisce solo i conti collegati dallo sviluppatore — [Firefly III docs](https://docs.firefly-iii.org/tutorials/data-importer/eb/); [issue TrackMyWealth #263](https://github.com/hugiFreezy0815/TrackMyWealth/issues/263)
- Per rendere il servizio disponibile ad altri serve un contratto; un'istanza ospitata multi-utente è fuori dalla modalità restricted — [issue TrackMyWealth #263](https://github.com/hugiFreezy0815/TrackMyWealth/issues/263)
- Produzione: "Since April 2026" prezzi solo tramite modulo "Get a Quote" (volumi AIS/PIS, paesi); nessun listino pubblico — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- Fattura minima mensile con quota inclusa, importo non pubblicato; produzione piena richiede contratto + KYB — [riepilogo comparatori rfp.wiki/softwr](https://www.rfp.wiki/financial-services-banking-fintech/open-banking-platforms/enable-banking); [softwr](https://www.softwr.com/pricing/enable-banking) (fonti deboli)
- Non trovato nessun piano personale/self-service a pagamento oltre al restricted mode e all'offerta a preventivo (l'offerta ~900 €/mese per startup citata nel brief non è stata ritrovata in fonti pubbliche).

**open-banking.io (unico self-service a consumo trovato)**
- "€3/month covers your first connected account, then €1/month per additional connected account" (IVA inclusa), nessun costo per chiamata, wallet prepagato, chiavi di produzione all'iscrizione senza chiamata commerciale, nessun certificato eIDAS/QWAC richiesto al cliente; solo AIS — [dev.to (autore = fondatore)](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab); [mcpservers.org](https://mcpservers.org/hi/servers/open-banking-io)

**Ponto (Isabel Group / Ibanity)**
- Abbonamento mensile "per linked account", sconto automatico oltre 10 conti, prova gratuita di 14 giorni; "use our API for free to integrate your bank account into your own software" (paghi l'uso); "more than 1700 banks", senza paesi elencati — [Ponto customer paying model](https://myponto.com/en/pricing/customer-paying-model/)
- Prezzi indicati da altre pagine: 4 €/mese per conto (anche documentazione Odoo) vs 1 €/conto + 0,03 €/transazione in una vecchia pagina campagna Ibanity — dati in conflitto — [ricerca su myponto/ibanity/odoo](https://campaigns.ibanity.com/connect-bank-accounts-to-your-software-with-pontos-api-integrations-for-saas-providers); [Odoo docs](https://www.odoo.com/documentation/saas-17.1/pt_BR/applications/finance/accounting/bank/bank_synchronization/ponto.html)

**Tink (Visa)**
- Pagina prezzi ufficiale: piani Standard ed Enterprise, "Contact us", prezzi personalizzati — [Tink pricing](https://tink.com/pricing)
- Blog di terze parti: ~0,50 €/utente connesso/mese per transazioni, 0,25 € per verifica conto — non verificati e forse vecchi — [blog Finexer su Tink](https://blog.finexer.com/tink-pricing/)
- "Hard to get a number below a four-figure monthly commitment"; i piccoli sviluppatori vengono rimandati a programmi partner — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)

**TrueLayer**
- `truelayer.com/pricing` restituisce 404 (agosto 2026); produzione via commerciale; piani starter storicamente ~150–300 GBP/mese + extra a chiamata (dato non verificato) — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- TrueLayer è attivo in Italia (lancio, partner di Revolut per l'open banking in Italia) — [TrueLayer blog](https://truelayer.com/blog/italy-launch); [FF News](https://ffnews.com/newsarticle/revolut-launches-open-banking-in-italy-in-partnership-with-truelayer/)

**Yapily**
- Piani di produzione d'ingresso ~200–500 GBP/mese, chiavi solo dopo un colloquio — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- "Yapily Connect" citato come opzione con licenza dell'aggregatore per team — [openbankingtracker guide (snippet)](https://www.openbankingtracker.com/guides/free-open-banking-apis)

**Plaid (EU)**
- A consumo, "often USD 0.30 to 1.00 per connected account per month", ma minimi mensili ~500–2.000 USD; produzione via commerciale; prezzi EU "enterprise" — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)

**Salt Edge**
- Sandbox gratis, produzione a prezzo personalizzato, storicamente mid-market — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- Risposta ricevuta da Matteo (registrata nel repo, commit `adbb9ea`): solo aziende, minimo 1.000 €/mese, contratto 3 anni; programma self-service annunciato per Q1 2027 — fonte interna (git log del progetto), non verificata pubblicamente.

**Powens (ex Budget Insight)**
- Un solo piano, prezzo personalizzato, prova gratuita su richiesta di demo; Capterra: "Contact vendor" — [Software Advice](https://www.softwareadvice.com/product/347231-Powens/); [Capterra](https://www.capterra.com/p/247868/Powens/reviews/); [Powens pricing](https://www.powens.com/products/pricing/)

**Klarna Kosma**
- Il marchio Kosma è stato ritirato a luglio 2023; Klarna ha detto che il business di connettività continua ("absolutely not true" che chiuda). Notizia del 2023: possibilmente superata — [Finextra](https://www.finextra.com/newsarticle/42716/klarna-ditches-open-banking-brand); [Tech.eu](https://tech.eu/2023/07/31/klarna-scraps-open-banking-brand-klarna-kosma/)

**Fabrick / CBI Globe (Italia)**
- CBI Globe: portale API riservato a PSP registrati (AISP/PISP/CISP) con certificato eIDAS: non accessibile a un privato — [CBI Globe FAQ](https://cbiglobe.com/Faq/L/1); [Registrazione TPP](https://www.cbiglobe.com/Registrazione-TPP/L/1)
- Fabrick è istituto di pagamento autorizzato da Banca d'Italia, licenza AISP/PISP, offre AISP "as a service" per aziende non bancarie; nessun prezzo pubblico — [Regione Lombardia e015](https://www.e015.regione.lombardia.it/site/adherent-detail?id=1488); [EconomyUp](https://www.economyup.it/?p=138465)

**Altro**
- BankSync (prodotto consumer, non API): 7 USD/mese, fino a 5 collegamenti, aperto a privati, UK + 28 paesi SEE — [BankSync](https://banksync.io/alternatives/gocardless-bank-account-data)
- Accesso diretto PSD2 alle banche: serve licenza AISP propria + QWAC eIDAS stimato 3.000–8.000 €/anno (stima senza fonte) — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)

### Inferences
- Per un'app iOS distribuita ad altri utenti con centinaia di collegamenti, oggi le strade realistiche sono: (a) contratto a preventivo (Enable Banking, Tink, Yapily, Salt Edge dal 2027 self-service?) con minimi da centinaia/migliaia di €/mese; (b) open-banking.io a ~1 €/conto/mese, se la copertura italiana e i termini per app mobile lo consentono; (c) Ponto a ~4 €/conto/mese se copre l'Italia (non verificato).
- Il "restricted mode" di Enable Banking è perfetto per Matteo che collega i SUOI conti per test/uso personale, ma non per la distribuzione ad altri utenti.

### Gaps
- Nessun listino ufficiale per Enable Banking produzione, Tink, TrueLayer, Yapily, Powens, Fintecture, Token.io, Kontomatik, Bridge (Bankin'), finAPI, Moneyhub, Mastercard Open Banking (ex Aiia), Finexer: non ricercati a fondo per limite di chiamate o senza risultati.
- Offerta Enable Banking ~900 €/mese per startup non ritrovata in fonti pubbliche.
- Salt Edge self-service Q1 2027: nessuna fonte pubblica trovata (solo nota interna).

## Quali accettano privati / sviluppatori singoli senza azienda?

### Takeaway
Solo Enable Banking (restricted mode, solo per i propri conti) accetta esplicitamente privati senza contratto; open-banking.io è self-service senza chiamata commerciale ma non è chiaro se richieda un'azienda. Tutti gli altri richiedono KYB/contratto aziendale; CBI Globe richiede licenza PSP.

### Cited Findings
- Enable Banking restricted mode: "anyone… using their own bank accounts for personal use" — [Enable Banking changelog](https://enablebanking.com/blog/2026/16/11/changelog-october-2026-675wa)
- Enable Banking produzione piena: contratto + KYB — [softwr](https://www.softwr.com/pricing/enable-banking) (fonte debole)
- Salt Edge: solo aziende (risposta a Matteo, commit `adbb9ea`, fonte interna)
- open-banking.io: chiavi di produzione all'iscrizione, nessun certificato richiesto — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- CBI Globe: accesso solo dopo registrazione come TPP con certificato eIDAS — [CBI Globe FAQ](https://cbiglobe.com/Faq/L/1)
- GoCardless descritto come prodotto per aziende, e comunque chiuso — [BankSync](https://banksync.io/alternatives/gocardless-bank-account-data)
- Tink "geared toward businesses ready to commit to a commercial relationship rather than hobby projects" — [startupik](https://startupik.com/tink-open-banking-platform-for-developers/)

### Inferences
- Senza partita IVA, Matteo può usare solo il restricted mode di Enable Banking (sui suoi conti). Per pubblicare la funzione ad altri utenti servirà con ogni probabilità una ditta/partita IVA e un contratto.
- Tutti i provider "licence-as-a-service" (Enable Banking, Tink, Yapily, TrueLayer, Salt Edge, Fabrick) operano con la loro licenza AISP: non serve una licenza propria, ma serve un contratto con loro.

### Gaps
- Requisiti esatti di open-banking.io (persona fisica ammessa? termini d'uso da app mobile?) non verificati.
- Ponto: la pagina non dice se un privato può abbonarsi.

## Prezzo reale per collegamento al mese a bassi volumi

### Takeaway
Cifre pubbliche o semi-pubbliche: open-banking.io ~1 €/conto/mese (+3 € base); Ponto 4 €/conto/mese (vecchia pagina: 1 € + 0,03 €/transazione); Tink ~0,50 €/utente/mese ma con impegni da migliaia di €/mese; Plaid 0,30–1,00 USD/conto ma minimi 500–2.000 USD; TrueLayer/Yapily starter ~150–500 GBP/mese; Salt Edge minimo 1.000 €/mese. Per qualche centinaio di collegamenti il costo effettivo per conto con i grandi provider è dominato dal minimo mensile.

### Cited Findings
- open-banking.io: €3/mese primo conto, €1/mese ogni conto aggiuntivo, IVA inclusa — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab); [mcpservers.org](https://mcpservers.org/hi/servers/open-banking-io)
- Ponto: "as low as 4€ per month" per conto, sconto 50% da 10 conti (snippet), 14 giorni di prova — [Ponto](https://myponto.com/en/pricing/customer-paying-model/); in conflitto con 1 €/conto + 0,03 €/transazione — [Ibanity campaign](https://campaigns.ibanity.com/connect-bank-accounts-to-your-software-with-pontos-api-integrations-for-saas-providers)
- Tink: ~€0,50/utente connesso/mese (non verificato) — [Finexer blog](https://blog.finexer.com/tink-pricing/); impegno mensile a 4 cifre — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- Plaid: 0,30–1,00 USD/conto/mese, minimi 500–2.000 USD/mese — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- TrueLayer 150–300 GBP/mese storico; Yapily 200–500 GBP/mese — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- Salt Edge: minimo 1.000 €/mese, 3 anni (fonte interna, commit `adbb9ea`)

### Inferences
- Esempio con 300 conti: open-banking.io ≈ 3 + 299 × 1 ≈ 302 €/mese; Ponto ≈ 300 × 4 = 1.200 €/mese (o meno con lo sconto); Salt Edge ≥ 1.000 €/mese per 36 mesi. Calcoli indicativi su prezzi non confermati.

### Gaps
- Prezzi ufficiali di quasi tutti i provider grandi non sono pubblici: servono preventivi.

## Copertura delle banche italiane, uso da app mobile, durata consenso e profondità storico

### Takeaway
Enable Banking ha la copertura italiana più documentata (molte banche via CBI Globe, storico oltre 90 giorni da ottobre 2026). Il consenso PSD2 dura tipicamente fino a 180 giorni, poi va rinnovato con SCA. Nessuna fonte trovata chiarisce esplicitamente i termini sull'uso da client mobile per i vari provider.

### Cited Findings
- Enable Banking (ott. 2026): estensione del consenso per storico oltre 90 giorni sulla maggior parte delle banche italiane via CBI Globe; prima lo storico era limitato a 90 giorni; può servire una seconda SCA. Banche citate: Intesa Sanpaolo, BancoPosta, Monte dei Paschi, Banco BPM, BNL, BPER, Credem, Crédit Agricole Italia, Raiffeisen Südtirol, Nexi, banche Allitude; nuove: Banca 360 FVG, Banca Veneto Centrale — [Enable Banking changelog](https://enablebanking.com/blog/2026/16/11/changelog-october-2026-675wa)
- Enable Banking marzo 2026: ampliata la copertura AIS dei conti carta in Italia — [dev.to](https://dev.to/johnfrandsen/the-cheapest-open-banking-apis-for-small-businesses-and-indie-builders-in-2026-5cab)
- Enable Banking: `access.valid_until` limitato per banca da `maximum_consent_validity`, esempio documentato 180 giorni; sessioni revocabili — [issue TrackMyWealth #263](https://github.com/hugiFreezy0815/TrackMyWealth/issues/263)
- Limiti di frequenza fissati da ogni banca; spesso 4 aggiornamenti in background al giorno — [riepilogo ricerca, anchorterminal review](https://www.anchorterminal.com/tools/enable-banking)
- Le banche chiedono una nuova approvazione "at least every 180 days, and may ask sooner" — [BankSync](https://banksync.io/alternatives/gocardless-bank-account-data)
- Per Enable Banking, la community consiglia un'applicazione separata per ogni banca — [enable-actual](https://github.com/2manyvcos/enable-actual)
- TrueLayer copre l'Italia ed è partner di Revolut per l'open banking italiano — [TrueLayer blog](https://truelayer.com/blog/italy-launch)
- Ponto: "more than 1700 banks", Italia non confermata — [Ponto](https://myponto.com/en/pricing/customer-paying-model/)

### Inferences
- Banche della lista coperte con conferma (Enable Banking): Intesa Sanpaolo, BancoPosta/Poste, BPER, Banco BPM. UniCredit, Fineco, ING Italia, Mediolanum, Hype, N26, Revolut, Trade Republic, PayPal: probabilmente coperte dai grandi aggregatori ma NON confermate da fonti lette. PayPal e Trade Republic sono spesso assenti o parziali negli aggregatori PSD2 (ipotesi da verificare).
- Uso da app mobile: con i provider a licenza, le chiavi API devono stare su un server (backend proprio, es. Supabase Edge Function), non nell'app — ipotesi tecnica, da verificare nei termini di ciascuno.

### Gaps
- Liste banche italiane per Tink, Yapily, Salt Edge, Powens, open-banking.io, Ponto: non verificate (openbankingtracker.com/api-aggregators?country=IT ha risposto 429).
- Termini contrattuali sull'uso da client mobile: non trovati per nessun provider.
- Fintecture, Token.io, Kontomatik, Bridge (Bankin'), finAPI, Moneyhub, Mastercard Open Banking (ex Aiia), Finexer: non coperti in questa ricerca (limite di chiamate). Finexer è noto come focalizzato sul Regno Unito (non verificato).
