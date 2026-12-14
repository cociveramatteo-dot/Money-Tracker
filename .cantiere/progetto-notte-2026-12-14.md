# Notte 13→14 dicembre 2026 — animazioni, fluidità, stress test, checkpoint

## Mandato di Matteo (parole sue)
«va bene, falle tutte. Dopo fai tutti i test che ti ho detto, uno stress test completo dell'app, un checkpoint con giudici e consegni
il cartellino, lavori in autonomia con tutti i permessi che servono, e collaudi e risolvi tutti i problemi che trovi in autonomia.
Al mio risveglio domani mattina installerò l'app, e la voglio perfetta graficamente, velocità impeccabile, nessun bug, nessuno scatto
e niente di aperto. […] se te ne vengono in mente altre aggiungile pure. Se ti vengono in mente delle CHICCHE in giro per l'app, nello
stile-idea in cui abbiamo implementato il pannello che si apre tenendo premuto, aggiungile, ricordando serietà velocità ecc.
cartellino mi dici tutto il fatto e cosa testare.»

- Test di velocità: «app iperfluida ovunque, guida e tour inclusi», niente scatti né lentezze (esempio: «?» e comparsa dei punti).
- L'installazione sull'iPhone la fa Matteo (`.cantiere/strumenti/installa-coci.sh`). Niente merge su main, niente App Store.

## Regole delle animazioni
0,2–0,4 s (i disegni del Sentiero fino a 0,6), senza rimbalzi né coriandoli; una protagonista per schermata; non ritardano mai un tocco;
spente con «Riduci movimento» e nei test UI; barre sempre, cascate solo alla prima entrata; mai animare lo scambio di elenchi
(si sovrapponevano le righe). iOS e Android.

## 0. Lavoro del turno da chiudere
- [x] Vibrazione, scorrimento icona, «+» più piccolo, barra che si allunga senza «+», pannello largo, barre Statistiche dal basso (commit 2695216)
- [x] Wallet: comando pronto, notifica vera, nomi carta al posto delle 4 cifre (da provare sul telefono)
- [x] Android: compilato e test di logica verdi

## 1. Animazioni (stato alle 01:45)
Fatte: sentiero Home che si traccia · saldo/totali che scorrono · spunta che si disegna, giroconto che viaggia, riga nuova che entra ·
modifica che si apre dalla riga (movimento, conto, obiettivo) · mesi in cascata e categorie che si riempiono · mese che scorre nel
verso del tempo · barre budget/obiettivi/rimborsi che si riempiono, bandierina · calendario a onda · oscura importi · eliminazione
che richiude la riga · grafico: tieni premuto e scorri · card saldo che si raccoglie scorrendo · quota rimborsata · categoria che
cambia icona · pillole che scivolano · stati vuoti col sentiero · riflettore che scivola, punti del «?», voci dei pannelli in sequenza.
Chicche: tieni premuto il saldo (nasconde), il nome del mese (torna a oggi), il grafico (legge il mese).
Vibrazioni: [x] interruttore iOS e Android · [x] tocchi su segmenti, mese, salvataggio, eliminazione, grafico, tenute premute.
Non fatte, con motivo (dirlo nel cartellino):
- swipe con icona che cresce, riordino conti sollevato, tema che sfuma: li fa già il sistema, non si toccano;
- «E se?» con linea di prima, percorso verso la bandierina: quelle schermate non hanno un grafico/dettaglio;
- ricerca dalla lente: il campo è sempre visibile; cifre una a una: campo di testo nativo;
- «+» che diventa il foglio, sentiero nel «trascina per aggiornare»: scartate per rischio di scatti.
- Android: niente apertura dalla riga né card che si raccoglie (solo iOS).

## 2. Velocità e fluidità
- [ ] «?»: punti subito, tutti entro 0,3 s
- [ ] Cambio scheda, fogli, filtri, ricerca, scorrimento, guida, tour, avvio: tempi misurati e video guardati
## 3. Stress test (skill stress-test) iOS e Android
## 4. Checkpoint completo (skill checkpoint, Commissione Suprema) + cartellino con cosa provare

## Aggiunta delle 01:1x — sito
«il sito va aggiornato con le nuove schermate, e nuove cose, quindi fai tutto tu, testi, screen, aggiunte» → T-SITO3.
[ ] testi (IT/EN e le altre lingue del sito) · [ ] schermate fresche dalla build finale · [ ] novità (barra, scorciatoie, calendario,
Wallet, animazioni, vibrazioni) · [ ] dopo ogni modifica di stile `.cantiere/strumenti/impronte-stile-sito.py --aggiorna` ·
[ ] controllo a video (chiaro/scuro, telefono e computer) PRIMA di pubblicare: la volta scorsa il CSS era sparito.
