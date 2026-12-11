import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "https://abbamohanan-ops.github.io",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

function base64url(bytes: Uint8Array) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
async function sha256(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "GET") return new Response("Method not allowed", { status: 405, headers: corsHeaders });

  const clientId = Deno.env.get("WHOOP_CLIENT_ID");
  const redirectUri = Deno.env.get("WHOOP_REDIRECT_URI");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!clientId || !redirectUri || !supabaseUrl || !serviceKey) {
    return new Response("WHOOP integration is not configured.", { status: 500, headers: corsHeaders });
  }

  const random = new Uint8Array(32);
  crypto.getRandomValues(random);
  const state = base64url(random);
  const stateHash = await sha256(state);
  const supabase = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });

  // Remove expired login states and store only the SHA-256 hash of this state.
  await supabase.from("whoop_oauth_states").delete()
    .lt("created_at", new Date(Date.now() - 10 * 60 * 1000).toISOString());
  const { error } = await supabase.from("whoop_oauth_states").insert({ state_hash: stateHash });
  if (error) {
    console.error("WHOOP OAuth state insert failed", { code: error.code, message: error.message, details: error.details, hint: error.hint });
    return new Response("Could not start WHOOP authorization. Check the whoop-start function logs.", { status: 500, headers: corsHeaders });
  }

  const auth = new URL("https://api.prod.whoop.com/oauth/oauth2/auth");
  auth.searchParams.set("response_type", "code");
  auth.searchParams.set("client_id", clientId);
  auth.searchParams.set("redirect_uri", redirectUri);
  auth.searchParams.set("scope", [
    "offline", "read:recovery", "read:cycles", "read:sleep",
    "read:workout", "read:profile", "read:body_measurement",
  ].join(" "));
  auth.searchParams.set("state", state);
  return Response.redirect(auth.toString(), 302);
});
