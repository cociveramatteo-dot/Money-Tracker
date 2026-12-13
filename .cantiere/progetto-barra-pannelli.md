# Barra nuova, pannelli a pressione lunga, calendario, guida — deciso con Matteo il 2026-12-13

Schizzi: `/Users/matteo/Downloads/IMG_8365.HEIC`. Esecutore: Claude Code da solo (ordine di Matteo), iOS poi Android.
Dubbi: si sceglie l'opzione consigliata e la si annota in fondo.

## Barra
- Solo icone (nome nascosto, resta per accessibilità). Inattive a contorno, attiva piena, nera (colore `ink`, adattivo).
- Barra e «+» sulla stessa riga, due blocchi separati ad angoli arrotondati. In Statistiche niente «+», posto vuoto (le icone non si spostano).

## Pressione lunga (1 secondo)
- Cerchietto che si riempie (parte dopo un attimo), mini vibrazione, l'icona scivola a sinistra e resta sola,
  sopra la barra si apre un pannello **nero come la card Sentiero** con titolo e ×. Funziona da qualsiasi tab,
  la tab non cambia finché non si sceglie una voce.

| Tab | Voci |
|---|---|
| Home | E se? · Spese fisse del mese · Entrate fisse del mese |
| Movimenti | Cerca · Da confermare · Da rimborsare |
| Statistiche | Calendario (dentro il pannello) |
| Pianifica | Crea budget · Crea obiettivo · Storico budget |
| Conti | Nuovo conto · Giroconto |

## Calendario
- Quadratino verde se quel giorno l'app è stata aperta, vuoto se no. Frecce per i mesi.
- Contatore in alto: tocco alterna «giorni verdi / giorni» e percentuale.
- Le aperture si registrano dal giorno dell'aggiornamento (solo locale, nessuna modifica allo schema dati).

## Icone in alto a destra
- Senza quadratino: ingranaggio (anche in Home) e «?». Tutte le altre: col quadratino come in Home oggi.
- Via dall'alto: «E se?» (Home) e «Storico» (Pianifica). Adattare tutto ciò che li puntava.

## Punto di domanda
- Ovunque sui dati veri, mai in demo. Pallini (sullo schermo e nell'elenco) solo per ciò che esiste; numerazione senza salti.
- Un pallino sulla barra: «tieni premuto per le scorciatoie».

## Giro guidato
- Resta sulla demo. Nuova sezione dedicata ai pannelli. Aggiornare guida, card primi passi, testi in 7 lingue.
- Correggere il bug visivo nel passaggio fra gli step (es. «Le basi» 1→2) e tutti quelli simili. Requisito di Matteo: fluidità.

## Fluidità e velocità in tutta l'app (aggiunto da Matteo il 2026-12-13, a lavoro in corso)
- Cercare e correggere scatti, lampi, salti, ritardi e lentezze visive in **tutta** l'app, non solo nella guida.
- Metodo: registrare il simulatore (cambio tab, fogli, filtri, ricerca, scorrimento, tema, avvio) e guardare i
  fotogrammi; controllare nel codice i calcoli pesanti dentro i `body` e le animazioni che spostano più del dovuto.

## Avanzamento
- Guida iOS: transizione fra step corretta (capitolo 1 verificato a video); capitoli 2–5 in controllo.

## Scelte fatte in autonomia

- «Crea budget» ha l'icona del tachimetro, «Crea obiettivo» la bandierina; «Storico budget» l'orologio con freccia.
- Nel calendario la percentuale è sui giorni di tutto il mese (non solo quelli trascorsi).
- Il calendario conta le aperture dal giorno dell'aggiornamento: prima non venivano registrate.
- In modalità demo il calendario mostra giorni di esempio.
- La voce in Conti si chiama «Trasferimento tra conti».
- La scorciatoia «Spese/Entrate fisse del mese» azzera i filtri avanzati, per non mostrare un elenco parziale.
- Col pannello Statistiche aperto il «+» resta nascosto, come nella scheda Statistiche.
- Il capitolo «Scorciatoie» è il numero 2 del giro guidato.
- Tolto l'ingrandimento di sistema delle icone della barra: la pressione lunga apre il pannello.
- Fluidità (13/12): cambio scheda, filtri dei Movimenti, Budget/Obiettivi, segmenti delle spese divise e modalità di
  ordinamento dei conti cambiano di colpo, senza animazione sul contenuto (si sovrapponevano righe e icone); sfuma solo il pulsante.
