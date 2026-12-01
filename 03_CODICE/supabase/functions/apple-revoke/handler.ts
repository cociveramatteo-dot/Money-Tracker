// Pure request handler for the `apple-revoke` Edge Function (S-89f, §8.2, F8/F9/F10).
// Dependency-injected so unit tests run deterministically with fake fetch/crypto/auth.

export const MAX_BODY_BYTES = 4096;
export const APPLE_TIMEOUT_MS = 8000;

export interface AppleRevokeEnv {
  appleTeamId: string;
  appleKeyId: string;
  appleClientId: string;
  applePrivateKey: string;
}

export interface SupabaseIdentity {
  provider?: string;
  id?: string;
  provider_id?: string;
  identity_data?: { sub?: string };
}

export interface AuthenticatedUser {
  id: string;
  identities?: SupabaseIdentity[];
}

export interface AppleRevokeDeps {
  getEnv: () => AppleRevokeEnv;
  getUserFromJwt: (jwt: string) => Promise<AuthenticatedUser | null>;
  signAppleClientSecret: (env: AppleRevokeEnv, nowSec: number) => Promise<string>;
  fetchFn: typeof fetch;
  nowSec?: () => number;
  log?: (message: string) => void;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

export function decodeJwtPayload(jwt: string): Record<string, unknown> | null {
  const parts = jwt.split(".");
  if (parts.length !== 3 || !parts[1]) return null;
  try {
    let b64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const rem = b64.length % 4;
    if (rem === 1) return null;
    if (rem > 0) b64 += "=".repeat(4 - rem);
    const decoded = atob(b64);
    const bytes = new Uint8Array(decoded.length);
    for (let i = 0; i < decoded.length; i++) bytes[i] = decoded.charCodeAt(i);
    const text = new TextDecoder().decode(bytes);
    const parsed = JSON.parse(text);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? (parsed as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}

function extractAppleSub(user: AuthenticatedUser): string | null {
  const apple = (user.identities ?? []).find((i) => i.provider?.toLowerCase() === "apple");
  if (!apple) return null;
  const sub = apple.provider_id || apple.identity_data?.sub || apple.id;
  return typeof sub === "string" && sub.trim().length > 0 ? sub.trim() : null;
}

async function readBoundedText(req: Request, maxBytes: number): Promise<{ ok: true; text: string } | { ok: false }> {
  const contentLength = req.headers.get("content-length");
  if (contentLength && Number(contentLength) > maxBytes) {
    return { ok: false };
  }
  const buf = new Uint8Array(await req.arrayBuffer());
  if (buf.byteLength > maxBytes) {
    return { ok: false };
  }
  return { ok: true, text: new TextDecoder().decode(buf) };
}

export async function handleAppleRevoke(req: Request, deps: AppleRevokeDeps): Promise<Response> {
  const log = deps.log ?? (() => {});

  if (req.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  const authHeader = req.headers.get("authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(authHeader.trim());
  if (!match || !match[1]) {
    return jsonResponse(401, { error: "missing_jwt" });
  }
  const jwt = match[1].trim();

  const bodyRead = await readBoundedText(req, MAX_BODY_BYTES);
  if (!bodyRead.ok) {
    return jsonResponse(413, { error: "payload_too_large" });
  }

  let code = "";
  try {
    const parsed = JSON.parse(bodyRead.text || "{}");
    code = typeof parsed?.code === "string" ? parsed.code.trim() : "";
  } catch {
    return jsonResponse(400, { error: "invalid_json" });
  }
  if (!code) {
    return jsonResponse(400, { error: "missing_code" });
  }

  const user = await deps.getUserFromJwt(jwt).catch(() => null);
  if (!user) {
    return jsonResponse(401, { error: "invalid_jwt" });
  }

  const expectedAppleSub = extractAppleSub(user);
  if (!expectedAppleSub) {
    log("apple-revoke: no_apple_identity");
    return jsonResponse(400, { error: "no_apple_identity" });
  }

  const env = deps.getEnv();
  if (!env.appleTeamId || !env.appleKeyId || !env.appleClientId || !env.applePrivateKey) {
    log("apple-revoke: missing_server_config");
    return jsonResponse(500, { error: "server_not_configured" });
  }

  const nowSec = (deps.nowSec ?? (() => Math.floor(Date.now() / 1000)))();
  let clientSecret: string;
  try {
    clientSecret = await deps.signAppleClientSecret(env, nowSec);
  } catch {
    log("apple-revoke: secret_signing_failed");
    return jsonResponse(500, { error: "secret_signing_failed" });
  }

  // 1. Exchange authorization_code for refresh_token + id_token at Apple
  const tokenParams = new URLSearchParams({
    client_id: env.appleClientId,
    client_secret: clientSecret,
    code,
    grant_type: "authorization_code",
  });

  let tokenRes: Response;
  try {
    tokenRes = await deps.fetchFn("https://appleid.apple.com/auth/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: tokenParams.toString(),
      signal: AbortSignal.timeout(APPLE_TIMEOUT_MS),
    });
  } catch {
    log("apple-revoke: apple_token_network_error");
    return jsonResponse(502, { error: "apple_unreachable" });
  }

  if (tokenRes.status >= 500) {
    log(`apple-revoke: apple_token_5xx status=${tokenRes.status}`);
    return jsonResponse(502, { error: "apple_upstream_error" });
  }

  const tokenJson = await tokenRes.json().catch(() => null) as Record<string, unknown> | null;
  if (!tokenRes.ok || !tokenJson) {
    const errCode = typeof tokenJson?.error === "string" ? tokenJson.error : "invalid_grant";
    log(`apple-revoke: apple_token_rejected code=${errCode}`);
    return jsonResponse(400, { error: errCode });
  }

  const idToken = typeof tokenJson.id_token === "string" ? tokenJson.id_token : "";
  const refreshToken = typeof tokenJson.refresh_token === "string" ? tokenJson.refresh_token : "";
  const claims = decodeJwtPayload(idToken);
  if (!claims || !refreshToken) {
    log("apple-revoke: apple_token_malformed");
    return jsonResponse(502, { error: "apple_malformed_response" });
  }

  // F8 defense: verify `sub` and `aud` match the authenticated Supabase user's Apple identity
  if (claims.sub !== expectedAppleSub || claims.aud !== env.appleClientId) {
    log("apple-revoke: apple_account_mismatch");
    return jsonResponse(403, { error: "apple_account_mismatch" });
  }

  // 2. Revoke the refresh_token at Apple
  const revokeParams = new URLSearchParams({
    client_id: env.appleClientId,
    client_secret: clientSecret,
    token: refreshToken,
    token_type_hint: "refresh_token",
  });

  let revokeRes: Response;
  try {
    revokeRes = await deps.fetchFn("https://appleid.apple.com/auth/revoke", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: revokeParams.toString(),
      signal: AbortSignal.timeout(APPLE_TIMEOUT_MS),
    });
  } catch {
    log("apple-revoke: apple_revoke_network_error");
    return jsonResponse(502, { error: "apple_unreachable" });
  }

  if (!revokeRes.ok) {
    log(`apple-revoke: apple_revoke_failed status=${revokeRes.status}`);
    return jsonResponse(502, { error: "apple_revoke_failed" });
  }

  log("apple-revoke: revoked_ok");
  return jsonResponse(200, { revoked: true });
}
