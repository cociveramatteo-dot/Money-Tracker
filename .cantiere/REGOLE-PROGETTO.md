# REGOLE DEL PROGETTO — MoneyTracker

> Valgono per **TUTTI**: Claude Code, Antigravity, Codex, Copilot, subagenti, consulenti (AGENTS.md §1 e §5 ti mandano qui).
> Prima stavano solo in CLAUDE.md, che gli altri strumenti non leggono: spostate qui il 2026-11-18 (AGENTS.md §6.14).
> Le frasi come «scrivi `/graphify` in Claude» sono comandi di Claude Code; le imprese usano `graphify update .` da terminale.


## Struttura cartella

```
MoneyTracker/          ← source Swift (Views/, Domain/, Models/, Auth/, ...) — resta qui, nessun trasloco
MoneyTracker.xcodeproj ← progetto Xcode
MoneyTrackerTests/     ← unit test XCTest
MoneyTrackerUITests/   ← UI test
graphify-out/          ← knowledge graph del progetto
SOCIAL/                ← piano di lancio social (manuale strategico, calendario, materiali)
docs/
├── MoneyTracker.md    ← documento master (sorgente)
└── MoneyTracker.pdf   ← documento master (PDF distribuibile)
.cantiere/ .agents/ AGENTS.md GEMINI.md   ← regolamento e stato del cantiere
00_CLIENTE 02_RISORSE 04_CONSEGNE         ← collegamenti al magazzino su Drive
01_PROGETTO 03_CODICE 99_DA_SMISTARE      ← cartelle del cantiere
```

Ammessi nella root **solo** le cartelle e i file elencati sopra (più i file di progetto già tracciati: `README.md`,
`TestPlan.xctestplan`, `report_notturno.md`). Non aggiungere altro. Il codice non si sposta in `03_CODICE`
(romperebbe i percorsi del progetto Xcode). L'unico documento di riferimento del prodotto è `docs/MoneyTracker.pdf`
(generato da `docs/MoneyTracker.md`); non creare nuovi documenti. Eccezione: i materiali del progetto social stanno in `SOCIAL/`.

## Progetto SOCIAL

Prima di ogni lavoro social leggi [SOCIAL/direttive-social.md](../SOCIAL/direttive-social.md), il riferimento operativo unico. Da lì si raggiungono manuale strategico, calendario approvabile, guida e archivio delle schermate.

## Workflow checkpoint

Ogni volta che si fa un checkpoint significativo, nell'ordine:

0. **Controllo qualità spietato ("Commissione Suprema")** — vedi sotto. Se anche un solo giudice non dà 10/10, correggi il codice e ripeti finché tutti i giudici non danno 10/10. Solo allora procedi allo step 1.
1. **Aggiorna** `docs/MoneyTracker.md` con le modifiche apportate (sezione Changelog + sezioni rilevanti)
2. **Rigenera il PDF**:
   ```bash
   \
   pandoc docs/MoneyTracker.md -o /tmp/mt_doc.html --standalone && \
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
     --headless --disable-gpu \
     --print-to-pdf="docs/MoneyTracker.pdf" \
     --print-to-pdf-no-header \
     "file:///tmp/mt_doc.html" 2>/dev/null
   ```
3. **Commit e push**:
   ```bash
   git add -A && git commit -m "checkpoint: [descrizione concisa]" && git push
   ```
4. **Aggiorna il grafo**: scrivi `/graphify --update` in Claude

### Commissione Suprema (controllo qualità pre-checkpoint)

Prima di ogni checkpoint, rivedi tutte le modifiche pendenti (diff rispetto all'ultimo commit) come un tribunale di 6 giudici spietati, tolleranza zero, un voto 1-10 ciascuno nel proprio dominio:

1. **Sicurezza & integrità dati** — falle di sicurezza, dati sensibili esposti, debolezze in SwiftData/Keychain/API, protezione file.
2. **Pulizia & architettura** — struttura, modularità, leggibilità, code smell, funzioni/view troppo lunghe da spezzare.
3. **Logica & matematica** — calcoli, arrotondamenti (`Decimal`), gestione del ciclo di vita dei dati, correttezza in ogni scenario.
4. **Performance & fluidità** — operazioni pesanti sul main thread, memory leak, re-render SwiftUI inutili, query non ottimizzate.
5. **Bug & robustezza** — edge case (DB vuoto, offline, input assurdi), force-unwrap pericolosi, percorsi che potrebbero far crashare l'app.
6. **Lingua & coerenza i18n/UX** — stringhe hardcoded non localizzate, coerenza tra le 7 lingue supportate, coerenza estetica/tipografica con Theme.swift.

Per ogni giudice sotto il 10/10: diagnosi precisa (file + riga) e codice esatto per risolvere il problema. Applica le correzioni, poi ripeti la valutazione. Non passare al commit finché ogni giudice non assegna 10/10.

## Graphify

Il grafo `graphify-out/graph.json` è già costruito. Per domande sul codebase:
`/graphify query "domanda"`

Per aggiornare il grafo dopo modifiche al codice:
`/graphify --update`

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).

## Chi riesegue i test nel collaudo (decisione di Matteo, 2026-11-29)

Quando un'impresa ha già passato la suite sullo stesso commit, **nessuno decide da solo** se il collaudatore la riesegue:
il capocantiere chiede ogni volta a Matteo «i test li rifà il collaudatore o bastano quelli dell'impresa?».
Matteo sceglie in base a chi ha più crediti in quel momento. La lettura del diff il collaudatore la fa sempre.
Nessuna regola fissa: si chiede caso per caso.

## Lavoro in parallelo: reparti separati e «riunione» (decisione di Matteo, 2026-11-29)

Si lavora come un'azienda con più reparti: **3, 4, 5 IA anche contemporaneamente**, se i lavori sono indipendenti.

1. **Ognuno la sua cartella clonata.** Ogni esecutore (impresa o subagente) lavora in un `git worktree` suo, su un ramo suo:
   `git worktree add ../MoneyTracker-<lavoro> -b <ramo> <ramo-di-partenza>`. Mai due esecutori nella stessa cartella.
2. **Mai interferire.** Ognuno tocca solo la sua cartella e i file del suo lavoro; le altre cartelle si leggono soltanto.
   Nelle cartelle clonate NON si aggiornano PIANO/STATO/DIARIO/CONSEGNA: li registra il capocantiere (evita conflitti al merge).
   Commit sul proprio ramo, push solo se il capocantiere lo dice.
3. **Ognuno verifica il suo lavoro** (build e test del proprio pezzo) prima di consegnare.
4. **«Riunione» (merge).** Appena possibile, e senza fermare chi sta ancora lavorando, il capocantiere porta i lavori finiti
   nel ramo comune uno alla volta (cherry-pick o merge), risolve i conflitti, rifà build e test dell'insieme, registra
   tutto in PIANO/DIARIO e cancella la cartella clonata (`git worktree remove`). Se un lavoro non funziona resta nel suo ramo.
5. **Il capocantiere tiene la mappa** di chi lavora dove (cartella, ramo, task) e la mostra a Matteo nel riepilogo.

## Test di interfaccia iOS su simulatore pulito (2026-11-30, S-86e)

I rami (`main`, `feature-import`, `feature-split`, …) hanno schemi dati diversi: un archivio lasciato sul simulatore da un altro
ramo fa fallire i test UI («unknown model version») senza che l'app sia rotta. Quindi, per TUTTI gli strumenti:
- i test UI iOS si lanciano con `.cantiere/strumenti/test-ui-ios.sh [MoneyTrackerUITests/Classe …]`, che toglie l'app dal
  simulatore di prova «iPhone 18 Pro B» e poi esegue i test;
- se si usa `xcodebuild` a mano: prima `xcrun simctl uninstall 0C1336D0-EDF4-4F7B-90F4-DE4EBE60A654 com.bucktrail.app`;
- il simulatore «iPhone 18 Pro» (senza B) è di Matteo: non si tocca.

## Lancio rimandato: archivio pubblicazione (decisione di Matteo, 2026-12-03)

Il lancio è rimandato a data indefinita e l'app è per uso di Matteo. Le voci in `.cantiere/ARCHIVIO-PUBBLICAZIONE.md`
sono **congelate**: nessuno le propone, le ricorda o le mette fra le cose da fare, finché Matteo non dice di voler pubblicare.
Il codice di login Apple/Google e acquisto resta dov'è, spento in Release: non si toglie e non si accende.

**Dal 2026-12-03 sono in pausa anche SOCIAL e la landing page:** niente post, calendario, modifiche o pubblicazioni del sito, né promemoria, finché Matteo non li riapre.
**Le notifiche banca (S-83) invece si fanno** (colori della cassetta e prove sui telefoni compresi).
**Stress test:** se ne farà uno totale (iOS + Android) da capo, solo quando e come lo dice Matteo.

## «2.0 COCI» è la versione di lavoro (decisione di Matteo, 2026-12-03)

L'app si sviluppa e si migliora per l'uso di Matteo: d'ora in poi la versione di riferimento è sempre **«2.0 COCI»** (Release con flag `-D COCI`).
- Per portare le modifiche sul suo iPhone: SOLO `.cantiere/strumenti/installa-coci.sh`, sopra l'app. Mai cancellare l'app, mai Run da Xcode sul suo telefono.
- Sul telefono ci sono **dati veri**: ogni modifica allo schema dati va fatta con migrazione provata, e prima di installarla si chiede a Matteo di esportare un backup.
- La firma gratuita dura 7 giorni: va rinnovata con lo stesso script.
