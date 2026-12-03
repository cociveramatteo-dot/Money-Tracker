# CHECKPOINT — MoneyTracker (Bucktrail)
**Data:** 2026-12-03 18:19 · **Tag:** `checkpoint-2026-12-03-1819` · **Fatto da:** seconda impresa (Codex · GPT-6) · checkpoint locale

## Siamo qui
- **2.0 COCI** con la rifinitura S-83 è stata installata sopra Bucktrail sull’iPhone di Matteo. La release installata deriva da `4da4f06`. Esito sul dispositivo registrato in `4de49f6`.
- Ramo di lavoro `redesign-sentiero`. Nessun reparto aperto. `main` resta alla sua base precedente. Il lavoro e le guide sono salvati in Git.
- In **Impostazioni → Automazioni** ci sono Siri, Notifiche banca e Comando rapido. La schermata Siri si intitola «Automazioni Siri». I passi 5 e 6 della guida Tocco posteriore usano le ultime due immagini fornite da Matteo.

## Fatto dall’ultimo checkpoint
| Quando | Chi | Cosa |
|---|---|---|
| 17:31 | Codex | Automazioni, due modelli Comandi e guide illustrate (`03723af`) |
| 17:36 | Codex | Prima installazione personale sopra Bucktrail (`92f41ae`) |
| 18:09 | Codex | Titolo Siri, rimozione pulsante Comandi e sostituzione delle immagini 5–6 (`4da4f06`) |
| 18:14 | Codex | Rifinitura installata sopra Bucktrail con `installa-coci.sh` (`4de49f6`) |

## Stato di salute
| Controllo | Esito | Note |
|---|---|---|
| Build e installazione | 🟢 | Release `-D COCI` firmata, installazione confermata sullo stesso iPhone, schema dati invariato. |
| Collaudo mirato | 🟢 | 4 UI e 15 unit verdi sul primo giro. Dopo la rifinitura, percorso UI in italiano verde sulla revisione installata. Controlli statici Swift senza errori o avvisi. |
| Lingue e grafo | 🟢 | 22 chiavi complete nelle 7 lingue. Grafo aggiornato. |
| Guardiano e pagella | — | Disponibile la misura storica del sito (92/100), fuori dal perimetro del collaudo iOS. |
| Spazio e magazzino | 🟢 | Circa 34 GiB liberi al controllo. Area da smistare vuota. Nessuna fonte da aggiornare nel notebook. |
| Backup | 📦 | Copia ripristinabile prevista in `backup/moneytracker-checkpoint-2026-12-03-1819.bundle` nel magazzino Drive, con una cartella accanto per le catture di collaudo. |

## Aperto
- S-83 resta `[~]`. Importazione, tocco posteriore e prima notifica bancaria sono da provare sul telefono. Le anteprime d’importazione dei due modelli si sono aperte in Comandi sul simulatore.
- Il collaudo è circoscritto alle modifiche. Il giro in tedesco AX-XL ha prodotto catture chiare anche con il simulatore impostato sul tema scuro. I test UI storici che puntano al percorso precedente restano fuori dal giro mirato.

## Domani si riparte così
1. Aprire il cantiere e scrivere `riprendiamo`. Leggere questo checkpoint e aspettare le modifiche che indica Matteo.
2. Per un eventuale aggiornamento su iPhone, aspettare il suo via e usare `.cantiere/strumenti/installa-coci.sh` sopra Bucktrail. Se cambia lo schema dati, provare la migrazione e far esportare prima un backup a Matteo.
3. Tenere il lavoro in locale fino a un suo ok esplicito al push. Nessuno stress test totale finché non lo richiede.
