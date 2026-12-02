// S-92 · Verifica JWS Apple (StoreKit 2 / App Store Server Notifications V2) con catena completa.
// Solo node:crypto (Deno Edge Runtime e Node 26): nessuna dipendenza esterna.
// Controlli: alg ES256; x5c con >= 2 certificati; ognuno firmato dal successivo; validità temporale di
// tutti; OID Apple (foglia 1.2.840.113635.100.6.11.1, intermedio 1.2.840.113635.100.6.2.1); la catena
// deve terminare nella radice Apple Root CA - G3 incorporata (SHA-256 fissato); firma ES256 col certificato foglia.

import crypto from "node:crypto";

// Apple Root CA - G3 (https://www.apple.com/certificateauthority/AppleRootCA-G3.cer), DER in base64.
// Scaduta il 2039-04-30. Per verificarla: openssl x509 -inform der -noout -fingerprint -sha256
export const APPLE_ROOT_CA_G3_DER_B64 =
  "MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==";
// Impronta SHA-256 pubblicata da Apple (hex minuscolo, senza due punti).
export const APPLE_ROOT_CA_G3_SHA256 =
  "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";

// OID in DER (tag 06 + lunghezza + contenuto)
const OID_LEAF = Buffer.from("060a2a864886f76364060b01", "hex"); // 1.2.840.113635.100.6.11.1
const OID_INTERMEDIATE = Buffer.from("060a2a864886f76364060201", "hex"); // 1.2.840.113635.100.6.2.1

export interface AppleJwsOptions {
  /** Radici fidate (DER base64). Default: solo Apple Root CA - G3. Iniettabile nei test. */
  trustedRootsDerB64?: string[];
  /** Impronte SHA-256 ammesse per le radici; default quella Apple. Nei test si passa quella della CA di prova. */
  trustedRootSha256?: string[];
  now?: () => Date;
}

function b64urlToBuf(s: string): Buffer {
  return Buffer.from(s, "base64url");
}

function sha256Hex(buf: Buffer): string {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function validNow(c: crypto.X509Certificate, now: Date): boolean {
  return now >= new Date(c.validFrom) && now <= new Date(c.validTo);
}

/** Verifica la catena x5c; true solo se tutto è corretto. */
export function verifyAppleChain(x5c: unknown, opts: AppleJwsOptions = {}): crypto.X509Certificate | null {
  try {
    if (!Array.isArray(x5c) || x5c.length < 2 || x5c.length > 5) return null;
    if (!x5c.every((c) => typeof c === "string" && c.length > 0)) return null;
    const now = (opts.now ?? (() => new Date()))();
    const rootB64s = opts.trustedRootsDerB64 ?? [APPLE_ROOT_CA_G3_DER_B64];
    const rootHashes = (opts.trustedRootSha256 ?? [APPLE_ROOT_CA_G3_SHA256]).map((h) => h.toLowerCase());

    // radici fidate: devono avere l'impronta fissata
    const roots = rootB64s.map((b) => new crypto.X509Certificate(Buffer.from(b, "base64")));
    const trustedRoots = roots.filter((r) => rootHashes.includes(sha256Hex(r.raw)));
    if (trustedRoots.length === 0) return null;

    const chain = (x5c as string[]).map((b) => new crypto.X509Certificate(Buffer.from(b, "base64")));

    // l'ultimo certificato è la radice fidata, oppure un intermedio firmato da una radice fidata
    const last = chain[chain.length - 1];
    let anchor = trustedRoots.find((r) => r.raw.equals(last.raw));
    const full = [...chain];
    if (anchor) {
      // già la radice in coda
    } else {
      anchor = trustedRoots.find((r) => last.verify(r.publicKey) && last.checkIssued(r));
      if (!anchor) return null;
      full.push(anchor);
    }

    for (let i = 0; i < full.length; i++) {
      if (!validNow(full[i], now)) return null;
      if (i < full.length - 1) {
        const next = full[i + 1];
        if (!full[i].checkIssued(next) || !full[i].verify(next.publicKey)) return null;
      }
    }
    // la radice deve essere autofirmata
    const rootCert = full[full.length - 1];
    if (!rootCert.verify(rootCert.publicKey)) return null;

    // OID Apple: foglia = primo, intermedio = secondo (la radice può coincidere con il secondo solo se x5c = [foglia, radice]: rifiutato)
    if (full.length < 3) return null;
    if (full[0].raw.indexOf(OID_LEAF) < 0) return null;
    if (full[1].raw.indexOf(OID_INTERMEDIATE) < 0) return null;

    return chain[0];
  } catch {
    return null;
  }
}

/** Verifica un JWS Apple: catena completa + firma ES256. Ritorna il payload o null. */
export function verifyAppleJwsPayload(
  jws: string,
  opts: AppleJwsOptions = {},
): Record<string, unknown> | null {
  try {
    const parts = jws.split(".");
    if (parts.length !== 3) return null;
    const header = JSON.parse(b64urlToBuf(parts[0]).toString("utf8"));
    if (header.alg !== "ES256") return null;
    const leaf = verifyAppleChain(header.x5c, opts);
    if (!leaf) return null;
    const ok = crypto.verify(
      "sha256",
      Buffer.from(`${parts[0]}.${parts[1]}`, "utf8"),
      { key: leaf.publicKey, dsaEncoding: "ieee-p1363" },
      b64urlToBuf(parts[2]),
    );
    if (!ok) return null;
    const payload = JSON.parse(b64urlToBuf(parts[1]).toString("utf8"));
    return payload && typeof payload === "object" ? (payload as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}
