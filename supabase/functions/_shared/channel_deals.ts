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
  return codes.map((c) => /^[A-Z]{2}$/.test(c) ? String.fromCodePoint(...[...c].map(ch=>127397+ch.charCodeAt(0)))+" "+(names.of(c) ?? c) : c).join(" · ");
}

export function channelCouponUrl(url: string | null): string {
  try {
    const u = new URL(url ?? "");
    if (u.protocol === "https:" && !u.username && !u.password) return u.href;
  } catch { /* missing or invalid URL */ }
  return "https://qetaatak.com";
}

export async function allChannelCoupons(supabase: SupabaseClient): Promise<ChannelCoupon[]> {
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
  const blocks = [...groups].flatMap(([region, entries]) => entries.map((entry) => `${region}\n${entry}`));
  const products = (coupons as ChannelCoupon[] & {products?:string[]}).products;
  if(products?.length) blocks.push(lang==="ar"?"🛒 أفضل عروض المنتجات":"🛒 Top products",...products);
  return blocks;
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


/** Codes that only work with one bank's card don't excite the channel: leave them to the app's bank-offers filter. */
export function needsBankCard(c: ChannelCoupon): boolean {
  const t = `${c.store} ${c.title} ${c.code ?? ""}`;
  return /بطاق|ائتمان|بنك|البنك|\b(NBE|CIB|QNB|HSBC|ADCB|FAB|bank|credit card|debit card|card ?holders?|mastercard|visa)\b/i.test(t);
}

/** Bigger, simpler savings first: the percentage, plus a bump for money off, free delivery and first-order codes. */
export function channelScore(c: ChannelCoupon): number {
  const t = c.title;
  const pct = Number(t.match(/(\d{1,3})\s*[%٪]/)?.[1] ?? 0);
  const money = Number(t.replace(/,/g, "").match(/(\d{2,5})\s*(ج\.?م|جنيه|EGP|SAR|ريال|AED|درهم|\$|USD)/i)?.[1] ?? 0);
  const bonus = (/مجان|free (delivery|shipping)/i.test(t) ? 8 : 0) + (/أول طلب|first order|new (user|customer)/i.test(t) ? 5 : 0)
    + (/حصري|exclusive|QATATAK|QETAATAK/i.test(`${t} ${c.code ?? ""}`) ? 100 : 0); // our own codes always lead
  return pct + Math.min(money / 20, 40) + bonus;
}

export function shortlist(all:ChannelCoupon[]) {
  const regions=(c:ChannelCoupon)=>/[Ѐ-ӿ₽]/u.test(c.store+" "+c.title+" "+(c.code??"")) ? [] : (c.region??"").toUpperCase().split(",").map(x=>x.trim());
  const score=channelScore;
  const eligible=all.filter(c=>channelCouponAllowed(c)&&!needsBankCard(c)&&c.code?.trim()&&channelCouponUrl(c.url)!=="https://qetaatak.com")
    .sort((a,b)=>score(b)-score(a)||b.created_at.localeCompare(a.created_at));
  const seen=new Set<string>();
  const selected:ChannelCoupon[]=[];
  function take(country:string,count:number) {
    for(const c of eligible) {
      if(count<=0) break;
      const codes=regions(c);
      const target=country || codes.find(x=>/^[A-Z]{2}$/.test(x)&&!["EG","WW","XX","EU"].includes(x));
      const key=c.store.trim().toLowerCase()+":"+c.code!.trim().toUpperCase();
      if(!target||!codes.includes(target)||seen.has(key)) continue;
      seen.add(key); selected.push({...c,region:target}); count--;
    }
    return count;
  }
  take("EG",3);
  take("",take("SA",2));
  return selected;
}

export async function channelCoupons(db:SupabaseClient) {
  const coupons=shortlist(await allChannelCoupons(db));
  const {data:feed}=await db.from("auto_deal_sources").select("enabled,configured").eq("id","offers_sheet").maybeSingle();
  const products:string[]=[];
  if(feed?.enabled && feed.configured) {
    const now=new Date().toISOString();
    const {data,error}=await db.from("external_products").select("source,title,price,original_price,currency,product_url")
      .eq("provider","auto-deals:offers_sheet").gt("expires_at",now).gt("verified_until",now).limit(1000);
    if(error) console.error("Sheet highlights unavailable");
    const flags:Record<string,string>={EGP:"🇪🇬",SAR:"🇸🇦",AED:"🇦🇪",USD:"🇺🇸",GBP:"🇬🇧",KWD:"🇰🇼",QAR:"🇶🇦",JOD:"🇯🇴"};
    const ranked=(data??[]).map(p=>({...p,pct:Math.round(100*(1-p.price/p.original_price))}))
      .filter(p=>p.pct>0 && p.pct<100).sort((a,b)=>b.pct-a.pct).slice(0,5);
    for(const p of ranked) products.push([flags[p.currency]??"🌍",p.source,p.title,"−"+p.pct+"%",p.price,p.currency].join(" ")+"\n"+p.product_url);
    if(ranked.some(p=>p.source.toLowerCase()==="jumia" && p.currency==="EGP")) products.push("⚡ Jumia Flash Sale https://jmia.io/W8Us1uz");
  }
  return Object.assign(coupons,{products});
}
