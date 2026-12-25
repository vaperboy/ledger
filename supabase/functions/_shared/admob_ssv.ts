export const ADMOB_KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";

export class AdMobSSVError extends Error {}

export type AdMobKey = { keyId: number | string; base64: string };

export type AdMobReward = { transactionId: string; userId: string; claim: string; adUnit: string; keyId: string };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const CLAIM = /^[A-Za-z0-9-]{8,64}$/;

function fromBase64(s: string): Uint8Array {
  const plain = s.replace(/-/g, "+").replace(/_/g, "/").replace(/\s+/g, "");
  const padded = plain + "=".repeat((4 - (plain.length % 4)) % 4);
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function integer(der: Uint8Array, at: number): { value: Uint8Array; next: number } {
  if (der[at] !== 0x02) throw new AdMobSSVError("signature");
  const len = der[at + 1];
  if (len & 0x80 || at + 2 + len > der.length) throw new AdMobSSVError("signature");
  let value = der.subarray(at + 2, at + 2 + len);
  while (value.length > 32 && value[0] === 0) value = value.subarray(1);
  if (value.length > 32) throw new AdMobSSVError("signature");
  const out = new Uint8Array(32);
  out.set(value, 32 - value.length);
  return { value: out, next: at + 2 + len };
}

export function derToRaw(der: Uint8Array): Uint8Array {
  if (der.length < 8 || der[0] !== 0x30) throw new AdMobSSVError("signature");
  let at = 2;
  if (der[1] & 0x80) at = 2 + (der[1] & 0x7f);
  const r = integer(der, at);
  const s = integer(der, r.next);
  const raw = new Uint8Array(64);
  raw.set(r.value, 0);
  raw.set(s.value, 32);
  return raw;
}

export function signedPart(rawQuery: string): { message: string; signature: string; keyId: string } {
  const query = rawQuery.startsWith("?") ? rawQuery.slice(1) : rawQuery;
  const cut = query.indexOf("&signature=");
  if (cut <= 0) throw new AdMobSSVError("unsigned");
  const tail = new URLSearchParams(query.slice(cut + 1));
  const signature = tail.get("signature") ?? "";
  const keyId = tail.get("key_id") ?? "";
  if (!signature || !keyId) throw new AdMobSSVError("unsigned");
  return { message: query.slice(0, cut), signature, keyId };
}

export function ownAdUnit(adUnit: string, allowed: string): boolean {
  return allowed.split(",").map((unit) => unit.trim()).filter((unit) => unit !== "").includes(adUnit);
}

export async function verifyAdMobReward(rawQuery: string, keys: AdMobKey[]): Promise<AdMobReward> {
  const { message, signature, keyId } = signedPart(rawQuery);
  const key = keys.find((k) => String(k.keyId) === keyId);
  if (!key) throw new AdMobSSVError("unknown_key");
  const publicKey = await crypto.subtle.importKey("spki", fromBase64(key.base64), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, derToRaw(fromBase64(signature)), new TextEncoder().encode(message));
  if (!ok) throw new AdMobSSVError("bad_signature");
  const fields = new URLSearchParams(message);
  const transactionId = fields.get("transaction_id") ?? "";
  const userId = (fields.get("user_id") ?? "").toLowerCase();
  const claim = fields.get("custom_data") ?? "";
  if (!transactionId || transactionId.length > 128 || !UUID.test(userId) || !CLAIM.test(claim)) throw new AdMobSSVError("fields");
  return { transactionId, userId, claim, adUnit: (fields.get("ad_unit") ?? "").slice(0, 128), keyId };
}
