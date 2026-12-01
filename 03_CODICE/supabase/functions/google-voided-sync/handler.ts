// S-92h · Edge Function `google-voided-sync` — logica pura testabile (Deno + Node 26).
// Chiamata 1 volta al giorno da pg_cron + pg_net con header `x-cron-secret`.
// Interroga Google Play `purchases.voidedpurchases.list` (ultime 48h) e imposta `revoked_at`.

export interface VoidedPurchase {
  orderId: string;
  voidedTimeMillis?: string;
}

export interface GoogleVoidedSyncDeps {
  expectedCronSecret: string;
  fetchVoidedPurchases: (startTimeMillis: number) => Promise<
    { ok: true; items: VoidedPurchase[] } | { ok: false; status: number }
  >;
  markRevokedByOrderId: (orderId: string, revokedAtIso: string) => Promise<void>;
  nowMillis: () => number;
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function handleGoogleVoidedSync(
  req: Request,
  deps: GoogleVoidedSyncDeps,
): Promise<Response> {
  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }

  const providedSecret = req.headers.get("x-cron-secret") ?? "";
  if (!constantTimeEqual(providedSecret, deps.expectedCronSecret)) {
    return json(401, { error: "unauthorized" });
  }

  const lookbackMillis = 48 * 60 * 60 * 1000;
  const startTimeMillis = deps.nowMillis() - lookbackMillis;
  const result = await deps.fetchVoidedPurchases(startTimeMillis);
  if (!result.ok) {
    return json(502, { error: "google_api_error" });
  }

  let processed = 0;
  for (const item of result.items) {
    if (!item.orderId) continue;
    const revokedIso = item.voidedTimeMillis
      ? new Date(Number(item.voidedTimeMillis)).toISOString()
      : new Date(deps.nowMillis()).toISOString();
    await deps.markRevokedByOrderId(item.orderId, revokedIso);
    processed += 1;
  }

  return json(200, { status: "ok", processed });
}
