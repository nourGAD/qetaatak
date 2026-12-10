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
