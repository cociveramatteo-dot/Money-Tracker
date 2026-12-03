# Commissione Suprema · Rifiniture 2

Perimetro del codice e del grafo `git diff 57106ca..e605258`. Revisione condotta da Codex nei sei ruoli richiesti da Matteo. Il grafo viene verificato separatamente alla chiusura.

## Giro 1 · Rilievi riprodotti e correzioni

- **Robustezza Android.** In Conti l'accesso diretto alle impostazioni di sistema saltava l'informativa e la scelta delle app bancarie. Il conto ora apre lo stesso foglio di Impostazioni e lo stato dell'accesso si aggiorna al rientro. Unit e integrazione emulatori coprono il percorso. Rif. `308bffe`.
- **Accessibilità Android.** Prima della correzione, il bottone del permesso in tedesco a 1,8× si divideva in frammenti di parola, quasi una lettera per riga. L'allineamento verticale del testo e del bottone lo lascia andare a capo su due righe utili. Screenshot R-17 dopo la correzione ispezionati.
- **Accessibilità e lingua.** In tedesco la soglia saldo spezzava una parola, il grafico iOS pronunciava due parole italiane e le durate del grafico erano fisse. I commit R-19 danno spazio alla traduzione e usano formati localizzati condivisi dalle due UI.
- **Pulizia.** Due espressioni iOS inutilizzate erano valutate per ogni riga e generavano warning. Eliminati i due valori, conservati i controlli effettivi nei percorsi di eliminazione.
- **Collaudo.** Nella prova Android il callback di un menu popup richiede l'azione di accessibilità sul nodo durante l'instrumentation. Il test controlla la scrittura DataStore e la selezione dopo avere riaperto Impostazioni. I test iOS delle guide e del fine mese usano AX-XL esplicito nella nuova prova finale.

## Giro 2 · Riesame

- La suite unit iOS completa ha rilevato che il test R-13 continuava a pretendere i due vecchi testi della guida rimossi in R-19. Il test copre ora i cinque testi che l’utente vede nella guida nuova, mantenendo le asserzioni di presenza e contenuto per ogni lingua (`3cfe1cb`). Suite completa rilanciata.

- Lo StoreKit simulato è rimasto fermo nel primo giro unit. Il riavvio del solo simulatore B, la compilazione per test e l’esecuzione separata con `test-without-building` hanno riportato l’intera suite a 0 fallimenti, incluso StoreKit.
- Su Android il tocco sul menu è stato verificato separatamente sull’emulatore. Dopo un tocco su «A fine mese», il menu si è chiuso e la preferenza era visibile nel selettore.

## Giro 3 · Catture al massimo font verificato

- iOS Statistiche, tedesco AX-XL. I tre importi nella riga risultavano troncati. L’impaginazione ora li dispone in verticale e lascia spazio a titolo e intervalli del grafico (`fe13d32`). Screenshot finale con importi interi.
- iOS Impostazioni, tedesco AX-XL. «Am Monatsende» era troncato nella riga. Il controllo si sposta sotto titolo e descrizione (`694106c`), con testo intero nel menu e nel selettore.
- iOS guida banca, tedesco AX-XL. Titolo di navigazione troncato e numeri dei passi sovradimensionati. Titolo nel contenuto alle taglie accessibili, testo tedesco più breve e dimensione massima per i numeri dei passi (`f636973`, `4d42b62`). Verificate le catture aggiornate.
- Android Statistiche, tedesco 1,8×. Etichette dei totali troncate e opzioni ravvicinate. Adattate le etichette con il componente esistente e aggiunto margine ai due intervalli (`a66b6ac`). Screenshot finale leggibile.

Il giro mirato dopo le correzioni ha chiuso 9/9 test UI iOS. L’ultima prova tedesca della guida banca ha superato il test dopo l’aggiornamento della traduzione. L’intera suite iOS è stata rilanciata sulla revisione finale.
