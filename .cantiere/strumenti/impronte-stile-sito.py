#!/usr/bin/env python3
"""Il sito lascia passare solo gli stili la cui impronta è scritta in _worker.js.
Dopo ogni modifica allo stile: `impronte-stile-sito.py --aggiorna`. Senza argomenti controlla e basta."""
import base64, hashlib, pathlib, re, sys

sito = pathlib.Path(__file__).resolve().parents[2] / "SOCIAL" / "landing"
worker = sito / "_worker.js"
servono, con_style_attr = {}, []
for pagina in sorted(sito.glob("*.html")):
    testo = pagina.read_text()
    for blocco in re.findall(r"<style[^>]*>(.*?)</style>", testo, re.S):
        impronta = "'sha256-" + base64.b64encode(hashlib.sha256(blocco.encode()).digest()).decode() + "'"
        servono.setdefault(impronta, []).append(pagina.name)
    if re.search(r"\sstyle=\"", testo):
        con_style_attr.append(pagina.name)

sorgente = worker.read_text()
riga = re.search(r"style-src 'self'((?: 'sha256-[^']+')*);", sorgente)
assert riga, "regola style-src non trovata in _worker.js"
mancano = [i for i in servono if i not in riga.group(1)]
if con_style_attr:
    print("ATTENZIONE: attributi style= (bloccati dal server) in", ", ".join(con_style_attr))
if "--aggiorna" in sys.argv:
    nuova = "style-src 'self' " + " ".join(sorted(servono)) + ";"
    worker.write_text(sorgente[: riga.start()] + nuova + sorgente[riga.end():])
    print("Impronte aggiornate:", len(servono))
    sys.exit(1 if con_style_attr else 0)
for impronta in mancano:
    print("BLOCCATO: lo stile di", ", ".join(servono[impronta]), "non è in _worker.js")
print("Tutto a posto" if not mancano and not con_style_attr else "Il sito si vedrebbe senza stile: usa --aggiorna")
sys.exit(1 if mancano or con_style_attr else 0)
