/**
 * fetch with a time limit, and a few retries (exponential backoff + jitter) when the other side is busy
 * (429 / 502 / 503 / 504) or the connection failed before any answer. A request that timed out is not
 * repeated, so an email or push is never sent twice.
 */
export async function fetchRetry(url: string | URL, init: RequestInit = {}, opts: { timeoutMs?: number; retries?: number } = {}) {
  const timeoutMs = opts.timeoutMs ?? 15000, retries = opts.retries ?? 2;
  for (let attempt = 0; ; attempt++) {
    try {
      const res = await fetch(url, { ...init, signal: init.signal ?? AbortSignal.timeout(timeoutMs) });
      if (attempt < retries && [429, 502, 503, 504].includes(res.status)) {
        await res.body?.cancel();
        await wait(attempt, res.headers.get("retry-after"));
        continue;
      }
      return res;
    } catch (e) {
      const timedOut = e instanceof DOMException && (e.name === "TimeoutError" || e.name === "AbortError");
      if (timedOut || attempt >= retries) throw e;
      await wait(attempt, null);
    }
  }
}

function wait(attempt: number, retryAfter: string | null) {
  const asked = Number(retryAfter);
  const base = Number.isFinite(asked) && asked > 0 ? Math.min(asked, 10) * 1000 : 400 * 2 ** attempt;
  return new Promise((r) => setTimeout(r, base + Math.random() * 300));
}
