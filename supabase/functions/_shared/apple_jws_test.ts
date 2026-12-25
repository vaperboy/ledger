import { APP_BUNDLE_ID, verifyAppleTransaction } from "./apple_jws.ts";

const dir = await Deno.makeTempDir();
const sh = async (args: string[]): Promise<void> => {
  const out = await new Deno.Command("openssl", { args, cwd: dir, stdout: "piped", stderr: "piped" }).output();
  if (!out.success) throw new Error(new TextDecoder().decode(out.stderr));
};
const file = async (name: string): Promise<Uint8Array> => new Uint8Array(await Deno.readFile(`${dir}/${name}`));
const std = (b: Uint8Array): string => btoa(String.fromCharCode(...b));
const url = (b: Uint8Array): string => std(b).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const hex = (b: ArrayBuffer): string => Array.from(new Uint8Array(b), (x) => x.toString(16).padStart(2, "0")).join("");

await sh(["ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", "root.key"]);
await sh(["req", "-x509", "-new", "-key", "root.key", "-sha384", "-days", "3000", "-subj", "/CN=Test Root", "-out", "root.pem"]);
await sh(["ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", "mid.key"]);
await sh(["req", "-new", "-key", "mid.key", "-subj", "/CN=Test Mid", "-out", "mid.csr"]);
await Deno.writeTextFile(`${dir}/mid.cnf`, "basicConstraints=critical,CA:TRUE\n1.2.840.113635.100.6.2.1=ASN1:NULL\n");
await sh(["x509", "-req", "-in", "mid.csr", "-CA", "root.pem", "-CAkey", "root.key", "-CAcreateserial", "-sha384", "-days", "2000", "-extfile", "mid.cnf", "-out", "mid.pem"]);
await sh(["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", "leaf.key"]);
await sh(["pkcs8", "-topk8", "-nocrypt", "-in", "leaf.key", "-out", "leaf.p8"]);
await sh(["req", "-new", "-key", "leaf.key", "-subj", "/CN=Leaf", "-out", "leaf.csr"]);
await Deno.writeTextFile(`${dir}/leaf.cnf`, "1.2.840.113635.100.6.11.1=ASN1:NULL\n");
await sh(["x509", "-req", "-in", "leaf.csr", "-CA", "mid.pem", "-CAkey", "mid.key", "-CAcreateserial", "-sha256", "-days", "1000", "-extfile", "leaf.cnf", "-out", "leaf.pem"]);
for (const n of ["leaf", "mid", "root"]) await sh(["x509", "-in", `${n}.pem`, "-outform", "DER", "-out", `${n}.der`]);

const chain = [await file("leaf.der"), await file("mid.der"), await file("root.der")];
const rootSha256 = hex(await crypto.subtle.digest("SHA-256", chain[2].slice()));
const pem = (await Deno.readTextFile(`${dir}/leaf.p8`)).replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
const signer = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);

const jws = async (payload: Record<string, unknown>): Promise<string> => {
  const enc = (o: unknown): string => url(new TextEncoder().encode(JSON.stringify(o)));
  const head = enc({ alg: "ES256", x5c: chain.map(std) });
  const body = enc(payload);
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signer, new TextEncoder().encode(`${head}.${body}`)));
  return `${head}.${body}.${url(sig)}`;
};

const purchase = { originalTransactionId: "1000", productId: "gold.100", environment: "Sandbox" };

Deno.test("a signed transaction for this app is accepted, sandbox and production alike", async () => {
  for (const environment of ["Sandbox", "Production"]) {
    const tx = await verifyAppleTransaction(await jws({ ...purchase, environment, bundleId: APP_BUNDLE_ID }), { rootSha256 });
    if (tx.originalTransactionId !== "1000" || tx.environment !== environment) throw new Error("wrong transaction");
  }
});

Deno.test("a validly signed transaction for another bundle id is refused", async () => {
  for (const bundleId of ["com.example.other", "", undefined]) {
    const signed = await jws({ ...purchase, bundleId });
    try {
      await verifyAppleTransaction(signed, { rootSha256 });
    } catch (e) {
      if ((e as Error).message === "bundle") continue;
      throw e;
    }
    throw new Error(`accepted bundle ${bundleId}`);
  }
});

Deno.test("a chain longer than Apple's three certificates is refused", async () => {
  const signed = await jws({ ...purchase, bundleId: APP_BUNDLE_ID });
  const [head, body] = signed.split(".");
  const header = JSON.parse(atob(head.replace(/-/g, "+").replace(/_/g, "/")));
  header.x5c.splice(2, 0, header.x5c[2]);
  const longer = url(new TextEncoder().encode(JSON.stringify(header)));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signer, new TextEncoder().encode(`${longer}.${body}`)));
  try {
    await verifyAppleTransaction(`${longer}.${body}.${url(sig)}`, { rootSha256 });
  } catch (e) {
    if ((e as Error).message === "header") return;
    throw e;
  }
  throw new Error("accepted a four certificate chain");
});
