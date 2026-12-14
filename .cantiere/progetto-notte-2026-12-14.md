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
- [ ] Vibrazione, scorrimento icona, «+» più piccolo, barra che si allunga senza «+», pannello largo, barre Statistiche dal basso
- [ ] Wallet: comando pronto, notifica vera (buddy / negozio. città, regione / importo), nomi carta al posto delle 4 cifre
- [ ] Android: compilare e testare le stesse modifiche (barra, «+»)

## 1. Animazioni
Firme: [ ] sentiero Home che si traccia col saldo che conta · [ ] movimento salvato (spunta, riga che entra, saldo che scorre) ·
[ ] dettaglio che si espande dalla riga (conto, movimento, budget, obiettivo) · [ ] «+» che diventa il foglio · [ ] marchio all'avvio
Schermate: [ ] mesi in cascata, categorie che si riempiono, cambio mese nel verso del tempo · [ ] barre budget/obiettivi che si
riempiono e cambiano colore, bandierina a obiettivo raggiunto · [ ] calendario a onda · [ ] barra rimborsi crediti divisi ·
[ ] oscura importi (cifre → puntini) · [ ] eliminazione: riga che si richiude, totali che scorrono · [ ] totali che scorrono in Pianifica/Movimenti
Gesti: [ ] scorrimento del dito sul grafico mesi con tocchi aptici · [ ] card saldo che si compatta scorrendo · [ ] swipe: icona che
cresce e colpetto alla soglia · [ ] riordino conti con card sollevata
Soldi: [ ] trasferimento fra due conti · [ ] pianificato pagato · [ ] quota rimborsata · [ ] cifre dell'importo digitato
Sentiero: [ ] «E se?» ridisegnato con la linea di prima in trasparenza · [ ] percorso verso la bandierina nell'obiettivo ·
[ ] stati vuoti · [ ] aggiorna trascinando
Passaggi: [ ] ricerca dalla lente · [ ] categoria che vola nel campo · [ ] tema che sfuma · [ ] pillole dei segmenti che scivolano
Guida: [ ] riflettore che si sposta e cambia forma · [ ] punti del «?» in cascata velocissima · [ ] voci dei pannelli in sequenza
Chicche: [ ] da scegliere (stile «tieni premuto»)
Vibrazioni (richiesta delle 01:2x): [ ] interruttore «Vibrazioni» in Impostazioni (iOS e Android) che le spegne tutte · [ ] brevi tocchi dove ha senso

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
