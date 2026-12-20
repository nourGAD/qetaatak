/** Only our own sites may call these functions from a browser. Phones send no Origin, so they are not affected. */
const ALLOWED = new Set([
  "https://qetaatak.com",
  "https://www.qetaatak.com",
  "https://admin.qetaatak.com",
  "https://qatatak.web.app",
  "https://qatatak.firebaseapp.com",
  "https://qetaatak.web.app",
  "https://qetaatak.firebaseapp.com",
]);

export function allowedOrigin(origin: string | null): string {
  return origin && ALLOWED.has(origin) ? origin : "https://qetaatak.com";
}

/** Wraps a handler: the response says which site may read it. */
export function withCors(handler: (req: Request) => Response | Promise<Response>) {
  return async (req: Request): Promise<Response> => {
    const res = await handler(req);
    try {
      res.headers.set("Access-Control-Allow-Origin", allowedOrigin(req.headers.get("origin")));
      res.headers.append("Vary", "Origin");
    } catch (_) { /* immutable headers: leave as is */ }
    return res;
  };
}
