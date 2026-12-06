# S-83f0 — baseline motore notifiche

Misura del motore attuale sui 19 campioni di movimento e sugli 8 negativi condivisi in `s83f0-baseline-v1.json`. Eseguita su iOS e Android senza memoria né regole utente, valuta EUR e fuso UTC. Gli esiti campo per campo sono identici sulle due piattaforme in questa misura.

**Completezza:** bozza completa = esito `draft` e tutti i campi `requiredFields` specificati per quel campione sono presenti. Il conteggio esclude i negativi. I testi abbreviati/troncati restano proprio tali: non sono stati completati inventando dati. `C/E/M` indica campi attesi corretti / errati / mancanti; conta solo le aspettative valorizzate nel vettore.

| Campione | Origine / qualità del testo | A senza memoria (§26.5) | Esito iOS / Android | C/E/M | Bozza completa |
|---|---|---|---|---:|---|
| S83-UC-001 | UniCredit, Matteo (primaria) | Completa | `draft`, 10,00 EUR entrata `transferIn`; importo, valuta, verso e tipo corretti | 5/0/0 | Sì |
| S83-UC-002 | UniCredit, Matteo (primaria; conto mascherato) | Completa | `draft`, 10,00 EUR uscita `transferOut`; beneficiario “Trade Repubblic”; campi attesi corretti | 6/0/0 | Sì |
| S83-FN-001 | SMS Fineco da README di terzi, non raccolto da Matteo | Completa | `draft`, 9,60 EUR uscita; carta ••2813; esercente Pepco Monza; campi attesi corretti | 7/0/0 | Sì |
| S83-IN-001 | SMS Intesa da zenmoney, terza parte (non push) | Incompleta, conto da scegliere | `draft`, 5,00 EUR uscita; Argenta; manca ••5071 (e il riferimento ••5605 non è nel campo singolo `last4`) | 6/0/1 | No |
| S83-RV-001 | Revolut da zenmoney, terza parte | Completa | `incomplete`, 1,37 EUR; verso `unknown`; esercente contiene anche il saldo ••185,03 | 3/2/0 | No |
| S83-RV-002 | Revolut da zenmoney, terza parte | Incompleta per valuta PLN | `incomplete`, 56,74 PLN uscita; esercente atteso Biedronka non estratto | 4/1/0 | No |
| S83-RV-003 | Revolut da zenmoney, terza parte; importo aggiornato condizionale | Condizionale: richiede bozza precedente da 1 EUR | `incomplete`, verso uscita; importo 4,00 EUR non estratto senza la bozza precedente | 1/0/2 | No |
| S83-RV-004 | Formato Revolut zenmoney, frammento con ellissi | Completa se il formato è integrale | `incomplete`, verso uscita corretto; importo/valuta non presenti nel frammento | 1/0/0 | No |
| S83-RV-005 | Formato Revolut zenmoney, frammento con ellissi | Completa se il formato è integrale | `incomplete`, verso entrata corretto; importo/valuta non presenti nel frammento | 1/0/0 | No |
| S83-RV-006 | Formato Revolut zenmoney, frammento con ellissi | Completa se il formato è integrale | `incomplete`, verso `unknown` invece di entrata; importo/valuta non presenti nel frammento | 0/1/0 | No |
| S83-N6-001 | N26 da zenmoney, terza parte | Incompleta: valuta assente (`E25.00`) | `incomplete`, verso uscita corretto; attesi 25,00 non estratti | 2/0/1 | No |
| S83-N6-002 | Formato N26 zenmoney, frammento con ellissi | Incompleta | `incomplete`, rimborso/entrata; CIRCLE K estratto; importo assente nel frammento | 2/0/0 | No |
| S83-N6-003 | Formato N26 zenmoney, frammento con ellissi | Incompleta | `incomplete`, trasferimento/entrata; importo assente nel frammento | 1/0/0 | No |
| S83-N6-004 | Formato N26 zenmoney, frammento con ellissi | Incompleta | `incomplete`, addebito diretto/uscita; importo assente nel frammento | 1/0/0 | No |
| S83-N6-005 | Formato N26 zenmoney, frammento con ellissi | Incompleta | `incomplete`, prelievo/uscita; importo assente nel frammento | 1/0/0 | No |
| S83-WI-001 | Wise da zenmoney, terza parte | Completa con ancora `That used` | `draft`, 15,53 EUR uscita; esercente Glovo; campi attesi corretti | 5/0/0 | Sì |
| S83-WI-002 | Formato Wise zenmoney, frammento con ellissi | Incompleta per valuta estera | `drop`; MYR mancante; il testo conservato non contiene l’importo | 0/0/1 | No |
| S83-BB-001 | BBVA España da outlayr, terza parte e troncato (non BBVA Italia) | Completa nel formato descritto | `drop`; EUR mancante e verso non determinato dal testo troncato | 0/1/1 | No |
| S83-BB-002 | BBVA España da outlayr, terza parte e troncato (non BBVA Italia) | Completa nel formato descritto | `incomplete`, verso uscita corretto; EUR/importo mancanti nel testo troncato | 1/0/1 | No |
| S83-NEG-001 | Estratto 3-D Secure Revolut riportato dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-002 | Frammento descrittivo OTP dalla ricerca, non messaggio integrale | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-003 | Esempio di accettazione C02, non campione bancario reale | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-004 | Frammento «Paga con Postepay» dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-005 | Frammento descrittivo richiesta Satispay dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-006 | Frammento descrittivo promemoria Poste dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-007 | Frammento descrittivo cashback bunq dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |
| S83-NEG-008 | Frammento descrittivo SEND/PagoPA dalla ricerca | Scarto | `drop` atteso | 1/0/0 | — |

**Risultato:** iOS **4/19 (21,1%)** bozze complete; Android **4/19 (21,1%)**. I negativi sono scartati correttamente in **8/8** casi su entrambe le piattaforme. Nessuna differenza osservata tra le uscite iOS e Android.

Il valore misurato è inferiore alla stima indicativa di §26.5 (≈11/19): diversi modelli citati dalla ricerca sono solo frammenti con ellissi o testi troncati e non forniscono importo/valuta da estrarre. I risultati sui frammenti non equivalgono a una misura su notifiche integrali. Le fonti non primarie sono etichettate nel vettore e non vengono chiamate campioni raccolti da Matteo.

**Verifiche:** test di misura e uguaglianza dei file passati su entrambe le piattaforme. Android: suite completa **648 test, 0 fallimenti, 3 saltati**; `assembleDebug` e `lintDebug` passati. iOS sul simulatore dedicato S83 f0: suite completa **642 passati, 0 fallimenti, 4 saltati**. La prima esecuzione iOS aveva superato di 1,6 ms la soglia del test di latenza preesistente (51,585 ms contro 50 ms); il test isolato e la suite seriale completa successiva sono passati.
