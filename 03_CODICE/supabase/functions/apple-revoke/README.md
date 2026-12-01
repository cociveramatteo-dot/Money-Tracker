# Edge Function `apple-revoke` (S-89f)

Revoca il token Sign in with Apple alla cancellazione dell'account iOS (Apple 5.1.1(v) + TN3194) senza conservare token Apple sul server.

- **Verify JWT:** ACCESO (usa chiave `anon` + JWT dell'utente; mai `service_role`).
- **Segreti in Supabase → Edge Functions → Secrets:** `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID` (`com.bucktrail.app`), `APPLE_PRIVATE_KEY` (contenuto `.p8`). Mai nel repo.
- **Deploy:** `supabase functions deploy apple-revoke --project-ref zblpzufsikxhuzdtcucg` (oppure incolla `handler.ts` + `index.ts` in Supabase Dashboard).
- **Test:** `deno test 03_CODICE/supabase/functions/apple-revoke/index.test.ts` (o `node --experimental-strip-types` su Node 22+).
