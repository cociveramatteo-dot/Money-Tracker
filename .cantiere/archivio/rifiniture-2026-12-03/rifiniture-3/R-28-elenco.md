# R-28 · Percorsi di eliminazione e fine ricorrenza

La spunta indica che il percorso è stato seguito nel codice fino alla conferma o al suo limite. Gli esiti sul simulatore sono riportati nel cartellino.

| Verificato | Punto di ingresso | iOS | Android |
|---|---|---|---|
| [x] | Editor della ricorrenza → Elimina → Solo questa | Alert R-09 con data effettiva dell’occorrenza | Idem |
| [x] | Editor → Elimina → Questa e le successive | Alert R-09 con data originale inclusa | Idem |
| [x] | Editor → Elimina → Tutte | Alert R-09 con data iniziale della serie | Idem |
| [x] | Editor → Termina da qui | Alert R-09 con data originale inclusa | Idem |
| [x] | Editor → Termina dopo questa | Alert R-09 con data originale esclusa | Idem |
| [x] | Editor → Salta mese | Alert R-09 con mese e anno | Idem |
| [x] | Movimenti → riga reale, tap, pressione lunga (Ricorrenza o Elimina) e swipe Elimina | Tutti aprono l’editor quando la regola si risolve | `edit`, `openRecurrence` e `requestDelete` portano allo stesso editor |
| [x] | Movimenti → Ricorrenti → scheda serie e occorrenza futura virtuale | L’editor riceve regola e data originale | `MovementActions.onSelectRule` apre lo stesso editor |
| [x] | Movimenti → Da confermare → tap o Rimanda → Elimina | L’editor riceve la ricorrenza risolta da `requestDelete` | `edit` o `requestDelete` risolvono regola e occorrenza |
| [x] | Statistiche → Abitudini → dettaglio serie → riga e swipe | Tap e swipe risolvono la regola in `RecurringSeriesDetailView` | Il dettaglio inoltra alle azioni condivise di modifica ed eliminazione |
| [x] | Home → Da confermare → tap o Rimanda → Elimina | `openTransaction` / `requestDeleteTransaction` aprono l’editor | Le azioni Home riusano `edit` / `requestDelete` |
| [x] | Home → Ultimi movimenti | R-20 esclude fisse, trasferimenti e copie collegate o legacy dalla sezione | Idem |
| [x] | Copia orfana con regola assente o ID incongruente | Conferma del singolo movimento, senza azioni sulla serie | Idem |
| [x] | Salva dopo una modifica «Questa e le successive» o «Tutte» | Modifica la pianificazione tramite il normale editor. Le azioni esplicite di cancella/termina/salta passano per R-09 | Idem |

Le copie già effettuate restano nello storico secondo le regole esistenti. L’alert usa il nome della regola salvata anche se il campo descrizione contiene un override o una modifica ancora da salvare. La data effettiva identifica la singola occorrenza spostata. Per i tagli di serie la data originale identifica il confine applicato dal motore.

I casi ai limiti includono la data spostata, il confine inclusivo ed esclusivo, una serie settimanale con più occorrenze nello stesso mese, un nome con Unicode e percentuale e l’assenza di conti e categorie. L’annullamento deve lasciare intatti i dati e una conferma deve inviare una sola operazione. I test di dominio già esistenti coprono storico, convalida e rollback.
