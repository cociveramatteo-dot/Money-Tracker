# Commissione Suprema · Rifiniture 3

Revisione di Codex in sei ruoli, come richiesto per il lavoro in autonomia. Base del diff `6c06c7b`, ramo `rifiniture-1`.

## Giro 1 · Diff e primo collaudo visivo

| Giudice | Voto | Rilievo e correzione |
|---|---:|---|
| Sicurezza e integrità | 9/10 | Verificare che ogni apertura dell’editor lasci i dati intatti fino alla conferma. iOS e Android usano un unico elemento pendente per fissare azione e ambito. I percorsi sono censiti in `R-28-elenco.md`. |
| Pulizia e architettura | 9/10 | R-27 aggiunge un secondo pulsante alla riga con swipe Android. L’opzione è attiva soltanto per il percorso richiesto. Aggiunto un test strumentale che controlla le due azioni. |
| Logica e matematica | 10/10 | Calcoli dei budget, saldi e motore delle ricorrenze invariati. Il filtro dei budget riusa il classificatore della card. Le preferenze Home precedenti mantengono le due direzioni di Saldo e Nome. |
| Prestazioni e fluidità | 9/10 | In `DashboardView.ultimiMovimentiSection` la lista veniva ricalcolata anche per l’ultima riga e per l’altezza. Ora il render riusa una sola selezione e calcola il lookup soltanto quando mostra le righe. Commit `1c6e27c`. |
| Bug e robustezza | 8/10 | I due test UI del foglio conti iOS cercavano un identificatore che mancava in `DashboardView`. Aggiunto `btn_homeAccountOrder` in `9925d73` per esercitare realmente entrambe le configurazioni. |
| Lingua e coerenza UX | 8/10 | Tre rilievi dalle catture. Il titolo Home tedesco AX-XL si spezzava, il simbolo di ordinamento Android ricadeva sul cerchio di riserva e il titolo dell’editor ricorrenze Android era compresso tra i pulsanti. Corretti in `4b461bd`, `d1b8144` e `18920f0`. La maiuscola di Saldo nella scheda Android è stata allineata in `5195e98`. |

## Giro 2 · Riesame dopo le correzioni

Le catture iOS e Android confermano i nove task. I tre comandi Home sono visibili anche in tedesco con testo grande, dopo la correzione `2fd3734`. R-28 usa lo stesso alert nativo su tutti gli ingressi censiti. I test iOS hanno richiesto due correzioni al modo in cui identificano l’editor e il pulsante dopo il ritorno dall’alert. Le tre prove fallite nel primo passaggio sono riuscite al rilancio. Commit `2cd7609` e `1a533d1`.

## Giro 3 · Verdetto sul diff finale

| Giudice | Voto | Esito |
|---|---:|---|
| Sicurezza e integrità | 10/10 | Conferma prima di ogni annullamento o fine di ricorrenza. I test verificano Annulla e la conservazione dei movimenti già avvenuti. |
| Pulizia e architettura | 10/10 | Riuso dei componenti R-09, della freccia di Conti e del classificatore Budget. Le preferenze di ordinamento restano compatibili. |
| Logica e matematica | 10/10 | Le sezioni usano i valori preesistenti. Verificati i confini delle date, il filtro Home, la separazione dei budget e gli ordinamenti. |
| Prestazioni e fluidità | 10/10 | L’elenco Home riusa la selezione nello stesso render. Il benchmark Android delle notifiche è passato insieme alla suite completa a simulatori spenti. |
| Bug e robustezza | 9/10 | I test UI richiesti sono riusciti. L’acquisto di prova StoreKit resta bloccato dalla richiesta di accesso Apple nel simulatore B. |
| Lingua e coerenza UX | 10/10 | Chiavi degli alert provate in sette lingue. Catture ispezionate in chiaro, scuro e tedesco con testo grande. |

**Totale 59/60.** Il limite residuo è il test d’integrazione dell’acquisto StoreKit. Le tre prove locali della stessa suite sono riuscite. L’accesso Apple è comparso nel secondo e nel terzo tentativo. Il primo ha raggiunto il timeout di 600 secondi e il terzo il limite operativo di 120 secondi. Le evidenze sono nei log `ios-unit-finale.log`, `ios-storekit-rilancio.log`, `ios-storekit-terzo.log` e in `ios-storekit-terzo-screen.png`.

La cattura iOS del foglio conti in tedesco mostra un caso con spunte vuote dopo la rigenerazione dei dati demo. Il filtro dei conti può incontrare ID vecchi nella preferenza di visibilità. La compatibilità delle preferenze di ordinamento è coperta dai test legacy e dalla riapertura del foglio dopo il salvataggio.

