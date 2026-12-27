// Picks a Gemini model that this API key can use: GEMINI_MODEL if set, otherwise the newest "flash"
// model from the models list (Google retires old models for new keys, e.g. gemini-2.5-flash).
let cached: string | null = null;

export async function geminiModel(key: string): Promise<string> {
  const fromEnv = Deno.env.get("GEMINI_MODEL");
  // Ignore a setting that points at a retired model.
  if (fromEnv && !/^gemini-(1\.|2\.0-|2\.5-flash$)/.test(fromEnv)) return fromEnv;
  if (cached) return cached;
  try {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?pageSize=200&key=${key}`, { signal: AbortSignal.timeout(8000) });
    if (r.ok) {
      const j = await r.json();
      const names: string[] = (j.models ?? [])
        .filter((m: { supportedGenerationMethods?: string[] }) => (m.supportedGenerationMethods ?? []).includes("generateContent"))
        .map((m: { name: string }) => m.name.replace(/^models\//, ""));
      // Stable "gemini-X.Y-flash" first (newest version), then any flash, then the alias.
      const ver = (n: string) => Number(n.match(/gemini-(\d+(?:\.\d+)?)/)?.[1] ?? 0);
      const stable = names.filter((n) => /^gemini-\d+(\.\d+)?-flash$/.test(n)).sort((a, b) => ver(b) - ver(a));
      const anyFlash = names.filter((n) => /^gemini-[\d.]+-flash/.test(n) && !/lite|image|tts|audio|live|thinking|exp/.test(n))
        .sort((a, b) => ver(b) - ver(a));
      cached = stable[0] ?? (names.includes("gemini-flash-latest") ? "gemini-flash-latest" : anyFlash[0]) ?? "gemini-flash-latest";
      return cached;
    }
  } catch { /* fall back */ }
  return "gemini-flash-latest";
}

/** Models to try in order: the main flash model, then "lite" ones. On Google's free tier each model has
 *  its own daily quota, so when one says 429 (quota used up) the next can still answer. */
export async function geminiModels(key: string): Promise<string[]> {
  const main = await geminiModel(key);
  return [...new Set([main, "gemini-flash-latest", "gemini-flash-lite-latest", "gemini-2.5-flash-lite"])];
}
