// S-92h · Edge Function `google-voided-sync` (Deno, verify_jwt = FALSE, protetta da `x-cron-secret`).
// Chiamata 1 volta al giorno da pg_cron + pg_net (§9.4).

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import * as jose from "npm:jose@5.9.6";
import { handleGoogleVoidedSync, VoidedPurchase } from "./handler.ts";

const TIMEOUT_MS = 8_000;

async function getGoogleAccessToken(serviceAccountJson: string): Promise<string | null> {
  try {
    const sa = JSON.parse(serviceAccountJson);
    const key = await jose.importPKCS8(sa.private_key, "RS256");
    const now = Math.floor(Date.now() / 1000);
    const assertion = await new jose.SignJWT({
      scope: "https://www.googleapis.com/auth/androidpublisher",
    })
      .setProtectedHeader({ alg: "RS256", typ: "JWT" })
      .setIssuer(sa.client_email)
      .setSubject(sa.client_email)
      .setAudience("https://oauth2.googleapis.com/token")
      .setIssuedAt(now)
      .setExpirationTime(now + 300)
      .sign(key);

    const res = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion,
      }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!res.ok) return null;
    const body = await res.json();
    return typeof body.access_token === "string" ? body.access_token : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const cronSecret = Deno.env.get("CRON_SECRET") ?? "";
  const googlePackage = Deno.env.get("GOOGLE_PACKAGE_NAME") ?? "com.bucktrail.app";
  const googleSaJson = Deno.env.get("GOOGLE_SERVICE_ACCOUNT_JSON") ?? "";

  const adminClient = createClient(supabaseUrl, serviceKey);

  return handleGoogleVoidedSync(req, {
    expectedCronSecret: cronSecret,
    nowMillis: () => Date.now(),
    fetchVoidedPurchases: async (startTimeMillis) => {
      const token = await getGoogleAccessToken(googleSaJson);
      if (!token) return { ok: false, status: 502 };
      const url =
        `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(googlePackage)}` +
        `/purchases/voidedpurchases?startTime=${startTimeMillis}`;
      try {
        const res = await fetch(url, {
          headers: { authorization: `Bearer ${token}` },
          signal: AbortSignal.timeout(TIMEOUT_MS),
        });
        if (!res.ok) return { ok: false, status: res.status };
        const data = await res.json();
        const items = Array.isArray(data.voidedPurchases)
          ? (data.voidedPurchases as VoidedPurchase[])
          : [];
        return { ok: true, items };
      } catch {
        return { ok: false, status: 502 };
      }
    },
    markRevokedByOrderId: async (orderId, revokedAtIso) => {
      await adminClient
        .from("mt_entitlements")
        .update({ revoked_at: revokedAtIso, updated_at: new Date().toISOString() })
        .eq("purchase_ref", orderId)
        .eq("purchase_store", "google");
    },
  });
});
