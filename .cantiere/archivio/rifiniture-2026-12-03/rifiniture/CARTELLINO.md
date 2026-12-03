# Cartellino finale — Rifiniture autonome Bucktrail (MoneyTracker)

- **Data e ora chiusura:** 2026-12-02 18:24
- **Esecutore:** Impresa principale + autocollaudo (Antigravity)
- **Cartella:** `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture`
- **Ramo:** `rifiniture-1` (nessun push eseguito, `main` intoccato, file `.cantiere/{PIANO,STATO,DIARIO,CONSEGNA,DECISIONI}.md` e `docs/MoneyTracker.md` intoccati)
- **HEAD:** `57106ca`

---

## 1. Stato di tutti i task (18/18 FATTI, 0 BLOCCATI)

| Task | Stato | Commit | Sintesi |
|---|---|---|---|
| **R-00a** | ✅ FATTO | `ea89db6` | Riparati tutti i test UI iOS (34/34 classi verdi) e determinismo `StoreKitIntegrationTests` (suite `MoneyTrackerTests` verde ×2 consecutive) |
| **R-00b** | ✅ FATTO | `3de9226` | Contatori rate-limit notifiche bancarie Android (30/ora, 200/giorno) persistiti nel file JSON della cassetta con migrazione tollerante |
| **R-01** | ✅ FATTO | `b3d8042` | Tocco su movimento ricorrente apre l'editor ricorrenze ovunque (iOS + Android) |
| **R-02** | ✅ FATTO | `4cd2521` | Etichetta «Segna come da rimborsare» → «Da Rimborsare» in 7 lingue, icona `person.2.fill` invariata (iOS + Android) |
| **R-03** | ✅ FATTO | `8b5f4e4` | Ridotto spazio tra casella «Archiviati» e lista conti archiviati a 8 pt/8 dp come «Liquidità» (iOS + Android) |
| **R-04** | ✅ FATTO | `903d9bc` | Completati testi Impostazioni (Avvisi automatici, Face ID, Demo/JSON in 7 lingue) e rimosso integralmente «Report mensile PDF» (export PDF Statistiche intatto + cleanup legacy) |
| **R-05** | ✅ FATTO | `df462b2` | Aggiornata versione app a **`1.1.0` build `2`** su iOS e Android (`1.1.0 (2)` in Impostazioni) |
| **R-06** | ✅ FATTO | `b81879d` | Aggiunto «Ripristina» in Cronologia modifiche con snapshot retrocompatibili in `audit-log.jsonl`, alert di conferma e registrazione dell'azione di ripristino (iOS + Android) |
| **R-07** | ✅ FATTO | `9ee908c` | Spese divise compatte in Home «Ultimi movimenti» con stessa altezza delle altre righe e barra percentuale sottile da 3 pt/3 dp integrata (iOS + Android) |
| **R-08** | ✅ FATTO | `6227b07` | Menu ordinamento compatto (`SortMenuButton` / `SortMenuChip`, freccia ↑/↓ che inverte cliccando la stessa voce) su Home, Movimenti, Budget e Obiettivi (iOS + Android) |
| **R-09** | ✅ FATTO | `e757509` | Tutti gli alert di eliminazione convertiti in veri alert nativi centrati con titolo «Elimina», descrizione specifica per oggetto e tasto rosso (`DeleteConfirmationAlert` / `DeleteConfirmationDialog`, inventario in `R-09-elenco.md`) |
| **R-10** | ✅ FATTO | `73a2cb8` | «Da confermare» configurabile in Impostazioni (default «Il giorno dopo»), swipe sinistra arancione «Conferma», swipe destra + orologio «Rimanda» → alert Riprogramma/Elimina + calendario custom date strettamente future (iOS + Android) |
| **R-11** | ✅ FATTO | `2304002` | Hero card Budget ribaltabile 180° (crossfade con Reduce Motion) separando Lato A (budget categorie) e Lato B (budget conti `category == "Tutti"`) (iOS + Android) |
| **R-12** | ✅ FATTO | `459e657` | Swipe actions + menu contestuale (Modifica, Elimina via R-09, Pianificato/Conferma solo per `!isFixed`) in Movimenti → «Da Rimborsare», tap invariato verso dettaglio credito (iOS + Android) |
| **R-13** | ✅ FATTO | `865abe3` | Riscritta sezione Impostazioni «Siri & Comandi rapidi» / «Scorciatoie» + nota trasparente automazioni bancarie Apple + toggle espandibile per conto «Collega il conto tramite notifiche» e badge campana in Conti (iOS + Android) |
| **R-14** | ✅ FATTO | `15af19c` | Separate «Risparmi» e «Investimenti» (Liquidità e totali intatti); **SchemaV5** + **Room v5** (`AccountOrderConfig`, migrazioni testate su store popolati); ordinamento conti Home (Personalizzato/Saldo/Nome) e Conti («Ordina conti»: Per categoria / Senza categorie con freccia 360° / Archiviati) |
| **R-15** | ✅ FATTO | `bf51e9a` | Suite UI simulatore reale per Auth welcome (IT light + DE dark AX-XL), Paywall P1–P5, blocco scrittura in sola lettura su tutte le schermate scriventi e Cassetta bancaria (match esistente + dedup); corretto bug hit-area `BankSettingsSection` |
| **R-16** | ✅ FATTO | `8be198c` | Rifiniture finali: 4 fix emersi dalla revisione visiva di R-15 (Paywall Privacy/Termini in tedesco, copy P2 prova attiva, contrasto CTA disabilitata dark mode, singolare «1 movimento dalla banca da confermare» in 7 lingue) + pulizia 4 warning `AutoMirrored` in `SfIcons.kt` |
| **Grafo** | ✅ FATTO | `57106ca` | `graphify update .` eseguito (`13353` nodi, `31749` archi, `810` comunità) |

---

## 2. Esito verifiche finali

- **iOS unit + migrazioni + StoreKit (`MoneyTrackerTests`):** **598/598 PASS in 128 suite** + XCTest `StoreKitIntegrationTests` PASS (**0 fallimenti**). Log completo: `.cantiere/tmp/rifiniture/final-ios-tests.log`.
- **iOS UI Tests (Simulatore «iPhone 18 Pro B»):** **34/34** classi preesistenti PASS + **11/11** nuove classi UI (`SettingsR04UITests`, `AuditRestoreUITests`, `HomeCompactSplitUITests`, `SortMenuUITests`, `DeleteAlertsR09UITests`, `OverdueR10UITests`, `BudgetHeroFlipR11UITests`, `SplitCreditsR12UITests`, `SiriAccountNotifR13UITests`, `AccountOrderingR14UITests`, `NewFlowsR15UITests`) PASS.
- **Android (`assembleDebug lintDebug testDebugUnitTest --offline`):** **BUILD SUCCESSFUL**, **612/612 test in 113 suite** (3 skipped, 0 fallimenti).
- **Localizzazione 7 lingue (`it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`):** 0 duplicati, 0 chiavi mancanti, `plutil -lint` e parsing XML verdi su tutti i 14 file.
- **Commissione Suprema (6 giudici):** **60/60 (10/10 ciascuno)** — vedi `.cantiere/tmp/rifiniture/COMMISSIONE.md`.

---

## 3. Scelte prese in autonomia per Matteo

1. **R-04 (Report mensile PDF):** rimosso integralmente (toggle, preferenza, notifica `monthly_report`, chiavi 7 lingue) aggiungendo cleanup silenzioso all'avvio per chi aveva l'opzione attiva; preservato interamente l'export PDF delle Statistiche.
2. **R-05 (Versione):** scelta `1.1.0` build `2` su iOS e Android (coerente con tutte le nuove funzioni dopo `1.0`).
3. **R-06 (Cronologia — cosa è ripristinabile):** abilitato «Ripristina» in modo sicuro per `updated` (riporta valori precedenti) e `deleted` (ricrea) di movimenti non-trasferimento, conti, budget e obiettivi, registrando l'evento `"restored"`. **Esclusi per prudenza i trasferimenti** (per evitare gambe orfane o discrepanze fra due conti) e le voci `created`/`restored`/legacy prive di snapshot.
4. **R-07 (Spese divise in Home):** riga della stessa altezza delle righe standard con barra percentuale sottile da 3 pt/3 dp integrata; footer dettagliato mantenuto nel tab Movimenti.
5. **R-08 (Ordinamento su Budget e Obiettivi):** valutato utile e coerente → applicato lo stesso componente compatto (`SortMenuButton`/`SortMenuChip`) anche a Budget (Utilizzo, Limite, Nome) e Obiettivi (Scadenza, Progresso, Importo, Nome), oltre a Home e Movimenti.
6. **R-09 (Alert di eliminazione):** sostituito il 100% di popover/cancellazioni immediate (inventario completo in `.cantiere/tmp/rifiniture/R-09-elenco.md`) con un componente unico riusabile; lo stato «già avvenuto / non ancora avvenuto» compare solo dove ha senso (movimenti e trasferimenti), non su budget/obiettivi/conti/categorie.
7. **R-10 (Soglia «Da confermare» e «Rimanda»):** default utente in Impostazioni = **«Il giorno dopo»** (mezzanotte del giorno successivo; scelte: giorno dopo / 3 giorni / 1 settimana / mese dopo); mantenuto `.nextMonth` come default dell'API pura per non alterare i test S-73 esistenti. Il calendario «Riprogramma» accetta solo date **strettamente future** (`> today`).
8. **R-11 (Budget hero flip):** separati Lato A (Budget categorie) e Lato B (Budget conti con `category == "Tutti"`), flip 180° su asse orizzontale con fallback crossfade su Reduce Motion.
9. **R-12 («Da Rimborsare» swipe/menu):** aggiunti Modifica, Elimina (via R-09/SplitDeletion) e Pianificato/Conferma **solo** per spese non fisse (`!isFixed`), lasciando invariato il tap verso `SplitDetailView`.
10. **R-13 (Siri & notifiche bancarie per conto):** registrate le `AppShortcuts` all'avvio (`updateAppShortcutParameters()`); rimosso il componente nativo `ShortcutsLink()` dopo verifica visiva (mostrava nome app vuoto sul simulatore) sostituendolo con riga Sentiero «Apri Comandi rapidi · Attiva»; inserita nota trasparente che Apple non consente l'aggiunta automatica di automazioni personali. Il toggle per conto «Collega il conto tramite notifiche» è salvato in `UserDefaults`/`AppPrefs` (nessun cambio schema per questo campo).
11. **R-14 (Risparmi vs Investimenti e ordinamento conti):** introdotti **SchemaV5** (lightweight V4→V5 + normalizzazione idempotente legacy → Risparmio) e **Room v5** (`AccountOrderConfig` / `account_order_configs`, `Migration4To5`, `schemas/5.json`) senza toccare «Liquidità» né alcun calcolo di saldo/patrimonio.
12. **R-16 (Pulizia prudente):** corretti i 4 rilievi visivi di R-15 e i 4 warning `AutoMirrored` in `SfIcons.kt`; lasciato intatto `sync/e2e/VaultCrypto.kt` per non toccare la zona `Sync/E2E` senza necessità.

---

## 4. Cartelle screenshot ispezionati

Tutte le catture reali (light, dark, Dynamic Type AX-XL, tedesco) si trovano in `.cantiere/tmp/rifiniture/`:
- `R-03/` (3 PNG) · `R-04/` (2 PNG) · `R-05/` (3 PNG) · `R-06/` (2 PNG) · `R-07/` (3 PNG) · `R-08/` (5 PNG) · `R-09/` (7 PNG) · `R-10/` (6 PNG) · `R-11/` (20 PNG) · `R-12/` (4 PNG) · `R-13/` (4 PNG) · `R-14/` (18 PNG) · `R-15/` (9 PNG) · `R-16/` (9 PNG)

---

## 5. Cronologia completa dei commit (`git log --oneline main..HEAD`)

```text
57106ca [impresa] grafo aggiornato dopo rifiniture R-00a..R-16
8be198c [impresa] Rifiniture Paywall (P2, contrasto scuro, Privacy/Termini), singolare banner banca e warning SfIcons (R-16)
bf51e9a [impresa] Suite UI simulatore per Auth, Paywall P1-P5, blocco sola lettura e Cassetta bancaria (R-15)
15af19c [impresa] Ordinamento conti Home/Conti, separazione Risparmi e Investimenti, SchemaV5/Room v5 iOS+Android (R-14)
865abe3 [impresa] Riscritta sezione Siri & Comandi rapidi e collegamento notifiche bancarie per conto iOS+Android (R-13)
459e657 [impresa] Swipe actions e menu contestuale in Da Rimborsare iOS+Android (R-12)
2304002 [impresa] Hero card Budget ribaltabile 180° separando budget categorie e budget conti iOS+Android (R-11)
73a2cb8 [impresa] Da confermare configurabile con Rimanda, swipe e calendario Riprogramma iOS+Android (R-10)
e757509 [impresa] uniforma tutti gli alert di eliminazione su iOS e Android (R-09)
27ccce9 Merge branch 'main' into rifiniture-1
6227b07 [impresa] aggiungi ordinamento compatto su Ultimi movimenti, Movimenti, Budget e Obiettivi (R-08)
9ee908c [impresa] rendi compatte le spese divise in Ultimi movimenti con barra sottile integrata (R-07)
b81879d [impresa] aggiungi Ripristina in Cronologia modifiche su iOS e Android (R-06)
df462b2 [impresa] aggiorna versione app a 1.1.0 build 2 su iOS e Android (R-05)
903d9bc [impresa] completa testi Impostazioni e rimuovi Report mensile PDF (R-04)
8b5f4e4 [impresa] Riduci spazio tra casella Archiviati e conti archiviati su iOS e Android (R-03)
4cd2521 [impresa] Rinomina etichetta 'Segna come da rimborsare' in 'Da Rimborsare' su iOS e Android (R-02)
b3d8042 [impresa] Tocco su movimento ricorrente apre editor ricorrenze su iOS e Android (R-01)
3de9226 [impresa] Persisti contatori limiti notifiche bancarie su Android (R-00b)
6c3a8c5 Merge branch 'main' into rifiniture-1
ea89db6 [impresa] Ripara test UI iOS e determinismo StoreKitIntegrationTests (R-00a)
```

---

## 6. Prossimo passo

➡️ **PROSSIMO: Matteo** — rivedere `CARTELLINO.md`, `COMMISSIONE.md` e `DA-MATTEO.md`, verificare le scelte prese e decidere quando fare il merge di `rifiniture-1` su `main` (e aggiornare `.cantiere/{PIANO,STATO,DIARIO,CONSEGNA,DECISIONI}.md` + `docs/MoneyTracker.md` al passo di merge).
