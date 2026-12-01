// S-92h · Edge Function `apple-notifications` (Deno, verify_jwt = FALSE).
// Riceve App Store Server Notifications V2 e aggiorna `revoked_at` in `mt_entitlements`.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import * as jose from "npm:jose@5.9.6";
import { DecodedAppleNotification, handleAppleNotification } from "./handler.ts";

async function verifyJwsPayload(jws: string): Promise<Record<string, unknown> | null> {
  try {
    const header = jose.decodeProtectedHeader(jws);
    if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length < 2) {
      return null;
    }
    const leafPem = `-----BEGIN CERTIFICATE-----\n${header.x5c[0]}\n-----END CERTIFICATE-----`;
    const publicKey = await jose.importX509(leafPem, "ES256");
    const { payload } = await jose.jwtVerify(jws, publicKey, { algorithms: ["ES256"] });
    return payload as Record<string, unknown>;
  } catch {
    return null;
  }
}

async function verifySignedPayload(signedPayload: string): Promise<DecodedAppleNotification | null> {
  const outer = await verifyJwsPayload(signedPayload);
  if (!outer || typeof outer.notificationType !== "string") return null;

  let originalTransactionId: string | null = null;
  const data = outer.data as Record<string, unknown> | undefined;
  if (data && typeof data.signedTransactionInfo === "string") {
    const tx = await verifyJwsPayload(data.signedTransactionInfo);
    if (!tx) return null;
    originalTransactionId =
      typeof tx.originalTransactionId === "string" ? tx.originalTransactionId : null;
  }

  return {
    notificationType: outer.notificationType,
    originalTransactionId,
  };
}

Deno.serve(async (req: Request) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const adminClient = createClient(supabaseUrl, serviceKey);

  return handleAppleNotification(req, {
    verifySignedPayload,
    nowIso: () => new Date().toISOString(),
    setRevokedByPurchaseRef: async (purchaseRef, revokedAtIso) => {
      await adminClient
        .from("mt_entitlements")
        .update({ revoked_at: revokedAtIso, updated_at: new Date().toISOString() })
        .eq("purchase_ref", purchaseRef)
        .eq("purchase_store", "apple");
    },
  });
});
