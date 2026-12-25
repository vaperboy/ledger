import { ADMOB_KEYS_URL, type AdMobKey, AdMobSSVError, ownAdUnit, verifyAdMobReward } from "../_shared/admob_ssv.ts";

const env = (k: string): string => Deno.env.get(k) ?? "";

let cachedKeys: { keys: AdMobKey[]; at: number } | null = null;

async function verifierKeys(refresh: boolean): Promise<AdMobKey[]> {
  const now = Date.now();
  if (!refresh && cachedKeys && now - cachedKeys.at < 12 * 3600 * 1000) return cachedKeys.keys;
  const res = await fetch(ADMOB_KEYS_URL);
  if (!res.ok) throw new Error(`keys ${res.status}`);
  const body: { keys?: AdMobKey[] } = await res.json();
  cachedKeys = { keys: body.keys ?? [], at: now };
  return cachedKeys.keys;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "GET") return new Response("GET only", { status: 405 });
  const query = new URL(req.url).search;
  let reward;
  try {
    reward = await verifyAdMobReward(query, await verifierKeys(false));
  } catch (e) {
    if (!(e instanceof AdMobSSVError) || e.message !== "unknown_key") return new Response("Rejected", { status: 400 });
    try {
      reward = await verifyAdMobReward(query, await verifierKeys(true));
    } catch {
      return new Response("Rejected", { status: 400 });
    }
  }
  if (!ownAdUnit(reward.adUnit, env("ADMOB_AD_UNITS") || "9022681069")) return new Response("Ignored", { status: 200 });
  const rpc = await fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/record_ad_view`, {
    method: "POST",
    headers: {
      apikey: env("SUPABASE_SERVICE_ROLE_KEY"),
      Authorization: `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ p_transaction: reward.transactionId, p_user: reward.userId, p_claim: reward.claim, p_ad_unit: reward.adUnit }),
  });
  const text = await rpc.text();
  if (rpc.status >= 500) return new Response("Try again", { status: 503 });
  return new Response(text, { status: 200, headers: { "Content-Type": "application/json" } });
});
