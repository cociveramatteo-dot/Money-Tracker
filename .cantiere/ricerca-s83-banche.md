# Le banche descrivono i campi, non i testi

> Ricerca del 2026-12-01 per S-83 (lettura automatica delle notifiche bancarie: iOS 27 Comandi + Android NotificationListenerService). Sintesi di cinque blocchi di note di ricerca più i testi reali UniCredit raccolti da Matteo il 2026-11-30. «non verificato» = non trovato in nessuna fonte: non è stato dedotto né inventato.

## 1. Sintesi in 10 righe

1. **Quasi tutte le 31 banche e app** studiate mandano push gratuite almeno sui **pagamenti e prelievi con carta**. Solo Poste, Revolut, ING, Hype e Intesa/MPS dichiarano anche le **entrate** (bonifici, stipendio, accrediti).
2. **Nessuna fonte pubblica riporta il testo esatto di una push di movimento** di una banca italiana. Gli unici testi veri sono i **due UniCredit di Matteo** (fonte primaria) e un **SMS Fineco** in un README GitHub.
3. Le fonti ufficiali dicono solo quali **campi** ci sono. Mediolanum e Nexi elencano tipo, ultime 4 cifre, importo, data/ora, esercente e valuta; UniCredit e Intesa elencano campi simili.
4. **Soglie.** Nexi, Mediolanum e illimity notificano solo da **2 €** in su. Intesa, Isybank, BPER Card, MPS e Poste hanno una **soglia scelta dal cliente**, da impostare al minimo nella guida utente.
5. **Nexi Pay lavora in «modalità Pull».** La notifica di sistema potrebbe non contenere importo ed esercente, che arrivano solo al tocco. Molte carte passano da Nexi: Mediolanum, Mediobanca Premier, illimity, Credem e l'ex Popolare di Sondrio.
6. Le push di carta nascono all'**autorizzazione**, non alla contabilizzazione. Con benzina, hotel e noleggi arriva l'importo **preautorizzato**, e nessuna fonte documenta una push di storno o di correzione.
7. **Doppioni probabili.** La stessa spesa può arrivare dall'app della banca, da Nexi Pay, da Apple/Google Wallet, dall'SMS all'estero e, se la carta paga Satispay o PayPal, anche da quelle app.
8. Molte notifiche **non sono movimenti**: approvazioni 3-D Secure, OTP, avvisi di accesso, «Paga con Postepay», promemoria di addebito Poste, riepiloghi Nexi ioCONTROLLO, cashback bunq e messaggi SEND/PagoPA.
9. **Il formato dei numeri cambia anche dentro la stessa banca.** UniCredit scrive «10 EUR» in una notifica ed «EUR 10.00» in un'altra; Fineco scrive «9,6 EUR». Il parser deve normalizzare gli importi, non usare una regex fissa.
10. Il trigger iOS 27 «Quando ricevo una notifica» **ha funzionato nella prova di Matteo**, anche a telefono bloccato. I forum però riportano mancate attivazioni (7 su 10, e 0 su 20 con notifiche di bonifico). Serve quindi un **corpus di notifiche reali** e una riconciliazione manuale.

## 2. Tabella riassuntiva

Legenda affidabilità: **A** = testo reale raccolto da Matteo · **B** = documento ufficiale della banca (regolamento, foglio informativo, FAQ, note dell'App Store) · **C** = estratto di ricerca da pagina ufficiale non aperta, oppure fonte terza · **D** = forum, recensione o fonte datata.

| Banca / app | Push movimenti | Attivazione | Importo | Esercente | Esempio di testo | Affidabilità | Link |
|---|---|---|---|---|---|---|---|
| UniCredit | Sì (carta via «SMS Alert» o push; bonifici) | SMS Alert gratuito con la carta o da Banca via Internet; nessuna soglia trovata | Sì | Sì per la carta, secondo la pagina ufficiale; no nei bonifici | «Bonifico Istantaneo» / «Caro Cliente, hai appena ricevuto un bonifico istantaneo di 10 EUR alle ore 14.03. I fondi sono già nella tua disponibilità.» · «Ordine di bonifico» / «UniCredit  c/c n.xxNNNN  bonifico  di  EUR 10.00  disposto tramite Banca Multicanale ben.  TRADE REPUBBLIC  30/11/26 , 14:08  .Per Info 800575757». Pagamento con carta: non verificato | **A** per i bonifici; C per la carta | [unicredit.it carte](https://www.unicredit.it/it/privati/carte/tutte-le-carte/informazioni-utili/le-carte-unicredit.html) |
| Intesa Sanpaolo | Sì (saldi, accrediti, addebiti, carte, anche all'estero) | IL MIO PROFILO > GESTIONE NOTIFICHE; push gratuita; soglia scelta dal cliente | Sì (con data e ora) | non verificato | non verificato | B | [Intesa notifiche](https://www.intesasanpaolo.com/it/common/landing/info/servizio-sms.html) |
| Isybank | Sì (conto e carte sopra la soglia; accredito BANCOMAT Pay) | Altro > Impostazioni e Privacy > Notifiche; soglia scelta dal cliente | non verificato | non verificato | non verificato | B | [Isybank FAQ](https://www.isybank.com/it/domande-frequenti/app-e-internet-banking.html) |
| BPER | Sì (carta; alert alla richiesta di autorizzazione) | App Smart BPER Card: push gratuita e soglia per transazione; SMS 0,15 € | non verificato | non verificato | non verificato | C | [Smart BPER Card](https://play.google.com/store/apps/details?id=it.gruppobper.smartbpercard&hl=en_GB) |
| Banco BPM / Webank | Sì (prelievi e pagamenti con carta) | YouApp > carta > Impostazioni Carta > Gestione Alert; PUSH gratuita **oppure** SMS | non verificato | non verificato | non verificato | B | [Istruzioni d'uso v8](https://www.bancobpm.it/media/2026/06/Istruzioni-duso-Debito-e-Credito_v8.pdf) |
| MPS | Sì (accrediti, addebiti, saldo, carte) | App > Menu > Notifiche > rotella; push gratuita; SMS alert della carta a parte | non verificato | non verificato | non verificato | B | [MPS notifiche](https://www.mps.it/supporto/profilo/il-mio-profilo-notifiche-via-email-e-sms.html) |
| Crédit Agricole | Sì (carta, conto, esito del bonifico istantaneo) | In app, gratuita | non verificato | non verificato | non verificato | B (App Store) | [App Store](https://apps.apple.com/it/app/credit-agricole-italia/id1502700297) |
| BNL | Sì (pagamenti e prelievi con carta) | App BNL, gratuita (in alternativa SMS Alert) | non verificato | non verificato | non verificato | B | [Carta di Debito BNL](https://bnl.it/rsc/infografiche/card-carrier_carta-debito-bnl.pdf) |
| Fineco | Sì (carte e bonifici in uscita); entrate e SDD probabilmente no | In app | Sì (nell'SMS) | Sì (nell'SMS) | SMS, non push: «Fineco - SMS Gratuito: Autorizzato utilizzo Carta ***2813 Importo: 9,6 EUR, per: PEPCO 220135 MONZA. Info: 0228992899». Testo della push: non verificato | C per l'SMS; D per le operazioni | [homebudget README](https://github.com/danielebufarini/homebudget) |
| Mediolanum | Sì (solo carta di debito) | Automatica quando si accede all'App Mediolanum o a Nexi Pay; da 2 € in su | Sì | Sì | non verificato (campi: tipo, ultime 4 cifre, importo, data/ora, esercente, valuta) | **B, ottima** | [Guida Alert 2026](https://www.bancamediolanum.it/static-assets/documenti/file/it/2026/04/16//Regolamento_Servizio_Alert.pdf) |
| Poste (BancoPosta / Postepay) | Sì (**tutte** le operazioni in entrata e in uscita) | App Poste Italiane (unica app); gratuita; soglia facoltativa | non verificato | non verificato | non verificato | B | [Foglio informativo Postepay Evolution](https://www.media.poste.it/bancoposta/pdf/trasparenza/FI_PE.pdf) |
| ING | Sì (accrediti e addebiti; secondo la Community anche bonifici, carta e stipendio) | Impostazioni > Alert; push gratuita | non verificato | non verificato | non verificato | B per l'App Store; D per la Community | [App Store ING](https://apps.apple.com/app/id6479606116) |
| N26 | Sì (carta, dopo l'autorizzazione) | Impostazioni notifiche del telefono | Sì (in EUR) | non verificato | Frase vicina alla push nel blog: «Il tuo pagamento è stato elaborato con successo!» (non è sicuro che sia il testo della push) | B/C | [N26 blog](https://n26.com/it-it/blog/come-funziona-una-notifica-istantanea-n26) |
| Revolut | Sì («ogni pagamento in entrata o uscita») | Attiva di default, si spegne da «Impostazioni di notifica» | non verificato | Sì, ma a volte sbagliato | non verificato (in inglese, per il 3DS: «Tap to verify an online payment with your card») | C | [Termini personali IT](https://cdn.revolut.com/terms_and_conditions/pdf/termini_personali_d035c1ce_2.6.0_1739531146_it.pdf) |
| Hype | Sì (ogni movimento, entrate e uscite) | In app; SMS MemoShop in più sopra i 500 € | non verificato | non verificato | non verificato | C | [Hype Support](https://support.hype.it/privati/subcategories/app-e-impostazioni) |
| Widiba | Sì (carte di debito e credito) | Configurabile da app; push gratuita, SMS 0,16 € | non verificato | non verificato | non verificato | B | [Widiba Classic](https://www.widiba.it/banca-online/campagna/conto-widiba-classic/quali-sono-i-costi-di-conto-widiba-pacchetto-classic) |
| Banca Sella | Sì (carta, servizio MemoShop) | Internet Banking > Profilo > SMS / Notifiche push > MemoShop > Push | non verificato | non verificato | non verificato | B | [Guida push Sella](https://www.sella.it/minisito-mobile/guida-notifiche-push-ib.pdf?v=1.0.1) |
| illimity | Sì (carta via Nexi, sopra i 2 €) | Da attivare a cura del titolare («ove la Banca offra il servizio») | non verificato | non verificato | non verificato | B | [Contratto agosto 2026](https://a.storyblok.com/f/186519/x/3fe666e01c/contratto-carta-di-debito-internazionale__agosto_2026.pdf) |
| Credem | Sì (Carta Ego in app; Credemcard via Nexi Pay) | In app | non verificato (il dettaglio si vede aprendo la push) | non verificato | non verificato | B (App Store) | [App Store Credem](https://apps.apple.com/it/app/credem-banca-per-privati/id441187556) |
| BCC Iccrea (RelaxBanking / myCartaBCC) | Documentata solo la push di autorizzazione 3DS | myCartaBCC chiede di attivare le notifiche degli acquisti online | non verificato | non verificato | non verificato | D | [Aranzulla](https://www.aranzulla.it/app-per-banca-bcc-1536443.html) |
| BCC Cassa Centrale (Inbank notify) | Sì (POS e ATM con carta di debito, più codici e accessi) | App Inbank notify | non verificato | non verificato | non verificato | B (App Store) | [Inbank notify](https://apps.apple.com/it/app/notify/id1086096361) |
| Popolare di Sondrio (ora BPER) | Conto: app BPER dal 20/04/2026; carte: Nexi Pay | Vedi BPER e Nexi | non verificato | non verificato | non verificato | C | [BPER da SCRIGNO](https://www.bper.it/documents/d/bper/da_scrignointernetbanking) |
| Mediobanca Premier (ex CheBanca!) | Sì (spese e movimenti di conto corrente e conto deposito) | App > Notifiche > interruttore ON; carte tramite i servizi Nexi | non verificato | non verificato | non verificato | B | [Mediobanca Premier notifiche](https://www.mediobancapremier.com/public/footer/accesso-e-sicurezza/notifiche) |
| Buddybank | Probabile (recensioni); push usate per la SCA | non verificato | non verificato | non verificato | non verificato | D | [BankingGeek](https://bankinggeek.com/it/buddybank-recensioni/) |
| Bunq | Sì (carta, con cashback e importo in EUR delle spese in valuta) | In app | Sì (in EUR) | non verificato | non verificato | C | [bunq Help](https://help.bunq.com/articles/get-notified-adding-your-card-to-apple-pay-google-pay-and-fitbit) |
| Wise | Sì (categoria «transazioni con carta», stato dei trasferimenti) | Impostazioni notifiche in app | non verificato | non verificato | non verificato | B | [Wise Help](https://wise.com/help/articles/2952327/how-do-i-manage-my-notifications) |
| Satispay | Sì (denaro ricevuto; richieste e conferme di pagamento) | In app | non verificato | non verificato | «Pagamento effettuato» (messaggio in app del 2019, non necessariamente la push) | D | [money.it](https://www.money.it/come-funziona-satispay-e-come-pagare) |
| Nexi Pay | Sì (pagamenti e prelievi da 2 €; all'estero arriva un SMS al posto della push) | In app: «Notifiche per Movimenti», carta per carta | Nel set di dati, ma **modalità Pull** | Nel set di dati, ma **modalità Pull** | non verificato | **B, ottima** | [Regolamento Nexi](https://www.nexi.it/content/dam/nexi/download/trasparenza/regolamenti/servizio-notifiche-applicative-app-nexi.pdf) |
| American Express | Sì («saldo, transazioni e molto altro») | In app | non verificato | non verificato | non verificato | B (generica) | [Amex IT app](https://www.americanexpress.com/it/servizio-clienti/digital/amex-app.html) |
| PayPal | Sì («in tempo reale»), tipi non elencati | In app | non verificato | non verificato | non verificato | C | [PayPal IT](https://www.paypal.com/it/digital-wallet/send-receive-money) |
| Apple Pay / Wallet | Sì (notifica Wallet; automazione «Transazione/Wallet» con i campi già separati) | Comandi > Automazione > Wallet | Sì (campo Importo) | Sì (campo Esercente, a volte vuoto) | Testo italiano della notifica: non verificato | C/D (forum sviluppatori) | [Apple Forum 765516](https://developer.apple.com/forums/thread/765516) |
| Google Wallet | Sì (notifica «Google Pay» qualche minuto dopo il pagamento) | Automatica, silenziosa | Sì | Sì | Testo italiano: non verificato | D (articolo del 2023) | [9to5Google](https://9to5google.com/2023/12/04/google-wallet-notifications/) |

## 3. Note per banca

### UniCredit fornisce gli unici testi reali, e già in due formati

Le due notifiche raccolte da Matteo il 2026-11-30 sono la fonte più affidabile di questa ricerca e mostrano già il problema centrale.

**Bonifico istantaneo in entrata.** Titolo «Bonifico Istantaneo», corpo «Caro Cliente, hai appena ricevuto un bonifico istantaneo di 10 EUR alle ore 14.03. I fondi sono già nella tua disponibilità.». È prosa: l'importo è senza decimali, la valuta viene **dopo**, l'ora usa il punto («14.03»). Non ci sono data, mittente né conto.

**Ordine di bonifico in uscita.** Titolo «Ordine di bonifico», corpo «UniCredit  c/c n.xxNNNN  bonifico  di  EUR 10.00  disposto tramite Banca Multicanale ben.  TRADE REPUBBLIC  30/11/26 , 14:08  .Per Info 800575757». È un tracciato: **spazi doppi**, valuta **prima**, **punto decimale**, conto mascherato, beneficiario dopo «ben.», data «30/11/26» e ora «14:08» con i due punti.

La direzione (entrata o uscita) non si ricava da un segno, ma dal **titolo** o da parole come «ricevuto» e «disposto».

Per la carta, la pagina ufficiale dichiara tipo di operazione, importo, ultime 4 cifre, esercente o ATM, data e ora. Il testo resta però **non verificato**: la pagina unicredit.it restituiva 403, e il dato viene dall'estratto di ricerca ([UniCredit carte](https://www.unicredit.it/it/privati/carte/tutte-le-carte/informazioni-utili/le-carte-unicredit.html)). Sui forum alcuni utenti, anni fa, riportavano pagamenti con carta senza notifica ([FinanzaOnline](https://forum.finanzaonline.com/threads/carta-prepagata-genius-pay-di-unicredit.2057087/page-28)). Circolano anche **SMS falsi «UniCredit»** che parlano di pagamenti autorizzati ([DIRE](https://www.dire.it/12-02-2025/1123405-allerta-della-polizia-di-stato-attenzione-ai-falsi-sms-da-unicredit/)).

### Intesa Sanpaolo e Isybank: soglie scelte dal cliente

Intesa copre **saldi, accrediti, addebiti, scadenze ed esiti di pagamento** in tempo reale, anche per le carte usate all'estero. La push è gratuita e si attiva da IL MIO PROFILO > GESTIONE NOTIFICHE, con soglie personalizzabili ([Intesa](https://www.intesasanpaolo.com/it/common/landing/info/servizio-sms.html)). La FAQ dice che l'avviso sulla carta riporta «l'importo, la data e l'ora» e scatta quando l'operazione è **«richiesta»**, cioè all'autorizzazione. Non dice se c'è l'esercente ([Intesa FAQ carte](https://www.intesasanpaolo.com/content/internetbanking/it/faq/common/faqHome/carte.privati.html)).

La stessa app manda anche la push di conferma 3DS per gli acquisti online, che va scartata.

Isybank notifica le operazioni **sopra il «limite che hai scelto»** (percorso: Altro > Impostazioni e Privacy > Notifiche) ([Isybank](https://www.isybank.com/it/domande-frequenti/app-e-internet-banking.html)). Per entrambe la guida dell'app deve far impostare la soglia al minimo. Testi: non verificati.

### BPER, Banco BPM, MPS: servizi di «alert» della carta

**BPER.** Il contratto Smart Banking descrive una push a ogni **richiesta di autorizzazione** di pagamento con carta, cioè anche per preautorizzazioni e, probabilmente, per operazioni poi rifiutate (inferenza). L'app Smart BPER Card offre push gratuite con soglia per transazione ([Smart BPER Card](https://play.google.com/store/apps/details?id=it.gruppobper.smartbpercard&hl=en_GB)).

**Banco BPM e Webank.** Si sceglie il canale **PUSH oppure SMS**, non entrambi. Il servizio copre «tutte le operazioni di prelievo e pagamento». Chi rinuncia agli alert riceve solo quelli di sicurezza ([Banco BPM v8](https://www.bancobpm.it/media/2026/06/Istruzioni-duso-Debito-e-Credito_v8.pdf)).

**MPS.** Elenca accrediti, addebiti, saldo, carte e titoli ([MPS](https://www.mps.it/supporto/profilo/il-mio-profilo-notifiche-via-email-e-sms.html)). Non è chiaro se la push copra davvero i pagamenti con la Debit Mastercard o se per le carte resti solo l'SMS alert.

Per tutte e tre non ci sono testi, né campi dichiarati oltre a quelli descritti.

### Crédit Agricole, BNL, Sella, Credem: carta sì, conto quasi mai

**Crédit Agricole.** Nell'App Store promette alert gratuiti su transazioni, prelievi con carta e movimenti di conto, l'esito «in tempo reale» del bonifico istantaneo e push per operazioni sospette ([App Store](https://apps.apple.com/it/app/credit-agricole-italia/id1502700297)). Le push servono anche per autorizzare l'accesso all'home banking.

**BNL.** Push gratuite su pagamenti e prelievi con carta di debito, prepagata e di credito ([BNL](https://bnl.it/rsc/infografiche/card-carrier_carta-debito-bnl.pdf)). Le stesse push autorizzano anche gli acquisti e-commerce ([BNL ecommerce](https://bnl.it/it/Individui-e-Famiglie/Internet-e-Mobile/Navigare-in-sicurezza/Pagamenti-ecommerce)).

**Sella.** Il servizio **MemoShop** è «GRATUITO, IMMEDIATO» e si passa da SMS a push con un OTP ([Sella](https://www.sella.it/minisito-mobile/guida-notifiche-push-ib.pdf?v=1.0.1)).

**Credem.** Dal 18/09/2025 manda push «in tempo reale per ogni movimento effettuato con Carta Ego» e il dettaglio si vede **aprendo la notifica**: indizio di un testo povero ([App Store Credem](https://apps.apple.com/it/app/credem-banca-per-privati/id441187556)). Le Credemcard passano invece da Nexi Pay.

Per nessuna di queste quattro sono documentati bonifici, SDD o stipendio.

### Poste: la copertura più ampia, ma con tre falsi positivi

Il foglio informativo Postepay Evolution (decorrenza 20/06/2026) è chiaro: «Ricezione automatica e gratuita di notifiche per **tutte le tipologie di operazioni in dare o avere**», con soglia facoltativa. Dopo la chiusura delle app Postepay (09/10/2025) e BancoPosta (30/06/2025) l'unica sorgente è l'**App Poste Italiane** ([Foglio informativo Postepay Evolution](https://www.media.poste.it/bancoposta/pdf/trasparenza/FI_PE.pdf)).

Da scartare:
- la richiesta di autorizzazione «Paga con Postepay» ([Poste](https://www.poste.it/paga-con-postepay));
- il **promemoria 3 giorni prima** di un addebito ricorrente, attivo da gennaio 2026 ([Postepay Evolution](https://www.poste.it/carte-postepay/postepay-evolution));
- gli avvisi di sicurezza PosteID.

Gli SMS falsi «Poste» sono frequenti ([Investireoggi](https://www.investireoggi.it/come-attivare-le-notifiche-e-gli-alert-su-bancoposta-e-postepay-ci-sono-costi-da-pagare/)). Testo delle push: non verificato.

### Fineco: l'unico esempio reale è un SMS

Un utente di forum, circa due anni fa, scriveva che l'app notifica l'uso delle carte e i bonifici in uscita, **ma non bonifici in entrata né SDD**. Un altro segnalava che un bonifico ricevuto alle 11 era stato notificato tra le 15 e le 17 ([FinanzaOnline](https://forum.finanzaonline.com/threads/conto-corrente-fineco-cap-xxiii.2068416/page-11)).

L'unico testo reale trovato è un **SMS**: «Fineco - SMS Gratuito: Autorizzato utilizzo Carta ***2813 Importo: 9,6 EUR, per: PEPCO 220135 MONZA. Info: 0228992899» ([homebudget](https://github.com/danielebufarini/homebudget)). Insegna tre cose:
- l'importo può avere **un solo decimale** («9,6»);
- il verbo è **«Autorizzato»**;
- l'esercente arriva con codice e città attaccati.

Lo stesso progetto contiene l'esempio «Pagamento carta 12,34 EUR presso SUPERMERCATO TEST». È un **dato di test inventato**, non un testo reale. Testo della push Fineco: non verificato. Package Android: `com.fineco.it` (fonte terza).

### Mediolanum e Nexi Pay: le specifiche migliori, con una trappola

La guida Mediolanum (aprile 2026) è il documento più preciso trovato. Le push sono gratuite e si attivano automaticamente quando si accede all'App Mediolanum o a Nexi Pay. Riguardano solo i pagamenti e prelievi con carta di debito **da 2 € in su**. Il contenuto dichiarato è: «tipologia operazione; ultimi quattro numeri della Carta; importo; data e ora; insegna esercente; valuta». Se l'utente ha **entrambe le app**, le push arrivano su tutte e due. All'estero arriva comunque un SMS dai 2 € in su, e i piccoli contactless a distributori o parcheggi possono non generare l'alert ([Mediolanum](https://www.bancamediolanum.it/static-assets/documenti/file/it/2026/04/16//Regolamento_Servizio_Alert.pdf)).

Il regolamento Nexi conferma la soglia di 2 € e lo stesso set di campi, ma aggiunge la frase chiave: «i dettagli vengono richiesti nel momento in cui tocca l'avviso ricevuto [...] (modalità "Pull")» ([Nexi](https://www.nexi.it/content/dam/nexi/download/trasparenza/regolamenti/servizio-notifiche-applicative-app-nexi.pdf)). **Il testo visibile al sistema operativo potrebbe non avere importo né esercente.** È da verificare subito con una notifica vera.

Altre regole Nexi utili:
- il «Tipo notifica» è «autorizzazione» oppure «prelievo»;
- con push e SMS entrambi attivi arriva solo la push;
- all'estero arriva un SMS «al posto della notifica»;
- ioCONTROLLO è un riepilogo periodico da scartare.

### Mediobanca Premier, illimity, Widiba, Sondrio: la catena delle carte Nexi

**Mediobanca Premier.** Push gratuite sui movimenti di conto corrente e conto deposito; le carte passano dai servizi Nexi («Avviso di Sicurezza - Movimenti») e possono notificare anche da Nexi Pay. Quindi **due sorgenti per la stessa spesa** ([Mediobanca Premier](https://www.mediobancapremier.com/public/footer/accesso-e-sicurezza/notifiche)).

**illimity.** La carta è gestita da Nexi. Gli SMS partono automaticamente da 200 € (abbassabili fino a 50 €); in alternativa ci sono le notifiche da app sopra i 2 €, da attivare «ove la Banca offra il servizio». Non è chiaro se arrivino dall'app illimity o da Nexi Pay ([contratto illimity](https://a.storyblok.com/f/186519/x/3fe666e01c/contratto-carta-di-debito-internazionale__agosto_2026.pdf)).

**Widiba.** Push ed email gratuite per le spese con carta, SMS a 0,16 €. L'emittente della carta non è confermato ([Widiba](https://www.widiba.it/banca-online/campagna/conto-widiba-classic/quali-sono-i-costi-di-conto-widiba-pacchetto-classic)).

**Popolare di Sondrio.** È entrata in BPER dal 20/04/2026: il conto passa all'app BPER e le carte restano su Nexi Pay ([BPER](https://www.bper.it/documents/d/bper/da_scrignointernetbanking)). Il documento sulle carte Nexi è stato visto solo nell'estratto di ricerca.

### ING, Hype, Buddybank: entrate dichiarate, testi assenti

**ING.** L'App Store promette push «in tempo reale» su accrediti e addebiti ([App Store ING](https://apps.apple.com/app/id6479606116)). La Community ING, oggi offline, elencava bonifici, carta di debito, assegni, addebito della carta di credito e stipendio. La stessa Community riportava casi di **push POS mancanti** con l'opzione attiva ([Community ING](https://community.ing.it/t5/Carte-di-pagamento/Notifiche-pagamenti-carta-di-debito/td-p/60539)). Questi dati sono datati e la nuova app potrebbe essere cambiata.

**Hype.** Push «per ogni operazione fondamentale», sia in entrata sia in uscita, su un solo dispositivo associato; SMS MemoShop in più sopra i 500 € ([Hype](https://support.hype.it/privati/subcategories/app-e-impostazioni)). Da scartare le push dei codici di sicurezza e quelle SEND/PagoPA.

**Buddybank.** Nessuna fonte ufficiale. Le recensioni lodano le notifiche in tempo reale, mentre i forum (datati) riportano **ritardi di ore** ([FinanzaOnline](https://forum.finanzaonline.com/threads/conto-corrente-buddybank-di-unicredit.1736261/page-55)).

### BCC: due gruppi, due mondi

**Gruppo Iccrea (RelaxBanking).** Documenta solo la push per **autorizzare** i pagamenti online; per le carte c'è l'app separata myCartaBCC ([Aranzulla](https://www.aranzulla.it/app-per-banca-bcc-1536443.html)).

**Gruppo Cassa Centrale (Inbank notify).** Notifica i pagamenti POS e i prelievi ATM con carta di debito, ma nella stessa app manda anche **codici di conferma e avvisi di accesso** ([Inbank notify](https://apps.apple.com/it/app/notify/id1086096361)).

### Neobanche e app di pagamento: multi-valuta e approvazioni

**Revolut.** I Termini italiani promettono una notifica «in occasione di ogni pagamento in entrata o uscita» ([Revolut](https://cdn.revolut.com/terms_and_conditions/pdf/termini_personali_d035c1ce_2.6.0_1739531146_it.pdf)). Gli utenti però segnalano push carta mancanti e nomi dell'esercente sbagliati («This merchant isn't supported») ([Revolut Community](https://community.revolut.com/t/wrong-name-of-merchants-in-notifications/47894)).

**N26.** Invia la push dopo l'autorizzazione e l'importo (in EUR) è nel messaggio. Al distributore può comparire l'importo trattenuto invece di quello finale ([N26](https://support.n26.com/it-it/pagamenti-prelievi-e-bonifici/pagamenti-online-e-con-carta/mi-hanno-fatto-pagare-troppo-alla-stazione-di-servizio)).

**Bunq.** Le push riportano l'importo in euro, cashback e ZeroFX. Le approvazioni 3DS scadono in 15 minuti ([bunq](https://help.bunq.com/articles/what-is-3ds-card-payment-approval)).

**Wise.** Ha una categoria di notifiche per le transazioni con carta e notifica lo stato dei trasferimenti ([Wise](https://wise.com/help/articles/2952327/how-do-i-manage-my-notifications)).

**Satispay, Amex, PayPal.** Solo descrizioni generiche.

Il **testo italiano** delle push di queste otto app è **non verificato**. Revolut e Wise sono app multi-valuta e possono essere usate in inglese: il parser deve leggere la valuta dal testo e capire sia l'italiano sia l'inglese.

### Apple Wallet e Google Wallet: canali strutturati ma fragili

L'automazione Comandi «Transazione» (chiamata «Wallet» da iOS 26) passa **Carta, Esercente, Importo e Nome come campi già separati** ([Apple Community](https://discussions.apple.com/thread/256252606)). I forum per sviluppatori riportano però **timeout**, attivazioni anche su transazioni **rifiutate**, esercente vuoto e importo zero, ritardi di ore e una Mastercard che fallisce sempre ([Apple Forum 765516](https://developer.apple.com/forums/thread/765516)). Quanto dettaglio arriva in Wallet dipende dall'emittente. Il testo italiano della notifica Wallet è non verificato.

Su Android, Google Wallet pubblica una notifica «Google Pay» con esercente, importo e carta, qualche minuto dopo il pagamento. Il package può essere Play services o l'app Wallet ([9to5Google, 2023](https://9to5google.com/2023/12/04/google-wallet-notifications/)).

## 4. Rischi trasversali

### Una spesa, fino a quattro notifiche

Per lo stesso pagamento con carta possono arrivare:
- la push dell'**app della banca**;
- la push di **Nexi Pay**: Mediolanum lo dice esplicitamente, per Mediobanca Premier e illimity è probabile;
- la notifica di **Apple o Google Wallet**, se si paga col telefono;
- un **SMS all'estero**: Mediolanum lo invia «indipendentemente dalle impostazioni».

Se la carta finanzia Satispay o PayPal, si aggiunge la push di quella app, mentre la carta mostra un esercente tipo «PAYPAL *…».

App concorrenti come uRekoin dichiarano di confrontare le notifiche e registrarne una sola ([TuttoAndroid](https://www.tuttoandroid.net/news/2026/07/07/urekoin-app-traccia-spese-1161580/)), ma nessuna pubblica l'algoritmo. L'esercente non è una buona chiave: si scrive in modi diversi a seconda della fonte e a volte compare solo «Apple Pay» ([Apple Community](https://discussions-cn-prz.apple.com/thread/256093305)). Anche la finestra temporale è fragile, perché Wallet è arrivato a ritardi di ore.

### Nexi «Pull»: notifiche senza dati

Per tutte le carte gestite da Nexi la notifica di sistema può essere un semplice avviso, con i dettagli scaricati solo al tocco ([Nexi](https://www.nexi.it/content/dam/nexi/download/trasparenza/regolamenti/servizio-notifiche-applicative-app-nexi.pdf)). Se il primo campione reale lo conferma, una notifica Nexi senza importo diventa al massimo un **promemoria da completare a mano**. In quel caso conviene usare come sorgente l'app della banca (es. App Mediolanum) e non Nexi Pay.

### Preautorizzazioni, rifiuti, storni

Le push di carta nascono all'autorizzazione: Nexi la chiama «autorizzazione», Fineco scrive «Autorizzato», Intesa parla di operazione «richiesta» e BPER di «richiesta di autorizzazione». Al self-service il distributore blocca spesso **circa 100 €** e poi addebita l'importo reale ([Autoblog](https://www.autoblog.it/post/carburante-self-service-e-carta-perche-ti-bloccano-100-euro-anche-se-ne-spendi-20)). Se non viene convertito, il blocco torna sul conto in circa 12 giorni ([Facile.it](https://facile.it/carta-di-credito/guida/preautorizzazione-su-carta-come-funziona.html)).

**Nessuna fonte documenta una push di storno, di rilascio o di importo definitivo.** Per le spese in valuta l'importo in euro dell'alert può differire dall'addebito: lo dice un contratto Hype letto da una copia su Scribd, quindi fonte debole ([Scribd](https://it.scribd.com/document/1014051942/T)). Il trigger Wallet scatta anche sulle transazioni **rifiutate**.

### Notifiche che non sono movimenti

Da scartare sempre:
- approvazioni 3-D Secure (Intesa, BNL, Nexi, N26, Revolut «Tap to verify…», bunq, Satispay, RelaxBanking);
- OTP e codici di conferma (Inbank notify, Hype);
- avvisi di accesso o di operazioni sospette (Crédit Agricole, Nexi ioSICURO);
- richieste da autorizzare («Paga con Postepay», richieste di denaro Satispay);
- previsioni (promemoria di addebito Poste);
- riepiloghi e marketing (ioCONTROLLO, cashback bunq, SEND/PagoPA).

Un buon filtro combina parole chiave come «autorizza», «conferma», «codice», «OTP», «accesso», «verify» con l'**assenza di un importo**. È un'inferenza, non è documentato da nessuna fonte.

### Notifiche false

Gli SMS truffa che imitano UniCredit, Poste e PayPal sono documentati. Le difese sono strutturali:
- **su Android**: filtrare per **package** dell'app (non per titolo) e proteggere il listener con `BIND_NOTIFICATION_LISTENER_SERVICE` ([Android Developers](https://developer.android.com/reference/android/service/notification/NotificationListenerService));
- **su iOS 27**: il trigger è legato a un'app scelta dall'utente, quindi un'altra app non può spacciarsi per la banca. È un'inferenza dalla descrizione di MacStories ([MacStories](https://www.macstories.net/stories/ios-and-ipados-27-review/13/)).

Gli SMS sono esclusi di fatto: su Google Play leggerli richiede di essere l'app SMS predefinita ([Google Play Help](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en)). Le spese all'estero che Nexi o Mediolanum notificano solo via SMS sfuggono quindi al parser.

### Numeri italiani e inglesi

Esempi reali:
- «10 EUR»: intero, valuta dopo (UniCredit);
- «EUR 10.00»: valuta prima, punto decimale (UniCredit);
- «9,6 EUR»: un solo decimale con virgola (Fineco).

Esempi da fonti terze:
- «You spent 12,40 €» ([Olik Split](https://oliksplit.app/features/bank-notifications));
- «€20.76 with Visa» (thread Tasker).

Il punto è ambiguo: «EUR 10.00» usa il punto come separatore decimale, mentre in italiano «1.234» è un separatore delle migliaia. Anche gli orari usano sia «14.03» sia «14:08», e le date sono nel formato «30/11/26». Il parser deve capire separatore decimale e migliaia **dal contesto** (cifre dopo il separatore, presenza di entrambi i segni), accettare da 0 a 2 decimali, valuta come codice o simbolo prima o dopo, e testo in italiano o in inglese.

### Affidabilità del trigger iOS 27

**Prova di Matteo (fonte primaria).** Su iOS 27 il trigger «Quando ricevo una notifica da <app>» **è scattato per UniCredit e WhatsApp, anche a telefono bloccato**.

**Forum sviluppatori (iOS 27.0.1).** Un utente ha avuto **7 attivazioni su 10** con notifiche Instagram. Un altro, su iPhone 18 Pro, **0 su più di 20** con notifiche di bonifico, senza risposta di Apple ([Apple Forum 852334](https://developer.apple.com/forums/thread/852334)). Nella beta 1 i filtri su titolo e messaggio erano rotti.

Le due cose non si contraddicono: il trigger funziona, ma **perde notifiche in modo silenzioso**. Restano aperte due ipotesi non verificate: che «Riassumi notifiche» di Apple Intelligence alteri il testo ricevuto dal Comando, e che la modalità Full immersion blocchi il trigger.

## 5. Indicazioni utili per l'architetto

**Primo vincolo: i testi bisogna raccoglierli da notifiche vere.** La ricerca web ha prodotto due testi reali di push (UniCredit) e un SMS (Fineco). Nessuna banca, nessun forum e nessun progetto GitHub pubblica i formati: un progetto italiano ha persino un'issue aperta il 5/11/2026 per raccoglierli ([FoglioSpese](https://github.com/Helio672/FoglioSpese_1/issues/7)). Scrivere oggi regex per 31 banche vorrebbe dire inventarle.

Serve un **corpus versionato** di notifiche reali anonimizzate. Per ogni campione si salvano:
- app o package;
- titolo e corpo letterali;
- versione dell'app e lingua del sistema;
- data;
- tipo di evento (pagamento, prelievo, bonifico in entrata o in uscita, SDD, rifiuto, 3DS).

Le fonti del corpus sono il telefono di Matteo, i beta tester e una funzione in app «incolla o inoltra notifica non riconosciuta». È lo stesso schema di uRekoin, dove l'utente associa una notifica sconosciuta e l'app impara. Ogni parser entra solo con i suoi campioni come test.

**Priorità della raccolta:**
1. **UniCredit**, pagamento con carta, ora che i bonifici sono noti.
2. **Una carta Nexi vista da Nexi Pay**, per confermare o escludere la modalità Pull.
3. **Poste, Intesa, Revolut, N26 e Fineco push**: per diffusione e copertura delle entrate.
4. **Apple Wallet in italiano**.

**Architettura consigliata.** Un parser generico di importo, valuta, data e direzione, con normalizzazione robusta dei numeri, più piccoli adattatori per banca costruiti sul corpus. Un classificatore a monte scarta ciò che non è un movimento.

**Bozze da confermare.** Ogni notifica estratta diventa una bozza, non un movimento definitivo. Le notifiche di carta sono «in attesa», perché importo e rifiuti possono cambiare.

**Deduplica.** Prima di tutto una **sorgente preferita per carta** scelta dall'utente (per esempio «per la carta X ascolta solo Wallet»). In aggiunta, un controllo sullo stesso importo in centesimi nella stessa finestra temporale, più le ultime 4 cifre quando ci sono, con l'avviso «possibile doppione» invece della fusione automatica.

**Su iOS servono due canali.** L'automazione Wallet «Transazione» dà campi già strutturati, ma solo per Apple Pay. Il trigger notifiche iOS 27 copre bonifici e carte fisiche, ma richiede il parsing del testo. Siccome entrambi perdono eventi, l'app deve avere una **riconciliazione** (import dell'estratto conto o controllo manuale) e non promettere completezza.

**Guida utente.** Deve spiegare tre cose: come attivare le push e abbassare la soglia al minimo (Intesa, Isybank, BPER Card, MPS, Poste, illimity); che le spese sotto i 2 € con Nexi e Mediolanum non arrivano; che all'estero alcune carte passano agli SMS.

**Privacy.**
- Parsing sul dispositivo.
- Si salvano solo i campi estratti, mai il testo grezzo né gli OTP.
- Su Android il filtro per package si applica in ingresso e tutto il resto viene scartato subito.
- Se la sincronizzazione Supabase invia le transazioni, va dichiarato nella privacy label e nella scheda Data safety.
- Su Play Console va compilata la dichiarazione «Financial features» ([Google Play Help](https://support.google.com/googleplay/android-developer/answer/13986130)).

**Package Android.** Sono noti solo da una fonte terza: `com.fineco.it`, `com.unicredit`, `com.illimity.retail`. Per Hype, `it.hype.app` è solo dedotto. Tutti gli altri sono non verificati e vanno letti sui dispositivi.

## Conclusione

La domanda «che testo manda la banca X?» non ha risposta pubblica per 30 banche su 31: le banche descrivono i **campi**, non i **formati**. Anche dove il formato è noto, cambia da un'operazione all'altra della stessa banca. Il valore di S-83 quindi non sta nelle regex, ma nella **macchina che raccoglie, classifica e verifica** notifiche reali.

Il rischio maggiore non è un importo letto male. È **credere completo un flusso che non lo è**: soglie di 2 € o scelte dal cliente, push Nexi senza dati, SMS all'estero, trigger iOS che perdono eventi, preautorizzazioni senza correzione. Il progetto va impostato come «bozze affidabili più riconciliazione», non come «contabilità automatica».

## Integrazione con la ricerca precedente (2026-11-30)

> Confronto con `01_PROGETTO/research_notes/notifiche-banche-italiane/notifiche_banche.md` (ricerca web del 2026-11-30, «la precedente»). Qui c'è **solo** ciò che la precedente aggiunge o contraddice. Testi copiati alla lettera; tra parentesi l'etichetta di affidabilità **originale** della precedente (che non usa la scala A–D). Dove le due ricerche non concordano sono riportate entrambe le versioni, senza decidere.

### Testi reali in più (assenti in questa ricerca)

Tutti dal dataset open-source `zenmoney/sms-formats`, che per ogni testo ha anche la **regex** per leggerlo: https://github.com/zenmoney/sms-formats (etichetta originale: «dataset reale»). Secondo la precedente il dataset **non contiene quasi nessuna banca italiana in formato push**.

- **Intesa Sanpaolo, SMS** (mittente 4860000): «INTESA SANPAOLO: Hai pagato 5,00 EUR con la carta virtuale *5071 rif. carta *5605 il 11.03 alle ore 08:52 da ARGENTA, 0, REGGIO EMILIA.» La precedente aggiunge: «è probabile che la push usi un testo simile (importo, carta, data/ora, esercente), ma **non è verificato**». Fonte: https://github.com/zenmoney/sms-formats/tree/main/src/Intesa%20Sanpaolo-it_15846
- **Revolut, push** (app `com.revolut.revolut`; «║» separa testo e titolo):
  - «🛒 Paid €1.37 at Pd Ramada Balance: €185.03 ║ Pd Ramada»
  - «🛒 You spent PLN56.74 Balance: PLN2,012.75 ║ Biedronka»
  - «🚎️️ Payment updated from 1 € to 4 € EUR balance: 1 010,85 € ║ Autolinee Toscane» (importo aggiornato dopo la preautorizzazione)
  - altri formati: «You sent … It will arrive …», «You've received … from …», «You've received a payment refund of … from …».
  - Esempi in italiano: non trovati (la lingua segue quella dell'app). Fonte: https://github.com/zenmoney/sms-formats/tree/main/src/Revolut_15693
- **N26, push** (in inglese/francese):
  - «Your payment of E25.00 to AMAZON has been successfully processed.»
  - altri formati: «Your refund of … from CIRCLE K … has been successfully …», «You've received a transfer of … from …», «Your direct debit payment of … has been collected by …», «Your withdrawal of … at … has been successful…».
  - Esempio in italiano: non trovato. Fonte: https://github.com/zenmoney/sms-formats/tree/main/src/N26-de_15542
- **Wise, push** (in inglese): «45.30 GEL spent at Glovo. That used 15.53 EUR. Want to split this bill? Tap to get started. ║ Card payment» · «Your transfer of … MYR is now in …». Fonte: https://github.com/zenmoney/sms-formats/tree/main/src/Wise_15804
- **BBVA Spagna** (stessa piattaforma di BBVA Italia, lingua diversa; testi troncati nella fonte): «Pago aceptado de … EUR en CIUDAD DE LAS ARTES Y LAS…», «Purchase of … EUR in EL FORNET ROGER LLURIA with you[r card]…». Fonte: https://github.com/danestves/outlayr/pull/781 (etichetta originale: «campioni reali BBVA ES»). Lo stesso progetto outlayr segnala che **per PayPal non esistono campioni pubblici**.

### Contraddizioni

| Punto | Questa ricerca (2026-12-01) | Ricerca precedente (2026-11-30) |
|---|---|---|
| Testi reali disponibili | §1.2 e §5: gli unici testi veri sono i due UniCredit e un SMS Fineco; «nessun progetto GitHub pubblica i formati» | Testi reali per Revolut, N26, Wise (push, in inglese) e Intesa (SMS, in italiano) da zenmoney; BBVA ES da outlayr. Concorde però sul fatto che per le **push delle banche italiane** non ci sono testi pubblici |
| Revolut: importo nel testo | «non verificato» (C, Termini IT) | «importo + esercente sempre; spesso anche saldo» (dataset reale zenmoney) |
| N26: esercente | «non verificato» (B/C, blog N26) | «importo + esercente» (dataset reale zenmoney) |
| Wise: importo/esercente | «non verificato» (B, Wise Help) | «importo + valuta + esercente (+ importo convertito)» (dataset reale zenmoney) |
| Push di importo definitivo dopo una preautorizzazione | §4: «Nessuna fonte documenta una push di storno, di rilascio o di importo definitivo» | Revolut «Payment updated from 1 € to 4 €» (dataset reale zenmoney): l'importo si **aggiorna** dopo la preautorizzazione. Non documentato per storno o rilascio |
| Preautorizzazione al distributore | «circa 100 €» (Autoblog); per N26 «l'importo trattenuto» (support.n26.com) | N26: «ai distributori di benzina l'importo nella push è la preautorizzazione (100–150 €), non la spesa reale» (fonti N26 ufficiali citate nella precedente, tra cui support.n26.com) |
| Poste | Push gratuita per «tutte le tipologie di operazioni in dare o avere», soglia facoltativa (B, foglio informativo Postepay Evolution 20/06/2026) | Le pagine ufficiali «Notifiche - informative e alert» descrivono solo **SMS a pagamento** (da 0,25 €); push «poco documentata» (articolo quotidiano.net). Giudizio ❓, «la più a rischio» (poste.it, quotidiano.net) |
| Fineco: push carta | «Sì (carte e bonifici in uscita)» (D, forum FinanzaOnline) | «non confermato»: le pagine ufficiali parlano di push per Mobile Code/conferme e Fineco Pay (finecobank.com, ufficiale) |
| BPER: push movimenti | «Sì (carta; alert alla richiesta di autorizzazione)» (C, Smart BPER Card su Google Play) | «probabile, non confermato da una pagina BPER» (brochure sicurezza BPER, documento Bibanca: affidabilità parziale) |
| MPS | Push dall'app MPS per accrediti, addebiti, saldo, carte (B, mps.it/supporto) | «probabile solo per le carte emesse da Nexi»; «nessuna pagina MPS trovata» sulle push di movimento (regolamento SMS MPS + Nexi: «affidabilità media: deduzione») |
| illimity | «Sì (carta via Nexi, sopra i 2 €)» (B, contratto agosto 2026) | «non confermato», nessuna fonte ufficiale (scheda App Store) |
| UniCredit carta: ultime 4 cifre | Dichiarate dalla pagina ufficiale (C, estratto di ricerca) | «Ultime cifre carta: non confermato» (unicredit.it, ufficiale) |
| ING: percorso di attivazione | Impostazioni > Alert (B, App Store) | «Altro > Notifiche push (percorso dal manuale carte commerciali; per il retail da verificare)» |

### Dettagli in più (non in contraddizione)

- **UniCredit:** attivazione da app Profilo > Impostazioni > Notifiche; storico in «Comunicazioni > Notifiche Push»; per Google Pay una push per ogni pagamento (unicredit.it, ufficiali).
- **Intesa:** per Gestione Notifiche serve O-Key/My Key attivo.
- **Sella:** SMS MemoShop a 0,12 € l'uno, push gratuite (sella.it, foglio informativo citato nei risultati di ricerca).
- **Mediolanum:** SMS solo per importi ≥ 50 € (o ≥ 2 € all'estero) (regolamento Alert 2026, ufficiale).
- **Mediobanca Premier:** alert «via e-mail, notifica push e - per importi superiori a €50 - anche via sms»; partnership Nexi dal 2021 (qualebanca.com, terzi, «possibile datata»).
- **Revolut + Apple Pay:** arriva anche la notifica del Wallet (doppione).
- **Hype:** la precedente nota che lo snippet sulla soglia 500 € è troncato: «non è chiaro se la soglia 500 € valga solo per gli SMS — probabilmente sì».
- **Lingua:** Revolut, N26 e Wise hanno testi reali solo in inglese; serve la versione con app in italiano.

### Banche in più (assenti in questa ricerca)

- **BBVA Italia:** push movimenti «probabile» («avvisi istantanei per ogni operazione», articolo di terzi di qualità bassa: businessonline.it); nessuna pagina ufficiale italiana; esempio italiano non trovato; esempi BBVA Spagna sopra → «indizio forte che la versione italiana contenga importo ed esercente, **da verificare**». Giudizio 🟡.
- **Trade Republic:** push movimenti carta «probabile», nessuna fonte che ne descriva il testo (pagamentidigitali.it, terzi, solo condizioni carta). Giudizio ❓.

### Classificazione della precedente (✅ / 🟡 / ❓)

Legenda originale: ✅ adatta (importo nel testo confermato da fonte ufficiale o testo reale) · 🟡 push esiste, testo da verificare · ❌ esclusa · ❓ informazioni insufficienti. Nessuna banca ❌ con certezza.

- ✅ UniCredit · Mediolanum («da verificare il testo») · Revolut · N26 · Wise
- 🟡 Intesa Sanpaolo · Banco BPM · Crédit Agricole · BNL · Banca Sella · MPS · ING Italia · Widiba · Mediobanca Premier · Hype · BBVA Italia · isybank
- ❓ BPER · Poste · Fineco · illimity · Satispay · PayPal · Trade Republic · buddybank

La precedente non copre Credem, BCC (Iccrea e Cassa Centrale), Popolare di Sondrio, bunq, Nexi Pay come voce a sé, American Express, Apple Wallet e Google Wallet.

## 6. Fonti

**Fonte primaria:** notifiche UniCredit reali raccolte da Matteo il 2026-11-30 e prova del trigger iOS 27 (UniCredit e WhatsApp, anche a telefono bloccato).

**Ufficiali (banche ed emittenti):** [Nexi, Regolamento notifiche applicative](https://www.nexi.it/content/dam/nexi/download/trasparenza/regolamenti/servizio-notifiche-applicative-app-nexi.pdf) · [Mediolanum, Guida Alert 2026](https://www.bancamediolanum.it/static-assets/documenti/file/it/2026/04/16//Regolamento_Servizio_Alert.pdf) · [Poste, foglio informativo Postepay Evolution](https://www.media.poste.it/bancoposta/pdf/trasparenza/FI_PE.pdf) · [Poste, Paga con Postepay](https://www.poste.it/paga-con-postepay) · [Poste, Postepay Evolution](https://www.poste.it/carte-postepay/postepay-evolution) · [Intesa, Gestione Notifiche](https://www.intesasanpaolo.com/it/common/landing/info/servizio-sms.html) · [Intesa, FAQ carte](https://www.intesasanpaolo.com/content/internetbanking/it/faq/common/faqHome/carte.privati.html) · [Isybank, FAQ](https://www.isybank.com/it/domande-frequenti/app-e-internet-banking.html) · [UniCredit, carte](https://www.unicredit.it/it/privati/carte/tutte-le-carte/informazioni-utili/le-carte-unicredit.html) · [UniCredit, sicurezza](https://www.unicredit.it/it/info/sicurezza/operazioni.html) · [Banco BPM, Istruzioni d'uso v8](https://www.bancobpm.it/media/2026/06/Istruzioni-duso-Debito-e-Credito_v8.pdf) · [MPS, notifiche](https://www.mps.it/supporto/profilo/il-mio-profilo-notifiche-via-email-e-sms.html) · [BPER, contratto Smart Banking (Bibanca)](https://bibanca.it/yep-repository/bibanca/media/T&C_smartbanking.pdf) · [Smart BPER Card](https://play.google.com/store/apps/details?id=it.gruppobper.smartbpercard&hl=en_GB) · [BPER, da SCRIGNO](https://www.bper.it/documents/d/bper/da_scrignointernetbanking) · [BNL, carta di debito](https://bnl.it/rsc/infografiche/card-carrier_carta-debito-bnl.pdf) · [BNL, e-commerce](https://bnl.it/it/Individui-e-Famiglie/Internet-e-Mobile/Navigare-in-sicurezza/Pagamenti-ecommerce) · [Sella, guida push](https://www.sella.it/minisito-mobile/guida-notifiche-push-ib.pdf?v=1.0.1) · [Mediobanca Premier, notifiche](https://www.mediobancapremier.com/public/footer/accesso-e-sicurezza/notifiche) · [illimity, contratto agosto 2026](https://a.storyblok.com/f/186519/x/3fe666e01c/contratto-carta-di-debito-internazionale__agosto_2026.pdf) · [Widiba, Classic](https://www.widiba.it/banca-online/campagna/conto-widiba-classic/quali-sono-i-costi-di-conto-widiba-pacchetto-classic) · [Hype Support](https://support.hype.it/privati/subcategories/app-e-impostazioni) · [Revolut, Termini IT](https://cdn.revolut.com/terms_and_conditions/pdf/termini_personali_d035c1ce_2.6.0_1739531146_it.pdf) · [N26, blog](https://n26.com/it-it/blog/come-funziona-una-notifica-istantanea-n26) · [N26, stazione di servizio](https://support.n26.com/it-it/pagamenti-prelievi-e-bonifici/pagamenti-online-e-con-carta/mi-hanno-fatto-pagare-troppo-alla-stazione-di-servizio) · [bunq, 3DS](https://help.bunq.com/articles/what-is-3ds-card-payment-approval) · [bunq, notifiche](https://help.bunq.com/articles/get-notified-adding-your-card-to-apple-pay-google-pay-and-fitbit) · [Wise, notifiche](https://wise.com/help/articles/2952327/how-do-i-manage-my-notifications) · [Amex IT, app](https://www.americanexpress.com/it/servizio-clienti/digital/amex-app.html) · [PayPal IT](https://www.paypal.com/it/digital-wallet/send-receive-money)

**App Store:** [Crédit Agricole](https://apps.apple.com/it/app/credit-agricole-italia/id1502700297) · [Credem](https://apps.apple.com/it/app/credem-banca-per-privati/id441187556) · [Inbank notify](https://apps.apple.com/it/app/notify/id1086096361) · [ING Italia](https://apps.apple.com/app/id6479606116)

**Apple, Google, piattaforme:** [Apple Developer Forums 765516](https://developer.apple.com/forums/thread/765516) · [Apple Developer Forums 852334](https://developer.apple.com/forums/thread/852334) · [Apple Community, campi Transazione](https://discussions.apple.com/thread/256252606) · [Apple Community, emittenti](https://discussions-cn-prz.apple.com/thread/256093305) · [MacStories, iOS 27](https://www.macstories.net/stories/ios-and-ipados-27-review/13/) · [9to5Google, Google Wallet](https://9to5google.com/2023/12/04/google-wallet-notifications/) · [Android NotificationListenerService](https://developer.android.com/reference/android/service/notification/NotificationListenerService) · [Google Play, permessi sensibili](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en) · [Google Play, Financial features](https://support.google.com/googleplay/android-developer/answer/13986130)

**Terze parti, forum, progetti:** [homebudget/Spesify (SMS Fineco)](https://github.com/danielebufarini/homebudget) · [FoglioSpese issue #7](https://github.com/Helio672/FoglioSpese_1/issues/7) · [TuttoAndroid, uRekoin](https://www.tuttoandroid.net/news/2026/07/07/urekoin-app-traccia-spese-1161580/) · [Olik Split](https://oliksplit.app/features/bank-notifications) · [FinanzaOnline, Fineco](https://forum.finanzaonline.com/threads/conto-corrente-fineco-cap-xxiii.2068416/page-11) · [FinanzaOnline, UniCredit Genius](https://forum.finanzaonline.com/threads/carta-prepagata-genius-pay-di-unicredit.2057087/page-28) · [FinanzaOnline, Buddybank](https://forum.finanzaonline.com/threads/conto-corrente-buddybank-di-unicredit.1736261/page-55) · [Community ING](https://community.ing.it/t5/Carte-di-pagamento/Notifiche-pagamenti-carta-di-debito/td-p/60539) · [Revolut Community](https://community.revolut.com/t/wrong-name-of-merchants-in-notifications/47894) · [BankingGeek, Buddybank](https://bankinggeek.com/it/buddybank-recensioni/) · [Aranzulla, BCC](https://www.aranzulla.it/app-per-banca-bcc-1536443.html) · [money.it, Satispay](https://www.money.it/come-funziona-satispay-e-come-pagare) · [Autoblog, preautorizzazione](https://www.autoblog.it/post/carburante-self-service-e-carta-perche-ti-bloccano-100-euro-anche-se-ne-spendi-20) · [Facile.it, preautorizzazione](https://facile.it/carta-di-credito/guida/preautorizzazione-su-carta-come-funziona.html) · [Scribd, contratto Hype](https://it.scribd.com/document/1014051942/T) · [DIRE, SMS falsi UniCredit](https://www.dire.it/12-02-2025/1123405-allerta-della-polizia-di-stato-attenzione-ai-falsi-sms-da-unicredit/) · [Investireoggi, Poste](https://www.investireoggi.it/come-attivare-le-notifiche-e-gli-alert-su-bancoposta-e-postepay-ci-sono-costi-da-pagare/)
