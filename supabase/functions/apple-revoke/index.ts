// Sign in with Apple token handling. action "store": exchanges the one-time authorization code from sign-in for a refresh token and keeps it.
// action "revoke": revokes that token at Apple (required when an account is deleted) and forgets it. A token whose row is deleted unrevoked
// (the account went first) waits in apple_revocations and is retried on every later call. Needs the secrets
// APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (the .p8 contents) and APPLE_CLIENT_ID (the app's bundle id).
const env = (k: string): string => Deno.env.get(k) ?? "";

const reply = (body: unknown, status = 200): Response =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const b64url = (b: ArrayBuffer | Uint8Array | string): string => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b);
  let s = "";
  bytes.forEach((c) => (s += String.fromCharCode(c)));
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function userID(auth: string): Promise<string | null> {
  if (!auth.startsWith("Bearer ")) return null;
  const res = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY") || env("SUPABASE_SERVICE_ROLE_KEY"), Authorization: auth },
  });
  if (!res.ok) return null;
  const user = await res.json();
  return typeof user?.id === "string" ? user.id : null;
}

// Apple's client secret: a short-lived ES256 JWT signed with the team's key.
async function clientSecret(): Promise<string> {
  const pem = env("APPLE_PRIVATE_KEY").replace(/\\n/g, "\n").replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "ES256", kid: env("APPLE_KEY_ID") }));
  const claims = b64url(JSON.stringify({ iss: env("APPLE_TEAM_ID"), iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: env("APPLE_CLIENT_ID") }));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${claims}`));
  return `${head}.${claims}.${b64url(sig)}`;
}

const apple = (path: string, form: Record<string, string>): Promise<Response> =>
  fetch(`https://appleid.apple.com/auth/${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: env("APPLE_CLIENT_ID"), ...form }),
  });

const rest = (path: string, init: RequestInit = {}): Promise<Response> => {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  return fetch(`${env("SUPABASE_URL")}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" },
  });
};

async function revoke(token: string): Promise<boolean> {
  return (await apple("revoke", { client_secret: await clientSecret(), token, token_type_hint: "refresh_token" })).ok;
}

const forget = (token: string): Promise<Response> => rest(`apple_revocations?refresh_token=eq.${encodeURIComponent(token)}`, { method: "DELETE" });

async function retryQueued(): Promise<void> {
  const rows = await (await rest("apple_revocations?select=refresh_token&order=tried_at.asc&limit=5", { method: "GET", headers: {} })).json().catch(() => []);
  for (const row of Array.isArray(rows) ? rows : []) {
    if (await revoke(row.refresh_token)) await forget(row.refresh_token);
    else await rest(`apple_revocations?refresh_token=eq.${encodeURIComponent(row.refresh_token)}`, { method: "PATCH", body: JSON.stringify({ tried_at: new Date().toISOString() }) });
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") return reply({ message: "invalid_action" }, 405);
  const uid = await userID(req.headers.get("Authorization") ?? "");
  if (!uid) return reply({ message: "not_signed_in" }, 401);
  if (!env("APPLE_TEAM_ID") || !env("APPLE_KEY_ID") || !env("APPLE_PRIVATE_KEY") || !env("APPLE_CLIENT_ID")) return reply({ message: "not_configured" }, 503);
  const body = await req.json().catch(() => null);
  try {
    await retryQueued().catch(() => {});
    if (body?.action === "store") {
      const code: unknown = body?.code;
      if (typeof code !== "string" || code.length < 10 || code.length > 2000) return reply({ message: "invalid_value" }, 400);
      const res = await apple("token", { client_secret: await clientSecret(), code, grant_type: "authorization_code" });
      const token = await res.json().catch(() => null);
      if (!res.ok || typeof token?.refresh_token !== "string") return reply({ message: "apple_refused" }, 400);
      await rest("apple_tokens?on_conflict=user_id", { method: "POST", body: JSON.stringify({ user_id: uid, refresh_token: token.refresh_token }) });
      return reply({ stored: true });
    }
    if (body?.action === "revoke") {
      const rows = await (await rest(`apple_tokens?user_id=eq.${uid}&select=refresh_token`, { method: "GET", headers: {} })).json().catch(() => []);
      const refresh: unknown = Array.isArray(rows) ? rows[0]?.refresh_token : null;
      if (typeof refresh !== "string") return reply({ revoked: false });
      if (!(await revoke(refresh))) return reply({ message: "apple_refused" }, 502);
      await rest(`apple_tokens?user_id=eq.${uid}`, { method: "DELETE" });
      await forget(refresh);
      return reply({ revoked: true });
    }
  } catch {
    return reply({ message: "apple_failed" }, 502);
  }
  return reply({ message: "invalid_action" }, 400);
});
