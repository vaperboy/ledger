const CODE = /^[A-Z0-9]{3}-?[A-Z0-9]{4}$/;
const PAGE = "https://ledger.vitoma.no/invite.html";

Deno.serve((req: Request) => {
  const code = (new URL(req.url).searchParams.get("c") ?? "").toUpperCase();
  if (!CODE.test(code)) return new Response("Invalid invite", { status: 400 });
  return new Response(null, { status: 302, headers: { Location: `${PAGE}?c=${code}`, "Cache-Control": "no-store" } });
});
