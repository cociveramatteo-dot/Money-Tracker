// S-92h · Edge Function `apple-notifications` — logica pura testabile (Deno + Node 26).
// Riceve App Store Server Notifications V2 (verify_jwt SPENTO: autenticità tramite firma Apple).
// Gestisce REFUND, REVOKE -> revoked_at = now(); REFUND_REVERSED -> revoked_at = null; TEST -> 200.

export interface DecodedAppleNotification {
  notificationType: string;
  originalTransactionId?: string | null;
  bundleId?: string | null;
  environment?: string | null; // "Production" | "Sandbox"
}

export interface AppleNotificationsDeps {
  expectedBundleId: string;
  allowSandbox: boolean;
  verifySignedPayload: (signedPayload: string) => Promise<DecodedAppleNotification | null>;
  setRevokedByPurchaseRef: (purchaseRef: string, revokedAtIso: string | null) => Promise<void>;
  nowIso: () => string;
}

const MAX_BODY_BYTES = 64 * 1024;

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export async function handleAppleNotification(
  req: Request,
  deps: AppleNotificationsDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }

  const rawBytes = new Uint8Array(await req.arrayBuffer());
  if (rawBytes.byteLength > MAX_BODY_BYTES) {
    return json(413, { error: "payload_too_large" });
  }

  let body: Record<string, unknown>;
  try {
    body = JSON.parse(new TextDecoder().decode(rawBytes));
  } catch {
    return json(400, { error: "invalid_json" });
  }
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    return json(400, { error: "invalid_json" });
  }

  const signedPayload =
    typeof body.signedPayload === "string" ? body.signedPayload.trim() : "";
  if (!signedPayload) {
    return json(400, { error: "missing_signed_payload" });
  }

  const decoded = await deps.verifySignedPayload(signedPayload);
  if (!decoded) {
    return json(400, { error: "invalid_signature" });
  }

  // Se la notifica porta `data`, deve riguardare questa app e un ambiente ammesso.
  if (decoded.bundleId != null && decoded.bundleId !== deps.expectedBundleId) {
    return json(400, { error: "bundle_mismatch" });
  }
  if (decoded.environment === "Sandbox" && !deps.allowSandbox) {
    return json(400, { error: "sandbox_not_allowed" });
  }
  // Una notifica che agisce su una transazione senza bundleId verificabile non è accettata.
  if (decoded.originalTransactionId && decoded.bundleId == null) {
    return json(400, { error: "bundle_mismatch" });
  }

  switch (decoded.notificationType) {
    case "TEST":
      return json(200, { status: "TEST ok" });
    case "REFUND":
    case "REVOKE":
      if (decoded.originalTransactionId) {
        await deps.setRevokedByPurchaseRef(decoded.originalTransactionId, deps.nowIso());
      }
      return json(200, { status: "revoked" });
    case "REFUND_REVERSED":
      if (decoded.originalTransactionId) {
        await deps.setRevokedByPurchaseRef(decoded.originalTransactionId, null);
      }
      return json(200, { status: "restored" });
    default:
      // Sempre 200 dopo verifica firma riuscita, anche per tipi ignorati (§9.4)
      return json(200, { status: "ignored" });
  }
}
