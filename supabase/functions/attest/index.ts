import { appId, AttestError, verifyAssertion, verifyAttestation } from "../_shared/app_attest.ts";
import { b64 } from "../_shared/apple_jws.ts";

const env = (k: string): string => Deno.env.get(k) ?? "";

const reply = (body: unknown, status = 200): Response =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function userID(auth: string): Promise<string | null> {
  if (!auth.startsWith("Bearer ")) return null;
  const res = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY") || env("SUPABASE_SERVICE_ROLE_KEY"), Authorization: auth },
  });
  if (!res.ok) return null;
  const user = await res.json();
  return typeof user?.id === "string" ? user.id : null;
}

async function rpc(name: string, args: Record<string, unknown>): Promise<{ ok: boolean; body: any }> {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const res = await fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  let body: any = null;
  try { body = text ? JSON.parse(text) : null; } catch { body = { message: text }; }
  return { ok: res.ok, body };
}

const failure = (r: { body: any }): Response => reply({ message: String(r.body?.message ?? "attest_failed") }, 400);

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") return reply({ message: "invalid_action" }, 405);
  const uid = await userID(req.headers.get("Authorization") ?? "");
  if (!uid) return reply({ message: "not_signed_in" }, 401);
  if (!env("APPLE_TEAM_ID") || !env("APPLE_CLIENT_ID")) return reply({ message: "not_configured" }, 503);
  const body = await req.json().catch(() => null);
  const id = appId(env("APPLE_TEAM_ID"), env("APPLE_CLIENT_ID"));
  const text = (v: unknown, max: number): string | null => (typeof v === "string" && v.length > 0 && v.length <= max ? v : null);
  try {
    if (body?.action === "challenge") {
      const purpose = body.purpose === "register" ? "register" : "assert";
      const made = await rpc("attest_issue_challenge", { p_user: uid, p_purpose: purpose });
      return made.ok ? reply({ challenge: made.body }) : failure(made);
    }
    const keyId = text(body?.keyId, 100);
    const challenge = text(body?.challenge, 100);
    if (!keyId || !challenge) return reply({ message: "invalid_request" }, 400);
    if (body.action === "register") {
      const attestation = text(body.attestation, 20000);
      if (!attestation) return reply({ message: "invalid_request" }, 400);
      const proven = await verifyAttestation(b64(attestation), {
        keyId, challenge, userId: uid, appId: id, allowDevelopment: env("ATTEST_ALLOW_DEVELOPMENT") === "true",
      });
      const stored = await rpc("attest_register_key", {
        p_user: uid, p_key_id: proven.keyId, p_public_key: proven.publicKey, p_environment: proven.environment, p_challenge: challenge,
      });
      return stored.ok ? reply(stored.body) : failure(stored);
    }
    if (body.action === "assert") {
      const assertion = text(body.assertion, 4000);
      if (!assertion) return reply({ message: "invalid_request" }, 400);
      const known = await rpc("attest_key_for", { p_user: uid, p_key_id: keyId });
      if (!known.ok || !known.body) return reply({ message: "attest_unknown_key" }, 400);
      const counter = await verifyAssertion(b64(assertion), {
        publicKey: String(known.body.publicKey), storedCounter: Number(known.body.counter), challenge, userId: uid, appId: id,
      });
      const accepted = await rpc("attest_accept_assertion", { p_user: uid, p_key_id: keyId, p_counter: counter, p_challenge: challenge });
      return accepted.ok ? reply(accepted.body) : failure(accepted);
    }
  } catch (e) {
    return reply({ message: e instanceof AttestError ? `attest_${e.message}` : "attest_failed" }, 400);
  }
  return reply({ message: "invalid_action" }, 400);
});
