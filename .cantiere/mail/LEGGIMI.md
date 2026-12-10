# Mail di Bucktrail (Supabase) — da incollare nella dashboard

Dove: Supabase → progetto Bucktrail → **Authentication → Emails → Templates**.

| Modello Supabase | Oggetto da scrivere | Corpo (incolla tutto il file) |
|---|---|---|
| **Confirm signup** | `Conferma il tuo account Bucktrail · Confirm your Bucktrail account` | `conferma-account.html` |
| **Reset Password** | `Scegli una nuova password · Choose a new password` | `reset-password.html` |

I pulsanti puntano a `bucktrailapp.com/account-confermato` e `bucktrailapp.com/reset-password` (pagine in `SOCIAL/landing`):
usano `{{ .TokenHash }}`, quindi funzionano uguale su iPhone e Android e **non dipendono** dall'impostazione «Redirect URLs».
In più: Authentication → URL Configuration → **Site URL** = `https://bucktrailapp.com` (così nessun link finisce più su `localhost`).
