// Apple push (APNs) for iPhone calls: a VoIP push wakes the app and shows the phone's call screen (CallKit)
// even when the app is closed. Needs the function secrets APNS_KEY_ID, APNS_KEY_P8_B64 (the .p8 key, base64)
// and APPLE_TEAM_ID; set from GitHub secrets by deploy-functions.yml.
const KEY_ID = Deno.env.get("APNS_KEY_ID") ?? "";
const TEAM_ID = Deno.env.get("APPLE_TEAM_ID") ?? "";
const P8 = (() => {
  try {
    return atob(Deno.env.get("APNS_KEY_P8_B64") ?? "");
  } catch {
    return "";
  }
})();
const BUNDLE_ID = Deno.env.get("IOS_BUNDLE_ID") ?? "com.Qetaatak";

export const apnsReady = () => !!(KEY_ID && TEAM_ID && P8);

let jwt: { token: string; at: number } | null = null;

const b64url = (b: Uint8Array | string) =>
  btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function token(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (jwt && now - jwt.at < 45 * 60) return jwt.token;
  const pem = P8.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", kid: KEY_ID }));
  const body = b64url(JSON.stringify({ iss: TEAM_ID, iat: now }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`)));
  jwt = { token: `${head}.${body}.${b64url(sig)}`, at: now };
  return jwt.token;
}

/** Sends a VoIP push; returns "ok" or the reason it failed (e.g. "410 Unregistered"). */
export async function sendVoip(device: string, payload: Record<string, unknown>, sandbox = false): Promise<string> {
  const host = sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
  const res = await fetch(`https://${host}/3/device/${device}`, {
    method: "POST",
    signal: AbortSignal.timeout(8000),
    headers: {
      authorization: `bearer ${await token()}`,
      "apns-topic": `${BUNDLE_ID}.voip`,
      "apns-push-type": "voip",
      "apns-priority": "10",
      "apns-expiration": String(Math.floor(Date.now() / 1000) + 40),
      "content-type": "application/json",
    },
    body: JSON.stringify({ aps: {}, ...payload }),
  });
  if (res.ok) return "ok";
  const reason = (await res.json().catch(() => ({})))?.reason ?? "";
  return `${res.status} ${reason}`.trim();
}
