// Cloudflare Web Analytics (senza cookie) solo sul dominio pubblicato: in locale e nelle anteprime
// il beacon viene rifiutato dal server di Cloudflare (CORS) e riempie la console di errori.
if (/^(www\.)?bucktrailapp\.com$/.test(location.hostname)) {
  const s = document.createElement("script");
  s.defer = true;
  s.src = "https://static.cloudflareinsights.com/beacon.min.js";
  s.setAttribute("data-cf-beacon", '{"token": "b8ce62379243471fb3a4c0e7d0a676f3"}');
  document.head.appendChild(s);
}
