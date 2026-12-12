import { appId, clientDataHash, decodeCbor, verifyAssertion, verifyAttestation } from "./app_attest.ts";

const dir = await Deno.makeTempDir();
const sh = async (args: string[], stdin?: string): Promise<string> => {
  const p = new Deno.Command("openssl", { args, cwd: dir, stdin: stdin ? "piped" : "null", stdout: "piped", stderr: "piped" }).spawn();
  if (stdin) { const w = p.stdin.getWriter(); await w.write(new TextEncoder().encode(stdin)); await w.close(); }
  const out = await p.output();
  if (!out.success) throw new Error(new TextDecoder().decode(out.stderr));
  return new TextDecoder().decode(out.stdout);
};

const cbor = (v: unknown): number[] => {
  const head = (major: number, n: number): number[] => (n < 24 ? [(major << 5) | n] : n < 256 ? [(major << 5) | 24, n] : [(major << 5) | 25, n >> 8, n & 255]);
  if (typeof v === "string") { const b = [...new TextEncoder().encode(v)]; return [...head(3, b.length), ...b]; }
  if (v instanceof Uint8Array) return [...head(2, v.length), ...v];
  if (Array.isArray(v)) return [...head(4, v.length), ...v.flatMap(cbor)];
  const entries = Object.entries(v as Record<string, unknown>);
  return [...head(5, entries.length), ...entries.flatMap(([k, x]) => [...cbor(k), ...cbor(x)])];
};

const sha = async (d: Uint8Array): Promise<Uint8Array> => new Uint8Array(await crypto.subtle.digest("SHA-256", d));
const cat = (...p: Uint8Array[]): Uint8Array => Uint8Array.from(p.flatMap((x) => [...x]));
const der = async (file: string): Promise<Uint8Array> => new Uint8Array(await Deno.readFile(`${dir}/${file}`));
const hexBytes = (h: string): Uint8Array => Uint8Array.from(h.match(/../g)!.map((x) => parseInt(x, 16)));
const b64 = (b: Uint8Array): string => btoa(String.fromCharCode(...b));

await sh(["ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", "root.key"]);
await sh(["req", "-x509", "-new", "-key", "root.key", "-sha384", "-days", "3000", "-subj", "/CN=Test Root", "-out", "root.pem"]);
await sh(["ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", "mid.key"]);
await sh(["req", "-new", "-key", "mid.key", "-subj", "/CN=Test Mid", "-out", "mid.csr"]);
await Deno.writeTextFile(`${dir}/ca.cnf`, "basicConstraints=critical,CA:TRUE\n");
await sh(["x509", "-req", "-in", "mid.csr", "-CA", "root.pem", "-CAkey", "root.key", "-CAcreateserial", "-sha384", "-days", "2000", "-extfile", "ca.cnf", "-out", "mid.pem"]);
await sh(["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", "leaf.key"]);
await sh(["pkcs8", "-topk8", "-nocrypt", "-in", "leaf.key", "-out", "leaf.p8"]);
await sh(["ec", "-in", "leaf.key", "-pubout", "-outform", "DER", "-out", "leaf.pub.der"]);
const spki = await der("leaf.pub.der");
const point = spki.subarray(spki.length - 65);
const keyHash = await sha(point);
const keyId = b64(keyHash);
const team = "TEAM123456";
const bundle = "com.example.ledger";
const id = appId(team, bundle);
const enc = (s: string): Uint8Array => new TextEncoder().encode(s);
const counterBytes = (n: number): Uint8Array => Uint8Array.from([0, 0, n >> 8, n & 255]);

const aaguid = cat(enc("appattest"), new Uint8Array(7));
const credLen = Uint8Array.from([0, 32]);
const authData = cat(await sha(enc(id)), Uint8Array.from([0x40]), counterBytes(0), aaguid, credLen, keyHash);
const challenge = "challenge-abc";
const user = "11111111-2222-3333-4444-555555555555";
const nonce = await sha(cat(authData, await clientDataHash(challenge, user)));
const nonceHex = [...nonce].map((x) => x.toString(16).padStart(2, "0")).join("");
await Deno.writeTextFile(`${dir}/leaf.cnf`, `1.2.840.113635.100.8.2=DER:3024A122` + `0420${nonceHex}\n`);
await sh(["req", "-new", "-key", "leaf.key", "-subj", "/CN=Leaf", "-out", "leaf.csr"]);
await sh(["x509", "-req", "-in", "leaf.csr", "-CA", "mid.pem", "-CAkey", "mid.key", "-CAcreateserial", "-sha256", "-days", "1000", "-extfile", "leaf.cnf", "-out", "leaf.pem"]);
await sh(["x509", "-in", "leaf.pem", "-outform", "DER", "-out", "leaf.der"]);
await sh(["x509", "-in", "mid.pem", "-outform", "DER", "-out", "mid.der"]);
const rootPem = await Deno.readTextFile(`${dir}/root.pem`);

const leafDer = await der("leaf.der");
const midDer = await der("mid.der");
const attestation = (over: { auth?: Uint8Array; fmt?: string } = {}): Uint8Array =>
  Uint8Array.from(cbor({ fmt: over.fmt ?? "apple-appattest", attStmt: { x5c: [leafDer, midDer], receipt: new Uint8Array([1, 2, 3]) }, authData: over.auth ?? authData }));
const base = { keyId, challenge, userId: user, appId: id, allowDevelopment: false, rootPem };

const rejects = async (p: Promise<unknown>, why: string): Promise<void> => {
  try { await p; } catch (e) { if ((e as Error).message === why) return; throw new Error(`expected ${why} got ${(e as Error).message}`); }
  throw new Error(`accepted, expected ${why}`);
};

Deno.test("attestation from a good chain is accepted and yields the key", async () => {
  const got = await verifyAttestation(attestation(), base);
  if (got.keyId !== keyId || got.environment !== "production" || got.publicKey !== b64(spki)) throw new Error("wrong result");
});

Deno.test("attestation is refused when anything is off", async () => {
  await rejects(verifyAttestation(attestation(), { ...base, challenge: "other" }), "nonce");
  await rejects(verifyAttestation(attestation(), { ...base, userId: "someone-else" }), "nonce");
  await rejects(verifyAttestation(attestation(), { ...base, appId: "OTHER.com.x" }), "app_id");
  await rejects(verifyAttestation(attestation(), { ...base, keyId: b64(new Uint8Array(32)) }), "key_id");
  await rejects(verifyAttestation(attestation({ fmt: "packed" }), base), "format");
  await rejects(verifyAttestation(attestation(), { ...base, rootPem: await Deno.readTextFile(`${dir}/mid.pem`) }), "chain");
  await rejects(verifyAttestation(attestation(), { ...base, now: Date.now() + 1e13 }), "expired");
  await rejects(verifyAttestation(Uint8Array.from([1, 2, 3]), base), "format");
});

Deno.test("development environment needs the switch", async () => {
  const devAuth = cat(await sha(enc(id)), Uint8Array.from([0x40]), counterBytes(0), enc("appattestdevelop"), credLen, keyHash);
  const devNonce = [...await sha(cat(devAuth, await clientDataHash(challenge, user)))].map((x) => x.toString(16).padStart(2, "0")).join("");
  await Deno.writeTextFile(`${dir}/dev.cnf`, `1.2.840.113635.100.8.2=DER:3024A1220420${devNonce}\n`);
  await sh(["x509", "-req", "-in", "leaf.csr", "-CA", "mid.pem", "-CAkey", "mid.key", "-CAcreateserial", "-sha256", "-days", "1000", "-extfile", "dev.cnf", "-out", "dev.pem"]);
  await sh(["x509", "-in", "dev.pem", "-outform", "DER", "-out", "dev.der"]);
  const devAtt = Uint8Array.from(cbor({ fmt: "apple-appattest", attStmt: { x5c: [await der("dev.der"), midDer], receipt: new Uint8Array(1) }, authData: devAuth }));
  await rejects(verifyAttestation(devAtt, base), "environment");
  const got = await verifyAttestation(devAtt, { ...base, allowDevelopment: true });
  if (got.environment !== "development") throw new Error("wrong environment");
});

const sign = async (data: Uint8Array): Promise<Uint8Array> => {
  const key = await crypto.subtle.importKey("pkcs8", pem2der(await Deno.readTextFile(`${dir}/leaf.p8`)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, data));
  const trim = (x: Uint8Array): number[] => { let i = 0; while (i < x.length - 1 && x[i] === 0) i++; const t = [...x.subarray(i)]; return t[0] & 0x80 ? [0, ...t] : t; };
  const r = trim(raw.subarray(0, 32)), s = trim(raw.subarray(32));
  return Uint8Array.from([0x30, 4 + r.length + s.length, 2, r.length, ...r, 2, s.length, ...s]);
};
const pem2der = (pem: string): Uint8Array => Uint8Array.from(atob(pem.replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));

const assertionFor = async (counter: number, ch: string, double: boolean): Promise<Uint8Array> => {
  const auth = cat(await sha(enc(id)), Uint8Array.from([0x40]), counterBytes(counter));
  const message = cat(auth, await clientDataHash(ch, user));
  const signature = await sign(double ? await sha(message) : message);
  return Uint8Array.from(cbor({ signature, authenticatorData: auth }));
};

Deno.test("assertions verify for either hashing reading and refuse replays and wrong bindings", async () => {
  const opts = { publicKey: b64(spki), storedCounter: 0, challenge: "ch-1", userId: user, appId: id };
  if (await verifyAssertion(await assertionFor(1, "ch-1", false), opts) !== 1) throw new Error("counter");
  if (await verifyAssertion(await assertionFor(4, "ch-1", true), opts) !== 4) throw new Error("counter");
  await rejects(verifyAssertion(await assertionFor(1, "ch-1", false), { ...opts, storedCounter: 1 }), "counter");
  await rejects(verifyAssertion(await assertionFor(2, "ch-1", false), { ...opts, challenge: "ch-2" }), "signature");
  await rejects(verifyAssertion(await assertionFor(2, "ch-1", false), { ...opts, userId: "x" }), "signature");
  await rejects(verifyAssertion(await assertionFor(2, "ch-1", false), { ...opts, appId: "A.b" }), "app_id");
});

Deno.test("cbor decoder reads maps, arrays, bytes and integers", () => {
  const got = decodeCbor(Uint8Array.from([0xa3, 0x61, 0x61, 0x18, 0xc8, 0x61, 0x62, 0x82, 0x01, 0x20, 0x61, 0x63, 0x43, 1, 2, 3])) as Record<string, unknown>;
  if (got.a !== 200 || (got.b as number[])[1] !== -1 || (got.c as Uint8Array).length !== 3) throw new Error("bad decode");
});
