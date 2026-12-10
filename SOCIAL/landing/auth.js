/* Pagine di conferma account e reset password di Bucktrail (nessuna libreria, nessun tracciamento).
   Il link nella mail porta qui con ?token_hash=…&type=signup|recovery. */
(function () {
  "use strict";
  var SUPABASE = "https://zblpzufsikxhuzdtcucg.supabase.co";
  var KEY = document.currentScript.dataset.key;
  var CONTACT = "ciao@bucktrailapp.com";
  var it = (navigator.language || "en").toLowerCase().indexOf("it") === 0;
  var T = it ? {
    working: "Un attimo…", doneTitle: "Fatto", signupOk: "Il tuo account è confermato.", resetOk: "La tua password è stata cambiata.",
    back: "Ora puoi tornare all’app.", open: "Apri Bucktrail", errTitle: "Si è verificato un problema",
    errExpired: "Il link non è valido o è scaduto. Richiedine uno nuovo dall’app (Password dimenticata).", errGeneric: "Non siamo riusciti a completare l’operazione. Controlla la connessione e riprova.",
    errSame: "La nuova password deve essere diversa dalla precedente.", retry: "Riprova", problems: "Problemi? Scrivi a ",
    resetTitle: "Scegli la nuova password", resetSub: "Usa una password che non usi altrove.", np: "Nuova password", cp: "Ripeti la nuova password", confirm: "Conferma",
    mismatch: "Le due password non coincidono.", show: "Mostra", hide: "Nascondi",
    c: ["Almeno 8 caratteri", "Una lettera minuscola", "Una lettera maiuscola", "Un numero", "Un carattere speciale"]
  } : {
    working: "One moment…", doneTitle: "Done", signupOk: "Your account is confirmed.", resetOk: "Your password has been changed.",
    back: "You can now go back to the app.", open: "Open Bucktrail", errTitle: "Something went wrong",
    errExpired: "The link is invalid or has expired. Request a new one from the app (Forgot password).", errGeneric: "We couldn’t complete the request. Check your connection and try again.",
    errSame: "The new password must be different from the previous one.", retry: "Try again", problems: "Problems? Write to ",
    resetTitle: "Choose a new password", resetSub: "Use a password you don’t use anywhere else.", np: "New password", cp: "Repeat new password", confirm: "Confirm",
    mismatch: "The two passwords don’t match.", show: "Show", hide: "Hide",
    c: ["At least 8 characters", "A lowercase letter", "An uppercase letter", "A number", "A special character"]
  };
  document.documentElement.lang = it ? "it" : "en";
  var $ = function (id) { return document.getElementById(id); };
  var mode = document.body.dataset.mode; // "signup" | "reset"
  var qs = new URLSearchParams(location.search);
  var tokenHash = qs.get("token_hash");
  // il token non deve restare nella barra degli indirizzi né nella cronologia
  if (window.history && history.replaceState) history.replaceState(null, "", location.pathname);

  var BADGE_OK = '<svg class="badge ok" viewBox="0 0 100 100" aria-hidden="true"><circle class="fill" cx="50" cy="50" r="46"/><circle class="ring" cx="50" cy="50" r="46"/><path class="glyph" d="M30 52l14 14 27-30"/></svg>';
  var BADGE_ERR = '<svg class="badge err" viewBox="0 0 100 100" aria-hidden="true"><circle class="fill" cx="50" cy="50" r="46"/><circle class="ring" cx="50" cy="50" r="46"/><path class="glyph" d="M35 35l30 30M65 35L35 65"/></svg>';
  var EYE = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
  var EYE_OFF = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6.5 0 10 7 10 7a17 17 0 0 1-3.2 4.1M6.5 6.6C3.7 8.4 2 12 2 12s3.5 7 10 7a9.7 9.7 0 0 0 4-.9"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/></svg>';

  function contact() { return '<p class="help">' + T.problems + '<a href="mailto:' + CONTACT + '">' + CONTACT + '</a></p>'; }
  function show(html) { var s = $("state"); s.className = "state"; s.innerHTML = html; }
  function success(text) {
    show(BADGE_OK + "<h1>" + T.doneTitle + "</h1><p>" + text + "</p><p style='margin-top:6px'>" + T.back + "</p>" +
      '<a class="btn green" href="bucktrail://open">' + T.open + "</a>");
  }
  function failure(text, retry) {
    show(BADGE_ERR + "<h1>" + T.errTitle + "</h1><p>" + text + "</p>" +
      (retry ? '<button class="btn on" id="retry" type="button">' + T.retry + "</button>" : "") + contact());
    if (retry) $("retry").onclick = retry;
  }
  function working() { show('<div class="spin" role="status" aria-label="' + T.working + '"></div><p>' + T.working + "</p>"); }

  function api(path, method, body, token) {
    return fetch(SUPABASE + path, {
      method: method,
      headers: { "content-type": "application/json", apikey: KEY, authorization: "Bearer " + (token || KEY) },
      body: body ? JSON.stringify(body) : undefined
    }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (j) { return { ok: r.ok, status: r.status, json: j }; });
    });
  }
  function verify() {
    return api("/auth/v1/verify", "POST", { type: mode === "signup" ? "signup" : "recovery", token_hash: tokenHash });
  }

  function runSignup() {
    if (!tokenHash) return failure(T.errExpired);
    working();
    verify().then(function (r) { r.ok ? success(T.signupOk) : failure(T.errExpired); },
      function () { failure(T.errGeneric, runSignup); });
  }

  var accessToken = null;
  function runReset() {
    if (!tokenHash && !accessToken) return failure(T.errExpired);
    if (accessToken) return form();
    working();
    verify().then(function (r) {
      if (r.ok && r.json.access_token) { accessToken = r.json.access_token; form(); } else failure(T.errExpired);
    }, function () { failure(T.errGeneric, runReset); });
  }

  function checks(p) { return [p.length >= 8, /[a-z]/.test(p), /[A-Z]/.test(p), /[0-9]/.test(p), /[^A-Za-z0-9\s]/.test(p)]; }
  function pwField(id, label, autocomplete) {
    return '<label for="' + id + '">' + label + '</label><div class="field" id="f_' + id + '"><input id="' + id + '" type="password" autocomplete="' + autocomplete +
      '" autocapitalize="off" autocorrect="off" spellcheck="false"><button class="eye" type="button" data-for="' + id + '" aria-label="' + T.show + '">' + EYE + "</button></div>";
  }
  function form() {
    show("<h1>" + T.resetTitle + "</h1><p>" + T.resetSub + "</p><form id=\"form\" novalidate>" +
      pwField("np", T.np, "new-password") +
      '<ul class="crit" id="crit">' + T.c.map(function (x) { return "<li><i>✕</i>" + x + "</li>"; }).join("") + "</ul>" +
      pwField("cp", T.cp, "new-password") + '<div class="msg" id="msg" aria-live="polite"></div>' +
      '<button class="btn" id="go" type="submit" disabled>' + T.confirm + "</button></form>" + contact());
    var np = $("np"), cp = $("cp"), go = $("go");
    document.querySelectorAll(".eye").forEach(function (b) {
      b.onclick = function () {
        var i = $(b.dataset["for"]), reveal = i.type === "password";
        i.type = reveal ? "text" : "password"; b.innerHTML = reveal ? EYE_OFF : EYE; b.setAttribute("aria-label", reveal ? T.hide : T.show);
      };
    });
    function refresh() {
      var c = checks(np.value), all = c.every(Boolean), same = np.value === cp.value && cp.value.length > 0;
      document.querySelectorAll("#crit li").forEach(function (li, i) { li.className = c[i] ? "ok" : ""; li.firstChild.textContent = c[i] ? "✓" : "✕"; });
      var mism = cp.value.length > 0 && !same;
      $("f_cp").classList.toggle("bad", mism); $("msg").textContent = mism ? T.mismatch : "";
      var ready = all && same; go.disabled = !ready; go.className = "btn" + (ready ? " on" : "");
    }
    np.oninput = cp.oninput = refresh; refresh();
    $("form").onsubmit = function (e) {
      e.preventDefault(); if (go.disabled) return;
      var pw = np.value; working();
      var send = function () {
        api("/auth/v1/user", "PUT", { password: pw }, accessToken).then(function (r) {
          if (r.ok) { accessToken = null; return success(T.resetOk); }
          var code = String((r.json && (r.json.error_code || r.json.msg || r.json.message)) || "").toLowerCase();
          if (code.indexOf("same_password") >= 0 || code.indexOf("different from the old") >= 0) { form(); $("msg").textContent = T.errSame; }
          else if (r.status === 401 || r.status === 403) { accessToken = null; failure(T.errExpired); }
          else failure(T.errGeneric, send);
        }, function () { failure(T.errGeneric, send); });
      };
      send();
    };
  }

  document.title = "Bucktrail";
  mode === "signup" ? runSignup() : runReset();
})();
