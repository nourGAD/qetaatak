// Records the last result of an outside service (Gemini, Serper…) so the admin can see quota problems.
const url = Deno.env.get("SUPABASE_URL");
const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const last = new Map<string, string>();

export async function reportStatus(service: string, ok: boolean, detail = ""): Promise<void> {
  if (!url || !key) return;
  const sig = `${ok}|${detail.slice(0, 60)}`;
  if (last.get(service) === sig && ok) return; // don't write the same "ok" again and again
  last.set(service, sig);
  try {
    await fetch(`${url}/rest/v1/app_status`, {
      method: "POST",
      headers: {
        apikey: key, authorization: `Bearer ${key}`, "content-type": "application/json",
        prefer: "resolution=merge-duplicates,return=minimal",
      },
      body: JSON.stringify({ key: service, ok, detail: detail.slice(0, 300), updated_at: new Date().toISOString() }),
      signal: AbortSignal.timeout(5000),
    });
  } catch { /* best effort */ }
}

/** Short reason from an HTTP failure body: "429 quota exceeded" etc. */
export function failDetail(status: number, body: string): string {
  const m = body.match(/"message"\s*:\s*"([^"]{0,160})/);
  return `${status} ${m ? m[1] : body.slice(0, 120)}`.trim();
}
