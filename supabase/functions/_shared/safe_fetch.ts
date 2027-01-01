// Fetching links that users give us (import an ad, Excel photo links) without letting them reach
// private/internal addresses (SSRF): http(s) only, public hosts only (checked again after DNS and on
// every redirect), at most 4 redirects.

const PRIVATE_V4 = [
  [0x00000000, 8], [0x0a000000, 8], [0x64400000, 10], [0x7f000000, 8], [0xa9fe0000, 16],
  [0xac100000, 12], [0xc0000000, 24], [0xc0a80000, 16], [0xc6120000, 15], [0xe0000000, 4], [0xf0000000, 4],
] as const;

function v4Private(ip: string): boolean {
  const p = ip.split(".").map(Number);
  if (p.length !== 4 || p.some((n) => !(n >= 0 && n <= 255))) return true;
  const n = ((p[0] << 24) >>> 0) + (p[1] << 16) + (p[2] << 8) + p[3];
  return PRIVATE_V4.some(([base, bits]) => (n >>> (32 - bits)) === (base >>> (32 - bits)));
}

function v6Private(ip: string): boolean {
  const s = ip.toLowerCase().replace(/^\[|\]$/g, "");
  if (s === "::" || s === "::1") return true;
  if (s.startsWith("fc") || s.startsWith("fd") || s.startsWith("fe8") || s.startsWith("fe9") ||
      s.startsWith("fea") || s.startsWith("feb") || s.startsWith("ff")) return true;
  const m = s.match(/::ffff:(\d+\.\d+\.\d+\.\d+)$/);
  return m ? v4Private(m[1]) : false;
}

/** True when the URL is http(s) and its host (and what it resolves to) is public. */
export async function isPublicUrl(raw: string | URL): Promise<boolean> {
  let u: URL;
  try { u = new URL(String(raw)); } catch { return false; }
  if (u.protocol !== "https:" && u.protocol !== "http:") return false;
  if (u.username || u.password) return false;
  const host = u.hostname.replace(/^\[|\]$/g, "").toLowerCase();
  if (!host || host === "localhost" || /\.(local|internal|localhost|lan|home|corp)$/.test(host) || !host.includes(".") && !host.includes(":")) return false;
  if (/^\d+\.\d+\.\d+\.\d+$/.test(host)) return !v4Private(host);
  if (host.includes(":")) return !v6Private(host);
  try {
    const [a, aaaa] = await Promise.all([
      Deno.resolveDns(host, "A").catch(() => [] as string[]),
      Deno.resolveDns(host, "AAAA").catch(() => [] as string[]),
    ]);
    if (!a.length && !aaaa.length) return false;
    return a.every((ip) => !v4Private(ip)) && aaaa.every((ip) => !v6Private(ip));
  } catch {
    return false;
  }
}

/** fetch() for user-given links: each hop must be a public address. Returns null when not allowed. */
export async function safeFetch(raw: string, init: RequestInit = {}, hops = 4): Promise<Response | null> {
  let url = raw;
  for (let i = 0; i <= hops; i++) {
    if (!(await isPublicUrl(url))) return null;
    const res = await fetch(url, { ...init, redirect: "manual" });
    if (res.status >= 300 && res.status < 400 && res.headers.get("location")) {
      url = new URL(res.headers.get("location")!, url).href;
      await res.body?.cancel();
      continue;
    }
    return res;
  }
  return null;
}
