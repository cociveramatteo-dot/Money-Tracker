# Notifiche push delle banche italiane — idoneità per la registrazione automatica delle spese (Bucktrail)

Ricerca web del 2026-11-30 (capocantiere, Claude Code · Sonnet). Collegata a S-83 «spese automatiche dalle notifiche».
Regola seguita: **nessun testo di notifica inventato**. Quando non è stato trovato un esempio reale c'è scritto «esempio non trovato».

## 0. Cose da sapere prima (valgono per molte banche)

1. **Molte carte italiane passano da Nexi.** Il regolamento Nexi «Servizio Notifiche Applicative» (n. 5, gennaio 2024) dice che per ogni pagamento o prelievo **da 2 € in su** arriva una notifica con questo «set minimo»: *tipo notifica (autorizzazione, prelievo), ultime 4 cifre della carta, importo, data e ora, insegna esercente, valuta*. Gratuito, si attiva in app Nexi Pay alla voce «Notifiche per Movimenti».
   - ⚠️ **Rischio importante per Bucktrail:** lo stesso regolamento dice che la notifica *«avvisa il Titolare di un ordine di pagamento … mentre i dettagli vengono richiesti nel momento in cui tocca l'avviso»* (modalità «Pull»). Quindi **il testo della push sullo schermo potrebbe non contenere l'importo**: i dettagli si vedono solo aprendo l'app. Da verificare con una notifica vera.
   - All'estero Nexi manda un **SMS** invece della push.
   - Fonte: https://www.nexi.it/content/dam/nexi/download/trasparenza/regolamenti/servizio-notifiche-applicative-app-nexi.pdf (ufficiale, gen. 2024)
2. **Le banche tradizionali spesso hanno due binari:** SMS Alert (a pagamento, o gratis sopra una soglia) e notifiche push in app (quasi sempre gratuite). Per Bucktrail serve **la push** (gli SMS non attivano il trigger «Quando ricevo una notifica» di iOS; su Android un SMS potrebbe essere letto dall'app Messaggi, ma non è l'obiettivo).
3. **Le notifiche di sicurezza (autorizzazione acquisti online / 3-D Secure)** non sono notifiche di movimento: chiedono di confermare un pagamento. Possono contenere importo ed esercente, ma arrivano *prima* del pagamento e solo per l'e-commerce: non vanno contate come spesa (rischio doppioni o spese mai concluse).
4. **Dataset di testi reali:** il repository open-source `zenmoney/sms-formats` raccoglie testi reali di SMS/push con le regex per leggerli. Contiene Revolut, N26, Wise, Intesa Sanpaolo (SMS) e altri; **non contiene** quasi nessuna banca italiana in formato push. https://github.com/zenmoney/sms-formats

---

## 1. UniCredit
1. **Push movimenti: sì.** Pagina ufficiale carte: «SMS Alert ti informa gratuitamente via SMS o notifica App sulle principali operazioni effettuate con la tua carta (importo, esercente, data e ora)». Per Google Pay: notifica push per ogni pagamento. Bonifici in entrata: **sì** (esempio reale catturato da Matteo, sotto).
2. **Contenuto:** importo, esercente, data, ora (dichiarato dalla banca). Ultime cifre carta: non confermato.
   - **Esempio reale (bonifico istantaneo in entrata, catturato col trigger iOS 27):** titolo «Bonifico Istantaneo», corpo «Caro Cliente, hai appena ricevuto un bonifico istantaneo di 10 EUR alle ore 14.03. I fondi sono già nella tua disponibilità.»
   - Esempio pagamento carta: **esempio non trovato.**
3. **Attivazione:** app UniCredit → Profilo > Impostazioni > Notifiche. Storico in «Comunicazioni > Notifiche Push». Gratis.
4. SMS: stesso servizio «SMS Alert», gratuito secondo la pagina carte.
5. Fonti: https://www.unicredit.it/it/privati/carte/tutte-le-carte/informazioni-utili/le-carte-unicredit.html · https://www.unicredit.it/it/privati/servizi-digitali/tutti-i-servizi/pagamenti-digitali/google-pay.html · https://www.unicredit.it/it/privati/servizi-digitali/tutti-i-servizi/pagamenti-digitali/bancomat-pay.html (ufficiali, consultate 2026-11-30) · esempio reale: test di Matteo, novembre 2026.

## 2. Intesa Sanpaolo
1. **Push movimenti: sì**, tramite «Gestione Notifiche» (canale app, SMS o email), per conto e carte.
2. **Contenuto push:** esempio push non trovato. **Esempio reale di SMS** (dal dataset zenmoney, mittente 4860000): «INTESA SANPAOLO: Hai pagato 5,00 EUR con la carta virtuale *5071 rif. carta *5605 il 11.03 alle ore 08:52 da ARGENTA, 0, REGGIO EMILIA.» → è probabile che la push usi un testo simile (importo, carta, data/ora, esercente), ma **non è verificato**.
3. **Attivazione:** sito/app → Il mio profilo → Gestione Notifiche; serve O-Key/My Key attivo. Push gratuite.
4. SMS disponibili (costo secondo contratto).
5. Fonti: https://www.intesasanpaolo.com/it/common/landing/info/servizio-sms.html (ufficiale) · https://github.com/zenmoney/sms-formats/tree/main/src/Intesa%20Sanpaolo-it_15846 (dataset reale, SMS).

## 3. BPER Banca
1. **Push movimenti: probabile, non confermato** da una pagina BPER. La brochure sicurezza invita a «usare l'app ufficiale per monitorare i pagamenti».
2. Contenuto: non documentato da BPER. (Un documento Bibanca — banca del gruppo BPER — descrive push con importo, valuta, esercente e ultime 4 cifre, ma riguarda l'autorizzazione delle transazioni.) **Esempio non trovato.**
3. Attivazione: non documentata online.
4. Non chiaro.
5. Fonti: https://www.bper.it/documents/d/bper/brochurebper_sicurezza_informatica · https://bibanca.it/yep-repository/bibanca/media/T&C_smartbanking.pdf (ufficiali, affidabilità parziale).

## 4. Banco BPM (YouApp, Webank)
1. **Push movimenti carta: sì**, per circuiti nazionali e internazionali.
2. Contenuto: non dettagliato nei documenti trovati. **Esempio non trovato.**
3. **Attivazione:** YouApp → Carta → Impostazioni carta → Gestione Alert → scelta canale **push (gratuito)** o SMS (a pagamento). Serve YouApp installata con notifiche attive.
4. SMS a pagamento secondo contratto.
5. Fonti: https://www.bancobpm.it/media/2026/06/Istruzioni-duso-Debito-e-Credito_v8.pdf · https://www.bancobpm.it/media/2025/04/NUMIA-Istruzioni-duso-Debito-Nazionale.pdf (ufficiali, 2025–2026).

## 5. Crédit Agricole Italia
1. **Push movimenti: sì.** Scheda App Store ufficiale: «notifiche push informative e alert gratuiti su transazioni e prelievi con carta, movimenti sul conto corrente e operazioni autorizzate».
2. Contenuto: non documentato. **Esempio non trovato.**
3. Attivazione: in app (percorso non documentato); gratuite.
4. —
5. Fonte: https://apps.apple.com/app/id1502700297 (scheda ufficiale dell'app).

## 6. BNL (BNP Paribas)
1. **Push movimenti carta: sì** («attivare e ricevere le notifiche sulle spese» dall'app BNL).
2. Contenuto: non documentato. **Esempio non trovato.**
3. **Attivazione:** gratis, app BNL (es. Conti e Carte > Carta > Gestisci), più permesso notifiche nel telefono; alternativa SMS Alert.
4. SMS Alert gratuito per la prepagata (card carrier).
5. Fonti: https://bnl.it/rsc/SupportingFiles/brochure-prodotti/Brocure_carte_BNL.pdf · https://bnl.it/rsc/infografiche/Card_Carrier_BNL_Prepagata_Mastercard.pdf (ufficiali).

## 7. Banca Sella
1. **Push movimenti carta: sì**, servizio **MemoShop** (push o SMS) per l'uso della carta. Movimenti di conto/bonifici: non confermato.
2. Contenuto: non documentato. **Esempio non trovato.**
3. **Attivazione:** Internet Banking → Profilo personale → SMS / Notifiche push → riga MemoShop → «Modifica» → da SMS a Notifiche Push → Salva (OTP in app Sella). Push **gratuite**, SMS 0,12 €.
4. SMS 0,12 € l'uno.
5. Fonti: https://www.sella.it/minisito-mobile/guida-notifiche-push-ib.pdf (ufficiale) · foglio informativo citato nei risultati di ricerca (costo push 0, SMS 0,12 €).

## 8. Monte dei Paschi (MPS)
1. **Push movimenti: probabile solo per le carte emesse da Nexi** (app Nexi Pay, vedi §0). Nessuna pagina MPS trovata che descriva push di movimento dall'app Banca MPS.
2. Se carta Nexi: set minimo Nexi (tipo, ultime 4 cifre, importo, data/ora, esercente, valuta), con il dubbio della modalità «Pull». **Esempio non trovato.**
3. App Nexi Pay → «Notifiche per Movimenti».
4. MPS ha un regolamento servizi SMS (a pagamento secondo contratto).
5. Fonti: https://www.mps.it/static/upload/reg/regolamento-servizi-sms2.pdf · regolamento Nexi §0 (affidabilità media: deduzione).

## 9. Poste Italiane (BancoPosta / Postepay)
1. **Push movimenti: sì, ma informazione poco precisa.** Dal 2025 le app BancoPosta e Postepay sono confluite nell'**App Poste Italiane**; un articolo parla di «avvisi in tempo reale su movimenti, pagamenti e operazioni non contabilizzate». Le pagine ufficiali «Notifiche - informative e alert» descrivono invece solo gli **SMS a pagamento** (da 0,25 € l'uno) per prelievi, pagamenti, soglia minima, accredito stipendio/pensione.
2. Contenuto push: **esempio non trovato.**
3. Attivazione: notifiche dal telefono + personalizzazione in App Poste Italiane (tutorial ufficiale).
4. **Sì, SMS a pagamento** (≥ 0,25 €).
5. Fonti: https://www.poste.it/servizi-accessori-conti-bancoposta/notifiche-alert · https://www.poste.it/tutorial/app-poste-italiane/attiva-le-notifiche-app-poste-italiane (ufficiali) · https://www.quotidiano.net/tech/addio-bancoposta-e-postepay-ecco-la-nuova-app-unificata-poste-italiane-p09bf6wk (giornale).

## 10. Fineco
1. **Push movimenti carta: non confermato.** Le pagine ufficiali parlano di notifiche push per Mobile Code/conferme e per Fineco Pay (accredito al beneficiario via SMS, email e push). Nessuna fonte su push per ogni pagamento con carta.
2. **Esempio non trovato.**
3. Notifiche da abilitare in app e nel telefono.
4. —
5. Fonti: https://it.finecobank.com/fineco-app/ · https://it.finecobank.com/banking/fineco-pay/ (ufficiali).

## 11. Banca Mediolanum
1. **Push movimenti carta: sì** (pagamenti e prelievi carta di debito Mediolanum Card, via app Mediolanum o Nexi Pay). Bonifici: articoli di terzi parlano di push su entrate e uscite, non confermato da fonte ufficiale.
2. **Contenuto (ufficiale, guida aprile 2026):** per operazioni **≥ 2 €** notifica con «tipologia operazione; ultimi quattro numeri della Carta; importo; data e ora; insegna esercente; valuta». **Esempio di testo non trovato.**
3. **Si attivano da sole** entrando nell'app Mediolanum (o attivando Nexi Pay); sostituiscono gli SMS. Gratis.
4. SMS solo per importi ≥ 50 € (o ≥ 2 € all'estero).
5. Fonte: https://www.bancamediolanum.it/static-assets/documenti/file/it/2026/04/16//Regolamento_Servizio_Alert.pdf (ufficiale, 2026). ✅ fonte migliore trovata tra le banche tradizionali.

## 12. ING Italia
1. **Push movimenti: sì.** Scheda ufficiale dell'app: «Con le notifiche push dell'app ING sei sempre a conoscenza di tutto quello che succede sul tuo conto», movimenti in entrata e uscita in tempo reale. Una recensione (BankingGeek 2026) dice che le push per ogni transazione sono attivabili in modo granulare.
2. Contenuto: **esempio non trovato.**
3. Attivazione: app → Altro → Notifiche push (percorso dal manuale carte commerciali; per il retail da verificare).
4. SMS Alert disponibile.
5. Fonti: https://apps.apple.com/app/id6479606116 (ufficiale) · https://bankinggeek.com/it/conto-corrente-arancio-recensione/ (terzi).

## 13. Banca Widiba
1. **Push movimenti carta: sì** secondo comparatori («notifica via SMS, push o email ogni volta che la carta viene utilizzata»).
2. **Esempio non trovato.**
3. In app (non documentato).
4. SMS disponibile.
5. Fonti: https://www.facile.it/banche-finanziarie/widiba/carte.html · https://www.sostariffe.it/confronto-carte/widiba/ (terzi, affidabilità media).

## 14. Mediobanca Premier (ex CheBanca!)
1. **Push movimenti carta: sì** secondo terzi: alert gratuiti «via e-mail, notifica push e - per importi superiori a €50 - anche via sms». Partnership con Nexi dal 2021.
2. **Esempio non trovato.**
3. In app (non documentato).
4. SMS solo sopra 50 €.
5. Fonte: https://www.qualebanca.com/conti/recensioni/chebanca (terzi, possibile datata).

## 15. Revolut
1. **Push movimenti: sì**, per pagamenti carta, rimborsi, bonifici in entrata e in uscita, pagamenti tra utenti. Attive di default.
2. **Contenuto: importo + esercente sempre; spesso anche saldo.** Esempi reali (dataset zenmoney, notifiche push dell'app `com.revolut.revolut`; il simbolo «║» separa testo e titolo):
   - «🛒 Paid €1.37 at Pd Ramada Balance: €185.03 ║ Pd Ramada»
   - «🛒 You spent PLN56.74 Balance: PLN2,012.75 ║ Biedronka»
   - «🚎️️ Payment updated from 1 € to 4 € EUR balance: 1 010,85 € ║ Autolinee Toscane» (importo aggiornato dopo la preautorizzazione)
   - Altri formati nel dataset: «You sent … It will arrive …», «You've received … from …», «You've received a payment refund of … from …».
   - Esempi in **italiano: non trovati** (la lingua segue quella dell'app). Formato variabile nel tempo; segnalati casi di nome esercente sbagliato e notifiche mancanti.
3. Nessuna attivazione (gestione in Profilo > Notifiche).
4. No.
5. Fonti: https://github.com/zenmoney/sms-formats/tree/main/src/Revolut_15693 (dataset reale) · https://community.revolut.com/t/wrong-name-of-merchants-in-notifications/47894 · https://community.revolut.com/t/card-notification-not-received/41219 (community).

## 16. N26
1. **Push movimenti: sì**, in tempo reale per pagamenti, rimborsi, bonifici in entrata, addebiti diretti, ordini permanenti, prelievi.
2. **Contenuto: importo + esercente.** Esempi reali (dataset zenmoney, in inglese/francese):
   - «Your payment of E25.00 to AMAZON has been successfully processed.»
   - Altri formati: «Your refund of … from CIRCLE K … has been successfully …», «You've received a transfer of … from …», «Your direct debit payment of … has been collected by …», «Your withdrawal of … at … has been successful…».
   - Esempio in italiano: **non trovato**. Attenzione: ai distributori di benzina l'importo nella push è la preautorizzazione (100–150 €), non la spesa reale.
3. Attive di default.
4. No.
5. Fonti: https://n26.com/it-it/blog/come-funziona-una-notifica-istantanea-n26 · https://support.n26.com/it-it/pagamenti-prelievi-e-bonifici/pagamenti-online-e-con-carta/mi-hanno-fatto-pagare-troppo-alla-stazione-di-servizio (ufficiali) · https://github.com/zenmoney/sms-formats/tree/main/src/N26-de_15542 (dataset reale).

## 17. Hype (Banca Sella)
1. **Push movimenti: sì**, «alert in tempo reale … per avvertirli di una transazione appena avvenuta», gratis.
2. **Esempio non trovato.** Il supporto Hype cita gli SMS MemoShop gratuiti che «accompagnano le notifiche push … per transazioni di importo maggiore a 500 euro» (snippet troncato: non è chiaro se la soglia 500 € valga solo per gli SMS — probabilmente sì).
3. Di default in app.
4. SMS MemoShop gratuiti solo sopra 500 €.
5. Fonti: https://support.hype.it/privati/subcategories/acquisti-online (ufficiale, snippet) · https://finanza.economia-italia.com/hype-vs-revolut-confronto-opinioni (terzi).

## 18. BBVA Italia
1. **Push movimenti: probabile** («avvisi istantanei per ogni operazione» secondo un articolo di terzi, di qualità bassa). Nessuna pagina ufficiale italiana trovata.
2. **Esempio italiano non trovato.** Esempi reali di BBVA **Spagna** (stessa piattaforma, lingua diversa): «Pago aceptado de … EUR en CIUDAD DE LAS ARTES Y LAS…», «Purchase of … EUR in EL FORNET ROGER LLURIA with you[r card]…» → indizio forte che la versione italiana contenga importo ed esercente, **da verificare**.
3. Da verificare in app.
4. No.
5. Fonti: https://www.businessonline.it/news/bbva-recensioni-e-opinioni-2024-dei-clienti-su-costi-servizi-affidabilita_n73953.html (terzi, bassa) · https://github.com/danestves/outlayr/pull/781 (campioni reali BBVA ES).

## 19. illimity
1. **Push movimenti: non confermato.** Nessuna fonte ufficiale trovata. La carta di credito Premium è Nexi (vedi §0).
2. **Esempio non trovato.**
3–4. —
5. Fonte: https://apps.apple.com/mx/app/illimity/id1458617320 (scheda app, nessuna menzione).

## 20. Satispay
1. **Push: sì** per pagamenti tra privati, accrediti, richieste; il pagamento in negozio richiede conferma. Testi **non trovati**.
2. **Esempio non trovato.**
3. Di default.
4. No.
5. Fonti: https://www.partitaiva.it/pagare-satispay/ · https://www.fastweb.it/fastweb-plus/digital-magazine/satispay-cose-e-come-funziona/ (terzi).

## 21. PayPal
1. **Push: sì** («notifiche sull'account in tempo reale»), per pagamenti inviati/ricevuti. Testo non documentato; anche il progetto open-source outlayr segnala che per PayPal non esistono campioni pubblici.
2. **Esempio non trovato.**
3. In app → Impostazioni → Notifiche.
4. No.
5. Fonti: https://www.paypal.com/it/digital-wallet (ufficiale) · https://github.com/danestves/outlayr/pull/781.

## 22. Trade Republic
1. **Push movimenti carta: probabile** (app con notifiche), nessuna fonte che ne descriva il testo.
2. **Esempio non trovato.**
3–4. —
5. Fonte: https://www.pagamentidigitali.it/digital-banking/trade-republic-carta-pagamento-saveback-roundup/ (terzi, solo condizioni carta).

## 23. isybank (gruppo Intesa)
1. **Push movimenti: sì**, per conto e carte; push anche per accrediti BANCOMAT Pay.
2. **Esempio non trovato** (probabile somiglianza con Intesa, non verificata).
3. **Attivazione:** app → Altro → Impostazioni e Privacy → Notifiche (app, email o SMS). App ed email gratis.
4. SMS: costo addebitato dal gestore telefonico.
5. Fonti: https://www.isybank.com/it/domande-frequenti/app-e-internet-banking.html · https://www.isybank.com/it/domande-frequenti/pagamenti-digitali.html (ufficiali).

## 24. buddybank (UniCredit)
1. **Push movimenti: non confermato** da fonti trovate (app solo mobile, limiti di spesa in app).
2. **Esempio non trovato.**
5. Fonti: https://www.aziendabanca.it/notizie/recensioni/buddybank · https://buddy.unicredit.it/assets/docs/Guida_al_servizio_buddy.pdf.

## 25. Wise
1. **Push movimenti: sì**, per pagamenti carta e bonifici.
2. **Contenuto: importo + valuta + esercente** (+ importo convertito). Esempi reali (dataset zenmoney, in inglese):
   - «45.30 GEL spent at Glovo. That used 15.53 EUR. Want to split this bill? Tap to get started. ║ Card payment»
   - «Your transfer of … MYR is now in …»
3. Di default.
4. No.
5. Fonte: https://github.com/zenmoney/sms-formats/tree/main/src/Wise_15804 (dataset reale).

---

## Tabella riassuntiva

| Banca | Push movimenti | Importo nel testo | Esercente | Da attivare | Idoneità per Bucktrail | Fonte |
|---|---|---|---|---|---|---|
| UniCredit | Sì (carta, bonifici in entrata) | Sì (verificato su bonifico) | Sì (dichiarato) | Sì, Profilo > Impostazioni > Notifiche | ✅ | unicredit.it + test reale Matteo |
| Intesa Sanpaolo | Sì (Gestione Notifiche) | Probabile (SMS reale sì) | Probabile (SMS reale sì) | Sì, Il mio profilo > Gestione Notifiche | 🟡 | intesasanpaolo.com, zenmoney (SMS) |
| BPER | Non confermato | ? | ? | ? | ❓ | bper.it (brochure) |
| Banco BPM | Sì (carte) | Non documentato | Non documentato | Sì, YouApp > Carta > Gestione Alert (push gratis) | 🟡 | bancobpm.it (istruzioni 2026) |
| Crédit Agricole | Sì (carta, conto, prelievi) | Non documentato | Non documentato | Sì, in app (gratis) | 🟡 | App Store ufficiale |
| BNL | Sì (spese carta) | Non documentato | Non documentato | Sì, app BNL (gratis) | 🟡 | bnl.it (brochure) |
| Banca Sella | Sì (MemoShop carta) | Non documentato | Non documentato | Sì, IB > Profilo > MemoShop → push (gratis) | 🟡 | sella.it |
| MPS | Solo via Nexi Pay (probabile) | Sì su Nexi (forse solo aprendo) | Sì su Nexi | Sì, Nexi Pay > Notifiche per Movimenti | 🟡 | regolamento Nexi |
| Poste (BancoPosta/Postepay) | Sì in App Poste (poco documentato); SMS a pagamento | ? | ? | Sì, App Poste Italiane | ❓ | poste.it, quotidiano.net |
| Fineco | Non confermato per i pagamenti carta | ? | ? | ? | ❓ | finecobank.com |
| Mediolanum | Sì (carta ≥ 2 €) | Sì (ufficiale) | Sì (ufficiale) | Automatico entrando in app | ✅ (da verificare il testo) | regolamento Alert 2026 |
| ING Italia | Sì (entrate e uscite) | Non documentato | Non documentato | Sì, Altro > Notifiche push | 🟡 | App Store ufficiale |
| Widiba | Sì (carta) | Non documentato | Non documentato | Sì, in app | 🟡 | facile.it, sostariffe.it |
| Mediobanca Premier | Sì (carta) | Non documentato | Non documentato | Sì, in app | 🟡 | qualebanca.com |
| Revolut | Sì (tutto) | Sì (testi reali) | Sì (testi reali) | No (default) | ✅ | zenmoney, community Revolut |
| N26 | Sì (tutto) | Sì (testi reali) | Sì (testi reali) | No (default) | ✅ | n26.com, zenmoney |
| Hype | Sì (tempo reale) | Non documentato | Non documentato | No (default) | 🟡 | support.hype.it |
| BBVA Italia | Probabile | Probabile (BBVA ES sì) | Probabile (BBVA ES sì) | ? | 🟡 | businessonline.it, outlayr (ES) |
| illimity | Non confermato | ? | ? | ? | ❓ | App Store |
| Satispay | Sì | Non documentato | Non documentato | No | ❓ | partitaiva.it, fastweb.it |
| PayPal | Sì | Non documentato | Non documentato | In app | ❓ | paypal.com, outlayr |
| Trade Republic | Probabile | ? | ? | ? | ❓ | pagamentidigitali.it |
| isybank | Sì (conto e carte) | Non documentato | Non documentato | Sì, Altro > Impostazioni e Privacy > Notifiche | 🟡 | isybank.com |
| buddybank | Non confermato | ? | ? | ? | ❓ | aziendabanca.it |
| Wise | Sì (carta, bonifici) | Sì (testi reali) | Sì (testi reali) | No (default) | ✅ | zenmoney |

Legenda: ✅ adatta (importo nel testo confermato da fonte ufficiale o testo reale) · 🟡 push esiste, testo da verificare · ❌ esclusa · ❓ informazioni insufficienti.
Nessuna banca è risultata ❌ con certezza: Poste è la più a rischio (gli alert documentati ufficialmente sono SMS a pagamento).

## Cosa resta da verificare con testi veri
- Per ogni banca 🟡/❓ serve **una notifica vera** (screenshot o cattura col trigger iOS 27) per pagamento carta, bonifico in entrata e in uscita.
- **Carte Nexi (MPS, Mediolanum, Mediobanca Premier, illimity Premium, carte di credito di varie banche):** controllare se il testo sullo schermo contiene davvero importo ed esercente o se è un avviso generico (modalità «Pull» del regolamento Nexi).
- **Revolut / N26 / Wise in italiano:** i testi reali trovati sono in inglese; serve la versione con app in italiano.
- Doppioni: alcune banche mandano sia la push di autorizzazione (3-D Secure) sia quella di movimento; Revolut con Apple Pay manda anche la notifica del Wallet. Il parser deve scartare autorizzazioni e doppioni.
- Preautorizzazioni (benzina, Revolut «Payment updated»): l'importo cambia dopo, il parser deve gestire l'aggiornamento.
