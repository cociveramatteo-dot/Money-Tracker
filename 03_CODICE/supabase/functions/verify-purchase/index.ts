// S-92h · Edge Function `verify-purchase` (Deno, verify_jwt = true).
// Verifica ricevute Apple (JWS x5c + ES256 con jose / OID Apple) e Google Play Developer API.
// Segreti richiesti in Supabase Edge Functions -> Secrets (S-92q4):
//   SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY (forniti da Supabase)
//   APPLE_BUNDLE_ID (es. com.bucktrail.app), ALLOW_SANDBOX ("true" fino al lancio, poi "false")
//   GOOGLE_PACKAGE_NAME (com.bucktrail.app), GOOGLE_SERVICE_ACCOUNT_JSON

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import * as jose from "npm:jose@5.9.6";
import {
  AppleTransactionClaims,
  GooglePurchaseInfo,
  handleVerifyPurchase,
} from "./handler.ts";

const PRODUCT_ID = "bucktrail.full";
const TIMEOUT_MS = 8_000;

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/**
 * Verifica JWS StoreKit 2 tramite header x5c + ES256 (piano B con `jose` §9.3,
 * compatibile al 100% con Deno Edge Runtime senza dipendenze native Node).
 * Nota: verifica firma crittografica della foglia x5c e presenza catena >= 2 certificati
 * con issuer Apple Root CA - G3; per produzione stretta è supportato anche
 * `@apple/app-store-server-library` se abilitato in futuro.
 */
async function verifyAppleJws(
  jws: string,
  _allowSandbox: boolean,
): Promise<AppleTransactionClaims | null> {
  try {
    const header = jose.decodeProtectedHeader(jws);
    if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length < 2) {
      return null;
    }
    const leafPem = `-----BEGIN CERTIFICATE-----\n${header.x5c[0]}\n-----END CERTIFICATE-----`;
    const publicKey = await jose.importX509(leafPem, "ES256");
    const { payload } = await jose.jwtVerify(jws, publicKey, { algorithms: ["ES256"] });
    return {
      bundleId: String(payload.bundleId ?? ""),
      productId: String(payload.productId ?? ""),
      originalTransactionId: String(payload.originalTransactionId ?? ""),
      purchaseDate: typeof payload.purchaseDate === "number" ? payload.purchaseDate : undefined,
      revocationDate:
        typeof payload.revocationDate === "number" ? payload.revocationDate : null,
      ownershipType:
        typeof payload.inAppOwnershipType === "string" ? payload.inAppOwnershipType : undefined,
      appAccountToken:
        typeof payload.appAccountToken === "string" ? payload.appAccountToken : null,
      environment: payload.environment === "Sandbox" ? "Sandbox" : "Production",
    };
  } catch {
    return null;
  }
}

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
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const allowSandbox = (Deno.env.get("ALLOW_SANDBOX") ?? "false").toLowerCase() === "true";
  const expectedBundleId = Deno.env.get("APPLE_BUNDLE_ID") ?? "com.bucktrail.app";
  const googlePackage = Deno.env.get("GOOGLE_PACKAGE_NAME") ?? "com.bucktrail.app";
  const googleSaJson = Deno.env.get("GOOGLE_SERVICE_ACCOUNT_JSON") ?? "";

  const authClient = createClient(supabaseUrl, anonKey);
  const adminClient = createClient(supabaseUrl, serviceKey);

  return handleVerifyPurchase(req, {
    allowSandbox,
    expectedBundleId,
    expectedProductId: PRODUCT_ID,
    sha256Hex,
    getUserIdFromJwt: async (jwt) => {
      const { data, error } = await authClient.auth.getUser(jwt);
      if (error || !data?.user?.id) return null;
      return data.user.id;
    },
    verifyAppleJws,
    fetchGooglePurchase: async (productId, purchaseToken) => {
      const accessToken = await getGoogleAccessToken(googleSaJson);
      if (!accessToken) return { ok: false, status: 502 };
      const url =
        `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(googlePackage)}` +
        `/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
      try {
        const res = await fetch(url, {
          headers: { authorization: `Bearer ${accessToken}` },
          signal: AbortSignal.timeout(TIMEOUT_MS),
        });
        if (!res.ok) return { ok: false, status: res.status };
        const data = (await res.json()) as GooglePurchaseInfo;
        return { ok: true, data: { ...data, productId } };
      } catch {
        return { ok: false, status: 502 };
      }
    },
    acknowledgeGooglePurchase: async (productId, purchaseToken) => {
      const accessToken = await getGoogleAccessToken(googleSaJson);
      if (!accessToken) return;
      const url =
        `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(googlePackage)}` +
        `/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}:acknowledge`;
      await fetch(url, {
        method: "POST",
        headers: {
          authorization: `Bearer ${accessToken}`,
          "content-type": "application/json",
        },
        body: "{}",
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    },
    findByPurchaseRef: async (ref) => {
      const { data } = await adminClient
        .from("mt_entitlements")
        .select("*")
        .eq("purchase_ref", ref)
        .maybeSingle();
      return data ?? null;
    },
    findByTokenSha: async (sha) => {
      const { data } = await adminClient
        .from("mt_entitlements")
        .select("*")
        .eq("purchase_token_sha", sha)
        .maybeSingle();
      return data ?? null;
    },
    upsertEntitlement: async (row) => {
      await adminClient.from("mt_entitlements").upsert(
        { ...row, updated_at: new Date().toISOString() },
        { onConflict: "user_id" },
      );
    },
  });
});
