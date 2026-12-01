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
5. **Nota Apple JWS:** usa `npm:jose@5.9.6` (ES256 + x5c) per piena compatibilità Deno Edge Runtime (§9.3 piano B).
6. **Test locali:** `node --experimental-strip-types 03_CODICE/supabase/functions/s92-store.test.ts`.
