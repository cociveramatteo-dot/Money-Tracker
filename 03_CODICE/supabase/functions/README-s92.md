# S-92h · Supabase Store Entitlements & Edge Functions

1. **SQL (`03_CODICE/supabase/sql/s92-entitlements.sql`):** eseguire in SQL Editor (`mt_entitlements` + RLS select-own + RPC `report_trial_start`).
2. **Segreti Edge Functions (`Dashboard → Edge Functions → Secrets`):**
   - `APPLE_BUNDLE_ID=com.bucktrail.app`
   - `APPLE_APP_APPLE_ID=<da App Store Connect>`
   - `ALLOW_SANDBOX=true` (fino al lancio, poi `false`)
   - `GOOGLE_PACKAGE_NAME=com.bucktrail.app`
   - `GOOGLE_SERVICE_ACCOUNT_JSON=<JSON service account>`
   - `CRON_SECRET=<openssl rand -hex 20>`
3. **Deploy:** `verify-purchase` (Verify JWT **ON**), `apple-notifications` (Verify JWT **OFF**), `google-voided-sync` (Verify JWT **OFF**).
4. **Cron giornaliero (`pg_cron` + `pg_net`):**
```sql
select cron.schedule(
  'bucktrail-google-voided-sync',
  '0 4 * * *',
  $$select net.http_post(
    url := 'https://zblpzufsikxhuzdtcucg.supabase.co/functions/v1/google-voided-sync',
    headers := jsonb_build_object('x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'CRON_SECRET'))
  );$$
);
```
5. **Verifica JWS Apple:** `functions/_shared/apple-jws.ts` (solo `node:crypto`) controlla la catena x5c completa: ogni certificato firmato dal successivo, validità temporale, OID Apple (foglia 1.2.840.113635.100.6.11.1, intermedio 1.2.840.113635.100.6.2.1), radice = Apple Root CA G3 incorporata (impronta SHA-256 fissata `63343abf…3e9179`, verificata contro apple.com il 2026-12-02). `apple-notifications` controlla anche `data.bundleId` (`APPLE_BUNDLE_ID`) ed `environment` (Sandbox solo se `ALLOW_SANDBOX=true`). Un acquisto già revocato non si riattiva da `verify-purchase` (400 `transaction_revoked`): solo `REFUND_REVERSED`. Se la radice non coincide con l'impronta, tutto viene rifiutato (fallisce sicuro). `jose` resta solo per il token OAuth Google.
6. **Test locali (serve `openssl` per la catena di prova):** `node --experimental-strip-types 03_CODICE/supabase/functions/s92-store.test.ts` e `.../apple-jws.test.ts`.
