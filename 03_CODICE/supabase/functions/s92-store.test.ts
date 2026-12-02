// S-92h · Suite test Edge Functions S-92 (compatibile Deno test e Node 26 --experimental-strip-types)
// Esecuzione locale: node --experimental-strip-types 03_CODICE/supabase/functions/s92-store.test.ts

import assert from "node:assert/strict";
import crypto from "node:crypto";
import {
  type AppleTransactionClaims,
  type EntitlementRow,
  type GooglePurchaseInfo,
  handleVerifyPurchase,
  type VerifyPurchaseDeps,
} from "./verify-purchase/handler.ts";
import { handleAppleNotification } from "./apple-notifications/handler.ts";
import { handleGoogleVoidedSync } from "./google-voided-sync/handler.ts";

async function sha256Hex(input: string): Promise<string> {
  return crypto.createHash("sha256").update(input, "utf8").digest("hex");
}

function makeStoreDb() {
  const rows = new Map<string, EntitlementRow>();
  return {
    rows,
    findByPurchaseRef: async (ref: string) =>
      [...rows.values()].find((r) => r.purchase_ref === ref) ?? null,
    findByTokenSha: async (sha: string) =>
      [...rows.values()].find((r) => r.purchase_token_sha === sha) ?? null,
    upsertEntitlement: async (row: EntitlementRow) => {
      rows.set(row.user_id, row);
    },
  };
}

function makeDeps(overrides: Partial<VerifyPurchaseDeps> = {}): VerifyPurchaseDeps {
  const db = makeStoreDb();
  return {
    allowSandbox: false,
    expectedBundleId: "com.bucktrail.app",
    expectedProductId: "bucktrail.full",
    getUserIdFromJwt: async (jwt) => (jwt === "jwt-u1" ? "user-1" : jwt === "jwt-u2" ? "user-2" : null),
    verifyAppleJws: async () => null,
    fetchGooglePurchase: async () => ({ ok: false, status: 400 }),
    findByPurchaseRef: db.findByPurchaseRef,
    findByTokenSha: db.findByTokenSha,
    upsertEntitlement: db.upsertEntitlement,
    sha256Hex,
    ...overrides,
  };
}

async function runTest(name: string, fn: () => Promise<void>) {
  await fn();
  console.log(`PASS: ${name}`);
}

async function main() {
  await runTest("verify-purchase: GET returns 405", async () => {
    const res = await handleVerifyPurchase(new Request("http://t", { method: "GET" }), makeDeps());
    assert.equal(res.status, 405);
  });

  await runTest("verify-purchase: missing/invalid JWT returns 401", async () => {
    const res = await handleVerifyPurchase(
      new Request("http://t", { method: "POST", body: "{}" }),
      makeDeps(),
    );
    assert.equal(res.status, 401);
  });

  await runTest("verify-purchase: oversized body returns 413", async () => {
    const big = "x".repeat(20 * 1024);
    const res = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: big,
      }),
      makeDeps(),
    );
    assert.equal(res.status, 413);
  });

  await runTest("verify-purchase Apple: valid production JWS succeeds & idempotent same user, 409 for other user", async () => {
    const db = makeStoreDb();
    const validClaims: AppleTransactionClaims = {
      bundleId: "com.bucktrail.app",
      productId: "bucktrail.full",
      originalTransactionId: "orig-1001",
      purchaseDate: Date.UTC(2026, 11, 1, 10, 0, 0),
      revocationDate: null,
      ownershipType: "PURCHASED",
      appAccountToken: "user-1",
      environment: "Production",
    };
    const deps = makeDeps({
      findByPurchaseRef: db.findByPurchaseRef,
      findByTokenSha: db.findByTokenSha,
      upsertEntitlement: db.upsertEntitlement,
      verifyAppleJws: async () => validClaims,
    });

    const r1 = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "apple", jws: "signed.jws.ok" }),
      }),
      deps,
    );
    assert.equal(r1.status, 200);
    assert.equal((await r1.json()).state, "full");

    // Idempotent for same user
    const r2 = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "apple", jws: "signed.jws.ok" }),
      }),
      deps,
    );
    assert.equal(r2.status, 200);

    // Account mismatch (appAccountToken = user-1, caller = user-2) -> 403
    const r3 = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u2" },
        body: JSON.stringify({ platform: "apple", jws: "signed.jws.ok" }),
      }),
      deps,
    );
    assert.equal(r3.status, 403);

    // Without appAccountToken, already linked to user-1 -> 409 for user-2
    const depsNoToken = makeDeps({
      findByPurchaseRef: db.findByPurchaseRef,
      findByTokenSha: db.findByTokenSha,
      upsertEntitlement: db.upsertEntitlement,
      verifyAppleJws: async () => ({ ...validClaims, appAccountToken: null }),
    });
    const r4 = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u2" },
        body: JSON.stringify({ platform: "apple", jws: "signed.jws.ok" }),
      }),
      depsNoToken,
    );
    assert.equal(r4.status, 409);
  });

  await runTest("verify-purchase Apple: rejects fake signature, wrong product, revoked, familyShared, sandbox when disallowed", async () => {
    const base: AppleTransactionClaims = {
      bundleId: "com.bucktrail.app",
      productId: "bucktrail.full",
      originalTransactionId: "orig-2",
      ownershipType: "PURCHASED",
      environment: "Production",
    };

    const cases: Array<[string, AppleTransactionClaims | null, boolean]> = [
      ["fake sig", null, false],
      ["wrong product", { ...base, productId: "bucktrail.trial7d" }, false],
      ["revoked", { ...base, revocationDate: Date.now() }, false],
      ["familyShared", { ...base, ownershipType: "FAMILY_SHARED" }, false],
      ["sandbox disallowed", { ...base, environment: "Sandbox" }, false],
    ];

    for (const [label, claims, allowSandbox] of cases) {
      const res = await handleVerifyPurchase(
        new Request("http://t", {
          method: "POST",
          headers: { authorization: "Bearer jwt-u1" },
          body: JSON.stringify({ platform: "apple", jws: "jws" }),
        }),
        makeDeps({ allowSandbox, verifyAppleJws: async () => claims }),
      );
      assert.equal(res.status, 400, `Expected 400 for ${label}`);
    }

    // Sandbox allowed -> 200
    const resSandboxOk = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "apple", jws: "jws" }),
      }),
      makeDeps({ allowSandbox: true, verifyAppleJws: async () => ({ ...base, environment: "Sandbox" }) }),
    );
    assert.equal(resSandboxOk.status, 200);
  });

  await runTest("verify-purchase Google: purchased + ack, pending 400, test purchase gating, account mismatch 403, 502 on Google 500", async () => {
    let ackCalled = false;
    const u1Hash = await sha256Hex("user-1");
    const goodGoogle: GooglePurchaseInfo = {
      productId: "bucktrail.full",
      orderId: "GPA.1234",
      purchaseState: 0,
      acknowledgementState: 0,
      purchaseType: null,
      obfuscatedExternalAccountId: u1Hash,
      purchaseTimeMillis: String(Date.UTC(2026, 11, 1)),
    };

    const rOk = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-1" }),
      }),
      makeDeps({
        fetchGooglePurchase: async () => ({ ok: true, data: goodGoogle }),
        acknowledgeGooglePurchase: async () => {
          ackCalled = true;
        },
      }),
    );
    assert.equal(rOk.status, 200);
    assert.equal(ackCalled, true);

    // Pending (purchaseState = 2) -> 400
    const rPending = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-p" }),
      }),
      makeDeps({
        fetchGooglePurchase: async () => ({ ok: true, data: { ...goodGoogle, purchaseState: 2 } }),
      }),
    );
    assert.equal(rPending.status, 400);

    // Test purchase without ALLOW_SANDBOX -> 400; with ALLOW_SANDBOX -> 200
    const rTestDeny = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-t" }),
      }),
      makeDeps({
        allowSandbox: false,
        fetchGooglePurchase: async () => ({ ok: true, data: { ...goodGoogle, purchaseType: 0 } }),
      }),
    );
    assert.equal(rTestDeny.status, 400);

    const rTestAllow = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-t" }),
      }),
      makeDeps({
        allowSandbox: true,
        fetchGooglePurchase: async () => ({ ok: true, data: { ...goodGoogle, purchaseType: 0 } }),
      }),
    );
    assert.equal(rTestAllow.status, 200);

    // Account mismatch -> 403
    const rMismatch = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u2" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-m" }),
      }),
      makeDeps({
        fetchGooglePurchase: async () => ({ ok: true, data: goodGoogle }),
      }),
    );
    assert.equal(rMismatch.status, 403);

    // Google 500 -> 502
    const r502 = await handleVerifyPurchase(
      new Request("http://t", {
        method: "POST",
        headers: { authorization: "Bearer jwt-u1" },
        body: JSON.stringify({ platform: "google", productId: "bucktrail.full", purchaseToken: "tok-500" }),
      }),
      makeDeps({
        fetchGooglePurchase: async () => ({ ok: false, status: 500 }),
      }),
    );
    assert.equal(r502.status, 502);
  });

  await runTest("apple-notifications: TEST, REFUND, REFUND_REVERSED, REVOKE, invalid signature 400, GET 405", async () => {
    const revokedMap = new Map<string, string | null>();
    const makeNotifDeps = (
      decoded: {
        notificationType: string;
        originalTransactionId?: string | null;
        bundleId?: string | null;
        environment?: string | null;
      } | null,
    ) => ({
      expectedBundleId: "com.bucktrail.app",
      allowSandbox: false,
      verifySignedPayload: async () =>
        decoded && decoded.notificationType !== "TEST"
          ? { bundleId: "com.bucktrail.app", environment: "Production", ...decoded }
          : decoded,
      setRevokedByPurchaseRef: async (ref: string, iso: string | null) => {
        revokedMap.set(ref, iso);
      },
      nowIso: () => "2026-12-02T00:00:00.000Z",
    });

    const rGet = await handleAppleNotification(
      new Request("http://t", { method: "GET" }),
      makeNotifDeps(null),
    );
    assert.equal(rGet.status, 405);

    const rBad = await handleAppleNotification(
      new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "bad" }) }),
      makeNotifDeps(null),
    );
    assert.equal(rBad.status, 400);

    const rTest = await handleAppleNotification(
      new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "ok" }) }),
      makeNotifDeps({ notificationType: "TEST" }),
    );
    assert.equal(rTest.status, 200);

    const rRefund = await handleAppleNotification(
      new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "ok" }) }),
      makeNotifDeps({ notificationType: "REFUND", originalTransactionId: "orig-77" }),
    );
    assert.equal(rRefund.status, 200);
    assert.equal(revokedMap.get("orig-77"), "2026-12-02T00:00:00.000Z");

    const rReversed = await handleAppleNotification(
      new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "ok" }) }),
      makeNotifDeps({ notificationType: "REFUND_REVERSED", originalTransactionId: "orig-77" }),
    );
    assert.equal(rReversed.status, 200);
    assert.equal(revokedMap.get("orig-77"), null);

    const rRevoke = await handleAppleNotification(
      new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "ok" }) }),
      makeNotifDeps({ notificationType: "REVOKE", originalTransactionId: "orig-88" }),
    );
    assert.equal(rRevoke.status, 200);
    assert.equal(revokedMap.get("orig-88"), "2026-12-02T00:00:00.000Z");
  });

  await runTest("apple-notifications: bundleId diverso, sandbox non ammesso, transazione senza bundleId rifiutati", async () => {
    const calls: string[] = [];
    const mk = (d: { notificationType: string; originalTransactionId?: string | null; bundleId?: string | null; environment?: string | null }, allowSandbox = false) => ({
      expectedBundleId: "com.bucktrail.app",
      allowSandbox,
      verifySignedPayload: async () => d,
      setRevokedByPurchaseRef: async (ref: string) => {
        calls.push(ref);
      },
      nowIso: () => "2026-12-02T00:00:00.000Z",
    });
    const post = () => new Request("http://t", { method: "POST", body: JSON.stringify({ signedPayload: "ok" }) });
    const r1 = await handleAppleNotification(post(), mk({ notificationType: "REFUND", originalTransactionId: "o1", bundleId: "com.altra.app", environment: "Production" }));
    assert.equal(r1.status, 400);
    const r2 = await handleAppleNotification(post(), mk({ notificationType: "REFUND", originalTransactionId: "o2", bundleId: "com.bucktrail.app", environment: "Sandbox" }));
    assert.equal(r2.status, 400);
    const r3 = await handleAppleNotification(post(), mk({ notificationType: "REFUND", originalTransactionId: "o3", bundleId: null }));
    assert.equal(r3.status, 400);
    assert.equal(calls.length, 0);
    const r4 = await handleAppleNotification(post(), mk({ notificationType: "REFUND", originalTransactionId: "o4", bundleId: "com.bucktrail.app", environment: "Sandbox" }, true));
    assert.equal(r4.status, 200);
    assert.deepEqual(calls, ["o4"]);
  });

  await runTest("verify-purchase: acquisto già revocato non si riattiva (Apple e Google) -> 400 transaction_revoked", async () => {
    const db = makeStoreDb();
    const base: AppleTransactionClaims = {
      bundleId: "com.bucktrail.app",
      productId: "bucktrail.full",
      originalTransactionId: "orig-rev",
      ownershipType: "PURCHASED",
      environment: "Production",
      appAccountToken: "user-1",
    };
    const post = (body: Record<string, unknown>) =>
      new Request("http://t", { method: "POST", headers: { authorization: "Bearer jwt-u1" }, body: JSON.stringify(body) });
    const deps = makeDeps({ ...db, verifyAppleJws: async () => base });
    assert.equal((await handleVerifyPurchase(post({ platform: "apple", jws: "j" }), deps)).status, 200);
    // rimborso (come apple-notifications)
    const row = db.rows.get("user-1")!;
    db.rows.set("user-1", { ...row, revoked_at: "2026-12-02T00:00:00.000Z" });
    const r = await handleVerifyPurchase(post({ platform: "apple", jws: "j" }), deps);
    assert.equal(r.status, 400);
    assert.equal((await r.json()).error, "transaction_revoked");
    assert.equal(db.rows.get("user-1")!.revoked_at, "2026-12-02T00:00:00.000Z");
    // ripristino legittimo (REFUND_REVERSED) -> di nuovo ok
    db.rows.set("user-1", { ...db.rows.get("user-1")!, revoked_at: null });
    assert.equal((await handleVerifyPurchase(post({ platform: "apple", jws: "j" }), deps)).status, 200);

    // Google
    const gdb = makeStoreDb();
    const u1Hash = await sha256Hex("user-1");
    const g: GooglePurchaseInfo = {
      productId: "bucktrail.full", orderId: "GPA.REV", purchaseState: 0, acknowledgementState: 1,
      purchaseType: null, obfuscatedExternalAccountId: u1Hash, purchaseTimeMillis: String(Date.UTC(2026, 11, 1)),
    };
    const gdeps = makeDeps({ ...gdb, fetchGooglePurchase: async () => ({ ok: true, data: g }) });
    const gbody = { platform: "google", productId: "bucktrail.full", purchaseToken: "tok-rev" };
    assert.equal((await handleVerifyPurchase(post(gbody), gdeps)).status, 200);
    gdb.rows.set("user-1", { ...gdb.rows.get("user-1")!, revoked_at: "2026-12-02T00:00:00.000Z" });
    const rg = await handleVerifyPurchase(post(gbody), gdeps);
    assert.equal(rg.status, 400);
    assert.equal((await rg.json()).error, "transaction_revoked");
    assert.equal(gdb.rows.get("user-1")!.revoked_at, "2026-12-02T00:00:00.000Z");
  });

  await runTest("stress: corpo JSON null/array/numero -> 400 invalid_json, mai 500 (verify-purchase e apple-notifications)", async () => {
    for (const raw of ["null", "[]", "42", "\"x\"", "true"]) {
      const r = await handleVerifyPurchase(
        new Request("http://t", { method: "POST", headers: { authorization: "Bearer jwt-u1" }, body: raw }),
        makeDeps(),
      );
      assert.equal(r.status, 400, `verify-purchase ${raw}`);
      const n = await handleAppleNotification(new Request("http://t", { method: "POST", body: raw }), {
        expectedBundleId: "com.bucktrail.app",
        allowSandbox: false,
        verifySignedPayload: async () => null,
        setRevokedByPurchaseRef: async () => {},
        nowIso: () => "2026-12-02T00:00:00.000Z",
      });
      assert.equal(n.status, 400, `apple-notifications ${raw}`);
    }
  });

  await runTest("google-voided-sync: missing secret 401, GET 405, valid secret revokes voided orders", async () => {
    const revoked: Array<[string, string]> = [];
    const baseDeps = {
      expectedCronSecret: "super-secret-40-chars",
      nowMillis: () => Date.UTC(2026, 11, 2, 4, 0, 0),
      fetchVoidedPurchases: async () => ({
        ok: true as const,
        items: [{ orderId: "GPA.999", voidedTimeMillis: String(Date.UTC(2026, 11, 1, 12, 0, 0)) }],
      }),
      markRevokedByOrderId: async (orderId: string, iso: string) => {
        revoked.push([orderId, iso]);
      },
    };

    const rGet = await handleGoogleVoidedSync(new Request("http://t", { method: "GET" }), baseDeps);
    assert.equal(rGet.status, 405);

    const rUnauth = await handleGoogleVoidedSync(
      new Request("http://t", { method: "POST", headers: { "x-cron-secret": "wrong" } }),
      baseDeps,
    );
    assert.equal(rUnauth.status, 401);

    const rOk = await handleGoogleVoidedSync(
      new Request("http://t", { method: "POST", headers: { "x-cron-secret": "super-secret-40-chars" } }),
      baseDeps,
    );
    assert.equal(rOk.status, 200);
    assert.equal(revoked.length, 1);
    assert.equal(revoked[0][0], "GPA.999");
  });

  console.log("ALL S-92h SERVER TESTS PASSED");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
