# Progetto S-82 — Archivio: movimenti «Da conservare», allegati sincronizzati, cartelle, scadenze (iOS + Android)

> Architetto (Claude Code · Opus), 2026-11-29. Idea di Matteo concordata col capocantiere. **Proposta: va approvata (S-82q) prima del codice.**
> **Per chi esegue:** file autosufficiente. Leggi §1–§5 e la sezione del tuo task. Non serve la chat.
> Decisione registrata in `.cantiere/DECISIONI.md` «2026-11-29 · Proposte S-71/S-81/S-82».
> È la più grande delle quattro funzioni e l'unica con **file sul cloud, costi variabili e dati sanitari** (GDPR art. 9): per questo è proposta
> in **due fasi rilasciabili** (A: archivio completo con allegati sul dispositivo; B: sincronizzazione dei file) — vedi Q1.

---

## 0. Indice
1. Obiettivo · 2. Decisioni · 3. Modello dati · 4. File: archiviazione locale e cloud · 5. E2E sui file · 6. Navigazione e UX ·
7. Export PDF+ZIP · 8. Scadenze e notifiche · 9. Sync · 10. Casi limite · 11. Impatti per modulo · 12. Sicurezza e GDPR ·
13. Costi Supabase · 14. Test · 15. Task · 16. Rischi · 17. Domande per Matteo

---

## 1. Obiettivo
Uno scontrino della farmacia, la fattura del frigorifero, la ricevuta del taxi di lavoro: oggi spariscono in mail, foto e cassetti.
Con l'Archivio:
- nel movimento un solo pallino **«Da conservare»**; se acceso, si allegano foto/PDF (anche più d'uno, anche dopo) e opzionalmente una cartella;
- una sezione **Archivio** con in alto «📥 Da smistare (n)» e le cartelle (predefinite + personali), dentro ogni cartella anno › mese con totale annuo;
- **export** per cartella o anno: riepilogo PDF + allegati in ZIP (CAF, commercialista, nota spese);
- **scadenza** facoltativa (garanzie) con avviso facoltativo un mese prima;
- graffetta nella riga, ricerca che trova i movimenti archiviati;
- allegati **sincronizzati tra dispositivi** e **cifrati con la Protezione avanzata** quando è attiva.

**Chi non lo usa:** vede solo il pallino nel modulo (una riga, Q2) e nient'altro. Nessuna sezione vuota, nessuna voce in tab bar, nessun
dato scritto, nessun traffico.

Fuori dalla v1: «Condividi → Bucktrail» (share extension, §15 fase C), riconoscimento testo/importo dallo scontrino (OCR), sottocartelle manuali,
cartelle condivise con altre persone, backup completo ZIP con allegati.

---

## 2. Decisioni

### 2.1 Vincolanti (di Matteo)
Pallino unico «Da conservare» · allegati Fotocamera/Foto/File, multipli e successivi · cartella facoltativa · «Da smistare» in alto · cartelle
come le categorie, predefinite 🩺 Detraibili · 🛡️ Garanzie · 💼 Lavoro/note spese · 🏠 Casa + personali (nome, icona, colore) · niente
sottocartelle, raggruppamento automatico anno › mese con totale annuo · export PDF + ZIP per cartella/anno · scadenza facoltativa (garanzie:
data spesa + 2 anni modificabile), avviso 1 mese prima accendibile in Impostazioni · graffetta e ricerca · **allegati sincronizzati** e cifrati
con la Protezione avanzata quando attiva · niente tab nuova se crea disordine · share extension solo come fase successiva.

### 2.2 Dell'architetto

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| R1 | **Nessun campo nuovo su `Transaction`.** Tre modelli nuovi: `ArchiveItem` (1:1 col movimento, `id` = `Transaction.id`), `ArchiveFolder`, `Attachment`. «Da conservare» = esiste un `ArchiveItem`. | Come S-80 A1 / S-81 V1: client vecchi ed E2E non perdono nulla; zero righe per chi non usa la funzione; due dispositivi che segnano lo stesso movimento scrivono la stessa riga. | Campi su `Transaction`. |
| R2 | **Cartelle predefinite virtuali:** non sono righe del database; hanno `id` fissi (UUID v5 di `bucktrail/archive-folder/<chiave>`), nome tradotto, icona e colore costanti; non si rinominano né si eliminano in v1 (come le categorie predefinite). Le cartelle personali sono righe sincronizzate. | Niente «semina» su più dispositivi (doppioni, cartelle cancellate che risorgono con la sync); i nomi cambiano con la lingua. | Righe predefinite create al primo avvio. |
| R3 | **Cartella mancante = «Da smistare».** Se `folderId` è nullo o punta a una cartella che non esiste più, il movimento è «da smistare». Eliminare una cartella **non scrive** sui movimenti. | Nessuna cancellazione a cascata, nessun conflitto di sync; regola derivata (come S-80 A4/A10). | Spostare in massa i movimenti alla cancellazione. |
| R4 | **Allegati immutabili.** Si aggiungono, si rinominano (solo il nome mostrato), si eliminano; mai si sostituisce il contenuto. | Nessun conflitto tra versioni dello stesso file; sync semplice (righe diverse per file diversi). | Modifica/annotazione dei file. |
| R5 | **Prima il file, poi la riga.** Un `Attachment` si sincronizza solo dopo che il suo file è stato caricato con successo. | Un altro dispositivo non vede mai un allegato che punta a un file inesistente. | Riga e file insieme (stati a metà visibili). |
| R6 | **Formati ammessi: JPEG, PNG, HEIC (convertite in JPEG), PDF.** Tipo verificato dai primi byte, non dall'estensione. Foto ridotte a lato lungo 2.400 px, JPEG qualità 0,75, **metadati EXIF/GPS rimossi**. PDF non modificati. Limite 15 MB per file, 10 allegati per movimento. | Leggibilità degli scontrini, ~300–600 KB per foto, nessuna posizione GPS sul cloud; CAF e commercialisti aprono JPEG e PDF. | HEIC (non universale per CAF/Windows); nessun limite. |
| R7 | **«Fotocamera» = scanner documenti** (iOS VisionKit `VNDocumentCameraViewController`: ritaglio automatico, più pagine → un PDF; Android ML Kit Document Scanner: niente permesso fotocamera). | Gli scontrini escono dritti e leggibili; più pagine in un file solo. | Foto semplice (storta, ombre). |
| R8 | **Anteprime piccole sincronizzate** (JPEG 320 px, ~20 KB, cifrate in E2E) + **file intero scaricato solo all'apertura** (download pigro) e tenuto in una cache locale con limite (predefinito 1 GB, «Libera spazio» in Impostazioni). I file creati sul dispositivo non si cancellano dalla cache finché non sono caricati. | Liste veloci e poco traffico (egress) anche con centinaia di allegati. | Scaricare tutto su ogni dispositivo. |
| R9 | **Percorso sul cloud senza nomi:** bucket privato `attachments`, oggetti `<user_id>/<attachment_id>` (file) e `<user_id>/<attachment_id>.t` (anteprima). Nome, tipo, movimento stanno nella riga `Attachment` (cifrata in E2E). | Il server non vede «referto_oncologico.pdf» nemmeno senza E2E. | Nomi originali nel percorso. |
| R10 | **Eliminazioni affidabili:** chi elimina un allegato mette il suo id in una **coda locale persistente** di oggetti da cancellare sul cloud; la coda si svuota appena c'è rete. In più, una **pulizia periodica** (al massimo una volta a settimana, dopo una sync completa riuscita e con Protezione sbloccata) elenca gli oggetti di `<user_id>/` e cancella quelli senza riga `Attachment` da più di 48 ore. | Nessun file «fantasma» a pagamento anche se un dispositivo resta spento. Le 48 ore proteggono i caricamenti in corso su altri dispositivi. | Solo cancellazione immediata (si perde offline). |
| R11 | **Togliere «Da conservare»** con allegati → conferma «Elimina anche i 3 allegati?» (sì = elimina; no = annulla). Eliminare il movimento → elimina `ArchiveItem` e allegati (coda R10), con l'avviso nel testo di conferma «e 3 allegati». | Allegati senza movimento non hanno senso nell'app; mai cancellare file senza dirlo. | Allegati che sopravvivono al movimento. |
| R12 | **Quota per utente** imposta dal server (funzione SQL usata dalla policy di inserimento): predefinita **250 MB** (Q4). Al raggiungimento: «Spazio dell'Archivio pieno: elimina allegati o esportali»; gli allegati restano sul dispositivo e non si caricano. | Il piano gratuito Supabase ha 1 GB in tutto (§13): senza quota pochi utenti lo esaurirebbero. | Nessuna quota; quota solo nell'app (aggirabile). |
| R13 | **Notifiche scadenze:** al massimo le 30 più vicine programmate (iOS ne tiene 64 in tutto per app); riprogrammate all'avvio e a ogni modifica. Identificatore `archive-<uuid>`. | Limite di sistema iOS; le notifiche esistenti (budget, ricorrenze, S-80) non devono sparire. | Una notifica per ogni garanzia. |
| R14 | **ZIP senza librerie:** iOS con `NSFileCoordinator` e opzione `.forUploading` su una cartella temporanea (produce uno ZIP di sistema); Android `java.util.zip`. | Nessuna dipendenza nuova da mantenere/verificare. | Librerie ZIP di terze parti. |

---

## 3. Modello dati

### 3.1 iOS — SwiftData (file nuovi in `MoneyTracker/Models/`, nessun modello esistente cambia)
```swift
@Model final class ArchiveItem {          // «Da conservare»
    var id: UUID                          // = Transaction.id (R1)
    var schemaVersion: Int                // 1
    var folderId: UUID?                   // nil o cartella inesistente = Da smistare (R3)
    var expiresAt: Date?                  // scadenza facoltativa (giorno di calendario)
    var remindBeforeExpiry: Bool          // avviso 1 mese prima per QUESTO movimento (default true se c'è una scadenza)
    var createdAt: Date
}
@Model final class ArchiveFolder {        // solo cartelle personali (R2)
    var id: UUID
    var name: String                      // max 40
    var icon: String                      // SF Symbol dall'elenco icone delle categorie
    var colorHex: String                  // dalla tavolozza Sentiero adattiva
    var sortOrder: Int
    var createdAt: Date
}
@Model final class Attachment {
    var id: UUID
    var transactionId: UUID
    var displayName: String               // nome mostrato, max 120, senza percorsi
    var contentType: String               // "image/jpeg" | "application/pdf"
    var byteSize: Int                     // dimensione del file in chiaro
    var sha256: String                    // del file in chiaro (integrità, dedup sullo stesso movimento)
    var pageCount: Int                    // PDF; 1 per immagini
    var isEncrypted: Bool                 // come è salvato l'oggetto sul cloud (E2E)
    var hasThumbnail: Bool
    var sortOrder: Int
    var createdAt: Date
}
```
Stato locale **non sincronizzato** (file JSON in `Application Support/archive/`, non SwiftData): coda caricamenti, coda cancellazioni (R10),
indice cache con ultima apertura. Cartelle predefinite: `enum ArchivePreset { deductible, warranty, work, home }` con `id` fisso, nome
localizzato, icona (`cross.case`, `shield`, `briefcase`, `house`) e colore costanti.

### 3.2 Android — Room
`ArchiveItemEntity` (`archive_items`), `ArchiveFolderEntity` (`archive_folders`), `AttachmentEntity` (`attachments`, indice su `transactionId`).
Versione Room +1, migrazione additiva. Code locali in DataStore/file interno.

### 3.3 Supabase (righe) e vault (E2E)
| Tabella | `kind` vault | Colonne |
|---|---|---|
| `mt_archive_items` | `archive_item` | id, user_id, schema_version, folder_id, expires_at, remind_before_expiry, created_at |
| `mt_archive_folders` | `archive_folder` | id, user_id, name, icon, color_hex, sort_order, created_at |
| `mt_attachments` | `attachment` | id, user_id, transaction_id, display_name, content_type, byte_size, sha256, page_count, is_encrypted, has_thumbnail, sort_order, created_at |

RLS identica alle altre `mt_*`, guardia `bt_e2e_active`, nessuna foreign key, `check` del `kind` del vault esteso.

### 3.4 Storage Supabase
- Bucket **privato** `attachments`, `file_size_limit` 16 MB, `allowed_mime_types` = `application/octet-stream` (tutto si carica come byte opachi:
  niente rendering lato server, niente tipo che riveli il contenuto in E2E).
- Policy su `storage.objects` (select/insert/delete; **niente update**: oggetti immutabili, `upsert: false`):
  `bucket_id = 'attachments' and (storage.foldername(name))[1] = (select auth.uid())::text`; l'insert aggiunge `and bt_attachment_quota_ok()`.
- `bt_attachment_quota_ok()` (security definer, `search_path` fisso): somma `metadata->>'size'` degli oggetti del chiamante < quota (tabella
  `bt_config` con `attachment_quota_bytes`, predefinito 262.144.000).
- Download sempre autenticato (`storage.from('attachments').download`), **mai URL pubblici**; URL firmati non usati.

---

## 4. File: dove stanno e come viaggiano
- **Sul dispositivo:** `Application Support/archive/files/<id>` e `…/thumbs/<id>.jpg`, protezione file `completeUntilFirstUserAuthentication`
  (serve per caricare in background), esclusi dal backup iCloud del telefono (`isExcludedFromBackup`) **solo dopo** il caricamento riuscito
  (prima sono l'unica copia). Android: memoria interna dell'app.
- **Aggiunta:** scelta (scanner/foto/file) → conversione R6 → anteprima → hash → file nella cartella locale → riga `Attachment` salvata in locale
  (visibile subito con «in caricamento») → coda caricamenti.
- **Caricamento** (iOS `URLSession` in background; Android WorkManager con vincolo rete): file (cifrato se E2E) → anteprima → solo allora la riga
  entra nella sync (R5). Errori: ritentativi con attesa crescente; quota piena → stato «non caricato» con spiegazione.
- **Altro dispositivo:** arriva la riga → mostra l'anteprima scaricata al bisogno (cache) → file intero al tocco, con indicatore; offline:
  «Disponibile quando torni online».
- **Apertura:** QuickLook (`QLPreviewController`) su file locale; Android `PdfRenderer`/visualizzatore immagini interno. Mai WebView.
- **Conflitti:** non esistono sul contenuto (R4). Due dispositivi aggiungono file diversi → due righe. Uno elimina mentre l'altro aggiunge → la
  sync a tre vie tiene l'aggiunta e applica l'eliminazione.

---

## 5. E2E sui file (Protezione avanzata)
- **Chiave per i file** derivata dalla chiave dati esistente (DEK del vault) con HKDF-SHA256, `info = "bucktrail/e2e/v1/attachment"`: la chiave
  dati non si usa mai direttamente sui file.
- **Formato oggetto cifrato:** `"BTF1"` (4 byte) ‖ nonce 12 byte ‖ AES-GCM(ciphertext ‖ tag 16 byte), con AAD
  `bucktrail/e2e/v1/file/<kind>/<attachment_id>/<user_id>` (`kind` = `file` | `thumb`). 15 MB in un colpo solo con CryptoKit/`javax.crypto` (memoria ~3×, accettabile).
- Riga `Attachment` → vault con `kind = attachment` come le altre righe; il server vede solo byte opachi e dimensioni.
- **Attivazione della Protezione** con allegati già sul cloud in chiaro: dopo la migrazione delle righe (procedura esistente invariata) parte una
  **fase allegati ripetibile**: per ogni allegato scarica → cifra → carica `<id>.e` → aggiorna la riga (`isEncrypted = true`, vault) → elimina
  l'oggetto in chiaro. Lo stato si ricava dal server (quale dei due oggetti esiste), quindi riprende da dove si era fermata (app chiusa, rete persa).
  Interfaccia: «Protezione attiva · cifratura allegati 34/120» finché non finisce; durante la fase nessun nuovo caricamento in chiaro.
- **Disattivazione:** stessa fase al contrario.
- Cambio frase/chiave di recupero: la DEK non cambia (si riavvolge soltanto), i file non vanno ricifrati.
- Verifica E2E (`E2EVerifier`): si estende con un controllo «nessun oggetto in chiaro se la Protezione è attiva» (prefisso `BTF1` sugli oggetti, a campione).

---

## 6. Navigazione e UX (stile «Sentiero», token `DS`, colori adattivi, mai `preferredColorScheme`, Dynamic Type fino ad AX-XL)

### 6.1 Dove sta l'Archivio (tab bar attuale: Home · Movimenti · Statistiche · Pianifica · Conti — piena, S-28)

**Opzione A — consigliata: ingresso da Movimenti + promemoria in Home solo quando serve**
```
 Movimenti                         🔍  🗄️      ← icona «Archivio» compare solo dopo il primo «Da conservare»
 [Tutti] [Fisse] [Ricorrenti] …
 …
 Home (solo se ci sono movimenti da smistare, stesso stile della card «Da confermare» S-73f)
 ┌──────────────────────────────────────────┐
 │ 📥 Da smistare · 3                     › │
 └──────────────────────────────────────────┘
```
Tocco → schermata Archivio (push). Per chi non usa la funzione: invisibile.

**Opzione B — segmento in Pianifica** (Budget · Obiettivi · Archivio): sempre visibile anche a chi non lo usa; «pianificare» ≠ «conservare». Scartata.
**Opzione C — sezione in fondo a Conti** («I tuoi soldi e i tuoi documenti»): poco intuitiva per chi cerca uno scontrino. Scartata.
**Opzione D — sesta tab:** tab bar già affollata con testo grande (S-28). Scartata.

### 6.2 Schermata Archivio
```
 ‹ Movimenti        Archivio                    ⋯  (Esporta · Nuova cartella · Scarica tutto offline)
 ┌──────────────────────────────────────────┐
 │ 📥 Da smistare                        3 › │   ← nascosto se 0
 └──────────────────────────────────────────┘
 ⏳ In scadenza   Frigorifero · scade tra 2 mesi ›   ← nascosto se nessuna scadenza entro 3 mesi
 Cartelle
  🩺 Detraibili       12 · 2026: 438,20 €     ›
  🛡️ Garanzie          4                        ›
  💼 Lavoro/note spese 7 · 2026: 215,00 €     ›
  🏠 Casa              0                        ›   ← predefinite vuote in fondo, in grigio
  🎓 Università (personale)                     ›
 [+ Nuova cartella]
```
- **Cartella:** elenco raggruppato **Anno › Mese** (intestazioni appiccicose), totale annuo nell'intestazione dell'anno; righe = righe di
  Movimenti (stesso componente) con graffetta e numero allegati; tocco → dettaglio movimento con la sezione allegati; menu ⋯ «Esporta questa
  cartella», «Rinomina/Icona/Colore», «Elimina cartella» (i movimenti tornano in Da smistare, R3).
- **Da smistare:** stesse righe; scorrimento a sinistra **«Sposta in…»** (foglio con le cartelle) e a destra **«Non conservare»**; selezione
  multipla «Sposta in…» per smistare in blocco.
- **Totali:** somma di `Transaction.amount` (uscite positive, entrate mostrate a parte se presenti). Con S-80, per le spese divise si usa la quota
  dell'utente (`SplitIndex.statsAmount`, se S-80 è già unito) — è ciò che si porta in detrazione.

### 6.3 Modulo movimento (`AddTransactionView`, Android `AddTransactionForm`)
In fondo al modulo, dopo Note, **una riga sola**:
```
 ○ Da conservare                                  ← spento: nient'altro
 ● Da conservare                                  ← acceso: si apre sotto
   📎 [+ Aggiungi]  [🧾 anteprima] [📄 fattura.pdf]   (Fotocamera · Foto · File)
   Cartella    Da smistare ▾
   Scadenza    + Aggiungi scadenza                ← per «Garanzie» proposta subito: data spesa + 2 anni
```
- Il pallino è un `Toggle` accessibile («Da conservare, disattivato»), forma cerchio come Promemoria.
- Allegati aggiunti a un movimento non ancora salvato restano in una cartella temporanea e si spostano al salvataggio; «Annulla» li cancella.
- Scadenza: data + interruttore «Avvisami un mese prima» (visibile solo se gli avvisi sono accesi in Impostazioni); testo relativo «scade tra 14 mesi» / «scaduta».
- Scorciatoie fuori dal modulo: scorrimento/menu contestuale della riga «Conserva» / «Aggiungi allegato» (segna e apre la scelta del file senza aprire il modulo).

### 6.4 Righe e ricerca
- Graffetta `paperclip` piccola accanto al nome solo se ci sono allegati; se segnato senza allegati nessun simbolo (lo trovi in Archivio).
- Ricerca di Movimenti: oltre a nome e note trova i **nomi degli allegati** e il **nome della cartella** («detraibili» → tutti i detraibili).

### 6.5 Impostazioni › Archivio (sezione visibile solo se l'Archivio è stato usato almeno una volta, tranne la prima riga)
- «Mostra "Da conservare" nel modulo» (sì) — per chi non lo vuole proprio (Q2).
- «Avvisi scadenze» (spento di serie, Q5) · «Spazio usato: 84 MB di 250 MB» · «Libera spazio sul telefono (i file restano sul cloud)».

### 6.6 Accessibilità e dark mode
Anteprime con etichetta = nome file; pulsanti 44 pt; AX-XL: la striscia allegati va a capo in griglia; anteprime con bordo adattivo
(gli scontrini bianchi su sfondo scuro hanno un bordo `DS` per non «bucare» lo schermo).

---

## 7. Export per cartella o per anno
- Ingresso: menu ⋯ della cartella, menu ⋯ dell'Archivio («Esporta…» → cartella: tutte/una; anno: tutti/uno).
- **Contenuto:** `Bucktrail-Detraibili-2026.zip` con `riepilogo.pdf` (titolo, periodo, tabella data · descrizione · conto · importo · n. allegati,
  totali per mese e anno, nota «documento di riepilogo, non fiscale») e cartella `allegati/` con nomi
  `2026-03-14_farmacia-centrale_12,50€_1.pdf` (nomi ripuliti, max 80 caratteri, numerati).
- Allegati non ancora scaricati → download prima della creazione con avanzamento e Annulla; offline con file mancanti → «Mancano 4 allegati:
  esporta senza / riprova online».
- PDF generato con il motore esistente (`Export/PDFReportGenerator.swift` → si aggiunge un generatore fratello `ArchiveReportGenerator.swift`
  per non toccare quello esistente; Android `domain/PdfReport.kt` idem).
- File temporanei in `tmp/` con protezione file, cancellati alla chiusura del foglio di condivisione. Oltre 300 MB: avviso e proposta di esportare per anno.
- «Oscura importi» non si applica all'export (azione esplicita), come S-80 §6.7.

---

## 8. Scadenze e notifiche
- `expiresAt` facoltativo su `ArchiveItem`. Default proposto solo nella cartella Garanzie: data spesa + 2 anni (garanzia legale UE per i consumatori).
- Avviso: alle 10:00 di 30 giorni prima, testo «La garanzia di "Frigorifero" scade il 14/03/2027» (senza importo; con «oscura importi» nessun
  dato economico comunque). Programmazione R13. Interruttore globale in Impostazioni (Q5) + interruttore per movimento.
- Scaduti: in cartella mostrati con etichetta «scaduta» grigia; nessuna cancellazione automatica.

---

## 9. Sync
- Righe: tre tabelle nuove, stesso protocollo (merge a tre vie S-51d, upsert completo, pull = istantanea, cancellazione = riga assente, baseline con
  chiavi nuove), ordine dopo `transactions`; tolleranza tabella assente (come S-80 A15); `Attachment` solo dopo il caricamento del file (R5).
- File: canale separato (§4), con code persistenti. Il pulsante «Sincronizza» non aspetta i file (non deve diventare lento).
- Cancellazione account: **prima** l'app elimina tutti gli oggetti di `<user_id>/` via API Storage (a blocchi di 1.000), **poi** chiama
  `delete_own_account` (che cancella righe e vault). Le tabelle di Storage non si possono svuotare con SQL diretto: come rete di sicurezza una
  **Edge Function «spazzino»** settimanale (chiave di servizio, solo lato server) elimina le cartelle di utenti che non esistono più (Q7).
- `clearLocalStore` (logout/cambio utente): elimina righe, file locali, cache e code.

---

## 10. Casi limite

| # | Caso | Comportamento |
|---|---|---|
| 1 | Segno «Da conservare» senza allegati e senza cartella | Va in Da smistare. |
| 2 | Allegato aggiunto offline | Visibile subito («in caricamento»), caricato al ritorno della rete (R5). |
| 3 | Apro su un altro dispositivo un allegato non scaricato, offline | Anteprima se in cache, altrimenti segnaposto «Disponibile online». |
| 4 | Elimino un allegato offline | Sparisce subito; oggetto cancellato dal cloud quando torna la rete (R10). |
| 5 | Elimino il movimento | Conferma con «e N allegati»; tutto eliminato (R11). |
| 6 | Movimento eliminato da un client vecchio o da un altro dispositivo | `ArchiveItem`/`Attachment` orfani ignorati e nascosti; la pulizia locale li elimina dopo una sync completa che conferma l'assenza del movimento; gli oggetti cloud li toglie la pulizia R10. |
| 7 | Movimento di una serie ricorrente | Ammesso (l'archivio non modifica il movimento); ma se l'editor delle serie ricrea l'occorrenza con un nuovo id, il collegamento si perde → orfano (caso 6). **Avviso nel modulo** sulle occorrenze: «Se modifichi la serie, gli allegati di questa occorrenza potrebbero staccarsi»; consigliato in v1 consentirlo solo su occorrenze già «fatte» (non vengono ricreate). |
| 8 | Trasferimento | «Da conservare» non disponibile (non è una spesa). |
| 9 | Spesa divisa (S-80) | Ammessa; totali dell'archivio con la quota dell'utente. |
| 10 | Spesa in valuta (S-81) | Ammessa; totali in valuta principale; nel PDF l'originale tra parentesi. |
| 11 | Quota piena | R12: messaggio, file restano locali, «Gestisci spazio». |
| 12 | File > 15 MB o tipo non ammesso (.docx, .zip, .html) | Rifiutato con motivo. |
| 13 | PDF protetto da password | Ammesso (si allega così com'è; anteprima generica). |
| 14 | Foto con GPS | EXIF rimossi (R6). |
| 15 | Stesso file allegato due volte allo stesso movimento | Riconosciuto da `sha256`: «Già allegato». |
| 16 | Due dispositivi segnano lo stesso movimento con cartelle diverse | Stessa riga (id = movimento): vince l'ultimo. |
| 17 | Cartella personale eliminata su A mentre B ci sposta un movimento | Movimento in Da smistare (R3). |
| 18 | Due cartelle personali con lo stesso nome | Ammesse con avviso. |
| 19 | Attivo la Protezione con 500 allegati in chiaro | Fase allegati ripetibile con avanzamento (§5). |
| 20 | Protezione bloccata (chiave non disponibile) | Allegati cifrati non apribili né caricabili; messaggio «Sblocca la Protezione avanzata». |
| 21 | Logout | Tutto locale eliminato; sul cloud resta. |
| 22 | Elimina account | §9: prima Storage, poi righe; spazzino come rete. |
| 23 | Telefono pieno | Cache con limite; «Libera spazio»; se manca spazio per un nuovo allegato → messaggio. |
| 24 | Upload interrotto a metà | Oggetto non creato o incompleto → ritentato; oggetti senza riga ripuliti dopo 48 h (R10). |
| 25 | Export con 0 movimenti | Voce disattivata. |
| 26 | Export enorme | Avviso > 300 MB, proposta per anno (§7). |
| 27 | Cambio lingua | Nomi delle predefinite cambiano; cartelle personali no. |
| 28 | Import S-71 | `archiveItems` e `archiveFolders` importati; **allegati no** (non sono nel JSON) con avviso. |
| 29 | Export JSON/CSV attuali | JSON v2: `archiveFolders`, `archiveItems`, `attachments` (solo metadati); CSV: colonne in coda «Conservato», «Cartella», «Allegati» (numero). |
| 30 | Modalità demo | 6 movimenti archiviati con scontrini finti disegnati dall'app (nessun file reale, niente caricamenti), per le schermate social. |
| 31 | Notifiche oltre il limite iOS | R13. |
| 32 | Movimento futuro (pianificato) segnato | Ammesso (es. preventivo); compare nell'anno/mese della sua data. |
| 33 | Totale annuo con entrate in cartella (es. rimborso nota spese) | Uscite e entrate mostrate separate: «Spese 215,00 € · Rimborsi 215,00 €». |

---

## 11. Impatti per modulo
> Zone delicate toccate (da autorizzare con S-82q): `Models/` (solo file nuovi), `Persistence/SchemaMigration.swift` (solo versione nuova),
> `Sync/` (tabelle nuove + canale file + fase E2E allegati in `E2EMigrator`), `Auth/SupabaseManager.deleteAccount` (svuotare Storage prima della RPC),
> `Export/` (generatore nuovo), notifiche (`Domain/NotificationManager.swift`: categoria nuova), `Info.plist` (permesso fotocamera: con VisionKit
> serve `NSCameraUsageDescription`). **Non si toccano** `Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, Intents.

| Modulo | iOS | Android |
|---|---|---|
| Logica pura | nuova cartella `MoneyTracker/Archive/`: `ArchiveIndex` (raggruppamenti, totali, Da smistare, scadenze), `ArchivePreset`, `AttachmentPolicy` (tipi, limiti, nomi export) | `domain/archive/*` |
| File | `Archive/AttachmentStore` (locale), `AttachmentUploader`, `AttachmentDownloader`, `AttachmentCrypto`, `ImageNormalizer` | `data/archive/*`, WorkManager |
| Modelli | 3 file `Models/`, schema nuovo | 3 entità, DAO, migrazione |
| UI | `Views/Archive/` (`ArchiveView`, `ArchiveFolderView`, `UnsortedView`, `FolderEditorSheet`, `AttachmentStrip`, `ExportArchiveSheet`), riga in `AddTransactionView`, icona in `TransactionsView`, card in `DashboardView`, sezione in `SettingsView` | `ui/screens/archive/*` + parità |
| Sync | `SyncService` (3 tabelle), `SyncRemote` (`SyncTable` +3), `E2EMigrator` (fase allegati), `E2EVerifier` | `SyncMapper`, `SyncEngine`, migratore |
| Export | `Export/ArchiveReportGenerator.swift`, `Export/ArchiveZipBuilder.swift` | `domain/ArchivePdf.kt`, `export/ArchiveZip.kt` |
| Notifiche | `NotificationManager` (scadenze) | `NotificationRules.kt` + scheduler |
| Demo | `DemoDataSeeder` | `DemoData.kt` |

---

## 12. Sicurezza e GDPR
- **OWASP:** tipo file dai primi byte; nomi ripuliti (niente `/`, `..`, caratteri di controllo); limiti dimensione e numero; nessun rendering web;
  download solo autenticato; RLS su righe e oggetti; policy senza update; funzione quota `security definer` con `search_path` fisso; mai nomi/file nei log.
- **Test RLS** sul server finto e su Supabase di prova: utente B non legge, non elenca, non cancella oggetti di A; non supera la quota.
- **GDPR art. 9 (dati sanitari):** con Protezione avanzata i file sono illeggibili per chiunque tranne l'utente. **Senza** Protezione i file sono
  sul cloud in chiaro (cifrati solo a riposo da Supabase): servono (a) informativa privacy aggiornata (redattore + Matteo), (b) DPA di Supabase
  accettato (Matteo, gratuito dal pannello), (c) al **primo allegato** con Protezione spenta un avviso una tantum: «Gli allegati vengono salvati
  sul tuo cloud Bucktrail. Per referti e documenti sanitari ti consigliamo la Protezione avanzata: nemmeno noi potremo leggerli. [Attiva] [Più tardi]».
  Vedi Q6 per l'alternativa più prudente.
- Export ZIP in chiaro: azione esplicita dell'utente, file temporanei cancellati.

---

## 13. Costi Supabase (da verificare su supabase.com/pricing al momento dell'avvio: le fonti terze sono discordi)
- **Piano gratuito (attuale):** 1 GB di file in tutto, 5 GB/mese di traffico in uscita, file max 50 MB. Con quota 250 MB/utente: pieno con ~4 utenti
  pesanti o ~40 utenti leggeri (25 MB = ~60 scontrini). Il traffico è contenuto da anteprime + download pigro.
- **Pro (25 $/mese):** 100 GB di file inclusi e 250 GB di traffico; oltre, ~0,021 $/GB/mese per i file e 0,09 $/GB di traffico (cifre 2025, da riverificare).
  Esempio: 1.000 utenti × 50 MB = 50 GB → dentro il Pro.
- **Conseguenza di prodotto:** «senza abbonamento» resta vero con una quota gratuita per utente; uno spazio maggiore potrebbe stare nel futuro
  abbonamento banca (S-60) — decisione di Matteo (Q4).
- Il server finto (`fake-supabase.py`) va esteso con gli endpoint Storage minimi (upload, download, list, remove, quota) per i test senza costi.

---

## 14. Test
- **Unitari** (`ArchiveIndexTests`, `AttachmentPolicyTests`, `AttachmentCryptoTests` con vettori condivisi iOS/Android `archive-vectors.json` e
  `attachment-crypto-vectors.json`: stesso file cifrato decifrabile sull'altra piattaforma), raggruppamento anno/mese/totali, R3 orfani, nomi export,
  tipi dai primi byte, EXIF rimossi (verifica sul JPEG prodotto), dedup `sha256`.
- **Code:** caricamento interrotto e ripreso, cancellazione offline, pulizia 48 h (oggetto senza riga cancellato, con riga mai).
- **Sync** con server finto: due dispositivi, aggiunta/eliminazione incrociata, R5 (riga mai prima del file), quota, RLS utente B, tabelle assenti.
- **E2E:** attivazione con 50 allegati e interruzione a metà → ripresa; disattivazione; nessun oggetto in chiaro a Protezione attiva.
- **Migrazione** schema con store popolato; golden: zero righe archivio → nessun numero dell'app cambia.
- **UI:** segna + allegato da File (fixture PDF) e da Foto (simulatore), Da smistare → Sposta in, cartella anno/mese, export ZIP (contenuto verificato),
  scadenza Garanzie, ricerca per nome allegato, AX-XL tedesco, chiaro/scuro, screenshot `.cantiere/tmp/s82/`.
- **Stress** (skill obbligatoria: file, rete, sync, costi): 1.000 allegati, 300 MB, rete intermittente, due simulatori + Android; liste fluide (anteprime con
  `CGImageSourceCreateThumbnailAtIndex`, mai immagini intere in lista).

---

## 15. Task (ramo `feature-archivio` da `main`, dopo S-81 unito)
Regole come S-80 (un commit per task, intero `MoneyTrackerTests` verde, Android `assembleDebug lintDebug testDebugUnitTest`, collaudo vero su sync/E2E).

**Fase A — Archivio completo, allegati solo sul dispositivo (rilasciabile da sola)**
| Task | Cosa | A chi | Ore |
|---|---|---|---|
| S-82q | Approvare il progetto, rispondere a Q1–Q8 | Matteo | 0,3 |
| S-82m | Mockup chiaro/scuro: riga «Da conservare» spenta/accesa, card Home, icona in Movimenti, Archivio, cartella anno/mese, Da smistare con scorrimento, editor cartella, export, scadenza | Antigravity | 4 |
| S-82a | iOS logica pura `Archive/` + vettori (§3, §6.2, §10) | Antigravity | 5 |
| S-82b | iOS modelli + schema + `clearLocalStore` + sync delle 3 tabelle righe (senza file) + SQL righe | Antigravity (SQL scritto dall'architetto) | 7 |
| S-82c | iOS file locali: scanner, foto, file, normalizzazione R6, QuickLook, cache | Antigravity | 7 |
| S-82d | iOS UI: modulo, Archivio, cartelle, Da smistare, righe, ricerca, impostazioni | Antigravity | 10 |
| S-82e | iOS export PDF + ZIP, scadenze e notifiche | Antigravity | 6 |
| S-82f | Android: logica, Room, sync righe, file locali (ML Kit), UI, export, notifiche (parità) + `android-parita.md` | Antigravity | 22 |
| S-82g | Testi 7 lingue + nomi predefinite + informativa privacy (bozza) | redattore | 2 |
| S-82s1 | Stress + collaudo + Commissione fase A | collaudatore | 3 |

**Fase B — Sincronizzazione dei file ed E2E sui file**
| Task | Cosa | A chi | Ore |
|---|---|---|---|
| S-82h | SQL Storage (bucket, policy, quota, `bt_config`) + Edge Function spazzino + server finto Storage | architetto (SQL/funzione) + Antigravity (server finto) | 4 |
| S-82h2 | Eseguire SQL, accettare DPA Supabase, pubblicare la funzione (istruzioni in PER-MATTEO) | Matteo | 0,5 |
| S-82i | iOS canale file: code, caricamento in background, download pigro, anteprime, pulizia R10, cancellazione account | Antigravity | 9 |
| S-82j | iOS E2E file: chiave HKDF, formato `BTF1`, fase allegati nel migratore, verificatore | Antigravity (modello più forte) | 8 |
| S-82k | Android canale file + E2E file (parità, vettori incrociati) | Antigravity | 14 |
| S-82s2 | Stress test file/rete/E2E + collaudo + Commissione | collaudatore (skill `stress-test`) | 4 |
| S-82r | Prova reale: scontrino su iPhone → visibile su Android; Protezione on/off con allegati; elimina account di prova | Matteo | 0,5 |

**Fase C — facoltativa, stima a parte:** «Condividi → Bucktrail» (share extension iOS con App Group già esistente `SharedStore`, Android intent
filter `ACTION_SEND`): sceglie movimento esistente o ne crea uno, allega il file. ≈ 14 h iOS + 5 h Android.

**Totali:** fase A ≈ 66 h impresa · fase B ≈ 39 h impresa · **≈ 105 h** + 1,3 h Matteo · fase C ≈ 19 h.

---

## 16. Rischi
- **R-a Costi/spazio** (piano gratuito 1 GB) → quota server, anteprime, download pigro, monitoraggio dello spazio nel pannello (Matteo).
- **R-b Dati sanitari in chiaro** senza Protezione → avviso, informativa, DPA; alternativa Q6.
- **R-c Complessità E2E sui file** (migrazione ripetibile) → fase B separata, vettori incrociati, collaudo vero obbligatorio.
- **R-d File fantasma** (pagati e invisibili) → coda + pulizia 48 h + spazzino.
- **R-e Ricorrenze che ricreano occorrenze** → caso 7.
- **R-f Disordine nel modulo** → una riga sola e interruttore per nasconderla (Q2).

---

## 17. Domande per Matteo (con raccomandazione)
- **Q1 Due fasi:** rilasciare prima l'Archivio con allegati sul solo dispositivo (fase A, ~66 h) e poi la sincronizzazione dei file (fase B, ~39 h)?
  **Consigliato sì**: hai la funzione prima, e la parte più rischiosa (file sul cloud, E2E, costi) arriva da sola con il suo collaudo. Le righe
  (segnati, cartelle, scadenze) si sincronizzano già nella fase A.
- **Q2 Il pallino nel modulo:** una riga «○ Da conservare» in fondo, sempre visibile (con interruttore in Impostazioni per nasconderla) — **consigliato**;
  oppure una graffetta piccola accanto a Note (zero righe in più, meno scopribile).
- **Q3 Dove sta l'Archivio:** **Opzione A consigliata** (icona in Movimenti che compare dopo il primo uso + card «Da smistare» in Home solo se ce ne sono). Alternative B/C/D in §6.1.
- **Q4 Spazio per utente:** 250 MB gratuiti (≈ 600 scontrini) — **consigliato**; più spazio in futuro dentro l'abbonamento banca? E per i costi: restiamo sul
  piano gratuito Supabase finché lo spazio totale resta sotto ~800 MB, poi Pro a 25 $/mese.
- **Q5 Avvisi scadenze:** interruttore globale **spento di serie** (come i promemoria di S-80), e quando aggiungi una scadenza l'app ti propone di accenderlo — **consigliato**.
- **Q6 Allegati senza Protezione avanzata:** (a) si sincronizzano lo stesso con avviso una tantum che consiglia la Protezione — **consigliato** (è la tua
  decisione «sincronizzati»); (b) più prudente: senza Protezione restano solo sul dispositivo, e si sincronizzano quando la attivi.
- **Q7 Spazzino lato server** (Edge Function settimanale che toglie i file di account eliminati): **consigliato sì** (5 minuti tuoi per pubblicarla, istruzioni pronte).
- **Q8 Occorrenze ricorrenti:** consentire «Da conservare» solo sulle occorrenze già fatte — **consigliato** (le future possono essere ricreate dall'editor delle serie).
