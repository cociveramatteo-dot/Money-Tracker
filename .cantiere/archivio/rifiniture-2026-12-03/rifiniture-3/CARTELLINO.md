# Bucktrail · Rifiniture 3

Cartella `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture` · ramo `rifiniture-1` · base `6c06c7b` · HEAD `45cb550` · Codex · 2026-12-03 02:26.

## Task e prova sul telefono

| Task | Stato | Commit | Verifiche | Cosa verificare sul telefono |
|---|---|---|---|---|
| R-20 · Ultimi movimenti | Fatto | `3dad437`, `4b461bd`, `1c6e27c` | HomeCompactSplit e prova di esclusione dell’occorrenza in RecurrenceFlow. Emulatore Android IT e DE a testo grande. | Apri Home e scorri fino a Ultimi movimenti. Controlla l’ordine per giorno decrescente, l’assenza del menu e di fisse, ricorrenze e trasferimenti, e la riga divisa compatta. |
| R-21 · Ordina Movimenti | Fatto | `1e43cf0` | SortMenu e ListSorting. Menu sul simulatore e sull’emulatore. | Apri il menu accanto al filtro Categoria. Le opzioni sono Data, Importo e Nome. Tocca due volte la stessa opzione per invertire la freccia. |
| R-22 · Barra Pianifica | Fatto | `d94d8a9`, `d1b8144` | SortMenu. Barra e opzioni su entrambi, con catture Android IT e DE a testo grande. | In Budget verifica ordinamento, storico e impostazioni in quest’ordine. In Obiettivi verifica ordinamento e impostazioni. Apri entrambi i menu e controlla le opzioni. |
| R-23 · Elenco Budget | Fatto | `a7f9087` | BudgetHeroFlip. Su Android prova con entrambi i tipi di budget e prova con lato conti vuoto. | Usa un mese con budget per categoria e per conto. Tocca Conti e Categorie sulla card. Controlla le righe sotto e prova un mese in cui un lato è vuoto. |
| R-24 · Sezione Banca | Fatto | `a6e9b23` | SiriAccountNotif e prova banca in NewFlowsR15. Posizione verificata sull’emulatore. | In Impostazioni scorri dopo la modalità demo. Movimenti dalla banca (Beta) è subito sopra Siri & Comandi rapidi su iOS e Scorciatoie su Android. |
| R-25 · Versione | Fatto | `46ea88a` | SettingsR04, test versione iOS e AppVersionTest Android. Metadati APK e Impostazioni. | In Impostazioni → Info verifica `2.0 (3)`. |
| R-26 · Ordina conti in Home | Fatto | `ac3cb5c`, `9925d73`, `5195e98`, `2fd3734` | AccountOrderingR14. Preferenze legacy, ripetizione del tocco e catture su Android IT e DE a testo grande. | In Home tocca il controllo accanto a Gestisci. Verifica Personalizzato, Saldo e Nome. Tocca Saldo e Nome due volte, salva e riapri per controllare la preferenza. |
| R-27 · Swipe crediti | Fatto | `981843d`, `deb7cea`, `97bb777` | SplitCreditsR12 e SplitCreditSwipeUiTest. Menu contestuale, modifica, elimina e conferma. | In Movimenti → Da rimborsare fai swipe verso sinistra su una spesa non fissa. Tocca Modifica. Ripeti con Elimina e annulla l’alert. Controlla la pressione lunga. |
| R-28 · Alert ricorrenze | Fatto | `5f73bc5`, `0424af3`, `cceb049`, `18920f0`, `2cd7609`, `1a533d1` | RecurrenceFlow, RecurrenceCancelAndHome, RecurrenceAppearance e RecurrenceConfirmationUiTest. Chiavi in sette lingue e confini delle date. | In una ricorrenza di prova apri Elimina nei tre ambiti, Termina da qui, Termina dopo questa e Salta mese. Verifica nome, data, ambito, Elimina rosso e Annulla. Per Home apri la ricorrenza da Da confermare. |

## Scelte

- In Home è rimasta la visualizzazione precedente dei movimenti normali pianificati. R-20 esclude le copie collegate tramite `templateId`, anche se la frequenza della copia è vuota.
- L’elenco Budget usa lo stesso classificatore della card. Gli stati vuoti riusano le chiavi R-11 già presenti nelle sette lingue.
- Le cinque preferenze salvate di ordinamento Home conservano valore e direzione. La scelta di Saldo o Nome preserva l’ordine manuale sottostante.
- L’alert delle ricorrenze usa la data effettiva per una sola occorrenza e la data originale per il confine di serie. I movimenti già avvenuti restano nello storico.
- Il collaudo ha usato il simulatore iOS **iPhone 18 Pro B** e l’emulatore Android **Bucktrail_API_36**. Le catture e i log sono nelle cartelle dei task. Il censimento dei percorsi di eliminazione è in [R-28-elenco.md](R-28-elenco.md).

## Collaudo complessivo

- Android completo riuscito a simulatori spenti. 618 test, 3 skip, zero fallimenti. Log `android-finale-isolato.log`.
- Android strumentale R-27 e R-28 riuscito in italiano chiaro e tedesco scuro con testo 1,8×. I test su emulatore e le schermate sono stati controllati.
- iOS UI. 14 prove ricorrenze passate, tre al rilancio. Ultimo gruppo 16/16. Siri e collegamento banca 2/2 nel primo gruppo. Log `ios-ui-ricorrenze/ios.log`, `ios-ui-r28-rilancio/ios.log`, `ios-ui-finale/ios.log` e `R-27/ios.log`.
- iOS unit. 597 esiti positivi nel giro completo prima del timeout StoreKit. Le tre prove locali di StoreKit sono riuscite al rilancio mirato. Il test di sincronizzazione a due dispositivi ha usato il suo skip previsto.
- **StoreKit acquisto di prova bloccato dopo tre tentativi.** Il primo ha raggiunto il timeout di 600 secondi. Dopo il riavvio del solo simulatore B è comparsa la richiesta di accesso Apple. La richiesta è ricomparsa con lingua e regione della configurazione di prova, fino al limite operativo di 120 secondi. Log e schermate sono raccolti nella cartella di rifinitura.

Grafo aggiornato in `45cb550` con 13.439 nodi, 31.907 archi e 794 comunità. La [Commissione Suprema](COMMISSIONE.md) chiude a 59/60. Il lavoro è locale su `rifiniture-1`.
