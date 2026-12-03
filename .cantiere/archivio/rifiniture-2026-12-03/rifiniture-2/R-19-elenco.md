# R-19 · Elenco delle rifiniture

## Piano e parità

- [x] Censita la sezione letterale «In corso / prossimi» di PIANO.md (righe 7–183): zero titoli o sottotask `[ ]` candidati. Le righe più avanti sono sezioni distinte. S-60, S-71, S-81, S-82 e le attività `[?]` sono escluse. S-91u cambierebbe i gesti e si trova nella roadmap separata.
- [x] Inventario Android §7 F-010/F-016: il documento è datato, `FixedTotalTile`/banner Home e lo splash nativo sono verificabili nel codice attuale.
- [x] F-015: in tedesco con font 1,8× l'avviso saldo basso nei Conti Android spezza una parola tra due righe. Applicare una formulazione che vada a capo per parole su entrambi i sistemi.
- [x] F-143: verifica presenza delle chiavi nuove e copertura delle nuove schermate con i test iOS/Android.
- [x] F-013/F-030/F-041/F-042/F-140: gli interventi residui riguardano interazioni, classificazione, preferenze, ciclo di vita o pubblicazione. Esclusi dal giro di rifiniture senza cambi di comportamento. L'equivalente dell'aggiunta rapida Android F-140 è coperto da R-17.

## Avvisi, testo e codice morto

- [x] Quantificare warning di build iOS e Android prima/dopo. Lint Android separato.
- [x] Rimuovere il valore non letto `needsConfirm` in Movimenti iOS. Nessuna modifica al percorso effettivo di eliminazione.
- [x] Tradurre i periodi 6/12 mesi in Statistiche e la descrizione VoiceOver del grafico.
- [x] Correggere l'etichetta ricorrenze «Da questa in poi» fuori dall'italiano usando la stringa dell'opzione già tradotta.
- [x] Eliminare due vecchie stringhe esclusivamente iOS della guida Siri, sostituite da R-17, e controllare chiavi duplicate/mancanti.


## Esito delle build pulite dell'app

| Piattaforma | Prima | Dopo | Avvisi residui |
|---|---:|---:|---|
| iOS | 3 | 1 | Costruttore UIKit deprecato in Auth, area protetta. |
| Android | 4 | 4 | Tre avvisi di nullabilità in Sync, area protetta. Uno in Sheets.kt per il callback che tiene la riga in posizione quando lo swipe apre una conferma. La migrazione ad ancore dinamiche richiederebbe una verifica separata del gesto. |

Lint Android: 0 errori, 261 → 260 warning, 7 suggerimenti. Il compilatore e lint hanno conteggi distinti. I log della suite test riportano inoltre avvisi preesistenti di XCTest/attori e KAPT sulle opzioni dei processori dei sorgenti di test. [API Compose](https://developer.android.com/reference/kotlin/androidx/compose/material3/rememberSwipeToDismissBoxState.composable)

La scansione delle risorse e dei letterali SwiftUI visibili rileva 0 duplicati e 0 chiavi mancanti tra le sei traduzioni iOS. I letterali sorgente italiani usano la normale risoluzione di SwiftUI. Android ha una chiave solo nel fallback, il nome invariabile Bucktrail. Le chiavi nuove sono testate in tutte e sette le lingue su entrambe le piattaforme. Il selettore Android è stato provato anche con un tocco sull'emulatore, oltre alla prova con accessibilità.

In iOS AX-XL, i tre totali delle Statistiche passano sotto l’altro, il menu della soglia si sposta sotto il testo e la guida banca mostra il titolo completo e i numeri dei passi. I 9 test UI iOS del dopo-correzione sono verdi. Le viste prima/dopo sono state confrontate sul simulatore B, con tedesco e AX-XL reali.
