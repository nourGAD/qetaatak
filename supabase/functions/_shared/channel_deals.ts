import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

// A channel reaches all countries, unlike the deliberately Egypt-only weekly email.
export type ChannelCoupon = { id: number; store: string; title: string; code: string | null;
  url: string | null; region: string | null; source: string | null; created_at: string };

export function channelCouponAllowed(c: ChannelCoupon): boolean {
  // DCM's Florose campaign explicitly does not permit push promotion.
  // Keep it available on the site/app, but never distribute it via the channels.
  const source = (c.source ?? "").toLowerCase();
  return !source.includes("dcm") &&
    !(c.store.toLowerCase().includes("florose") && (c.code ?? "").toUpperCase() === "FL54");
}

export function channelRegion(region: string | null, lang: "ar" | "en" = "ar"): string {
  const codes = [...new Set((region ?? "").toUpperCase().split(",").map((x) => x.trim()).filter(Boolean))].sort();
  if (!codes.length) return "🌍";
  const names = new Intl.DisplayNames([lang], { type: "region", fallback: "code" });
  return codes.map((c) => /^[A-Z]{2}$/.test(c) ? (names.of(c) ?? c) : c).join(" · ");
}

export function channelCouponUrl(url: string | null): string {
  try {
    const u = new URL(url ?? "");
    if (u.protocol === "https:" && !u.username && !u.password) return u.href;
  } catch { /* missing or invalid URL */ }
  return "https://qetaatak.com";
}

export async function channelCoupons(supabase: SupabaseClient): Promise<ChannelCoupon[]> {
  const all: ChannelCoupon[] = [];
  const now = new Date().toISOString();
  const pageSize = 200;
  // Keyset pagination: an arbitrary API row cap must never silently hide countries or deals.
  let lastId: number | null = null;
  while (true) {
    let q = supabase.from("coupons").select("id, store, title, code, url, region, source, created_at")
      .eq("active", true).or(`expires_at.is.null,expires_at.gt.${now}`)
      .order("id", { ascending: true }).limit(pageSize);
    if (lastId !== null) q = q.gt("id", lastId);
    const { data, error } = await q;
    if (error) throw error;
    const rows = (data ?? []) as ChannelCoupon[];
    if (!rows.length) break;
    all.push(...rows.filter(channelCouponAllowed));
    lastId = rows[rows.length - 1].id;
  }
  return all.sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)) || b.id - a.id);
}

export function channelCouponBlocks(coupons: ChannelCoupon[], lang: "ar" | "en" = "ar"): string[] {
  const groups = new Map<string, string[]>();
  const unique = new Set<string>();
  for (const c of coupons) {
    const region = channelRegion(c.region, lang);
    const lines = c.title.split("\n");
    const title = (lang === "en" && lines.length > 1 ? lines[1] : lines[0]).trim();
    const code = c.code?.trim() ?? "";
    const url = channelCouponUrl(c.url);
    const key = JSON.stringify([region, c.store.trim().toLowerCase(), code.toUpperCase(), code ? "" : title, url]);
    if (unique.has(key)) continue;
    unique.add(key);
    const line = `🏷️ ${c.store}: ${title}${code ? ` — ${lang === "ar" ? "كود" : "code"}: ${code}` : ""}\n${url}`;
    const entries = groups.get(region) ?? [];
    entries.push(line);
    groups.set(region, entries);
  }
  return [...groups].flatMap(([region, entries]) => entries.map((entry) => `${region}\n${entry}`));
}

// Keep normal coupon blocks intact; never drop characters or cut off the last countries.
// Use a conservative UTF-16 length so Telegram's 4096-character limit is respected.
export function splitChannelBlocks(blocks: string[], limit = 3800): string[] {
  const messages: string[] = [];
  let current = "";
  for (const block of blocks) {
    if (!block) continue;
    if (block.length > limit) {
      if (current) { messages.push(current); current = ""; }
      let part = "";
      for (const char of block) {
        if (part.length + char.length > limit) { messages.push(part); part = ""; }
        part += char;
      }
      current = part;
    } else if (current && current.length + 2 + block.length > limit) {
      messages.push(current);
      current = block;
    } else {
      current = current ? `${current}\n\n${block}` : block;
    }
  }
  if (current) messages.push(current);
  return messages;
}

