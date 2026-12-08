# S-91 · Inventario completo di ciò che l'app fa (per impostare il tour)

> Capocantiere (Claude Code · Sonnet), 2026-12-08. Ricavato da `docs/MoneyTracker.md` v3.37, dal changelog e dalla struttura delle viste.
> **Provvisorio finché non ci sono le catture S-91m** (`.cantiere/tmp/s91-catture/INDICE.md`): lì si verifica ogni voce sull'app vera.
> Colonna «Come lo spiego»: **B** = benvenuto · **G** = giro guidato nella demo (capitolo) · **M** = mappa a pallini su una schermata · **S** = suggerimento man mano · **V** = stato vuoto che insegna · **Gd** = pagina della Guida · **—** = si capisce da sola, niente.
> Principio (Matteo, 08/12): cose grandi = spiegate bene; cose piccole = una riga o raggruppate in una mappa.

## 1. Il cuore: saldo e previsione
| Cosa | Dove | Come lo spiego |
|---|---|---|
| Saldo attuale + Sentiero (verde reale / ambra previsione) | Home, hero | B1, G 1.1, S |
| «Saldo atteso a fine mese» e regola della previsione (singolo = solo nel suo mese, giroconti fuori) | Home, Conti («A conti fatti», «→») | G 1.1, M Home/Conti, Gd |
| «Da recuperare» (+ badge, incluso nelle previsioni su scelta) | Home hero | G cap.3, M Home |
| Occhio: nasconde tutti gli importi | Home | G 4.3 |
| Conti in scroll, «Gestisci», ordine (Personalizzato/Saldo/Nome) | Home | M Home |
| Fissi del mese (spese e entrate fisse, mostrabili a parte) | Home | M Home |
| Ultimi movimenti (collassabile, «Vedi tutti») | Home | M Home |
| **Da confermare** (pianificati con data passata; ✓ o swipe; «A fine mese») | Home, Movimenti | G 1.2, S |
| Tema chiaro/scuro segue il sistema | — | — |

## 2. Registrare
| Cosa | Dove | Come |
|---|---|---|
| Nuovo movimento: importo, descrizione, categoria, conto, data, note | «+» → form | B2, G 1.3, M form |
| Categoria proposta («Ultima usata»/«Suggerita», memoria personale) | form, Siri, bozze | G 1.3, S |
| Data futura ⇒ pianificato; «Già effettuato» in modifica | form | S |
| Spesa fissa (appare in «Fissi del mese») | form | M form |
| Ricorrenza: crea serie; ambiti *solo questa / questa e successive / tutte*; salta mese, termina, elimina | form, dettaglio serie | G cap.2, S, Gd |
| Serie rilevate e programmate; occorrenze virtuali nei mesi futuri | Movimenti → Ricorrenti | M Movimenti, G cap.2 |
| **Diviso con altri** (persone, quote, parti uguali o diseguali) | form | G cap.3 |
| **Trasferimento/giroconto** (Da → A, un'unica riga, fuori da spese e statistiche) | «+»/form | G 1.3 variante, S |
| Registra senza aprire l'app: Siri («Aggiungi spesa/entrata», «Bilancio Sentiero»), Comando rapido, **Tocco posteriore** | Impostazioni → Automazioni | B2, Gd (con schermate), S T11 |
| Notifiche della banca → bozze («Ricevi bozze», cassetta, «Conferma tutti», associazioni, Wallet, giroconti abbinati, «Collega avviso», «Ignora», «Cosa ha imparato Bucktrail») | Impostazioni → Automazioni → Notifiche banca | G cap.5 (breve), Gd (dettagliata), S T12 |

## 3. Guardare e cercare
| Cosa | Dove | Come |
|---|---|---|
| Lista per giorno, subtotali, «In arrivo · pianificati» | Movimenti | G 1.4, M |
| Ricerca per nome; chip Tutti/Fisse/Trasf./Uscite/Entrate/Ricorrenti/Da rimborsare | Movimenti | M |
| Mese ▾, Categoria ▾, **filtri avanzati** (importo min/max, periodo, badge) | Movimenti | M |
| Ordinamento (Data/Importo/Nome) | Movimenti | M |
| Swipe: destra conferma/«Pianificato», sinistra Elimina (con conferma); tap = modifica; pressione lunga = menu | Movimenti, Conti, Home | G 1.4, Gd «Gesti utili» |
| Statistiche: Uscite/Entrate/Netto, Andamento 6M/12M, Per categoria, PDF, CSV | Statistiche | M |
| **Abitudini** (spese ripetute rilevate, filtri, dettaglio) | Statistiche → «Abitudini» | G 2.4, S T10, V |

## 4. Prevedere e tenere sotto controllo
| Cosa | Dove | Come |
|---|---|---|
| **«E se…?»**: ipotesi con interruttori, risultato su oggi e fine mese, non salva | ± in Home | G 2.1–2.2, S T02 |
| Budget per categoria o per conto: soglia 80%, sforato, storico, avvisi | Pianifica → Budget | G 2.3, V |
| Obiettivi: target, scadenza, avanzamento, aggiornamento | Pianifica → Obiettivi | G 2.3 bis, V |
| Cronologia budget | Pianifica | M |
| Avvisi: budget quasi esaurito, spese da confermare, scadenze obiettivi, saldo basso per conto, promemoria del 1° del mese, report PDF mensile | Impostazioni → Avvisi | M Impostazioni |

## 5. Conti
| Cosa | Dove | Come |
|---|---|---|
| Patrimonio totale, raggruppati per tipo, «A conti fatti» | Conti | M |
| Nuovo conto (tipo, nome, saldo, «Escludi dal totale») | Conti → + | G 4.1 |
| **Rettifica del saldo**: scrivi il saldo vero, la differenza la aggiunge l'app | modifica conto | G 4.1, S T08 |
| Archivia / ripristina / elimina; esclusi dal totale | Conti, menu pressione lunga | G 4.2, M |
| Conti collegati (carte/identificativi verificati) | Notifiche banca | Gd |

## 6. Spese divise
| Cosa | Dove | Come |
|---|---|---|
| «Da recuperare» in Home e filtro «Da rimborsare» | Home, Movimenti | G 3.2 |
| Dettaglio credito: totale, tua quota, da recuperare, barra | spesa divisa | G 3.3 |
| Registra incasso, Promemoria (condividi), Segna saldato | dettaglio credito | G 3.3 |
| Persone (chi ti deve cosa), segna per rimborso | Persone / menu movimento | G 3.2, M |
| Promemoria crediti (impostazione), inclusione nelle previsioni | Impostazioni | M Impostazioni |

## 7. Dati e sicurezza
| Cosa | Dove | Come |
|---|---|---|
| Esporta CSV, backup JSON completo | Impostazioni → Dati | G 4.x breve, Gd, M |
| Importa dati (anteprima, «Annulla ultima importazione» 7 giorni) | Impostazioni → Dati | Gd |
| Blocco con Face ID / codice (copertura immediata) | Impostazioni → Sicurezza | M |
| **Protezione avanzata** (cifratura end-to-end: frase, chiave di recupero) | Impostazioni → Sicurezza | Gd (spiegazione + avvertenza «frase persa = dati persi») |
| Cronologia modifiche (diario) | Impostazioni | M |
| Account/sync (Supabase): **spento fino alla decisione S-89/S-92** | Impostazioni | non nel tour finché spento |
| Modalità Demo (dati di esempio) | Impostazioni | G (è lì che si fa il giro), M |
| Categorie: elenco, nuova, modifica | Impostazioni → Categorie | M Impostazioni |
| Valuta, lingua (segue il sistema, 7 lingue), versione | Impostazioni | M |
| Pagamento/prova (paywall, banner) | **spento** | non nel tour finché spento |

## 8. Proposta di impostazione del tour (da confermare con le catture)
1. **Benvenuto** (4 schermate, saltabili): sentiero · registra in un attimo (con Siri/Tocco posteriore) · sai prima se puoi permettertelo (E se… + spese divise) · tuoi per sempre (dati sul telefono, export, protezione).
2. **Giro guidato nella demo, 5 capitoli** (≤4 tappe ciascuno, «Passo n di N», avviato dall'utente):
   1. *Le basi* — sentiero, Da confermare, nuovo movimento, righe e swipe.
   2. *Pianificare e prevedere* — E se…?, ricorrenze, budget e obiettivi, abitudini.
   3. *Spese divise* — dividere, da recuperare, incasso.
   4. *Conti e dati* — rettifica saldo, archivia/escludi, esporta/importa, privacy (occhio, Face ID).
   5. *Registrare senza aprire l'app* — Siri, Tocco posteriore, notifiche della banca.
3. **Mappe a pallini** (cose piccole, una schermata ciascuna, una riga per pulsante): Home · Movimenti (filtri, chip, ordinamento, pianificato/ricorrente) · Nuovo movimento (spesa fissa, ricorrenza, data, note) · Statistiche · Pianifica · Conti · Impostazioni (sezione per sezione).
4. **Suggerimenti man mano** (12–14, ognuno 1–2 volte, solo con dati veri): quelli di §6.3 di `progetto-s91-tour.md`, più «Da recuperare», «Rettifica», «Importa».
5. **Stati vuoti che insegnano** (Home, Movimenti, Budget, Obiettivi, Abitudini, Conti, Da recuperare, Persone).
6. **Guida in Impostazioni**: giro (5 capitoli con spunta) · Primi passi · Registra senza aprire l'app · Notifiche della banca · Gesti utili · Dati e backup · Protezione avanzata · Mappe (le 7) · Rivedi il benvenuto · Rivedi i suggerimenti.
7. Non nel tour finché spenti: accesso/sync, prova e acquisto; fuori ambito 1.0: valute, allegati, banca diretta.

## 9. Da verificare sulle catture (non darlo per certo)
- Dove sta davvero «Persone» e come si arriva a «Segna per rimborso».
- Se «Trasferimento» è un tipo del form o un'azione a parte.
- Dove stanno Cronologia budget, Cronologia modifiche, Categorie e il foglio «Ordine dei conti».
- Il primo avvio di oggi (cosa vede un utente nuovo) e se la modalità Demo ha un punto d'ingresso evidente.
- Se i confronti mese su mese di Statistiche sono stati tolti (S-91v): nel doc master v3.37 sono ancora elencati ma il changelog v3.17 dice rimossi.
