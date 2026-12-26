export function safeExternalUrl(link: string): boolean {
  try {
    const u = new URL(link);
    return u.protocol === "https:" && !u.username && !u.password &&
      !u.port && /^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/i.test(u.hostname) &&
      !/^\d+\./.test(u.hostname) && !/\.(local|internal|localhost)$/i.test(u.hostname);
  } catch {
    return false;
  }
}
export function matchesSite(link: string, site: string): boolean {
  if (!safeExternalUrl(link)) return false;
  const u = new URL(link);
  const [host, ...parts] = site.split("/");
  const path = parts.join("/");
  return (u.hostname === host || u.hostname.endsWith("." + host)) &&
    (!path || u.pathname === "/" + path || u.pathname.startsWith("/" + path + "/"));
}
export function youtubeVideo(link: string): boolean {
  if (!safeExternalUrl(link)) return false;
  const u = new URL(link);
  if (u.hostname === "youtu.be") return /^\/[\w-]{11}\/?$/.test(u.pathname);
  if (!matchesSite(link, "youtube.com")) return false;
  return (u.pathname === "/watch" && /^[\w-]{11}$/.test(u.searchParams.get("v") ?? "")) ||
    /^\/(shorts|live)\/[\w-]{11}\/?$/.test(u.pathname);
}
export function cacheKey(q: string, id: number | null, browse: boolean): string {
  return `store:v2:${id ?? "all"}:${browse ? "browse" : "search"}:${q}`;
}
export function uniqueLinks<T extends { product_url: string }>(items: T[]): T[] {
  const seen = new Set<string>();
  return items.filter(p => !seen.has(p.product_url) && !!seen.add(p.product_url));
}

/** Reject known off-topic titles in the newly specialised industrial sections. */
export function categoryTitleMatches(category: string, title: string): boolean {
  const rules: Record<string, RegExp> = {
    "Commercial Solar Systems": /شمس|solar|photovoltaic|\bPV\b/i,
    "Hotel & Catering Equipment": /معدات مطاعم|معدات فنادق|مطابخ|مطبخ|جريل|قلاي|بوتجاز|فرن|restaurant equipment|catering|commercial kitchen|fryer|grill/i,
    "Warehouse Equipment": /مخازن|مستودع|كلارك|رافعة|رافعات|فوركلفت|warehouse|forklift|pallet|racking/i,
    "Printing Equipment": /طابع[هة]|طباعة|printer|printing|press/i,
    "Packaging": /تعبئ|تغليف|packag|packing|filling/i,
    "Industrial Automation": /تحكم|صناع|اوتومات|أوتومات|\bPLC\b|\bCNC\b|automation|\bHMI\b/i,
    "Security & Networking": /مراقب|كاميرات|كاميرا|شبكات|راوتر|سويتش|camera|cctv|network|router|switch|\bNVR\b|\bDVR\b/i,
    "Robotics & Electronics": /روبوت|اردوينو|أردوينو|إلكتروني|الكتروني|robot|arduino|electronic|raspberry/i,
  };
  return rules[category]?.test(title) ?? true;
}

/** A course/content page, never a certificate, login, generic listing or search. */
export function coursePage(link: string): boolean {
  if (!safeExternalUrl(link)) return false;
  const path = new URL(link).pathname.toLowerCase();
  if (/(?:^|\/)(?:verify-certificate|certificate|certificates|login|signup|search|browse|catalog|category|categories)(?:\/|$)/.test(path)) return false;
  return path.split("/").filter(Boolean).length > 1;
}

/** Normalise Egyptian spellings without expanding unrelated product terms. */
export function normalizeEgyptianSearch(q: string): string {
  return q.trim().toLowerCase().replace(/[\u064b-\u065f\u0670\u0640]/g, "")
    .replace(/[٠-٩]/g, d => String("٠١٢٣٤٥٦٧٨٩".indexOf(d)))
    .replace(/\s+/g, " ").slice(0, 80);
}
export function allowFashionBrands(root: string, categorySelected: boolean): boolean {
  return !categorySelected || root === "Fashion" || root === "Sports & Fitness";
}
export function legitimateSoftwareTitle(title: string): boolean {
  return !/\b(crack(ed|s)?|keygen|pirated|warez)\b|كراك|مكرك|مقرصن|تهكير|تفعيل مهكر/i.test(title);
}

/** Match actual marine craft, not Arabic compound chemicals or toy boats. */
export function boatQuery(q: string): boolean {
  return /^(?:مركب|مراكب|قارب|قوارب|يخت|يخوت|لانش|boat|boats|yacht|yachts)(?:\s|$)/i.test(normalizeEgyptianSearch(q)) &&
    !/كيميائ|دواء|لعب|toy|model kit/i.test(q);
}

/** For broad searches, only return pages with the query in their visible title. */
export function relevantWebTitle(q: string, title: string): boolean {
  if (boatQuery(q)) return /مركب(?:\s|$)|مراكب|قارب|قوارب|يخت|يخوت|مركبات بحرية|\bboats?\b|\byachts?\b|watercraft/i.test(title) &&
    !/كيميائ|دواء|لعب|toy|model kit/i.test(title);
  const fold = (v: string) => normalizeEgyptianSearch(v).replace(/[أإآ]/g, "ا").replace(/ى/g, "ي").replace(/ة/g, "ه")
    .replace(/[^\p{L}\p{N}\s]/gu, " ");
  const tokens = fold(q).split(/\s+/).filter(w => w.length > 1 && !/^(?:سعر|اسعار|في|مصر|للبيع|price|prices|egypt|buy|sale|for|in)$/.test(w));
  const candidate = fold(title);
  return tokens.length > 0 && tokens.every(w => candidate.includes(w));
}

/**
 * Best product photo declared by a store page: og:image, twitter:image, then
 * JSON-LD "image" (string, array, or ImageObject). Returns an absolute https
 * URL or null. Pure, so it is unit-tested without fetching pages.
 */
export function extractPageImage(html: string, base: string): string | null {
  const clean = (raw: string): string | null => {
    try {
      const img = raw.replace(/&amp;/g, "&").replace(/\\\//g, "/").trim();
      const abs = img.startsWith("//") ? `https:${img}` : new URL(img, base).toString();
      return safeExternalUrl(abs) ? abs : null;
    } catch {
      return null;
    }
  };
  const meta = html.match(/<meta[^>]+(?:property|name)=["'](?:og:image(?::secure_url)?|twitter:image(?::src)?)["'][^>]*content=["']([^"']+)["']/i) ??
    html.match(/<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name)=["'](?:og:image(?::secure_url)?|twitter:image(?::src)?)["']/i);
  if (meta) {
    const found = clean(meta[1]);
    if (found) return found;
  }
  for (const block of html.matchAll(/<script[^>]+type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)) {
    try {
      const walk = (v: unknown): string | null => {
        if (typeof v === "string") return clean(v);
        if (Array.isArray(v)) {
          for (const item of v) {
            const found = walk(item);
            if (found) return found;
          }
          return null;
        }
        if (v && typeof v === "object") {
          const o = v as Record<string, unknown>;
          if ("image" in o) {
            const found = walk(o.image);
            if (found) return found;
          }
          if (typeof o.url === "string" && /image/i.test(String(o["@type"] ?? ""))) return clean(o.url);
          for (const item of Object.values(o)) {
            const found = walk(item);
            if (found) return found;
          }
        }
        return null;
      };
      const found = walk(JSON.parse(block[1].trim()));
      if (found) return found;
    } catch { /* malformed JSON-LD: keep looking */ }
  }
  return null;
}
