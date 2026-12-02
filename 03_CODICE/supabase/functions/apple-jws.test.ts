// S-92 · Test verifica catena Apple JWS con catene finte generate con openssl (CA di prova iniettata come radice).
// Esecuzione: node --experimental-strip-types 03_CODICE/supabase/functions/apple-jws.test.ts

import assert from "node:assert/strict";
import crypto from "node:crypto";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  APPLE_ROOT_CA_G3_DER_B64,
  APPLE_ROOT_CA_G3_SHA256,
  verifyAppleJwsPayload,
} from "./_shared/apple-jws.ts";

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "s92-jws-"));
const ossl = (...args: string[]) => execFileSync("openssl", args, { cwd: dir, stdio: "pipe" });

interface Pki { rootDer: string; interDer: string; leafDer: string; leafKeyPem: string }

function makePki(tag: string, opts: { leafOid?: boolean; interOid?: boolean; leafDays?: number } = {}): Pki {
  const { leafOid = true, interOid = true, leafDays = 30 } = opts;
  const f = (n: string) => `${tag}-${n}`;
  for (const n of ["root", "inter", "leaf"]) ossl("ecparam", "-name", "secp256r1", "-genkey", "-noout", "-out", f(`${n}.key`));
  ossl("req", "-x509", "-new", "-key", f("root.key"), "-subj", "/CN=Test Root", "-days", "3650", "-sha256", "-out", f("root.pem"),
    "-addext", "basicConstraints=critical,CA:TRUE");
  fs.writeFileSync(path.join(dir, f("inter.ext")),
    `basicConstraints=critical,CA:TRUE\n${interOid ? "1.2.840.113635.100.6.2.1=DER:0500\n" : ""}`);
  ossl("req", "-new", "-key", f("inter.key"), "-subj", "/CN=Test Inter", "-out", f("inter.csr"));
  ossl("x509", "-req", "-in", f("inter.csr"), "-CA", f("root.pem"), "-CAkey", f("root.key"), "-CAcreateserial",
    "-days", "3000", "-sha256", "-extfile", f("inter.ext"), "-out", f("inter.pem"));
  fs.writeFileSync(path.join(dir, f("leaf.ext")), leafOid ? "1.2.840.113635.100.6.11.1=DER:0500\n" : "basicConstraints=CA:FALSE\n");
  ossl("req", "-new", "-key", f("leaf.key"), "-subj", "/CN=Test Leaf", "-out", f("leaf.csr"));
  ossl("x509", "-req", "-in", f("leaf.csr"), "-CA", f("inter.pem"), "-CAkey", f("inter.key"), "-CAcreateserial",
    "-days", String(leafDays), "-sha256", "-extfile", f("leaf.ext"), "-out", f("leaf.pem"));
  const der = (n: string) => new crypto.X509Certificate(fs.readFileSync(path.join(dir, f(`${n}.pem`)))).raw.toString("base64");
  return { rootDer: der("root"), interDer: der("inter"), leafDer: der("leaf"), leafKeyPem: fs.readFileSync(path.join(dir, f("leaf.key")), "utf8") };
}

function sign(pki: Pki, x5c: string[], payload: Record<string, unknown>, keyPem = pki.leafKeyPem): string {
  const h = Buffer.from(JSON.stringify({ alg: "ES256", x5c })).toString("base64url");
  const p = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.sign("sha256", Buffer.from(`${h}.${p}`), { key: keyPem, dsaEncoding: "ieee-p1363" });
  return `${h}.${p}.${sig.toString("base64url")}`;
}

const sha = (b64: string) => crypto.createHash("sha256").update(Buffer.from(b64, "base64")).digest("hex");
const optsFor = (pki: Pki, now?: Date) => ({
  trustedRootsDerB64: [pki.rootDer],
  trustedRootSha256: [sha(pki.rootDer)],
  now: now ? () => now : undefined,
});
const claims = { bundleId: "com.bucktrail.app", productId: "bucktrail.full" };

function test(name: string, fn: () => void) {
  fn();
  console.log(`PASS: ${name}`);
}

try {
  const good = makePki("good");
  test("apple-jws: Apple Root CA G3 incorporata ha l'impronta fissata", () => {
    assert.equal(sha(APPLE_ROOT_CA_G3_DER_B64), APPLE_ROOT_CA_G3_SHA256);
  });
  test("apple-jws: catena valida (con radice in coda) accettata", () => {
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good))?.bundleId, "com.bucktrail.app");
  });
  test("apple-jws: catena valida senza radice in x5c accettata (radice aggiunta dalla fidata)", () => {
    const jws = sign(good, [good.leafDer, good.interDer], claims);
    assert.ok(verifyAppleJwsPayload(jws, optsFor(good)));
  });
  test("apple-jws: con la radice Apple vera, una catena di prova è rifiutata", () => {
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws), null);
  });
  test("apple-jws: certificato autogenerato (solo foglia duplicata) rifiutato", () => {
    const self = makePki("self");
    const jws = sign(self, [self.leafDer, self.leafDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(jws), null);
  });
  test("apple-jws: catena di un'altra CA rifiutata anche se completa", () => {
    const other = makePki("other");
    const jws = sign(other, [other.leafDer, other.interDer, other.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good)), null);
  });
  test("apple-jws: firma di un'altra chiave rifiutata", () => {
    const other = makePki("other2");
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims, other.leafKeyPem);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good)), null);
  });
  test("apple-jws: payload manomesso rifiutato", () => {
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims);
    const [h, , s] = jws.split(".");
    const p = Buffer.from(JSON.stringify({ ...claims, productId: "altro" })).toString("base64url");
    assert.equal(verifyAppleJwsPayload(`${h}.${p}.${s}`, optsFor(good)), null);
  });
  test("apple-jws: intermedio e foglia scambiati rifiutati", () => {
    const jws = sign(good, [good.interDer, good.leafDer, good.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good)), null);
  });
  test("apple-jws: OID Apple mancanti rifiutati", () => {
    const noLeaf = makePki("noleaf", { leafOid: false });
    assert.equal(verifyAppleJwsPayload(sign(noLeaf, [noLeaf.leafDer, noLeaf.interDer, noLeaf.rootDer], claims), optsFor(noLeaf)), null);
    const noInter = makePki("nointer", { interOid: false });
    assert.equal(verifyAppleJwsPayload(sign(noInter, [noInter.leafDer, noInter.interDer, noInter.rootDer], claims), optsFor(noInter)), null);
  });
  test("apple-jws: certificato scaduto / non ancora valido rifiutato", () => {
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good, new Date(Date.now() + 40 * 86400_000))), null);
    assert.equal(verifyAppleJwsPayload(jws, optsFor(good, new Date(Date.now() - 86400_000))), null);
  });
  test("apple-jws: radice con impronta diversa da quella fissata rifiutata", () => {
    const jws = sign(good, [good.leafDer, good.interDer, good.rootDer], claims);
    assert.equal(verifyAppleJwsPayload(jws, { trustedRootsDerB64: [good.rootDer], trustedRootSha256: [APPLE_ROOT_CA_G3_SHA256] }), null);
  });
  test("apple-jws: alg diverso, x5c assente, input spazzatura rifiutati", () => {
    const h = Buffer.from(JSON.stringify({ alg: "none" })).toString("base64url");
    assert.equal(verifyAppleJwsPayload(`${h}.e30.x`, optsFor(good)), null);
    const h2 = Buffer.from(JSON.stringify({ alg: "ES256" })).toString("base64url");
    assert.equal(verifyAppleJwsPayload(`${h2}.e30.x`, optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload("abc", optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload("", optsFor(good)), null);
  });
  test("apple-jws: stress, x5c troppo lungo / non stringhe / header spazzatura / input enorme rifiutati senza eccezioni", () => {
    const mk = (hdr: unknown) => `${Buffer.from(JSON.stringify(hdr)).toString("base64url")}.e30.AAAA`;
    const chain = [good.leafDer, good.interDer, good.rootDer];
    assert.equal(verifyAppleJwsPayload(mk({ alg: "ES256", x5c: [...chain, ...chain] }), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(mk({ alg: "ES256", x5c: [1, 2, 3] }), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(mk({ alg: "ES256", x5c: ["", "", ""] }), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(mk({ alg: "ES256", x5c: ["not-base64!!", "@@"] }), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(mk(null), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload(mk([]), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload("a.b.c.d", optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload("x".repeat(2_000_000), optsFor(good)), null);
    assert.equal(verifyAppleJwsPayload("\u0000.\u{1F600}.\uFFFF", optsFor(good)), null);
  });
  console.log("ALL APPLE-JWS TESTS PASSED");
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
