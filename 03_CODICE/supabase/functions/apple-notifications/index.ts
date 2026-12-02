// S-92h · Edge Function `apple-notifications` (Deno, verify_jwt = FALSE).
// Riceve App Store Server Notifications V2 e aggiorna `revoked_at` in `mt_entitlements`.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { verifyAppleJwsPayload } from "../_shared/apple-jws.ts";
import { DecodedAppleNotification, handleAppleNotification } from "./handler.ts";

async function verifySignedPayload(signedPayload: string): Promise<DecodedAppleNotification | null> {
  const outer = verifyAppleJwsPayload(signedPayload);
  if (!outer || typeof outer.notificationType !== "string") return null;

  let originalTransactionId: string | null = null;
  let bundleId: string | null = null;
  let environment: string | null = null;
  const data = outer.data as Record<string, unknown> | undefined;
  if (data) {
    bundleId = typeof data.bundleId === "string" ? data.bundleId : null;
    environment = typeof data.environment === "string" ? data.environment : null;
    if (typeof data.signedTransactionInfo === "string") {
      const tx = verifyAppleJwsPayload(data.signedTransactionInfo);
      if (!tx) return null;
      // la transazione deve riferirsi alla stessa app
      if (bundleId !== null && typeof tx.bundleId === "string" && tx.bundleId !== bundleId) return null;
      originalTransactionId =
        typeof tx.originalTransactionId === "string" ? tx.originalTransactionId : null;
    }
  }

  return {
    notificationType: outer.notificationType,
    originalTransactionId,
    bundleId,
    environment,
  };
}

Deno.serve(async (req: Request) => {
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const adminClient = createClient(supabaseUrl, serviceKey);

  const expectedBundleId = Deno.env.get("APPLE_BUNDLE_ID") ?? "com.bucktrail.app";
  const allowSandbox = (Deno.env.get("ALLOW_SANDBOX") ?? "false").toLowerCase() === "true";

  return handleAppleNotification(req, {
    expectedBundleId,
    allowSandbox,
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
