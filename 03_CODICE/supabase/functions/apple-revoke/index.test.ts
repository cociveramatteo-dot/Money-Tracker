// Deno unit tests for `apple-revoke` (S-89f, §8.2, F8/F9).
// Run with: `deno test index.test.ts` (and also verified with Node via `node --test`).

import { handleAppleRevoke, type AppleRevokeDeps, type AuthenticatedUser } from "./handler.ts";

function makeJwt(payload: Record<string, unknown>): string {
  const encode = (obj: Record<string, unknown>) =>
    btoa(JSON.stringify(obj)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  return `${encode({ alg: "RS256" })}.${encode(payload)}.sig`;
}

function baseDeps(overrides: Partial<AppleRevokeDeps> = {}): AppleRevokeDeps {
  const user: AuthenticatedUser = {
    id: "user-uuid-1",
    identities: [{ provider: "apple", provider_id: "apple-sub-123" }],
  };
  return {
    getEnv: () => ({
      appleTeamId: "TEAM123456",
      appleKeyId: "KEY1234567",
      appleClientId: "com.bucktrail.app",
      applePrivateKey: "FAKE_TEST_KEY",
    }),
    getUserFromJwt: async (jwt) => (jwt === "valid-jwt" ? user : null),
    signAppleClientSecret: async () => "signed-client-secret",
    fetchFn: async (input) => {
      const url = String(input);
      if (url.endsWith("/auth/token")) {
        return new Response(
          JSON.stringify({
            refresh_token: "apple-rt-1",
            id_token: makeJwt({ sub: "apple-sub-123", aud: "com.bucktrail.app" }),
          }),
          { status: 200 },
        );
      }
      if (url.endsWith("/auth/revoke")) {
        return new Response("", { status: 200 });
      }
      throw new Error(`Unexpected URL: ${url}`);
    },
    nowSec: () => 1800000000,
    ...overrides,
  };
}

export async function runAllTests(assertEq: (a: unknown, b: unknown, msg?: string) => void) {
  // 1. Happy path -> 200 { revoked: true }
  {
    const calls: string[] = [];
    const deps = baseDeps({
      fetchFn: async (input, init) => {
        calls.push(String(input));
        return baseDeps().fetchFn(input, init);
      },
    });
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt", "Content-Type": "application/json" },
      body: JSON.stringify({ code: "fresh-auth-code" }),
    });
    const res = await handleAppleRevoke(req, deps);
    assertEq(res.status, 200, "happy path status");
    assertEq((await res.json()).revoked, true, "revoked true");
    assertEq(calls.length, 2, "called token and revoke");
  }

  // 2. invalid_grant -> 400
  {
    const deps = baseDeps({
      fetchFn: async () => new Response(JSON.stringify({ error: "invalid_grant" }), { status: 400 }),
    });
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ code: "expired" }),
    });
    const res = await handleAppleRevoke(req, deps);
    assertEq(res.status, 400, "invalid_grant status");
    assertEq((await res.json()).error, "invalid_grant", "invalid_grant code");
  }

  // 3. F8: mismatched Apple sub -> 403 and NEVER calls /auth/revoke
  {
    let revokeCalled = false;
    const deps = baseDeps({
      fetchFn: async (input) => {
        const url = String(input);
        if (url.endsWith("/auth/token")) {
          return new Response(
            JSON.stringify({
              refresh_token: "other-rt",
              id_token: makeJwt({ sub: "OTHER-USER-SUB", aud: "com.bucktrail.app" }),
            }),
            { status: 200 },
          );
        }
        revokeCalled = true;
        return new Response("", { status: 200 });
      },
    });
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ code: "someone-elses-code" }),
    });
    const res = await handleAppleRevoke(req, deps);
    assertEq(res.status, 403, "mismatch status");
    assertEq((await res.json()).error, "apple_account_mismatch", "mismatch code");
    assertEq(revokeCalled, false, "revoke must not be called on mismatch");
  }

  // 4. Apple 500 -> 502
  {
    const deps = baseDeps({
      fetchFn: async () => new Response("Internal error", { status: 500 }),
    });
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ code: "abc" }),
    });
    const res = await handleAppleRevoke(req, deps);
    assertEq(res.status, 502, "apple 500 -> 502");
  }

  // 5. GET method -> 405
  {
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "GET",
      headers: { Authorization: "Bearer valid-jwt" },
    });
    const res = await handleAppleRevoke(req, baseDeps());
    assertEq(res.status, 405, "GET -> 405");
  }

  // 6. Oversized body (> 4 KB) -> 413
  {
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ code: "x".repeat(5000) }),
    });
    const res = await handleAppleRevoke(req, baseDeps());
    assertEq(res.status, 413, "oversized -> 413");
  }

  // 7. Missing JWT -> 401
  {
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      body: JSON.stringify({ code: "abc" }),
    });
    const res = await handleAppleRevoke(req, baseDeps());
    assertEq(res.status, 401, "missing jwt -> 401");
  }

  // 8. User without Apple identity -> 400 no_apple_identity
  {
    const deps = baseDeps({
      getUserFromJwt: async () => ({ id: "u2", identities: [{ provider: "google", provider_id: "g1" }] }),
    });
    const req = new Request("https://example.supabase.co/functions/v1/apple-revoke", {
      method: "POST",
      headers: { Authorization: "Bearer valid-jwt" },
      body: JSON.stringify({ code: "abc" }),
    });
    const res = await handleAppleRevoke(req, deps);
    assertEq(res.status, 400, "no apple identity -> 400");
    assertEq((await res.json()).error, "no_apple_identity", "no_apple_identity code");
  }
}

// Register with Deno.test when running under Deno
if (typeof (globalThis as { Deno?: { test: (name: string, fn: () => Promise<void>) => void } }).Deno !== "undefined") {
  (globalThis as unknown as { Deno: { test: (name: string, fn: () => Promise<void>) => void } }).Deno.test(
    "apple-revoke handler suite (S-89f)",
    async () => {
      await runAllTests((a, b, msg) => {
        if (a !== b) throw new Error(`${msg ?? "assertion failed"}: expected ${String(b)}, got ${String(a)}`);
      });
    },
  );
}
