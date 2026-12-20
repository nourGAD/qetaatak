// Many more jobs, automatically (pg_cron every 6 hours):
//  1) Remote jobs from free public job APIs (Remotive, Jobicy) — no cost.
//  2) Popular job searches in Egypt, Saudi Arabia and the UAE, refreshed in rotation through Serper
//     (one combined search per term, ~2 credits), so people see fresh jobs without paying per tap.

// deno-lint-ignore no-explicit-any
type Db = any;
type Job = { url: string; title: string; company: string | null; location: string | null; via: string | null;
  posted: string | null; job_type: string | null; logo: string | null; query: string };

const SITES: Record<string, { q: string; names: [RegExp, string][]; where: string }> = {
  EG: {
    q: "site:wuzzuf.net/jobs/p OR site:linkedin.com/jobs/view OR site:forasna.com OR site:bayt.com/en/egypt/jobs OR site:eg.indeed.com/viewjob",
    names: [[/wuzzuf\.net\/jobs\/p\//, "Wuzzuf"], [/linkedin\.com\/jobs\/view\//, "LinkedIn"], [/forasna\.com\/(a3lan-wazifa|job|wazifa)/, "Forasna"],
      [/bayt\.com\/.*jobs\/[^/?]*\d{5,}/, "Bayt"], [/indeed\.com\/(viewjob|rc\/clk|m\/viewjob)/, "Indeed"]],
    where: "مصر",
  },
  SA: {
    q: "site:bayt.com/en/saudi-arabia/jobs OR site:linkedin.com/jobs/view OR site:naukrigulf.com OR site:sa.indeed.com/viewjob",
    names: [[/bayt\.com\/.*jobs\/[^/?]*\d{5,}/, "Bayt"], [/linkedin\.com\/jobs\/view\//, "LinkedIn"], [/naukrigulf\.com\/.+-jid-\d+/, "Naukrigulf"],
      [/indeed\.com\/(viewjob|rc\/clk|m\/viewjob)/, "Indeed"]],
    where: "السعودية",
  },
  AE: {
    q: "site:bayt.com/en/uae/jobs OR site:linkedin.com/jobs/view OR site:naukrigulf.com OR site:ae.indeed.com/viewjob",
    names: [[/bayt\.com\/.*jobs\/[^/?]*\d{5,}/, "Bayt"], [/linkedin\.com\/jobs\/view\//, "LinkedIn"], [/naukrigulf\.com\/.+-jid-\d+/, "Naukrigulf"],
      [/indeed\.com\/(viewjob|rc\/clk|m\/viewjob)/, "Indeed"]],
    where: "الإمارات",
  },
};

/** What people search for most, plus the common jobs. [country, what we save it as, what we ask Google]. */
export const JOB_TERMS: [string, string, string][] = [
  ...["محاسب", "مبيعات", "خدمة عملاء", "كول سنتر", "شغل من البيت", "مهندس مدني", "مهندس كهرباء", "مهندس ميكانيكا",
    "مبرمج", "مصمم جرافيك", "تسويق", "سكرتارية", "موارد بشرية", "مندوب مبيعات", "سواق", "أمن", "كاشير", "أمين مخزن",
    "صيدلي", "ممرض", "طبيب", "مدرس", "شيف", "فني صيانة", "محامي", "إدخال بيانات", "موظف إداري", "حديث التخرج",
    "مهندس زراعي", "مهندس بترول"].map((t): [string, string, string] => ["EG", t, `وظيفة ${t} مصر`]),
  ...["محاسب", "مبيعات", "مهندس", "سائق", "ممرض", "خدمة عملاء"].map((t): [string, string, string] => ["SA", t, `وظيفة ${t} السعودية`]),
  ...[["محاسب", "accountant"], ["مبيعات", "sales"], ["استقبال", "receptionist"], ["سائق", "driver"], ["مهندس", "engineer"], ["خدمة عملاء", "customer service"]]
    .map(([ar, en]): [string, string, string] => ["AE", ar, `${en} jobs UAE`]),
];

function parseTitle(raw: string, site: string, where: string) {
  const parts = raw.split(/\s+[-|–]\s+/).map((x) => x.trim()).filter(Boolean)
    .filter((x) => !/^(wuzzuf|linkedin|bayt(\.com)?|indeed|forasna|naukri ?gulf)/i.test(x) && x.toLowerCase() !== site.toLowerCase());
  let title = (parts[0] ?? raw).replace(/^(job|وظيفة)\s*[:：-]?\s*/i, "");
  let location: string | null = null;
  const m = title.match(/^(.+?)\s+(?:Jobs?|وظيفة|وظائف)?\s*(?:in|في)\s+(.+)$/i);
  if (m) { title = m[1].replace(/\s+Jobs?$/i, ""); location = m[2]; }
  const company = parts.find((x, i) => i > 0 && x.length < 60 && !/egypt|مصر|cairo|القاهرة|saudi|riyadh|jeddah|uae|dubai|abu dhabi|hiring/i.test(x)) ?? null;
  return { title: title.slice(0, 140), company, location: (location ?? where).slice(0, 80) };
}

async function serperJobs(key: string, cc: string, term: string, ask: string): Promise<Job[]> {
  const s = SITES[cc];
  const r = await fetch("https://google.serper.dev/search", {
    method: "POST",
    headers: { "X-API-KEY": key, "Content-Type": "application/json" },
    body: JSON.stringify({ q: `${ask} ${s.q}`, gl: cc.toLowerCase(), hl: cc === "AE" ? "en" : "ar", num: 20, tbs: "qdr:m" }),
    signal: AbortSignal.timeout(15000),
  });
  if (!r.ok) throw new Error(`serper ${r.status} ${(await r.text()).slice(0, 80)}`);
  // deno-lint-ignore no-explicit-any
  const organic = ((await r.json())?.organic ?? []) as any[];
  const out: Job[] = [];
  for (const o of organic) {
    const url = String(o.link ?? "");
    const site = s.names.find(([re]) => re.test(url))?.[1];
    if (!site || !o.title || !url.startsWith("https://")) continue;
    const p = parseTitle(String(o.title), site, s.where);
    out.push({ url, ...p, via: site, posted: o.date ?? null, job_type: null, logo: o.imageUrl ?? null, query: term });
  }
  return out;
}

async function remoteJobs(): Promise<Job[]> {
  const out: Job[] = [];
  try {
    const r = await fetch("https://remotive.com/api/remote-jobs?limit=80", { signal: AbortSignal.timeout(15000) });
    // deno-lint-ignore no-explicit-any
    for (const j of ((await r.json())?.jobs ?? []) as any[]) {
      if (!String(j.url ?? "").startsWith("https://") || !j.title) continue;
      out.push({ url: j.url, title: String(j.title).slice(0, 140), company: j.company_name ?? null,
        location: `عن بعد${j.candidate_required_location ? " — " + String(j.candidate_required_location).slice(0, 50) : ""}`,
        via: "Remotive", posted: j.publication_date ? String(j.publication_date).slice(0, 10) : null,
        job_type: j.job_type ?? null, logo: j.company_logo ?? null, query: "feed:remote" });
    }
  } catch (e) { console.error("remotive", String(e).slice(0, 80)); }
  try {
    const r = await fetch("https://jobicy.com/api/v2/remote-jobs?count=50", { signal: AbortSignal.timeout(15000) });
    // deno-lint-ignore no-explicit-any
    for (const j of ((await r.json())?.jobs ?? []) as any[]) {
      if (!String(j.url ?? "").startsWith("https://") || !j.jobTitle) continue;
      out.push({ url: j.url, title: String(j.jobTitle).slice(0, 140), company: j.companyName ?? null,
        location: `عن بعد${j.jobGeo ? " — " + String(j.jobGeo).slice(0, 50) : ""}`,
        via: "Jobicy", posted: j.pubDate ? String(j.pubDate).slice(0, 10) : null,
        job_type: Array.isArray(j.jobType) ? j.jobType.join(", ").slice(0, 40) : null, logo: j.companyLogo ?? null, query: "feed:remote" });
    }
  } catch (e) { console.error("jobicy", String(e).slice(0, 80)); }
  return out;
}

async function save(supabase: Db, jobs: Job[]) {
  const seen = new Set<string>();
  const rows = jobs.filter((j) => !seen.has(j.url) && seen.add(j.url)).map((j) => ({ ...j, updated_at: new Date().toISOString() }));
  if (!rows.length) return 0;
  const { error } = await supabase.from("external_jobs").upsert(rows, { onConflict: "url" });
  if (error) throw error;
  return rows.length;
}

export async function refreshJobs(supabase: Db, serperKey: string, batch = 8) {
  const report: Record<string, number | string> = {};
  report.remote = await save(supabase, await remoteJobs()).catch((e) => String(e).slice(0, 60));

  if (serperKey) {
    // The terms refreshed longest ago go first.
    const keys = JOB_TERMS.map(([cc, t]) => `jobs_auto:${cc}:${t}`);
    const { data: done } = await supabase.from("external_search_cache").select("query, fetched_at").in("query", keys);
    const at = new Map<string, number>((done ?? []).map((d: { query: string; fetched_at: string }) => [d.query, new Date(d.fetched_at).getTime()]));
    const order = JOB_TERMS.map((t, i) => ({ t, k: keys[i], at: at.get(keys[i]) ?? 0 })).sort((a, b) => a.at - b.at).slice(0, batch);
    for (const { t: [cc, term, ask], k } of order) {
      try {
        const n = await save(supabase, await serperJobs(serperKey, cc, term, ask));
        await supabase.from("external_search_cache").upsert({ query: k, fetched_at: new Date().toISOString(), results: n });
        report[`${cc}:${term}`] = n;
      } catch (e) {
        report[`${cc}:${term}`] = String(e).slice(0, 40);
      }
    }
  }
  // Old jobs are usually filled: keep three weeks.
  await supabase.from("external_jobs").delete().lt("updated_at", new Date(Date.now() - 21 * 864e5).toISOString());
  const { count } = await supabase.from("external_jobs").select("id", { count: "exact", head: true });
  report.total = count ?? 0;
  return report;
}
