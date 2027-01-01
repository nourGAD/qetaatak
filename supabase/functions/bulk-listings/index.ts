// قطعتك — Excel bulk upload for sellers with many items.
//   GET  ?template=1          → the Excel template (live sections list + governorates), no login needed.
//   POST {file: base64, dry_run?: true} → reads the sheet; dry_run returns what would be posted (and row
//        problems) without saving; otherwise posts the good rows as the seller (RLS + all listing triggers
//        apply). Photos: links in the "photos" column (any public link, Google Drive share links too) are
//        copied into our storage; rows without photos can get them later from "My ads".
// Limits: user_limits.bulk_rows rows per file (default 50), 5 files a day.
import { createClient } from "npm:@supabase/supabase-js@2";
import * as XLSX from "npm:xlsx@0.18.5";
import { reportStatus } from "../_shared/status.ts";
import { safeFetch } from "../_shared/safe_fetch.ts";

const SB_URL = Deno.env.get("SUPABASE_URL")!;
const admin = createClient(SB_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, status = 200) => Response.json(b, { status, headers: cors });
const BUCKET = "listing-images";
const DEFAULT_ROWS = 50;
const FILES_PER_DAY = 5;
const MAX_PHOTOS = 6;

const GOVS: [string, string, string][] = [
  ["cairo", "القاهرة", "Cairo"], ["giza", "الجيزة", "Giza"], ["alexandria", "الإسكندرية", "Alexandria"],
  ["qalyubia", "القليوبية", "Qalyubia"], ["sharqia", "الشرقية", "Sharqia"], ["dakahlia", "الدقهلية", "Dakahlia"],
  ["gharbia", "الغربية", "Gharbia"], ["monufia", "المنوفية", "Monufia"], ["beheira", "البحيرة", "Beheira"],
  ["kafr_el_sheikh", "كفر الشيخ", "Kafr El Sheikh"], ["damietta", "دمياط", "Damietta"], ["port_said", "بورسعيد", "Port Said"],
  ["ismailia", "الإسماعيلية", "Ismailia"], ["suez", "السويس", "Suez"], ["faiyum", "الفيوم", "Faiyum"],
  ["beni_suef", "بني سويف", "Beni Suef"], ["minya", "المنيا", "Minya"], ["asyut", "أسيوط", "Asyut"],
  ["sohag", "سوهاج", "Sohag"], ["qena", "قنا", "Qena"], ["luxor", "الأقصر", "Luxor"], ["aswan", "أسوان", "Aswan"],
  ["red_sea", "البحر الأحمر", "Red Sea"], ["new_valley", "الوادي الجديد", "New Valley"], ["matrouh", "مطروح", "Matrouh"],
  ["north_sinai", "شمال سيناء", "North Sinai"], ["south_sinai", "جنوب سيناء", "South Sinai"],
];

// Column headers (Arabic as in the template; English and close spellings accepted too).
const COLS: Record<string, string[]> = {
  title: ["العنوان", "اسم المنتج", "title", "name"],
  category: ["القسم", "category", "section"],
  price: ["السعر", "price"],
  condition: ["الحالة", "condition"],
  description: ["الوصف", "description", "details"],
  governorate: ["المحافظة", "governorate", "city"],
  area: ["المنطقة", "area"],
  negotiable: ["قابل للتفاوض", "negotiable"],
  photos: ["روابط الصور", "الصور", "photos", "images", "photo_urls"],
};

type Cat = { id: number; parent_id: number | null; name_ar: string; name_en: string };

const norm = (s: unknown) => String(s ?? "").trim().toLowerCase()
  .replace(/[أإآ]/g, "ا").replace(/ة/g, "ه").replace(/ى/g, "ي").replace(/[\u064B-\u0652ـ]/g, "").replace(/\s+/g, " ");
const digits = (s: unknown) => String(s ?? "").replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d)));

async function categories(): Promise<Cat[]> {
  const { data } = await admin.from("categories").select("id, parent_id, name_ar, name_en").order("id");
  return (data ?? []) as Cat[];
}

function catPath(c: Cat, all: Cat[]): string {
  const p = c.parent_id ? all.find((x) => x.id === c.parent_id) : undefined;
  return p ? `${p.name_ar} › ${c.name_ar}` : c.name_ar;
}

function findCat(v: unknown, all: Cat[]): Cat | undefined {
  const s = digits(v).trim();
  if (/^\d+$/.test(s)) return all.find((c) => c.id === Number(s));
  const n = norm(s);
  if (!n) return undefined;
  const last = norm(s.split(/›|>|\/|-/).pop());
  return all.find((c) => norm(c.name_ar) === n || norm(c.name_en) === n || norm(catPath(c, all)) === n) ??
    all.find((c) => norm(c.name_ar) === last || norm(c.name_en) === last);
}

function findGov(v: unknown): string | null {
  const n = norm(v);
  if (!n) return null;
  return GOVS.find((g) => g[0] === n || norm(g[1]) === n || norm(g[2]) === n)?.[0] ?? null;
}

function template(all: Cat[]): ArrayBuffer {
  const wb = XLSX.utils.book_new();
  const head = ["العنوان", "القسم", "السعر", "الحالة", "الوصف", "المحافظة", "المنطقة", "قابل للتفاوض", "روابط الصور"];
  const sample = all.find((c) => c.parent_id) ?? all[0];
  const ads = XLSX.utils.aoa_to_sheet([
    head,
    ["فلتر زيت تويوتا كورولا 2018 أصلي", sample ? sample.id : "", 350, "جديد", "أصلي ياباني، متاح كمية", "القاهرة", "مدينة نصر", "نعم",
      "https://example.com/photo1.jpg , https://example.com/photo2.jpg"],
  ]);
  ads["!cols"] = [{ wch: 36 }, { wch: 22 }, { wch: 10 }, { wch: 10 }, { wch: 40 }, { wch: 14 }, { wch: 14 }, { wch: 12 }, { wch: 60 }];
  XLSX.utils.book_append_sheet(wb, ads, "الإعلانات");
  const help = XLSX.utils.aoa_to_sheet([
    ["إزاي تملا الشيت"],
    ["• كل صف = إعلان. امسح صف المثال قبل الرفع."],
    ["• العنوان: من 3 لـ 120 حرف. السعر: رقم بس (مش رقم موبايل)."],
    ["• القسم: اكتب رقم القسم أو اسمه من شيت «الأقسام»."],
    ["• الحالة: جديد أو مستعمل. قابل للتفاوض: نعم أو لا."],
    ["• المحافظة: من شيت «المحافظات» (لو فاضية بناخد محافظتك من حسابك)."],
    ["• روابط الصور: لحد 6 روابط بينهم فاصلة. ينفع روابط Google Drive (خليها «أي حد معاه اللينك»)."],
    ["• مفيش صور؟ عادي — ارفع الشيت وبعدين ضيف الصور من «إعلاناتي» لكل إعلان."],
  ]);
  help["!cols"] = [{ wch: 90 }];
  XLSX.utils.book_append_sheet(wb, help, "التعليمات");
  const cats = XLSX.utils.aoa_to_sheet([["رقم القسم", "القسم", "Category"], ...all.map((c) => [c.id, catPath(c, all), c.name_en])]);
  cats["!cols"] = [{ wch: 10 }, { wch: 40 }, { wch: 30 }];
  XLSX.utils.book_append_sheet(wb, cats, "الأقسام");
  const govs = XLSX.utils.aoa_to_sheet([["المحافظة", "Governorate"], ...GOVS.map((g) => [g[1], g[2]])]);
  XLSX.utils.book_append_sheet(wb, govs, "المحافظات");
  return XLSX.write(wb, { type: "array", bookType: "xlsx" }) as ArrayBuffer;
}

function directLink(u: string): string {
  const d = u.match(/drive\.google\.com\/(?:file\/d\/|open\?id=|uc\?(?:export=\w+&)?id=)([\w-]+)/);
  if (d) return `https://drive.google.com/uc?export=download&id=${d[1]}`;
  if (/dropbox\.com/.test(u)) return u.replace(/[?&]dl=0/, "").replace(/(\?|$)/, (m) => (m ? "?dl=1&" : "?dl=1"));
  return u;
}

async function copyPhoto(url: string, path: string): Promise<string | null> {
  try {
    const r = await safeFetch(directLink(url), { signal: AbortSignal.timeout(15000) });
    if (!r || !r.ok) return null;
    const type = r.headers.get("content-type") ?? "";
    if (!type.startsWith("image/")) return null;
    const buf = new Uint8Array(await r.arrayBuffer());
    if (buf.length < 1000 || buf.length > 8_000_000) return null;
    const ext = type.includes("png") ? "png" : type.includes("webp") ? "webp" : "jpg";
    const { error } = await admin.storage.from(BUCKET).upload(`${path}.${ext}`, buf, { contentType: type, upsert: true });
    if (error) return null;
    return admin.storage.from(BUCKET).getPublicUrl(`${path}.${ext}`).data.publicUrl;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const all = await categories();

  if (req.method === "GET") {
    const bytes = template(all);
    return new Response(bytes, {
      headers: {
        ...cors,
        "Content-Type": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "Content-Disposition": "attachment; filename=\"qetaatak-listings.xlsx\"",
      },
    });
  }

  const auth = req.headers.get("Authorization") ?? "";
  const { data: who } = await admin.auth.getUser(auth.replace(/^Bearer\s+/i, ""));
  const uid = who?.user?.id;
  if (!uid) return json({ error: "login" }, 401);

  let body: { file?: string; dry_run?: boolean };
  try { body = await req.json(); } catch { return json({ error: "bad_file" }, 400); }
  if (!body.file) return json({ error: "bad_file" }, 400);

  let rows: Record<string, unknown>[];
  try {
    const bin = Uint8Array.from(atob(body.file.replace(/^data:[^,]*,/, "")), (c) => c.charCodeAt(0));
    const wb = XLSX.read(bin, { type: "array" });
    const sheet = wb.Sheets[wb.SheetNames[0]];
    rows = XLSX.utils.sheet_to_json(sheet, { defval: "" }) as Record<string, unknown>[];
  } catch {
    return json({ error: "bad_file" }, 400);
  }

  // Map the sheet's headers to our fields.
  const pick = (row: Record<string, unknown>, field: string) => {
    for (const k of Object.keys(row)) if (COLS[field].some((h) => norm(h) === norm(k))) return row[k];
    return "";
  };
  rows = rows.filter((r) => Object.values(r).some((v) => String(v).trim() !== ""));
  if (!rows.length) return json({ error: "empty" }, 400);

  const { data: lim } = await admin.from("user_limits").select("bulk_rows").eq("user_id", uid).maybeSingle();
  const maxRows = (lim?.bulk_rows as number | null) ?? DEFAULT_ROWS;
  if (rows.length > maxRows) return json({ error: "too_many", max: maxRows, rows: rows.length }, 400);

  const { data: prof } = await admin.from("profiles").select("city").eq("id", uid).maybeSingle();
  const myGov = findGov(prof?.city) ?? (prof?.city as string | null) ?? null;

  type Item = { row: number; data: Record<string, unknown>; photos: string[] };
  const ok: Item[] = [];
  const problems: { row: number; title: string; reason: string }[] = [];
  rows.forEach((r, i) => {
    const row = i + 2; // header is row 1
    const title = String(pick(r, "title")).trim().replace(/\s+/g, " ");
    const priceS = digits(pick(r, "price")).replace(/[^0-9.]/g, "");
    const price = Number(priceS);
    const cat = findCat(pick(r, "category"), all);
    const condS = norm(pick(r, "condition"));
    const gov = findGov(pick(r, "governorate")) ?? myGov;
    const neg = norm(pick(r, "negotiable"));
    const photos = String(pick(r, "photos")).split(/[\s,،;|]+/).filter((u) => /^https?:\/\//i.test(u)).slice(0, MAX_PHOTOS);
    let reason = "";
    if (title.length < 3 || title.length > 120) reason = "title";
    else if (!cat) reason = "category";
    else if (!priceS || !Number.isFinite(price) || price < 0) reason = "price";
    else if (/^(0?1[0125]\d{8}|201[0125]\d{8}|0?5\d{8}|9665\d{8})$/.test(String(Math.round(price)))) reason = "price_phone";
    if (reason) { problems.push({ row, title, reason }); return; }
    const desc = String(pick(r, "description")).trim();
    const area = String(pick(r, "area")).trim();
    ok.push({
      row,
      photos,
      data: {
        title, category_id: cat!.id, price,
        condition: /مستعمل|used|مستخدم/.test(condS) ? "used" : "new",
        description: desc || null, governorate: gov, area: area || null,
        negotiable: /^(نعم|اه|ايوه|yes|y|true|1)$/.test(neg),
      },
    });
  });

  if (body.dry_run) {
    return json({
      ok: ok.length, problems, max: maxRows,
      preview: ok.slice(0, 5).map((o) => ({ row: o.row, title: o.data.title, price: o.data.price, photos: o.photos.length,
        category: catPath(all.find((c) => c.id === o.data.category_id)!, all) })),
    });
  }

  // Real upload: count the file against the daily quota.
  const { data: allowed } = await admin.rpc("take_search_quota", { p_key: `bulk:${uid}`, p_limit: FILES_PER_DAY });
  if (allowed === false) return json({ error: "limit" }, 429);

  // Post as the seller so RLS and every listing trigger (price guard, review, free boost…) apply.
  const asUser = createClient(SB_URL, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: auth } } });
  const created: number[] = [];
  let photosCopied = 0;
  for (const it of ok) {
    const { data: row, error } = await asUser.from("listings").insert({ ...it.data, seller_id: uid }).select("id").single();
    if (error || !row) {
      problems.push({ row: it.row, title: String(it.data.title), reason: /price_phone/.test(error?.message ?? "") ? "price_phone" : /ad_links/.test(error?.message ?? "") ? "ad_links" : "save" });
      continue;
    }
    const id = row.id as number;
    created.push(id);
    if (it.photos.length) {
      const urls = (await Promise.all(it.photos.map((u, j) => copyPhoto(u, `${uid}/${id}/xl_${Date.now()}_${j}`))))
        .filter((u): u is string => !!u);
      if (urls.length) {
        await asUser.from("listing_images").insert(urls.map((url, j) => ({ listing_id: id, url, sort_order: j })));
        photosCopied += urls.length;
      }
    }
  }
  await reportStatus("bulk_listings", created.length > 0 || ok.length === 0, created.length ? "" : "no rows saved").catch(() => {});
  return json({ created: created.length, ids: created, photos: photosCopied, problems });
});
