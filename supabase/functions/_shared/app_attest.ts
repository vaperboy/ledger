import { b64, type Cert, key, parseCert, rawSignature, tlv } from "./apple_jws.ts";

export const APP_ATTEST_ROOT_PEM = `-----BEGIN CERTIFICATE-----
MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYw
JAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwK
QXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNa
Fw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlv
biBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9y
bmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdh
NbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9au
Yen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/
MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYw
CgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn
53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijV
oyFraWVIyd/dganmrduC1bmTBGwD
-----END CERTIFICATE-----`;

export class AttestError extends Error {}

type Cbor = number | string | boolean | null | Uint8Array | Cbor[] | { [k: string]: Cbor };

export function decodeCbor(bytes: Uint8Array): Cbor {
  let at = 0;
  const read = (): Cbor => {
    if (at >= bytes.length) throw new AttestError("cbor");
    const head = bytes[at++];
    const major = head >> 5;
    const info = head & 31;
    let len = info;
    if (info === 24) len = bytes[at++];
    else if (info === 25) { len = (bytes[at] << 8) | bytes[at + 1]; at += 2; }
    else if (info === 26) { len = bytes[at] * 16777216 + ((bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]); at += 4; }
    else if (info === 27) { len = 0; for (let i = 0; i < 8; i++) len = len * 256 + bytes[at + i]; at += 8; }
    else if (info > 27) throw new AttestError("cbor");
    if (major === 0) return len;
    if (major === 1) return -1 - len;
    if (major === 2 || major === 3) {
      if (at + len > bytes.length) throw new AttestError("cbor");
      const part = bytes.slice(at, at + len);
      at += len;
      return major === 2 ? part : new TextDecoder().decode(part);
    }
    if (major === 4) {
      const out: Cbor[] = [];
      for (let i = 0; i < len; i++) out.push(read());
      return out;
    }
    if (major === 5) {
      const out: { [k: string]: Cbor } = {};
      for (let i = 0; i < len; i++) {
        const k = read();
        if (typeof k !== "string") throw new AttestError("cbor");
        out[k] = read();
      }
      return out;
    }
    if (major === 7) return info === 20 ? false : info === 21 ? true : null;
    throw new AttestError("cbor");
  };
  return read();
}

const sha256 = async (data: Uint8Array): Promise<Uint8Array> => new Uint8Array(await crypto.subtle.digest("SHA-256", data));

const concat = (...parts: Uint8Array[]): Uint8Array => {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) { out.set(p, at); at += p.length; }
  return out;
};

const equal = (a: Uint8Array, b: Uint8Array): boolean => a.length === b.length && a.every((v, i) => v === b[i]);

const indexOf = (b: Uint8Array, ref: number[]): number => {
  outer: for (let i = 0; i + ref.length <= b.length; i++) {
    for (let j = 0; j < ref.length; j++) if (b[i + j] !== ref[j]) continue outer;
    return i;
  }
  return -1;
};

const text = (s: string): Uint8Array => new TextEncoder().encode(s);

export const pemToDer = (pem: string): Uint8Array => b64(pem.replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, ""));

export const clientDataHash = (challenge: string, userId: string): Promise<Uint8Array> => sha256(text(`${challenge}|${userId}`));

export const appId = (teamId: string, bundleId: string): string => `${teamId}.${bundleId}`;

const NONCE_OID = [0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x08, 0x02];
const AAGUID_PRODUCTION = [...text("appattest"), 0, 0, 0, 0, 0, 0, 0];
const AAGUID_DEVELOPMENT = [...text("appattestdevelop")];

async function checkLink(child: Cert, issuer: Cert, now: number): Promise<void> {
  if (now < child.notBefore || now > child.notAfter) throw new AttestError("expired");
  const size = issuer.curve === "P-384" ? 48 : 32;
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: child.sigHash }, await key(issuer), rawSignature(child.sig, size), child.tbs);
  if (!ok) throw new AttestError("chain");
}

export type Attested = { keyId: string; publicKey: string; environment: "production" | "development" };

export async function verifyAttestation(
  attestation: Uint8Array,
  opts: { keyId: string; challenge: string; userId: string; appId: string; allowDevelopment: boolean; rootPem?: string; now?: number },
): Promise<Attested> {
  const now = opts.now ?? Date.now();
  const top = decodeCbor(attestation) as { fmt?: Cbor; attStmt?: { x5c?: Cbor[] }; authData?: Cbor };
  if (top?.fmt !== "apple-appattest" || !(top.authData instanceof Uint8Array) || !Array.isArray(top.attStmt?.x5c) || top.attStmt!.x5c!.length !== 2) throw new AttestError("format");
  const chain = top.attStmt!.x5c!.map((c) => {
    if (!(c instanceof Uint8Array)) throw new AttestError("format");
    return parseCert(c);
  });
  const root = parseCert(pemToDer(opts.rootPem ?? APP_ATTEST_ROOT_PEM));
  await checkLink(chain[0], chain[1], now);
  await checkLink(chain[1], root, now);
  await checkLink(root, root, now);
  const authData = top.authData;
  const clientHash = await clientDataHash(opts.challenge, opts.userId);
  const nonce = await sha256(concat(authData, clientHash));
  const leaf = chain[0];
  let p = indexOf(leaf.der, NONCE_OID);
  if (p < 0) throw new AttestError("nonce");
  p += NONCE_OID.length;
  while (leaf.der[p] === 0x01) p = tlv(leaf.der, p).next;
  const wrapper = tlv(leaf.der, p);
  if (wrapper.tag !== 0x04) throw new AttestError("nonce");
  const embedded = leaf.der.subarray(wrapper.start, wrapper.end);
  if (!equal(embedded.subarray(embedded.length - 32), nonce)) throw new AttestError("nonce");
  const point = leaf.spki.subarray(leaf.spki.length - 65);
  if (leaf.curve !== "P-256" || point[0] !== 4) throw new AttestError("key");
  const keyHash = await sha256(point);
  if (!equal(keyHash, b64(opts.keyId))) throw new AttestError("key_id");
  if (authData.length < 55) throw new AttestError("auth_data");
  if (!equal(authData.subarray(0, 32), await sha256(text(opts.appId)))) throw new AttestError("app_id");
  const counter = new DataView(authData.buffer, authData.byteOffset + 33, 4).getUint32(0);
  if (counter !== 0) throw new AttestError("counter");
  const aaguid = authData.subarray(37, 53);
  const production = equal(aaguid, Uint8Array.from(AAGUID_PRODUCTION));
  const development = equal(aaguid, Uint8Array.from(AAGUID_DEVELOPMENT));
  if (!production && !(development && opts.allowDevelopment)) throw new AttestError("environment");
  const credLen = new DataView(authData.buffer, authData.byteOffset + 53, 2).getUint16(0);
  if (!equal(authData.subarray(55, 55 + credLen), keyHash)) throw new AttestError("credential");
  let bin = "";
  leaf.spki.forEach((c) => (bin += String.fromCharCode(c)));
  return { keyId: opts.keyId, publicKey: btoa(bin), environment: production ? "production" : "development" };
}

export async function verifyAssertion(
  assertion: Uint8Array,
  opts: { publicKey: string; storedCounter: number; challenge: string; userId: string; appId: string },
): Promise<number> {
  const top = decodeCbor(assertion) as { signature?: Cbor; authenticatorData?: Cbor };
  if (!(top?.signature instanceof Uint8Array) || !(top.authenticatorData instanceof Uint8Array) || top.authenticatorData.length < 37) throw new AttestError("format");
  const authData = top.authenticatorData;
  if (!equal(authData.subarray(0, 32), await sha256(text(opts.appId)))) throw new AttestError("app_id");
  const counter = new DataView(authData.buffer, authData.byteOffset + 33, 4).getUint32(0);
  if (counter <= opts.storedCounter) throw new AttestError("counter");
  const message = concat(authData, await clientDataHash(opts.challenge, opts.userId));
  const imported = await crypto.subtle.importKey("spki", b64(opts.publicKey), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  const sig = rawSignature(top.signature, 32);
  const single = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, imported, sig, message);
  const double = single ? true : await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, imported, sig, await sha256(message));
  if (!double) throw new AttestError("signature");
  return counter;
}
