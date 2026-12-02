// S-92h · Edge Function `verify-purchase` — logica pura testabile (Deno + Node 26).
// Verifica ricevute Apple JWS (StoreKit 2) e Google Play Developer API,
// lega l'acquisto a un solo `user_id` in `mt_entitlements` (409 se già legato ad altro utente).
// Mai loggare JWS, purchaseToken o user_id completo (§18.2.6).

export interface AppleTransactionClaims {
  bundleId: string;
  productId: string;
  originalTransactionId: string;
  purchaseDate?: number;
  revocationDate?: number | null;
  ownershipType?: string;
  appAccountToken?: string | null;
  environment?: "Production" | "Sandbox";
}

export interface GooglePurchaseInfo {
  productId: string;
  orderId: string;
  purchaseState: number; // 0 = purchased, 1 = canceled, 2 = pending
  acknowledgementState?: number; // 0 = not acknowledged, 1 = acknowledged
  purchaseType?: number | null; // 0 = test purchase
  obfuscatedExternalAccountId?: string | null;
  purchaseTimeMillis?: string;
}

export interface EntitlementRow {
  user_id: string;
  purchase_store: "apple" | "google" | "grant" | null;
  purchase_ref: string | null;
  purchase_token_sha: string | null;
  purchased_at: string | null;
  revoked_at: string | null;
  environment: "production" | "sandbox" | null;
}

export interface VerifyPurchaseDeps {
  allowSandbox: boolean;
  expectedBundleId: string;
  expectedProductId: string;
  getUserIdFromJwt: (jwt: string) => Promise<string | null>;
  verifyAppleJws: (jws: string, allowSandbox: boolean) => Promise<AppleTransactionClaims | null>;
  fetchGooglePurchase: (
    productId: string,
    purchaseToken: string,
  ) => Promise<{ ok: true; data: GooglePurchaseInfo } | { ok: false; status: number }>;
  acknowledgeGooglePurchase?: (productId: string, purchaseToken: string) => Promise<void>;
  findByPurchaseRef: (ref: string) => Promise<EntitlementRow | null>;
  findByTokenSha: (sha: string) => Promise<EntitlementRow | null>;
  upsertEntitlement: (row: EntitlementRow) => Promise<void>;
  sha256Hex: (input: string) => Promise<string>;
}

const MAX_BODY_BYTES = 16 * 1024;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export async function handleVerifyPurchase(
  req: Request,
  deps: VerifyPurchaseDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }

  const authHeader = req.headers.get("authorization") ?? "";
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!match) {
    return json(401, { error: "missing_authorization" });
  }
  const userId = await deps.getUserIdFromJwt(match[1].trim());
  if (!userId) {
    return json(401, { error: "invalid_token" });
  }

  const rawBytes = new Uint8Array(await req.arrayBuffer());
  if (rawBytes.byteLength > MAX_BODY_BYTES) {
    return json(413, { error: "payload_too_large" });
  }

  let payload: Record<string, unknown>;
  try {
    payload = JSON.parse(new TextDecoder().decode(rawBytes));
  } catch {
    return json(400, { error: "invalid_json" });
  }
  if (payload === null || typeof payload !== "object" || Array.isArray(payload)) {
    return json(400, { error: "invalid_json" });
  }

  const platform = payload.platform;
  if (platform === "apple") {
    const jws = typeof payload.jws === "string" ? payload.jws.trim() : "";
    if (!jws) return json(400, { error: "missing_jws" });

    const claims = await deps.verifyAppleJws(jws, deps.allowSandbox);
    if (!claims) return json(400, { error: "invalid_signature" });

    if (claims.bundleId !== deps.expectedBundleId) {
      return json(400, { error: "bundle_mismatch" });
    }
    if (claims.productId !== deps.expectedProductId) {
      return json(400, { error: "wrong_product" });
    }
    if (claims.revocationDate != null) {
      return json(400, { error: "transaction_revoked" });
    }
    if (claims.ownershipType && claims.ownershipType !== "PURCHASED") {
      return json(400, { error: "ownership_not_purchased" });
    }
    const env = claims.environment === "Sandbox" ? "sandbox" : "production";
    if (env === "sandbox" && !deps.allowSandbox) {
      return json(400, { error: "sandbox_not_allowed" });
    }
    if (
      claims.appAccountToken &&
      claims.appAccountToken.toLowerCase() !== userId.toLowerCase()
    ) {
      return json(403, { error: "account_mismatch" });
    }
    if (!claims.originalTransactionId) {
      return json(400, { error: "missing_original_transaction_id" });
    }

    const existing = await deps.findByPurchaseRef(claims.originalTransactionId);
    if (existing && existing.user_id !== userId) {
      return json(409, { error: "already_linked" });
    }
    // Un acquisto rimborsato/revocato non si riattiva da qui: solo REFUND_REVERSED (apple-notifications).
    if (existing && existing.revoked_at) {
      return json(400, { error: "transaction_revoked" });
    }

    const purchasedAt = claims.purchaseDate
      ? new Date(claims.purchaseDate).toISOString()
      : new Date().toISOString();

    await deps.upsertEntitlement({
      user_id: userId,
      purchase_store: "apple",
      purchase_ref: claims.originalTransactionId,
      purchase_token_sha: null,
      purchased_at: purchasedAt,
      revoked_at: null,
      environment: env,
    });

    return json(200, { state: "full" });
  }

  if (platform === "google") {
    const productId = typeof payload.productId === "string" ? payload.productId.trim() : "";
    const purchaseToken =
      typeof payload.purchaseToken === "string" ? payload.purchaseToken.trim() : "";
    if (!productId || !purchaseToken) {
      return json(400, { error: "missing_google_fields" });
    }
    if (productId !== deps.expectedProductId) {
      return json(400, { error: "wrong_product" });
    }

    const googleRes = await deps.fetchGooglePurchase(productId, purchaseToken);
    if (!googleRes.ok) {
      if (googleRes.status >= 500 || googleRes.status === 0) {
        return json(502, { error: "store_unreachable" });
      }
      return json(400, { error: "invalid_google_purchase" });
    }

    const info = googleRes.data;
    if (info.purchaseState !== 0) {
      return json(400, { error: "purchase_not_completed" });
    }
    const isTest = info.purchaseType === 0;
    if (isTest && !deps.allowSandbox) {
      return json(400, { error: "sandbox_not_allowed" });
    }
    if (info.obfuscatedExternalAccountId) {
      const expectedHash = await deps.sha256Hex(userId);
      if (info.obfuscatedExternalAccountId.toLowerCase() !== expectedHash.toLowerCase()) {
        return json(403, { error: "account_mismatch" });
      }
    }
    if (!info.orderId) {
      return json(400, { error: "missing_order_id" });
    }

    const tokenSha = await deps.sha256Hex(purchaseToken);
    const existingRef = await deps.findByPurchaseRef(info.orderId);
    if (existingRef && existingRef.user_id !== userId) {
      return json(409, { error: "already_linked" });
    }
    const existingTok = await deps.findByTokenSha(tokenSha);
    if (existingTok && existingTok.user_id !== userId) {
      return json(409, { error: "already_linked" });
    }
    if ((existingRef && existingRef.revoked_at) || (existingTok && existingTok.revoked_at)) {
      return json(400, { error: "transaction_revoked" });
    }

    if (info.acknowledgementState === 0 && deps.acknowledgeGooglePurchase) {
      try {
        await deps.acknowledgeGooglePurchase(productId, purchaseToken);
      } catch {
        // Best-effort belt-and-suspenders: client retries acknowledge too (§9.3)
      }
    }

    const purchasedAt = info.purchaseTimeMillis
      ? new Date(Number(info.purchaseTimeMillis)).toISOString()
      : new Date().toISOString();

    await deps.upsertEntitlement({
      user_id: userId,
      purchase_store: "google",
      purchase_ref: info.orderId,
      purchase_token_sha: tokenSha,
      purchased_at: purchasedAt,
      revoked_at: null,
      environment: isTest ? "sandbox" : "production",
    });

    return json(200, { state: "full" });
  }

  return json(400, { error: "unsupported_platform" });
}
