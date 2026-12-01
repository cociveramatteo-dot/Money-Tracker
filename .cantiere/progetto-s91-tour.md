# Progetto S-91 — Tour e guida di Bucktrail (iOS + Android)

> Capocantiere/architetto (Claude Code · Sonnet), 2026-12-01. **Proposta: va approvata (S-91z) prima di qualsiasi lavoro.**
> **Per chi esegue:** file autosufficiente. Leggi §1, §5 (opzione scelta), §6 e la riga del tuo task in §8. Non serve la chat.
> Fonti: note di ricerca in `.cantiere/tmp/ricerca/research_notes/Onboarding app mobili/` (4 file, 2026-12-01). Dove è scritto
> «non verificato» la cifra o il fatto non è stato controllato sulla fonte originale.

---

## 0. Indice
1. Sintesi e consiglio · 2. Ricerca · 3. Listone delle funzioni · 4. Livelli possibili · 5. Le tre opzioni · 6. Contenuti dell'opzione
consigliata · 7. Parte tecnica · 8. Task · 9. Decisioni da approvare · 10. Fonti

---

## 1. Sintesi e consiglio

Matteo vuole **un'infarinatura iniziale non troppo sintetica, e poi spiegazioni man mano** che l'utente arriva a ogni funzione. La seconda metà
(spiegazioni man mano) è esattamente ciò che la ricerca indipendente consiglia: NN/g e Apple preferiscono l'aiuto **contestuale**, un
suggerimento alla volta, nel momento in cui serve. La prima metà va invece **dosata**: i tour lanciati a tutti all'avvio si completano poco
(**23%** se automatici contro **69%** se li avvia l'utente), il completamento **crolla oltre 4–5 passi** (1–2 passi 73%, 3–5 passi 38%, 9+ passi 8%)
e le schermate brevi vengono **scorse in ~2 secondi l'una**, non lette. Un tutorial a schede all'avvio, in un test NN/g, non ha migliorato i compiti
e ha fatto sembrare l'app **più difficile**.

**Consiglio: opzione B «Benvenuto breve + giro guidato a capitoli nella demo + suggerimenti man mano».** All'avvio 4 schermate saltabili
(l'infarinatura, ricca ma entro il limite dei dati); l'ultima offre «Fai il giro guidato» nella demo, **scelto dall'utente** (il formato che si
completa di più), diviso in 4 capitoli da 3–4 tappe con indicatore di avanzamento: così il giro è **completo** come vuole Matteo senza superare
la soglia di 5 passi per volta. Poi 12 suggerimenti contestuali alla prima visita, stati vuoti che insegnano, checklist «Primi passi» e un centro
**Guida** in Impostazioni da cui si riapre tutto. Circa **68 ore di imprese** + 3 h Claude Design + ~3 ore Matteo, 18 task, dopo S-89 e S-92.

## 2. Ricerca

> Avvertenza sulle fonti: quasi tutti i numeri vengono da aziende che **vendono strumenti di onboarding** (Chameleon, Produktly, Userpilot,
> Adapty), con campioni propri, soprattutto siti web aziendali (SaaS), non app iPhone. Sono **correlazioni**, non prove di causa. Le uniche fonti
> indipendenti con metodo dichiarato sono NN/g (Nielsen Norman Group) e le linee guida Apple.

### 2.1 Sei tipi di onboarding: «spingere» o «tirare» l'aiuto

NN/g divide l'aiuto in due famiglie. Il **«push»** (spinto) arriva all'avvio o in momenti casuali: caroselli di schede, catene di fumetti (coach
mark), finestre «Novità». Il **«pull»** (tirato) arriva quando l'utente ne ha bisogno: un suggerimento accanto al pulsante che sta per usare, un
passo-passo legato a un'azione. NN/g definisce il push **«invadente e senza contesto»** e i giri guidati **«usati molto più del necessario»**,
adatti solo a interazioni davvero nuove ([NN/g 2023](https://www.nngroup.com/articles/onboarding-tutorials/)).

| Tipo | Come funziona | Cosa dicono i dati |
|---|---|---|
| **Carosello iniziale** (schede da scorrere) | 3–7 schede prima di entrare | NN/g 2020, 70 persone, 4 app: compiti riusciti **91% con tutorial vs 94% senza** (differenza non significativa); facilità percepita **4,92 vs 5,49** su 7, **significativamente peggio con il tutorial** ([NN/g 2020](https://www.nngroup.com/articles/mobile-tutorials/)). Eppure è nel **54%** delle 50 app più scaricate USA di 7 categorie ([Adapty 2026](https://adapty.io/state-of-onboarding/report/)) |
| **Coach mark / riflettore** (schermo scuro, un pulsante illuminato) | Catena di fumetti sopra l'app | NN/g 2014 (**vecchio**): gli utenti li chiudono subito, dimenticano quasi tutto in ~20 secondi, provano a toccare l'overlay credendolo l'app. Consiglio: **uno alla volta, nel momento giusto** ([NN/g 2014](https://www.nngroup.com/articles/mobile-instructional-overlay/)) |
| **Suggerimento passivo** («?» che aspetta un tocco) | Icona in attesa | Aperto in mediana dallo **0,1%** degli utenti ([Produktly 2026](https://produktly.com/research/saas-onboarding-benchmarks-2026)): quasi ignorato |
| **Checklist «Primi passi»** | Elenco di cose da fare, si riprende quando si vuole | Completamento medio **19,2%**, mediana 10,1%; finanza/assicurazioni **24,5%** ([Userpilot](https://userpilot.com/blog/?p=197841), cifra letta da riassunto). I giri lanciati **da un menu aperto dall'utente** si completano al **67% contro 31%** ([Chameleon 2025](https://www.chameleon.io/benchmark-report)) |
| **Stato vuoto che insegna** | La pagina vuota spiega cosa fare e offre il pulsante | NN/g lo consiglia ([NN/g](https://nngroup.com/articles/empty-state-interface-design)); il **46%** di 809 app accoglie con uno stato vuoto semplice, solo 100 lo riempiono di esempi ([Lazyweb 2026](https://experiments.lazyweb.com/research/what-brand-new-users-see-on-empty-home-screen.md)) — descrive cosa fanno, non cosa funziona |
| **Giro con dati demo** | Si impara usando l'app piena di dati finti | Pratica consigliata: dati etichettati come esempio e facili da togliere. Il «+15–20% di esplorazione» è **non verificato** ([Supademo](https://supademo.com/content/activation)) |
| **Video brevi** | Clip dentro l'app | «74% guarda un video per capire un'app» e «+123% di ritorno» sono **non verificati** ([Wyzowl](https://wyzowl.com/power-of-onboarding-videos/), [Guidde](https://www.guidde.com/knowledge-hub/embedding-video-tutorials-mobile-apps-guide)) |

**Apple (linee guida HIG):** onboarding breve e interattivo («insegna facendo fare»); insegnare troppo sopraffà e si ricorda meno; il tutorial
dev'essere **saltabile**; se saltato **non va riproposto** ai lanci successivi ma deve restare **facile da ritrovare** (aiuto, account, Impostazioni)
([Apple HIG Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding); formulazione letta da riassunto, da verificare).

### 2.2 Le cifre su completamento e abbandono

| Dato | Cifra | Fonte |
|---|---|---|
| Completamento per lunghezza del giro | **1–2 passi 73% · 3–5 passi 38% · 6–8 passi 25% · 9+ passi 8%** (256 giri, 464 aziende, gen–giu 2026) | [Produktly 2026](https://produktly.com/research/saas-onboarding-benchmarks-2026) |
| Punto di rottura | massimo a **4 passi**, calo netto da 5 in su; il top 1% dei giri ha tutti ≤5 passi; per passo: 3 = 72%, 4 = 74%, 7+ = 16% (**non verificate**, lette da grafico) | [Chameleon 2025](https://www.chameleon.io/benchmark-report) |
| Giro di 5 passi | completamento mediano **34%** (Intercom, da snippet); **21,6%** (Chameleon 2024, **non verificato**) | [Intercom](https://www.intercom.com/help/en/articles/3027087-see-how-your-product-tours-are-performing) · [Chameleon 2024](https://www.chameleon.io/benchmark-report-24) |
| Chi lo avvia | **69%** se lo avvia l'utente · 32% misto · **23%** se parte da solo | [Produktly 2026](https://produktly.com/research/saas-onboarding-benchmarks-2026) |
| Indicatore «passo 2 di 4» | **+12%** di completamento | [Chameleon 2025](https://www.chameleon.io/benchmark-report) |
| Schermate iniziali in app iPhone | il **91%** le finisce, ma la **prima schermata perde il 10,2%** delle persone; **89,7% con 1–5 schermate vs 62,8% con 21+**; tempo mediano 14 s (**~2 s a schermata**: scorse, non lette) | [Adapty 2026](https://adapty.io/state-of-onboarding/report/) |
| Togliere il tutorial (Vevo, **vecchio, ~2015**, >160.000 persone) | senza tutorial: login **+~10%**, iscrizioni **+~6%**, ritorno a 1 e 7 giorni **invariato** | [Mobile World Live / Apptimize](https://www.mobileworldlive.com/apps/focus-apps/apptimize-onboarding-tutorials-value-ab-testing/) |
| Eyecon (Google Play) | **+30%** iscrizioni togliendo video iniziale e promo premium (effetto sulla permanenza non verificato) | [Google Play Console](https://play.google.com/console/about/eyecon-casestudy/) |

**Cosa ne ricaviamo, con onestà.** Il limite non è «quante cose spiegare» ma **quante in una volta**: 4–5 tappe al massimo per blocco, e funziona
molto meglio se il blocco **lo sceglie l'utente**. Le schermate iniziali brevi vengono «finite» quasi da tutti ma lette poco: completare non vuol
dire imparare. Mancano dati specifici su app di finanza iPhone e studi indipendenti recenti sui coach mark: le soglie vengono da siti web
aziendali e da flussi prima del paywall.

### 2.3 Cosa fanno le app di finanza e produttività fatte bene

- **YNAB** (budget): breve «trailer» che spiega il metodo, poi dal 2025 una **checklist da fare «con i tuoi tempi»**, che sostituisce una
  configurazione «bloccata» ([YNAB 2025](https://www.ynab.com/whats-new/set-up-ynab-at-your-own-pace)). Nel 2026 un incidente ha azzerato
  l'onboarding di alcuni utenti: **lo stato va salvato bene** ([YNAB Status](https://ynabstatus.com/incidents/pk5v2cjykf5v)).
- **Copilot Money**: collega la banca e mostra subito un budget pronto e gli abbonamenti dimenticati (dato aziendale non verificato). Per
  un'app manuale come Bucktrail l'equivalente è **la demo piena di dati** ([Copilot](https://help.copilot.money/en/articles/11157550-quick-start-guide)).
- **Splitwise**: gruppo → membri → «Aggiungi spesa»; criticato perché dividere «sembra più semplice di quanto sia» ([Aubergine](https://www.aubergine.co/insights/the-art-of-spending-helping-splitwise-split-right)):
  le spese divise di Bucktrail vanno spiegate.
- **Things 3**: il tutorial è un progetto vero da spuntare, **ricreabile da Impostazioni → Aiuto** ([Cultured Code](https://culturedcode.com/things/support/articles/2803553)).
- **Todoist**: attività d'esempio e **suggerimenti dentro i campi** (es. «domani alle 9») invece di un tour ([Todoist](https://www.todoist.com/help/todoist/get-started/get-started-with-todoist-OgNNJR)).
- **Linear**: ~7 schermate veloci, **nessun tour**, demo esplorabile ([Candu 2026](https://www.candu.ai/blog/linear-onboarding-teardown), fonte di parte).
- **Duolingo**: si prova subito, **l'account si chiede dopo** aver visto il valore; un test su registrazione ritardata l'ha aumentata «in modo
  significativo» (senza numeri ufficiali) ([Appcues](https://goodux.appcues.com/blog/duolingo-user-onboarding), [Taplytics](https://taplytics.com/blog/duolingo-ab-test-onboarding)).
- **Finly Money**: modalità «dati di esempio» che riempie tutte le pagine: riferimento diretto per la demo di Bucktrail ([Finly](https://www.finlywealth.com/money/help/articles/try-sample-data)).
- **Non verificati** (ricerca interrotta per quota): Monarch, Revolut, N26, Spendee, Wallet, Money Lover, Toshl, Emma, Notion, Headspace, Bear.

La tendenza comune: **via dai caroselli, verso checklist da riprendere, dati d'esempio e aiuto riapribile**.

### 2.4 Come si costruisce: iPhone (SwiftUI)

- **TipKit** (di Apple) fa i suggerimenti singoli: dentro la pagina (`TipView`, «inline») o a fumetto ancorato a un pulsante (`.popoverTip`).
  Ha regole («mostra dopo 3 movimenti»), **massimo di volte** (`MaxDisplayCount`), **frequenza** globale (es. uno al giorno), si spegne da solo
  quando l'utente usa la funzione (`invalidate`), mette in fila più suggerimenti (`TipGroup`, iOS 18+) e, **da iOS 26, `resetEligibility()`**
  riaccende i suggerimenti già visti: è ciò che serve al pulsante «Rivedi i suggerimenti» ([WWDC24](https://developer.apple.com/videos/play/wwdc2024/10070/);
  [Apple doc](https://developer.apple.com/documentation/tipkit/tip/reseteligibility().md)). I testi passano per le traduzioni normali dell'app.
- **Bucktrail richiede iOS 26.5** (`IPHONEOS_DEPLOYMENT_TARGET = 26.5`, verificato): tutto TipKit è disponibile, compreso `resetEligibility()`,
  senza riavvio dell'app.
- **Limiti e bug**: TipKit **non fa il riflettore** (schermo scuro con buco) né giri multi-schermata. Bug segnalati: in iOS 18 un fumetto
  `.popoverTip` può «mangiare» il tocco ([forum 770699](https://developer.apple.com/forums/thread/770699)); in iOS 26 il fumetto **ricompare
  cambiando tab** ([forum 805796](https://developer.apple.com/forums/thread/805796)) e non appare su pulsanti-menu della barra in 26.1 (non
  verificato nel dettaglio). Quindi: **`TipView` inline nei punti critici**, fumetti solo dove provati. Mai contenuti indispensabili nei tip
  (potrebbero non comparire mai).
- **Riflettore su misura**: non esiste una libreria SwiftUI matura; la storica «Instructions» (UIKit) è **deprecata** dal suo autore, che
  consiglia TipKit ([ephread/Instructions](https://github.com/ephread/Instructions/blob/main)). Si costruisce un componente piccolo
  (`anchorPreference` per sapere dov'è il pulsante + velo con buco). Costo vero: accessibilità, testi lunghi in tedesco/giapponese, schermi
  ruotati, elementi fuori schermo; **non attraversa i fogli modali** (sheet). Va usato solo per il giro guidato.
- **Test**: argomenti di lancio `-com.apple.TipKit.HideAllTips 1`, `-com.apple.TipKit.ShowTips TipA,TipB`, `-com.apple.TipKit.ResetDatastore 1`
  per test e screenshot ripetibili ([swift-ios-skills](https://tessl.io/registry/dpearson2699/swift-ios-skills/3.9.0/files/skills/tipkit/SKILL.md)).

### 2.5 Come si costruisce: Android (Compose)

- **`TooltipBox` + `RichTooltip`** (Material 3): fumetto con titolo, testo e pulsante, apribile da codice (`tooltipState.show()`)
  ([Android Developers](https://developer.android.com/develop/ui/compose/components/tooltip)). **Non ha** regole, conteggi né memoria:
  serve un piccolo **motore proprio su DataStore** (le preferenze salvate) che imita TipKit ([DataStore](https://developer.android.com/topic/libraries/architecture/datastore)).
  DataStore finisce nel backup automatico di Android: i suggerimenti «visti» sopravvivono al cambio telefono (come TipKit + iCloud).
- **Librerie riflettore**: Canopas Intro Showcase View (Apache 2.0), Reveal (MIT) — **nessuna dichiara il supporto a TalkBack**
  ([canopas](https://github.com/canopas/compose-intro-showcase), [reveal](https://github.com/svenjacobs/reveal)). Consiglio: componente proprio,
  gemello di quello iOS.
- Android minimo dell'app: `minSdk = 26` (verificato nel Gradle).

### 2.6 Accessibilità e lingue

- Ogni giro deve avere **sempre un'uscita visibile** («Salta»/«Chiudi»), annunciarsi a VoiceOver/TalkBack, non intrappolare il focus,
  riportarlo in un punto logico alla chiusura, rispettare «Riduci movimento» e non contenere informazioni indispensabili
  ([AudioEye](https://www.audioeye.com/courses/accessible-coding/chapter-10/), [W3C 2.4.11](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured),
  [eBay tourtip](https://opensource.ebay.com/evo-web/components/tourtip/accessibility)).
- **Testi tradotti si allungano**: fino a +200–300% per frasi sotto 10 caratteri, +130% oltre 70; giapponese e cinese più alti
  ([W3C](https://www.w3.org/International/articles/article-text-size/index.en)); tedesco +30–70% (fonti secondarie non verificate).
  Regola: **titolo ≤ 40 caratteri, testo ≤ 120** in italiano; bolle che crescono in altezza; caso peggiore da provare sempre: **tedesco + giapponese
  + testo grandissimo (AX5) + modalità scura**. Mai testo dentro le immagini.
- TipKit con VoiceOver/Dynamic Type AX: **nessuna documentazione Apple trovata**: va provato sul simulatore.

## 3. Listone delle funzioni

Stato di `main` al commit 7b1d049 (import S-71 e spese divise S-80/S-88 **sono su main**; S-89, S-92, S-83 sono solo progetti).
Colonne: **Chiara?** = si capisce da sola · **Spiega** = no / una riga / sì · **Unicità** = rispetto a Spendee, Money Manager, Wallet, YNAB, Splitwise ·
**Gesto** = gesto o ingresso nascosto. ★ = tra le 7 più distintive (§3.3).

### 3.1 Funzioni su `main`

| Area | Funzione | Dove sta | Chiara? | Spiega | Unicità | Gesto |
|---|---|---|---|---|---|---|
| Home | ★ Saldo + «sentiero» del mese (verde reale, ambra tratteggiato = previsione) | Home, in alto | in parte | una riga | **alta** (firma visiva) | no |
| Home | Saldo atteso (futuro, n. pianificati) | Home, solo con pianificati | in parte | una riga | media | no |
| Home | Carte conti + «Gestisci»; scegli e ordina i conti in Home | Home | sì / no | no / una riga | bassa | scroll orizz.; icona a cursori poco parlante |
| Home | Nascondi importi (occhio), vale ovunque | Home, intestazione | in parte | una riga | media | no |
| Home | Fissi del mese (mini-card) | Home | sì | no | media | no |
| Home | Ultimi movimenti | Home | sì | no | bassa | **swipe sinistra = Elimina** |
| Home | ★ «Da confermare» (pianificati scaduti) | Home e Movimenti | in parte | una riga | **alta** | swipe per confermare |
| Home | «Da recuperare» (crediti spese divise) | Home, tendina | in parte | una riga | alta | tendina |
| Home | ★ Pulsante «Simulazione» (±) → «E se…?» | Home, intestazione | **no** | **sì** | **alta** | icona `±` poco parlante |
| Movimenti | Aggiungi spesa/entrata | «+» | sì | no | bassa | — |
| Movimenti | Categoria automatica sul telefono («Ultima usata»/«Suggerita») | form | in parte | una riga | media-alta | no |
| Movimenti | Data futura ⇒ pianificato; spesa fissa; «Già effettuato» | form | in parte | una riga | media | no |
| Movimenti | Ricorrenze (solo questa / successive / tutte, salta mese, termina) | form + dettaglio serie | in parte | **sì** | media | no |
| Movimenti | Trasferimenti, chip, mese, categoria, ricerca, filtri avanzati, totali per giorno e sezione | Movimenti | sì | no | bassa-media | no |
| Movimenti | Serie rilevate (spese ripetute non impostate come ricorrenti) | Movimenti → Ricorrenti | no | una riga | media | no |
| Movimenti | **Swipe destra = Conferma/Pianificato** | righe | no | **sì** | bassa | **sì** |
| Movimenti | Swipe sinistra = Elimina | righe | in parte | una riga | bassa | **sì** |
| Conti | Patrimonio + «A conti fatti»; inclusi/esclusi dal totale | Conti | in parte | una riga | media | no |
| Conti | **Rettifica saldo** (scrivi il saldo vero → l'app crea la differenza) | modifica conto | no | **sì** | **alta** (utile all'inizio) | no |
| Conti | Archivia / Ripristina | Conti | no | una riga | media | **pressione lunga** |
| Conti | Swipe destra = Modifica, sinistra = Elimina | righe conti | no | una riga | bassa | **sì, al contrario di Movimenti** |
| Pianifica | Budget per categoria/conto (80%, sforato, storico); Obiettivi | Pianifica | sì | no | bassa | no |
| Statistiche | Uscite/Entrate/Netto, andamento 6M/12M, per categoria, export PDF/CSV | Statistiche | sì | no | bassa | no |
| Statistiche | Confronti mese scorso / media 12 mesi / anno vs anno | Statistiche | — | — | — | **da verificare** (§3.4) |
| E se…? | ★ Simula una spesa/entrata e vedi il saldo futuro, senza salvare | Home → ± | **no** | **sì** | **alta** («posso permettermelo?») | ingresso nascosto |
| Abitudini | ★ Rileva movimenti ripetuti ≥3 volte in 3 mesi diversi | Statistiche → «Abitudini» | in parte | una riga | **alta** | sepolta; vuota senza 3 mesi |
| Spese divise | ★ Dividi una spesa all'inserimento | form, tipo «Divisa» | in parte | **sì** | **alta** (Splitwise + conto vero) | no |
| Spese divise | «Segna come da rimborsare» una spesa salvata | menu della riga | no | una riga | alta | menu contestuale |
| Spese divise | Registra incasso, barra ricevuto/residuo, Saldato, Archivia | dettaglio | in parte | una riga | alta | no |
| Spese divise | «Per persona» + promemoria da condividere | Home/Movimenti | in parte | una riga | alta | no |
| Spese divise | Filtro «Da rimborsare»; crediti nella previsione + promemoria dopo N giorni | Movimenti, Impostazioni | in parte / no | una riga | media | no |
| Impostazioni | Valuta, lingua, tema, Face ID, report PDF mensile, categorie, mini-card Home | Impostazioni | sì | no | bassa | no |
| Impostazioni | Cronologia delle modifiche (registro immutabile) | Impostazioni | in parte | una riga | media-alta | no |
| iOS | ★ Azione Siri/Comandi «Aggiungi movimento» + widget di Comandi | app Comandi | **no** | **sì** | **alta** | **sì** |
| iOS | ★ **Tocco posteriore** (doppio tocco sul retro → aggiungi spesa) | Impostazioni iOS → Accessibilità | **no** | **sì** | **alta** | **totalmente** |
| Android | Widget saldo; tile Impostazioni rapide; scorciatoia dall'icona | launcher, tendina | sì / no | una riga | bassa-media | **sì** |
| Sync | Account e sync iPhone ↔ Android (l'app funziona anche senza) | Impostazioni → Account | sì | una riga | media | no |
| Sync | ★ Protezione avanzata E2E (frase + chiave di recupero) | Impostazioni → Sicurezza | **no** | **sì** | **alta** | no |
| Dati | Export JSON/CSV/PDF; Importa dati con anteprima | Impostazioni → Dati | sì / in parte | no / una riga | media | no |
| Dati | «Annulla ultima importazione» (7 giorni) | Impostazioni → Dati | sì | no | **alta** | no |
| Demo | Modalità demo (dati finti, poi si torna ai propri) | Impostazioni → Modalità Demo | sì | una riga | media | no |

### 3.2 In arrivo al lancio (solo progetti)

| Progetto | Funzione | Dove | Spiega | Unicità |
|---|---|---|---|---|
| **S-89** | Benvenuto «Continua con Apple / Google / email» + badge «Ultimo usato» | iOS: apertura; Android: Impostazioni → Account | no | bassa |
| **S-92** | Prova 7 giorni (P1: «Inizia 7 giorni gratis» / «Acquista ora» / Ripristina / «Guarda la demo») | iOS: dopo il login; Android: dopo l'introduzione | una riga | **alta** (una tantum) |
| S-92 | **Sola lettura** dopo la scadenza (vedi, esporta, sync, demo, «E se…?» restano) | ovunque | **sì**, va detto PRIMA (obbligo Apple 3.1.1: lo dice già P1) | **alta** |
| **S-83** | ★ Movimenti dalle notifiche della banca → bozze «Da confermare» | Home banner → cassetta | **sì** | **altissima** |
| S-83 | Guida iOS «Collega le notifiche della banca» (banca → «Apri Comandi» → 6 passi → «Prova adesso») | Impostazioni → «Movimenti dalla banca» | **guida dedicata, già progettata in S-83 §10.5** | alta |
| S-83 | Android: permesso lettura notifiche per le app scelte; cassetta «Da confermare · Da completare · Da insegnare» | Impostazioni, cassetta | sì | alta |

Futuro, **fuori dal tour**: valute diverse dall'euro (S-81), scontrini (S-82), CSV di altre app (S-71h), collegamento bancario (S-61), Coppia/Famiglia, AI coach.

### 3.3 Gesti nascosti e le 7 funzioni più distintive

**Gesti e ingressi che nessuno scoprirebbe da solo:** (1) Tocco posteriore; (2) azione Comandi/Siri e widget di Comandi; (3) swipe destra = Conferma,
sinistra = Elimina; (4) nei Conti lo swipe è **al contrario** (destra = Modifica) e la pressione lunga archivia; (5) «E se…?» dietro `±`;
(6) Abitudini dentro Statistiche; (7) Rettifica saldo; (8) «Segna come da rimborsare» e «Per persona»; (9) occhio «nascondi importi» e ordine conti
in Home; (10) Annulla importazione e Cronologia; (11) Android: tile, scorciatoia, widget; (12) in arrivo: «Registra da notifica», «Incolla notifica», «Insegna».

**Le 7 più distintive** (da mettere al centro del giro e del messaggio social): (1) movimenti dalle notifiche della banca (S-83); (2) «E se…?»;
(3) sentiero del saldo reale + previsione con «Da confermare»; (4) spese divise dentro il conto personale; (5) Tocco posteriore / Siri;
(6) Abitudini rilevate da sole; (7) una tantum + dati mai persi + Protezione avanzata E2E + sync iPhone ↔ Android.

### 3.4 Discrepanze trovate (da sistemare, non in questo progetto)

- **Documento master v3.32** (`docs/MoneyTracker.md`): il changelog dice che import S-71 e spese divise S-80/S-88 «non sono su main», ma lo sono
  (commit 87ca784, 6e74744, 1827679). Va aggiornato al prossimo checkpoint (task S-91w).
- **Statistiche, S-72e**: il PIANO dice «via mese scorso, media 12 mesi, anno vs anno»; il documento master elenca ancora questi confronti.
  Va verificato nel codice prima di scrivere i testi del giro (task S-91w): **nessun suggerimento su quei confronti** finché non è chiarito.
- **Avanzo del vecchio tour**: in `MoneyTracker/it.lproj/Localizable.strings` (e nelle altre 6 lingue) resta l'intestazione di commento
  «Tour / Onboarding» del tour tolto in S-0 (tag `tour-v1`). Innocua; le chiavi nuove vanno sotto un'intestazione nuova `S-91 Guida`.
- **Swipe in direzioni opposte** tra Movimenti (destra = Conferma) e Conti (destra = Modifica): non è un errore del tour, ma il giro lo deve dire
  chiaramente. Se Matteo preferisce, si uniforma in un task a parte (D7).

## 4. Livelli possibili

Sei «mattoni» combinabili. Le opzioni del §5 sono combinazioni diverse.

| Livello | Cosa vede l'utente | Pro | Contro | Costo indicativo |
|---|---|---|---|---|
| **L1 Infarinatura iniziale** | 3–7 schermate a tutto schermo prima della Home, saltabili | presenta il carattere dell'app; Matteo la vuole | dati: scorse in ~2 s, la 1ª perde il 10%; oltre 5 cala; può far sembrare l'app difficile | 6–10 h per piattaforma |
| **L2 Suggerimenti contestuali alla prima visita** | un fumetto o un riquadro, **uno alla volta**, quando si arriva a una funzione | il formato che la ricerca consiglia; si spegne quando si usa la funzione | troppi = fastidio; servono regole di frequenza | iOS TipKit 4–6 h; Android motore + fumetti 7–9 h |
| **L3 Stati vuoti che insegnano** | la pagina vuota spiega e offre il pulsante («Crea il tuo primo budget», «Prova con i dati demo») | zero fastidio, sempre al posto giusto | si vede solo finché è vuoto | 3–4 h per piattaforma |
| **L4 Centro «Guida» in Impostazioni** | elenco capitoli riapribili, «Rivedi i suggerimenti», link alla guida Comandi S-83 | obbligo Apple «ritrovabile»; aiuto «tirato» | lo apre una minoranza (nessun dato sull'uso) | 3 h per piattaforma |
| **L5 Checklist «Primi passi»** | scheda in Home con 5 voci da spuntare, chiudibile | YNAB 2025; si riprende con calma | completamento medio 10–25% | 3–4 h per piattaforma |
| **L6 Giro guidato interattivo nella demo** | schermo velato, una zona illuminata, fumetto «passo 2 di 4», si tocca davvero l'app con dati finti | è il «tour della demo» del PIANO; insegna facendo; avviato dall'utente → ~67–69% | il più caro (riflettore su misura, accessibilità); non attraversa i fogli | 8–10 h per piattaforma + grafica |

## 5. Le tre opzioni

Ordine al primo avvio comune a tutte (vedi D2): **benvenuto S-91 → accesso S-89 → prova P1 S-92 → Home**. Il tour non compare mai insieme
al paywall.

### Opzione A — «Panoramica completa + man mano» (la preferenza di Matteo, alla lettera)
- **Primo avvio:** 7 schermate di panoramica a tutto schermo, una per area (sentiero e saldo · registrare · pianificati e «Da confermare» ·
  «E se…?» · spese divise · statistiche e abitudini · dati tuoi/una tantum/sicurezza), con «Salta» e puntini di avanzamento.
- **Dopo:** 16 suggerimenti contestuali alla prima visita di ogni funzione (i 12 del §6.3 più 4: nascondi importi, ordine conti in Home, serie
  rilevate, cronologia), uno alla volta.
- **Dove si riapre:** Impostazioni → «Guida» con «Rivedi la panoramica» e «Rivedi i suggerimenti».
- **Demo vs dati veri:** la demo resta com'è oggi, senza giro; tutto si spiega sui dati veri.
- **Costo:** ≈ **50 h** imprese + 3 h Claude Design.
- **Pro:** è esattamente ciò che chiede Matteo; semplice da capire; meno tecnica (niente riflettore).
- **Contro:** 7 schermate superano la soglia dei dati (oltre 5 il completamento cala; NN/g: l'app sembra più difficile; ~2 s a schermata = non
  lette); 16 suggerimenti sono tanti; la demo, che il PIANO chiama «tour della demo», non viene usata per insegnare.

### Opzione B — «Benvenuto breve + giro guidato a capitoli nella demo + man mano» ✅ **CONSIGLIATA**
- **Primo avvio:** **4 schermate** di benvenuto, saltabili, con contenuto vero (non slogan): l'infarinatura di Matteo, ma entro il limite di 5.
- **Subito dopo P1:** in Home la scheda **«Primi passi»** (5 voci); la prima voce è **«Fai il giro guidato · 2 minuti»**, che apre la demo.
  Anche il link «Guarda la demo» del paywall P1 porta lì.
- **Giro guidato nella demo (avviato dall'utente):** riflettore con zone d'ombra e zona importante illuminata (grafica Claude Design),
  **4 capitoli da 3–4 tappe** (14 tappe in tutto), «Passo 2 di 4», «Salta» sempre visibile, ogni capitolo si fa quando si vuole. È il giro
  **completo** che Matteo vuole, diviso in pezzi della lunghezza che i dati dicono funzionare.
- **Man mano sui dati veri:** **12 suggerimenti** contestuali, uno alla volta, ognuno al massimo 1–2 volte, si spengono quando si usa la funzione.
- **Stati vuoti che insegnano** in 6 pagine.
- **Dove si riapre:** Impostazioni → **«Guida»**: capitoli del giro, Primi passi, «Registra senza aprire l'app», «Movimenti dalla banca» (→ guida
  S-83), gesti utili, «Rivedi il benvenuto», «Rivedi i suggerimenti».
- **Costo:** ≈ **68 h** imprese + 3 h Claude Design + ~3 h Matteo.
- **Pro:** rispetta la preferenza (infarinatura + man mano) e i dati (blocchi ≤5, avviati dall'utente → 67–69% invece di 23%); usa la demo,
  dove si può sbagliare senza rischi (swipe che elimina, conferme); tutto ritrovabile come chiede Apple.
- **Contro:** il più caro; il riflettore su misura va costruito due volte (iOS e Android) con cura per l'accessibilità; chi salta tutto vede solo
  i suggerimenti.

### Opzione C — «Solo man mano» (minimo, come dicono i dati più severi)
- **Primo avvio:** nessuna schermata S-91 (si vedono solo accesso S-89 e prova S-92); Home vuota con stato vuoto che insegna.
- **Dopo:** 10 suggerimenti contestuali, stati vuoti, Impostazioni → «Guida» con link alla demo (senza giro).
- **Costo:** ≈ **33 h** imprese + 1,5 h Claude Design.
- **Pro:** il più economico; segue alla lettera NN/g («via i tutorial») e il caso Vevo (togliere il tutorial non ha peggiorato il ritorno).
- **Contro:** **contraddice la preferenza di Matteo**; le funzioni distintive («E se…?», spese divise, Tocco posteriore) restano scoperte solo
  da chi ci arriva; niente «effetto vetrina» al primo avvio, che conta per un'app venduta sui social.

| | A | **B** | C |
|---|---|---|---|
| Schermate al primo avvio | 7 | **4** | 0 |
| Giro guidato in demo | no | **4 capitoli × 3–4 tappe, avviato dall'utente** | no |
| Suggerimenti man mano | 16 | **12** | 10 |
| Stati vuoti / Primi passi | sì / no | **sì / sì** | sì / no |
| Guida in Impostazioni | sì | **sì** | sì |
| Ore imprese | ~50 | **~68** | ~33 |
| Aderenza alla preferenza | piena | **piena, dosata** | bassa |
| Aderenza ai dati | bassa | **alta** | massima |

**Perché B:** i dati dicono che il problema non è spiegare tanto, ma **spiegare tanto in una volta e senza che l'utente l'abbia chiesto**.
B mantiene la quantità che vuole Matteo (giro completo + spiegazioni man mano) ma la spezza in blocchi da ≤4 e la fa partire dall'utente, il
formato associato al completamento più alto (**69% vs 23%**, Produktly; **67% vs 31%**, Chameleon). Le 4 schermate iniziali restano sotto la
soglia di 5 (89,7% di completamento con 1–5 schermate, Adapty).

## 6. Contenuti dell'opzione consigliata (B)

Tutti i testi sono **bozze** in italiano per il redattore (S-91d). Limiti: titolo ≤ 40 caratteri, testo ≤ 120. Mai importi o nomi veri dentro i
testi. Le chiavi di traduzione sono indicate per il catalogo condiviso (§7.3).

### 6.1 Benvenuto (4 schermate, prima dell'accesso S-89)

Ogni schermata: illustrazione Claude Design in alto (zone d'ombra, la parte importante in chiaro), titolo, 2–3 righe, puntini, **«Salta»** in alto
a destra (porta all'accesso S-89), «Avanti». Appare **una sola volta** per installazione; si rivede da Guida → «Rivedi il benvenuto».

| # | Titolo (bozza) | Testo (bozza) | Illustrazione |
|---|---|---|---|
| W1 | «Il sentiero dei tuoi soldi» | «Vedi quanto hai oggi e dove arriverai a fine mese: la linea verde è reale, il tratto ambra è la previsione.» | hero della Home con il sentiero in chiaro |
| W2 | «Registra in un attimo» | «Nome e importo: la categoria la ricorda Bucktrail. Ricorrenze e spese fisse si ripetono da sole.» (iOS + «Anche con Siri o un doppio tocco sul retro dell'iPhone.») | form con la categoria suggerita illuminata |
| W3 | «Sai prima se puoi permettertelo» | «Con «E se…?» provi una spesa senza salvarla. Dividi i conti con gli amici e tieni traccia di chi ti deve.» | schermata «E se…?» + barra rimborso |
| W4 | «Tuoi, per sempre» | «Una volta sola, niente abbonamento. I dati restano sul telefono, li esporti quando vuoi, e puoi cifrarli.» Pulsante **«Inizia»** | lucchetto + export |

W4 non nomina il prezzo (lo fa P1 di S-92 dallo store). Con S-83 pronto, W2 aggiunge: «Oppure lascia che arrivino dalle notifiche della banca.»

### 6.2 Giro guidato nella demo (4 capitoli, avviato dall'utente)

Si avvia da: voce 1 di «Primi passi», link «Guarda la demo» del paywall P1, Guida → «Giro guidato». All'avvio si accende la demo (se non lo è) e
compare la scelta del capitolo (consigliato: «Le basi»). Ogni tappa: velo scuro adattivo, buco sulla zona, bolla con titolo + testo + «Passo n di N»
+ «Avanti» + «Salta». Quando la tappa chiede un gesto («scorri a destra»), l'utente lo fa davvero sui dati finti e il giro avanza da solo. A fine
capitolo: «Fatto! Prossimo capitolo / Torna ai tuoi dati». Nessun suggerimento contestuale durante la demo.

| Capitolo | Tappa | Dove | Testo bozza |
|---|---|---|---|
| **1 · Le basi** (4) | 1.1 | Home, sentiero | «Verde: il saldo vero. Ambra tratteggiato: dove arrivi con le spese già pianificate.» |
| | 1.2 | Home, «Da confermare» | «Spese pianificate con la data passata. Scorri a destra per dire «pagata».» (gesto vero) |
| | 1.3 | «+» → form (bolla dentro il foglio) | «Scrivi nome e importo: la categoria la propone Bucktrail. Una data futura la rende pianificata.» |
| | 1.4 | Movimenti, una riga | «Scorri a sinistra per eliminare, tocca per modificare.» |
| **2 · Pianificare e prevedere** (4) | 2.1 | Home, pulsante ± | «Ti chiedi se puoi permetterti una spesa? Provala qui: niente viene salvato.» |
| | 2.2 | «E se…?» | «Guarda come cambia il saldo nei prossimi mesi, per tutti i conti o per uno solo.» |
| | 2.3 | Pianifica → Budget | «Un tetto per categoria: ti avvisiamo all'80% e quando lo superi.» |
| | 2.4 | Statistiche → «Abitudini» | «Le spese che ripeti spesso, trovate da sole. Con i tuoi dati servono 3 mesi.» |
| **3 · Spese divise** (3) | 3.1 | form, tipo «Divisa» | «Hai pagato per tutti? Dividi la spesa: nel saldo resta solo la tua parte.» |
| | 3.2 | Home, «Da recuperare» / «Per persona» | «Chi ti deve quanto. Da qui mandi un promemoria gentile.» |
| | 3.3 | dettaglio spesa divisa | «Quando ti ridanno i soldi, registra l'incasso: la barra si riempie.» |
| **4 · Conti e sicurezza** (3) | 4.1 | Conti → modifica conto | «Il saldo non torna? Scrivi quello vero: Bucktrail aggiunge la differenza da solo.» |
| | 4.2 | Conti, una riga | «Qui scorri a destra per modificare, a sinistra per eliminare. Tieni premuto per archiviare.» |
| | 4.3 | Home, occhio | «In pubblico? Tocca l'occhio e tutti gli importi si nascondono.» |

### 6.3 Suggerimenti man mano (12, solo con dati veri)

Regole comuni: **uno solo visibile**, al massimo **uno nuovo all'ora**; mai con un foglio, il paywall P1/P3, il benvenuto o il giro aperti;
mai in demo; mai nella stessa sessione in cui è apparso P1; ognuno compare **al massimo 2 volte** (salvo dove scritto) e **sparisce per sempre**
quando l'utente usa la funzione o lo chiude con la ✕. Inline = riquadro dentro la pagina (`TipView`); fumetto = solo dove provato senza bug.

| Id | Dove | Quando appare | Testo bozza | Quando sparisce |
|---|---|---|---|---|
| T01 sentiero | Home, sotto il sentiero (inline) | dopo il 1° movimento salvato | «Verde: il saldo vero. Ambra: dove arrivi con i pianificati.» | ✕ o 2 visualizzazioni |
| T02 e-se | Home, vicino a ± (inline sotto l'intestazione) | dalla 3ª apertura della Home con ≥5 movimenti | «Una spesa grossa in vista? Tocca ± e guarda il saldo futuro, senza salvare.» | apre «E se…?» |
| T03 conferma | sezione «Da confermare» (inline) | la prima volta che la sezione compare | «Già pagata? Scorri verso destra per confermarla.» | prima conferma |
| T04 righe | Movimenti, sopra la lista | prima visita con ≥3 movimenti | «Scorri a sinistra per eliminare, tocca una riga per modificarla.» | primo swipe o modifica |
| T05 categoria | form, sotto la categoria | prima volta che compare «Suggerita»/«Ultima usata» | «Bucktrail ricorda la categoria di ogni nome: controlla e salva.» | 1 visualizzazione |
| T06 pianificato | form, sotto la data | prima data futura scelta | «Con una data futura diventa pianificato: lo confermi quando lo paghi.» | 1 visualizzazione |
| T07 divisa | form, vicino al tipo | dopo 5 spese salvate | «Hai pagato per altri? Scegli «Divisa»: il saldo resta vero e sai chi ti deve.» | prima spesa divisa |
| T08 rettifica | modifica conto, sotto il saldo | prima modifica di un conto | «Il saldo non torna? Scrivi quello vero: la differenza la aggiunge Bucktrail.» | prima rettifica |
| T09 conti | Conti, sopra la lista | prima visita con ≥2 conti | «Qui: destra = modifica, sinistra = elimina. Tieni premuto per archiviare.» | primo swipe/pressione lunga |
| T10 abitudini | Statistiche, sul link «Abitudini» | quando le Abitudini hanno ≥1 risultato | «Abbiamo trovato spese che ripeti spesso: dai un'occhiata alle tue abitudini.» | apre Abitudini |
| T11 veloce | Home (inline), pulsante «Mostrami come» | dopo 10 movimenti inseriti a mano | iOS: «Registri spesso? Con Siri o un doppio tocco sul retro dell'iPhone fai prima.» Android: «…con la tile nelle impostazioni rapide o il widget.» | apre la pagina della Guida o ✕ |
| T12 banca | Home (inline), pulsante «Collega» | dopo 15 movimenti a mano, **solo con S-83 rilasciato** | «Pagamenti con carta che arrivano da soli? Collega le notifiche della banca.» | apre la guida S-83 o ✕ (1 volta) |

### 6.4 Stati vuoti che insegnano (6)

| Pagina | Testo bozza | Pulsanti |
|---|---|---|
| Home senza movimenti | «Qui vedrai il sentiero dei tuoi soldi. Inizia dalla prima spesa.» | «Aggiungi» · «Guarda la demo» |
| Movimenti vuoto | «Nessun movimento. Spese, entrate e trasferimenti appariranno qui, giorno per giorno.» | «Aggiungi» |
| Budget vuoto | «Dai un tetto a una categoria: ti avvisiamo prima di sforarlo.» | «Crea budget» |
| Obiettivi vuoto | «Mettiti un obiettivo: una vacanza, un fondo di sicurezza…» | «Crea obiettivo» |
| Abitudini vuote | «Le abitudini compaiono dopo 3 mesi di movimenti. Intanto guardale nella demo.» | «Guarda la demo» |
| Da rimborsare vuoto | «Nessuno ti deve niente. Quando paghi per altri, scegli «Divisa».» | — |

### 6.5 Scheda «Primi passi» (Home, dopo P1)

Compare in cima alla Home **dopo** la chiusura del paywall P1, chiudibile con ✕ (si riapre da Guida). Le voci si spuntano **da sole**; a 5/5 la
scheda dice «Fatto, sei pronto!» e sparisce.
1. «Fai il giro guidato · 2 minuti» (fatto = capitolo 1 completato)
2. «Aggiungi i tuoi conti con il saldo vero» (fatto = ≥1 conto creato)
3. «Registra la prima spesa»
4. «Pianifica una spesa futura o fissa»
5. «Prova «E se…?»»

### 6.6 Centro «Guida» (Impostazioni → «Guida»)

Voci: Giro guidato (4 capitoli con spunta) · Primi passi · **Registra senza aprire l'app** (iOS: Siri/Comandi «Aggiungi movimento» + Tocco
posteriore passo passo con screenshot; Android: tile, scorciatoia, widget) · **Movimenti dalla banca** (solo collegamento alla guida S-83 §10.5,
nessun contenuto doppio) · Gesti utili (elenco fisso degli swipe e della pressione lunga) · Prova e acquisto (cosa succede dopo 7 giorni, testo
dal progetto S-92) · Protezione avanzata (cos'è, perché la frase va conservata) · **Rivedi il benvenuto** · **Rivedi i suggerimenti**.

### 6.7 Incastro con S-89, S-92, S-83

- **S-89 (accesso):** il benvenuto S-91 viene **prima** della schermata di accesso (valore prima di chiedere l'account, come Duolingo). La
  schermata di accesso non ha suggerimenti. Su Android, dove l'accesso è in Impostazioni, il benvenuto porta direttamente al P1.
- **S-92 (prova/paywall):** P1 viene **dopo** il benvenuto (su Android S-92 dice già «primo avvio dopo l'introduzione»). Regole: nessun
  suggerimento, giro o scheda Primi passi mentre P1 o P3 sono aperti e nella sessione in cui compaiono; il link «Guarda la demo» di P1 apre il
  giro (capitolo 1); **la demo e il giro restano usabili in sola lettura** (S-92 tiene la demo fuori dal blocco): da verificare in S-91x che una
  tappa del giro non apra mai il paywall. La voce «Prova e acquisto» della Guida riusa i testi di P1/P3.
- **S-83 (notifiche banca):** la guida passo passo è già progettata in S-83 §10.5: S-91 aggiunge solo T12, la voce della Guida e la riga in W2,
  **accesi solo quando S-83 è rilasciato** (interruttore nel catalogo).

## 7. Parte tecnica

### 7.1 Zone e regole
- File nuovi in `MoneyTracker/Guide/` (iOS) e `ui/guide/` (Android, `03_CODICE/bucktrail-android/`). Modifiche minime nelle viste che ospitano
  suggerimenti, stati vuoti e scheda Primi passi (`Views/…`). **Non si toccano** `Models/`, `Persistence/`, `Domain/`, `Sync/`, `Auth/`,
  `Intents/`, `Export/`, `Formatting/`, notifiche, ricorrenze, test esistenti.
- Lo stato della guida (benvenuto visto, capitoli fatti, Primi passi chiusa, contatori) sta in **UserDefaults/`@AppStorage`** (iOS) e
  **Preferences DataStore** (Android), **non** in SwiftData né in sync: ogni dispositivo ha la sua guida (D6).
- Serve l'autorizzazione di Matteo (come in S-89) per `MoneyTrackerApp.swift`: una riga `Tips.configure` nell'`init` e l'ordine della radice
  benvenuto → accesso → P1 → app (D8).
- Mai `preferredColorScheme`; velo e bolle con colori adattivi di `Theme.swift`.
- **I test UI esistenti non devono vedere la guida.** Tutti passano `--uitesting`: con quell'argomento benvenuto, giro, suggerimenti e Primi passi
  sono **spenti** (TipKit con `Tips.hideAllTipsForTesting()`), a meno che il test passi anche `-S91Guide YES`. Così nessun test esistente va modificato.
  Stesso schema su Android (argomento della strumentazione).

### 7.2 iOS (minimo 26.5, verificato)
- **Suggerimenti T01–T12: TipKit.** Un `struct` per suggerimento con `id` dal catalogo, `#Rule` su `@Parameter` (es. `movimentiSalvati >= 5`) e
  `Tips.Event` (es. `homeAperta.donations.count >= 3`), `options { MaxDisplayCount(2) }`, `invalidate(reason: .actionPerformed)` quando l'utente
  usa la funzione. `Tips.configure([.displayFrequency(.hourly), .datastoreLocation(.applicationDefault)])` all'avvio. **Senza CloudKit.**
- **`TipView` inline** in tutti i punti; `.popoverTip` **no** su barra dei tab e barre degli strumenti (bug iOS 26 «ricompare cambiando tab»).
- Un parametro globale `GuideGate.isQuiet` (vero con fogli, paywall, benvenuto, giro, demo, `--uitesting`) entra in **ogni** regola: così nessun
  suggerimento si sovrappone a P1/P3.
- **«Rivedi i suggerimenti»**: `await tip.resetEligibility()` su tutti i tip del catalogo (iOS 26+), senza riavvio.
- **Benvenuto**: `TabView` a pagine con `.tabViewStyle(.page)`, testo che va a capo, illustrazioni da Assets (versione chiara e scura).
- **Giro guidato**: componente su misura `SpotlightHost` + `.spotlightAnchor(id)` (`anchorPreference` → `overlayPreferenceValue`, velo con
  buco a riempimento pari-dispari). Un `SpotlightHost` **per ogni presentazione** (radice e foglio del form), perché gli anchor non attraversano
  gli sheet. Se la zona è fuori schermo: scroll automatico (`ScrollViewReader`) prima di illuminarla. Bolla che si sposta sopra/sotto e diventa
  a tutta larghezza in taglie AX.
- **Accessibilità del giro**: `.accessibilityAddTraits(.isModal)` sul velo; `@AccessibilityFocusState` sulla bolla; annuncio «Passo 2 di 4»
  (`AccessibilityNotification.Announcement`); gesto a Z di VoiceOver (`.accessibilityAction(.escape)`) = Salta; con `accessibilityReduceMotion`
  solo dissolvenze; alla fine il focus torna all'elemento illuminato. Le tappe con gesto («scorri») hanno sempre anche «Avanti» per chi usa VoiceOver.

### 7.3 Catalogo condiviso dei suggerimenti
Un'unica tabella (§6.2–§6.5 di questo file è la sorgente) riprodotta in `Guide/GuideCatalog.swift` e `ui/guide/GuideCatalog.kt`, con gli stessi campi:

| Campo | Esempio |
|---|---|
| `id` | `t07_divisa` (uguale nelle due piattaforme) |
| `trigger` | `spese_salvate >= 5` · `evento: home_aperta >= 3` · `prima_visita: conti && conti >= 2` |
| `luogo` | `form.tipo` |
| `chiave testo` | iOS `guide.t07.title` / `guide.t07.body`; Android `guide_t07_title` / `guide_t07_body` (stesso testo, nomi adattati) |
| `max volte` | 2 |
| `sparisce quando` | `azione: spesa_divisa_salvata` |
| `piattaforma` | entrambe / solo iOS (T11 versione Siri) / solo Android |
| `acceso` | `true`; T12 e voce «Movimenti dalla banca» = `S83Feature.isEnabled` |

Un test (per piattaforma) controlla che ogni `id` del catalogo abbia le chiavi in tutte e 7 le lingue.

### 7.4 Android (minSdk 26)
- **Motore `GuideEngine`** su Preferences DataStore: chiavi `tip_<id>_shown`, `tip_<id>_done`, `last_tip_at`, `welcome_seen`, `chapter_<n>_done`;
  replica `MaxDisplayCount`, invalidazione, frequenza (1 all'ora) e silenzio con paywall/fogli/demo. Letto da ViewModel con
  `collectAsStateWithLifecycle`, una sola istanza DataStore.
- **Suggerimenti**: riquadro inline (stesso aspetto della `TipView` iOS) come scelta principale; `TooltipBox` + `RichTooltip` aperto con
  `tooltipState.show()` dove serve un fumetto. TalkBack da provare su dispositivo.
- **Giro**: componente proprio gemello di iOS (`Modifier.spotlightAnchor(id)` + `onGloballyPositioned`, velo disegnato con `Path` e
  `PathFillType.EvenOdd`), `semantics { paneTitle; liveRegion }`, `FocusRequester`, pulsante «Salta» con descrizione, animazioni spente se la
  scala animazioni di sistema è 0. Niente librerie esterne (nessuna dichiara il supporto TalkBack).
- Aggiornare `android-parita.md` con le eventuali differenze (es. T11 parla di tile e widget).

### 7.5 Demo
- Il giro **accende** la demo (`demoModeEnabled`) se spenta e alla fine offre «Torna ai tuoi dati», che la rispegne solo se l'aveva accesa il giro.
- Le tappe dipendono da dati demo precisi (almeno un pianificato scaduto per 1.2, una spesa divisa aperta per 3.2–3.3, abitudini per 2.4): l'impresa
  verifica che il generatore demo li produca; **se mancano non si tocca il generatore** (zona da autorizzare) ma si segnala in CONSEGNA.
- In demo i suggerimenti T01–T12 sono spenti.

### 7.6 Test, screenshot, lingue
- **Unit**: regole del `GuideEngine` Android (contatori, invalidazione, frequenza, silenzio con paywall); logica di `GuideState` iOS; test
  chiavi in 7 lingue.
- **UI iOS** (con `.cantiere/strumenti/test-ui-ios.sh`, simulatore «iPhone 18 Pro B»): benvenuto → Salta; benvenuto completo; capitolo 1 completo
  con swipe vero; Salta a metà capitolo; «Rivedi il benvenuto»; «Rivedi i suggerimenti»; nessun suggerimento con paywall aperto;
  `-com.apple.TipKit.ShowTips t03_conferma` per vedere un suggerimento preciso.
- **Screenshot**: benvenuto (4), una tappa per capitolo (4), 3 suggerimenti, Primi passi, Guida → **7 lingue × chiaro/scuro**, più giro di
  controllo **tedesco + giapponese + AX5** su iOS e Android. Gli screenshot per i social non devono avere la scritta demo (memoria di Matteo).
- **Pseudo-lingua** a doppia lunghezza (Xcode) e pseudolocale `en-XA` (Android) per scovare testi tagliati.

## 8. Task (opzione B; ramo `feature-guida` da `main` **dopo** la riunione di S-89 e S-92)

Regole per tutti: un commit per task; iOS intera `MoneyTrackerTests` verde e UI test con `test-ui-ios.sh`; Android
`assembleDebug lintDebug testDebugUnitTest`; **nessun test esistente modificato**; zone del §7.1. Worktree separati per iOS e Android.

| Task | Cosa | File principali | Fatto quando | A chi | Ore | Dopo |
|---|---|---|---|---|---|---|
| **S-91z** | Approvare opzione, argomenti e decisioni D1–D10 (§9) | — | risposte in DECISIONI | **Matteo** `[?]` | 0,3 | — |
| S-91w | Verificare nel codice i confronti di Statistiche (S-72e) e scrivere la correzione per il documento master v3.32 (import e spese divise su main) | nota in CONSEGNA | discrepanze chiarite | operaio (Sonnet) | 0,5 | — |
| S-91a | Screenshot di base dalla demo per Claude Design: Home, form, Movimenti, Conti, «E se…?», Pianifica, Abitudini, spesa divisa; iOS + Android, chiaro/scuro, italiano, senza scritta demo | `.cantiere/tmp/s91/screenshot/` | ~32 immagini nominate | Antigravity | 1,5 | S-91z |
| S-91b | Grafica: 4 illustrazioni del benvenuto, stile velo + buco + bolla + «Passo n di N», riquadro suggerimento, scheda Primi passi, pagina Guida, stati vuoti; chiaro/scuro; variante AX | `.cantiere/tmp/s91/design/` | mockup pronti | **Claude Design** (lo apre Matteo, prompt del capocantiere) | 3 | S-91a |
| S-91c | Scegliere/approvare la grafica | APPROVAZIONI | ✅ | **Matteo** `[?]` | 0,3 | S-91b |
| S-91d | Rifinire i testi italiani del §6 (limiti 40/120) | `.cantiere/tmp/s91/testi-it.md` | ✅ Matteo in APPROVAZIONI | redattore (Sonnet) + **Matteo** | 1,3 | S-91z |
| S-91e | iOS motore: `GuideCatalog`, `GuideState`, `GuideGate`, `Tips.configure`, spegnimento con `--uitesting`, pagina Guida in Impostazioni, «Rivedi…» | `MoneyTracker/Guide/*`, `SettingsView` (una voce), `MoneyTrackerApp.swift` (1 riga) | unit test verdi | Antigravity | 5 | S-91z |
| S-91f | iOS benvenuto 4 schermate + ordine radice benvenuto → accesso S-89 → P1 S-92 | `Guide/WelcomeView.swift`, `MoneyTrackerApp.swift` (radice) | UI test benvenuto | Antigravity | 5 | S-91e, S-91c, S-89, S-92 |
| S-91g | iOS giro guidato: `SpotlightHost`, anchor, 4 capitoli, accessibilità §7.2, avvio da Primi passi/P1/Guida | `Guide/Spotlight*.swift`, `Guide/TourChapters.swift`, anchor nelle viste | UI test capitolo 1 + Salta; prova VoiceOver | Antigravity | 10 | S-91e, S-91c |
| S-91h | iOS 12 suggerimenti TipKit inline, 6 stati vuoti, scheda Primi passi | `Guide/Tips.swift`, viste ospiti | UI test «nessun tip con paywall» | Antigravity (riserva Copilot) | 7 | S-91e, S-91c |
| S-91i | Android motore `GuideEngine` (DataStore) + catalogo + Guida in Impostazioni | `ui/guide/*` | unit test motore verdi | Antigravity | 6 | S-91z |
| S-91j | Android benvenuto 4 schermate + ordine con P1 S-92 | `ui/guide/WelcomeScreen.kt`, navigazione | screenshot = iOS | Antigravity | 5 | S-91i, S-91c, S-92 |
| S-91k | Android giro guidato (componente proprio) + TalkBack | `ui/guide/Spotlight*.kt` | prova TalkBack; `android-parita.md` | Antigravity | 10 | S-91i, S-91c |
| S-91l | Android suggerimenti, stati vuoti, Primi passi | `ui/guide/*`, schermate ospiti | test di UI | Antigravity (riserva Copilot) | 7 | S-91i, S-91c |
| S-91n | Testi 7 lingue + test presenza chiavi + giro tedesco/giapponese AX5 | `*.lproj`, `values-*/strings.xml` | test chiavi verdi | redattore (Sonnet) | 3 | S-91d, S-91h, S-91l |
| S-91m | Test UI completi + screenshot 7 lingue × chiaro/scuro (§7.6) | `MoneyTrackerUITests/` (file nuovi), `.cantiere/tmp/s91/finali/` | tutti verdi | Antigravity | 4 | S-91n, S-91g, S-91k |
| S-91x | Collaudo: diff, accessibilità, sovrapposizione con paywall, demo in sola lettura, `stress-test`, Commissione Suprema 10/10 (chiedere a Matteo chi riesegue i test) | — | 10/10 | collaudatore (Sonnet) | 3 | S-91m |
| S-91t | Prova reale di Matteo su iPhone e Android: primo avvio pulito, giro, 3 suggerimenti | — | ok di Matteo | **Matteo** + capocantiere | 0,5 | S-91x |
| **Totale** | | | | | **≈ 68 h imprese** + 3 h Claude Design + ~3 h Matteo | |

**Ordine e parallelismo:** S-91z → (S-91w, S-91a, S-91d, S-91e, S-91i in parallelo) → S-91b → S-91c → (iOS S-91f/g/h) ∥ (Android S-91j/k/l) →
S-91n → S-91m → S-91x → S-91t → riunione su `main` con l'ok di Matteo. Il lavoro su S-91e/S-91i può partire prima di S-89/S-92; il benvenuto
(S-91f/S-91j) va agganciato solo quando le schermate di accesso e P1 esistono su `main`. Nel PIANO: S-83 → **S-91** → S-90 (stress test totale per ultimo).

**Rischi:** (R1) bug TipKit iOS 26 → solo inline, provati; (R2) riflettore + VoiceOver/TalkBack, la parte più delicata → «Avanti» sempre presente,
tappe senza informazioni indispensabili; (R3) dati demo che non coprono tutte le tappe → segnalazione, non modifica del generatore; (R4) testi lunghi
in tedesco/giapponese → limiti 40/120 e prova AX5; (R5) S-89/S-92 in ritardo → il benvenuto aspetta, il resto si può unire prima con il benvenuto
spento.

## 9. Decisioni da approvare da Matteo (S-91z)

| # | Domanda | Opzioni | Consiglio |
|---|---|---|---|
| **D1** | Quale opzione? | A panoramica 7 schermate + 16 suggerimenti · **B benvenuto 4 + giro a capitoli in demo + 12 suggerimenti** · C solo man mano | **B**: tiene la tua idea, dosata come dicono i dati |
| **D2** | Dove sta il benvenuto? | **a) prima dell'accesso** (prima il valore, poi l'account) · b) dopo il paywall, in Home | **a** |
| **D3** | Quante schermate di benvenuto? | **4** · 5 · 6–7 | **4** (sotto la soglia di 5) |
| **D4** | Argomenti del giro (§6.2) | approvare i 4 capitoli / togliere o aggiungere tappe (max 4 per capitolo) | approvare così |
| **D5** | Suggerimenti man mano (§6.3) | approvare i 12 / togliere o aggiungere | approvare così; T12 solo con S-83 |
| **D6** | Guida sincronizzata tra dispositivi? | **a) no, ogni telefono la sua** · b) sì (più lavoro, tocca la sync) | **a** |
| **D7** | Swipe dei Conti al contrario rispetto ai Movimenti | **a) lasciarli e spiegarli** · b) uniformarli (task a parte, cambia un'abitudine) | **a** per ora |
| **D8** | Autorizzi `MoneyTrackerApp.swift` (1 riga + ordine radice) e le viste ospiti? | sì · no | **sì** (come per S-89) |
| **D9** | Android uguale a iPhone? | **sì, parità** · solo iPhone al lancio | **sì** |
| **D10** | Il giro c'è anche nei social? | sì, video del giro senza scritta demo · no | decidi dopo la grafica (S-91c) |

## 10. Fonti

**Indipendenti / Apple / Google**
- NN/g, Examples of Tutorials in Apps (2023) — https://www.nngroup.com/articles/onboarding-tutorials/
- NN/g, Mobile Tutorials (2020) — https://www.nngroup.com/articles/mobile-tutorials/
- NN/g, Instructional Overlays and Coach Marks (2014, vecchio) — https://www.nngroup.com/articles/mobile-instructional-overlay/
- NN/g, Empty State Interface Design — https://nngroup.com/articles/empty-state-interface-design
- Apple HIG, Onboarding — https://developer.apple.com/design/human-interface-guidelines/onboarding
- Apple WWDC24 «Customize feature discovery with TipKit» — https://developer.apple.com/videos/play/wwdc2024/10070/
- Apple doc `resetEligibility()` — https://developer.apple.com/documentation/tipkit/tip/reseteligibility().md · `TipGroup` — https://developer.apple.com/documentation/tipkit/tipgroup.md
- Forum Apple sui bug TipKit — https://developer.apple.com/forums/thread/770699 · https://developer.apple.com/forums/thread/805796 · https://developer.apple.com/forums/tags/tipkit
- Android Developers, Tooltip — https://developer.android.com/develop/ui/compose/components/tooltip · DataStore — https://developer.android.com/topic/libraries/architecture/datastore
- W3C, Text size in translation — https://www.w3.org/International/articles/article-text-size/index.en · WCAG 2.4.11 — https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured

**Fornitori di strumenti di onboarding (dati propri, correlazioni)**
- Produktly, SaaS Onboarding Benchmarks 2026 — https://produktly.com/research/saas-onboarding-benchmarks-2026
- Chameleon, Benchmark Report 2025 — https://www.chameleon.io/benchmark-report · 2024 — https://www.chameleon.io/benchmark-report-24
- Adapty, State of Onboarding 2026 — https://adapty.io/state-of-onboarding/report/
- Userpilot, Checklist benchmark — https://userpilot.com/blog/?p=197841
- Intercom, product tours — https://www.intercom.com/help/en/articles/3027087-see-how-your-product-tours-are-performing
- Lazyweb, empty home screen — https://experiments.lazyweb.com/research/what-brand-new-users-see-on-empty-home-screen.md
- Vevo/Apptimize (vecchio) — https://www.mobileworldlive.com/apps/focus-apps/apptimize-onboarding-tutorials-value-ab-testing/
- Eyecon, Google Play — https://play.google.com/console/about/eyecon-casestudy/

**Esempi di app**
- YNAB — https://www.ynab.com/whats-new/set-up-ynab-at-your-own-pace · https://www.ynab.com/whats-new/first-impressions-reimagined · https://ynabstatus.com/incidents/pk5v2cjykf5v
- Copilot Money — https://help.copilot.money/en/articles/11157550-quick-start-guide
- Splitwise (critica) — https://www.aubergine.co/insights/the-art-of-spending-helping-splitwise-split-right
- Things 3 — https://culturedcode.com/things/support/articles/2803553
- Todoist — https://www.todoist.com/help/todoist/get-started/get-started-with-todoist-OgNNJR
- Linear (Candu, fonte di parte) — https://www.candu.ai/blog/linear-onboarding-teardown
- Duolingo — https://goodux.appcues.com/blog/duolingo-user-onboarding · https://taplytics.com/blog/duolingo-ab-test-onboarding
- Finly Money, dati di esempio — https://www.finlywealth.com/money/help/articles/try-sample-data

**Implementazione (community)**
- swift-ios-skills TipKit — https://tessl.io/registry/dpearson2699/swift-ios-skills/3.9.0/files/skills/tipkit/SKILL.md
- ephread/Instructions (deprecata) — https://github.com/ephread/Instructions/blob/main
- Canopas Intro Showcase — https://github.com/canopas/compose-intro-showcase · Reveal — https://github.com/svenjacobs/reveal
- Accessibilità tour: AudioEye — https://www.audioeye.com/courses/accessible-coding/chapter-10/ · eBay tourtip — https://opensource.ebay.com/evo-web/components/tourtip/accessibility

**Interne:** `docs/MoneyTracker.md` v3.32; `.cantiere/PIANO.md` (S-91, S-70, S-72, S-80); `.cantiere/progetto-s89-login.md`;
`.cantiere/progetto-s92-prova-acquisto.md` (P1, P3); `.cantiere/progetto-s83-notifiche-banca.md` (§10.5); `MoneyTracker.xcodeproj` (iOS 26.5);
`03_CODICE/bucktrail-android/app/build.gradle.kts` (minSdk 26); `MoneyTrackerUITests/` (argomento `--uitesting`).
