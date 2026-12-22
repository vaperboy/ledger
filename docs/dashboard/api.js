"use strict";
window.LedgerAPI = (function () {
  const config = window.LEDGER_CONFIG;
  const SESSION = "ledger.dashboard.session";
  const VERIFIER = "ledger.dashboard.verifier";

  class Failure extends Error {
    constructor(kind, detail) {
      super(detail || kind);
      this.kind = kind;
    }
  }

  const read = () => {
    try { return JSON.parse(sessionStorage.getItem(SESSION)); } catch (e) { return null; }
  };
  const write = (s) => sessionStorage.setItem(SESSION, JSON.stringify(s));
  const clear = () => sessionStorage.removeItem(SESSION);

  const base64url = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  const here = () => location.origin + location.pathname;

  async function send(path, body, token) {
    const headers = { apikey: config.key, "Content-Type": "application/json" };
    if (token) headers.Authorization = "Bearer " + token;
    let response;
    try {
      response = await fetch(config.url + path, {
        method: body === undefined ? "GET" : "POST",
        headers,
        body: body === undefined ? undefined : JSON.stringify(body),
        cache: "no-store",
        referrerPolicy: "no-referrer"
      });
    } catch (e) {
      throw new Failure("offline");
    }
    const text = await response.text();
    let json = null;
    if (text) {
      try { json = JSON.parse(text); } catch (e) { json = null; }
    }
    return { status: response.status, ok: response.ok, json };
  }

  function keep(reply) {
    if (!reply.ok || !reply.json || !reply.json.access_token) throw new Failure("signin");
    write({
      access: reply.json.access_token,
      refresh: reply.json.refresh_token,
      expires: Date.now() + (Number(reply.json.expires_in) || 3600) * 1000
    });
  }

  let refreshing = null;
  function refresh() {
    if (!refreshing) {
      refreshing = (async () => {
        const s = read();
        if (!s) throw new Failure("signed_out");
        const reply = await send("/auth/v1/token?grant_type=refresh_token", { refresh_token: s.refresh });
        if (reply.status >= 500) throw new Failure("server", "Sign-in service error " + reply.status);
        if (!reply.ok) {
          clear();
          throw new Failure("signed_out");
        }
        keep(reply);
      })().finally(() => { refreshing = null; });
    }
    return refreshing;
  }

  async function rpc(name, args) {
    if (!read()) throw new Failure("signed_out");
    if (read().expires - Date.now() < 30000) await refresh();
    let reply = await send("/rest/v1/rpc/" + name, args, read().access);
    if (reply.status === 401) {
      await refresh();
      reply = await send("/rest/v1/rpc/" + name, args, read().access);
    }
    if (reply.ok) return reply.json;
    const message = reply.json && typeof reply.json.message === "string" ? reply.json.message : "";
    if (message === "not_admin" || message === "not_signed_in" || reply.status === 403) throw new Failure("refused");
    if (reply.status === 401) {
      clear();
      throw new Failure("signed_out");
    }
    if (reply.status === 404 || (reply.json && reply.json.code === "PGRST202")) {
      throw new Failure("missing", "The server does not have " + name + " yet. Its database migration has not been applied.");
    }
    throw new Failure("server", "Server error " + reply.status + (message ? ": " + message : ""));
  }

  async function providers() {
    try {
      const reply = await send("/auth/v1/settings");
      if (reply.ok && reply.json && reply.json.external) {
        return config.providers.filter((p) => reply.json.external[p] === true);
      }
    } catch (e) {
      return config.providers;
    }
    return config.providers;
  }

  async function signIn(provider) {
    const verifier = base64url(crypto.getRandomValues(new Uint8Array(48)));
    sessionStorage.setItem(VERIFIER, verifier);
    const challenge = base64url(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier)));
    const query = new URLSearchParams({ provider, redirect_to: here(), code_challenge: challenge, code_challenge_method: "s256" });
    location.assign(config.url + "/auth/v1/authorize?" + query);
  }

  async function finishSignIn() {
    const query = new URLSearchParams(location.search);
    const fragment = new URLSearchParams(location.hash.slice(1));
    const code = query.get("code");
    const failed = query.get("error") || fragment.get("error");
    if (location.search || location.hash) history.replaceState(null, "", here());
    const verifier = sessionStorage.getItem(VERIFIER);
    if (!code && !failed) return;
    sessionStorage.removeItem(VERIFIER);
    if (failed || !verifier) throw new Failure("signin");
    keep(await send("/auth/v1/token?grant_type=pkce", { auth_code: code, code_verifier: verifier }));
  }

  async function signOut() {
    const s = read();
    clear();
    if (s) {
      try { await send("/auth/v1/logout?scope=local", {}, s.access); } catch (e) { return; }
    }
  }

  return { Failure, rpc, providers, signIn, finishSignIn, signOut, signedIn: () => read() !== null };
})();
