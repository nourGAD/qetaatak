// قطعتك — network servers for in-app voice calls.
// Returns STUN servers always, plus short-lived TURN credentials from Cloudflare when the function
// secrets CF_TURN_KEY_ID and CF_TURN_API_TOKEN are set (Cloudflare dashboard → Realtime → TURN).
// TURN is what makes calls connect on mobile data / strict networks.
import { createClient } from "npm:@supabase/supabase-js@2";
import { withCors } from "../_shared/cors.ts";
import { fetchRetry } from "../_shared/http.ts";

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const STUN = [{ urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] }];

Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth } = await supabase.auth.getUser(jwt);
  if (!auth?.user) return Response.json({ error: "login" }, { status: 401, headers: cors });

  const keyId = Deno.env.get("CF_TURN_KEY_ID"), token = Deno.env.get("CF_TURN_API_TOKEN");
  if (!keyId || !token) return Response.json({ iceServers: STUN, turn: false }, { headers: cors });
  try {
    const r = await fetchRetry(`https://rtc.live.cloudflare.com/v1/turn/keys/${keyId}/credentials/generate-ice-servers`, {
      method: "POST",
      signal: AbortSignal.timeout(8000),
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify({ ttl: 7200 }),
    });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const body = await r.json();
    const servers = Array.isArray(body.iceServers) ? body.iceServers : [body.iceServers];
    return Response.json({ iceServers: [...STUN, ...servers.filter(Boolean)], turn: true }, { headers: cors });
  } catch (e) {
    console.error("turn", String(e).slice(0, 120));
    return Response.json({ iceServers: STUN, turn: false }, { headers: cors });
  }
}));
