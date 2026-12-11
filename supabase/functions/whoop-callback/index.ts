import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

async function sha256(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function resultPage(title: string, message: string, ok: boolean) {
  const color = ok ? "#54765c" : "#9a5147";
  const html = `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title} · Vitalia</title><body style="margin:0;background:#f6f5f0;color:#29362f;font:16px system-ui;display:grid;min-height:100vh;place-items:center"><main style="background:#fffefa;border:1px solid #e7e6de;border-radius:16px;padding:32px;max-width:520px;margin:20px"><h1 style="font:500 30px Georgia">${title}</h1><p style="line-height:1.65;color:#69766d">${message}</p><p><a style="color:${color}" href="https://abbamohanan-ops.github.io/vitalia/">Return to Vitalia</a></p></main></body></html>`;
  return new Response(html, { status: ok ? 200 : 400, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

Deno.serve(async (req) => {
  if (req.method !== "GET") return new Response("Method not allowed", { status: 405 });
  const url = new URL(req.url);
  const providerError = url.searchParams.get("error");
  if (providerError) return resultPage("WHOOP connection not completed", "WHOOP did not authorize the connection. You can return to Vitalia and try again.", false);

  const code = url.searchParams.get("code");
  const state = url.searchParams.get("state");
  if (!code || !state) return resultPage("Missing authorization details", "The WHOOP callback did not include the expected authorization code and state.", false);

  const clientId = Deno.env.get("WHOOP_CLIENT_ID");
  const clientSecret = Deno.env.get("WHOOP_CLIENT_SECRET");
  const redirectUri = Deno.env.get("WHOOP_REDIRECT_URI");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!clientId || !clientSecret || !redirectUri || !supabaseUrl || !serviceKey) {
    return resultPage("Vitalia setup incomplete", "The secure WHOOP integration is not fully configured yet.", false);
  }

  const supabase = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
  const stateHash = await sha256(state);
  const { data: stateRow, error: stateError } = await supabase
    .from("whoop_oauth_states").delete().eq("state_hash", stateHash).select("state_hash").maybeSingle();
  if (stateError || !stateRow) return resultPage("Authorization expired", "This WHOOP authorization link is invalid or has expired. Start the connection again from Vitalia.", false);

  const tokenResponse = await fetch("https://api.prod.whoop.com/oauth/oauth2/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded", "accept": "application/json" },
    body: new URLSearchParams({
      grant_type: "authorization_code",
      code,
      redirect_uri: redirectUri,
      client_id: clientId,
      client_secret: clientSecret,
    }),
  });
  const token = await tokenResponse.json().catch(() => ({}));
  if (!tokenResponse.ok || !token.access_token) {
    console.error("WHOOP token exchange failed:", tokenResponse.status, JSON.stringify(token));
    return resultPage("WHOOP connection failed", "WHOOP did not complete the token exchange. Check the registered redirect URL and app credentials, then try again.", false);
  }

  const expiresAt = new Date(Date.now() + Number(token.expires_in ?? 3600) * 1000).toISOString();
  const { error: saveError } = await supabase.from("whoop_connections").upsert({
    id: 1,
    access_token: token.access_token,
    refresh_token: token.refresh_token ?? null,
    token_type: token.token_type ?? "bearer",
    scope: token.scope ?? null,
    expires_at: expiresAt,
    updated_at: new Date().toISOString(),
  }, { onConflict: "id" });
  if (saveError) {
    console.error("Could not store WHOOP connection:", saveError.message);
    return resultPage("Connection storage failed", "WHOOP authorized Vitalia, but the secure database could not save the connection. Please contact the project maintainer.", false);
  }
  return resultPage("WHOOP connected", "Your WHOOP authorization was successful. Your tokens have been stored in the protected Vitalia database. The data dashboard sync is the next setup step.", true);
});
