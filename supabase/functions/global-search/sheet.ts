import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

const source = "offers_sheet";
const url = "https://docs.google.com/spreadsheets/d/1HKfPZurFdPbCB2lggznB8pKmPnSii1YfPkGxP0VvezA/export?format=csv&gid=88533062";
export const currencies: Record<string,string> = { EG:"EGP", SA:"SAR", AE:"AED", US:"USD", GB:"GBP", KW:"KWD", QA:"QAR", JO:"JOD",
  BH:"BHD", OM:"OMR", MA:"MAD", TN:"TND", DZ:"DZD", IQ:"IQD", LB:"USD", TR:"TRY", DE:"EUR", FR:"EUR", IT:"EUR", ES:"EUR", NL:"EUR",
  IN:"INR", PK:"PKR", CA:"CAD", AU:"AUD" };
export function csv(input: string) {
  const rows: string[][] = [];
  let row: string[] = [], field = "", quoted = false;
  for (let i=0;i<input.length;i++) {
    const c=input[i];
    if (c==='"') {
      if (quoted && input[i+1]==='"') { field+='"'; i++; }
      else quoted=!quoted;
    } else if (!quoted && (c===',' || c==='\n')) {
      row.push(field.trim()); field="";
      if (c==='\n') { rows.push(row); row=[]; }
    } else if (c!=='\r') field+=c;
  }
  if (quoted) throw Error("Incomplete CSV");
  if (row.length || field) rows.push([...row,field.trim()]);
  return rows;
}

// Sheet dates are Egyptian wall time. A date without a time includes the entire day.
function expiry(value:string) {
  const m=/^(\d{4}-\d\d-\d\d)(?:[ T](\d\d?:\d\d)(?::(\d\d))?)?$/.exec(value);
  if (!m) return NaN;
  const wall=Date.parse(m[1]+"T"+(m[2]?.padStart(5,"0")??"23:59")+":"+(m[3]??(m[2]?"00":"59"))+"Z");
  if (!Number.isFinite(wall) || new Date(wall).toISOString().slice(0,10)!==m[1]) return NaN;
  const fmt=new Intl.DateTimeFormat("sv-SE",{timeZone:"Africa/Cairo",dateStyle:"short",timeStyle:"medium"});
  let t=wall;
  for(let i=0;i<2;i++) t+=wall-Date.parse(fmt.format(t).replace(" ","T")+"Z");
  return t;
}

function valid(value:string) {
  try {
    const u=new URL(value);
    return u.protocol==="https:" && !u.username && !u.password && !u.port &&
      /^[a-z0-9.-]+\.[a-z]{2,}$/.test(u.hostname) && !/\s/.test(value);
  } catch { return false; }
}

// Jumia's jmia.io short links send shoppers to the Jumia app's store listing, not to the product,
// and on iPhone they end on "Can't reach page". Jumia offers open the product page itself.
// Set JUMIA_DEEPLINK (Edge secret) to a deep-link template with {url}, e.g. an Admitad or Jumia KOL
// link like https://ad.admitad.com/g/XXXX/?ulp={url}, and Jumia rows keep the commission while opening the product.
function jumiaDeeplink(): string {
  try { return (globalThis as {Deno?:{env:{get(k:string):string|undefined}}}).Deno?.env.get("JUMIA_DEEPLINK") ?? ""; }
  catch { return ""; } // tests run without env access
}
export function offerLink(affiliate:string,product:string,deeplink=jumiaDeeplink()) {
  // The sheet's affiliate links (jmia.io included) open the product with our commission: always use them,
  // unless a JUMIA_DEEPLINK template is set on purpose.
  if (new URL(affiliate).hostname==="jmia.io" && deeplink.includes("{url}")) return deeplink.replace("{url}", encodeURIComponent(product));
  return affiliate;
}

export function offers(rows:string[][],now:number) {
  const [header,...data]=rows;
  if (!header || header.slice(0,13).join("|")!=="Date|Product Name|Category|Sale Price|Original Price|Discount|Affiliate URL|Product URL|Offer Type|Country|Image URL|Expiry Date|Store") throw Error("Offers header");
  const seen=new Set<string>(), links=new Set<string>();
  let rejected=0;
  // Why rows were skipped, by store: shown in the admin's auto-deals tab and db-check.
  const reasons:Record<string,Record<string,number>>={};
  const skip=(store:string,why:string)=>{ rejected++; const s=(store||"?").slice(0,30); (reasons[s]??={})[why]=(reasons[s][why]??0)+1; };
  const result=[];
  for(const row of data) {
    if(!row.some(Boolean)) continue;
    const [date,title,,sale,original,,affiliate,product,kind,country,image,end,store]=row;
    const price=Number(sale?.replaceAll(",","")), old=Number(original?.replaceAll(",",""));
    const until=expiry(end), cc=country?.toUpperCase();
    const start=expiry(date+" 00:00");
    if(!store || !title || title.length<4) { skip(store,"missing store or name"); continue; }
    if(!Object.hasOwn(currencies,cc)) { skip(store,`country ${cc||"empty"}`); continue; }
    if(!valid(product) || !valid(affiliate)) { skip(store,"bad link"); continue; }
    if(!(price>0 && old>price && old<1e10)) { skip(store,"prices (sale must be below original)"); continue; }
    if(!(start<=now)) { skip(store,"starts later"); continue; }
    if(!(until>now)) { skip(store,"expired or bad expiry date"); continue; }
    const key=cc+":"+new URL(product).origin+new URL(product).pathname+new URL(product).search;
    if(seen.has(key)||links.has(affiliate)){ skip(store,"duplicate"); continue; }
    seen.add(key); links.add(affiliate);
    result.push({flash_sale:kind.trim().toLowerCase()==="flash sale",source:store.slice(0,80),title:title.replace(/\s+/g," ").slice(0,180),price,original_price:old,
      currency:currencies[cc],product_url:offerLink(affiliate,product),image_url:valid(image)?image:null,
      expires_at:new Date(until).toISOString(),verified_until:new Date(Math.min(until,now+86400000)).toISOString(),
      updated_at:new Date(now).toISOString()});
  }
  if(!result.length && rejected && data.some(r=>r.some(Boolean)&&!(expiry(r[11])<=now))) throw Error("Invalid data");
  return {result,rejected,reasons};
}

export async function refreshSheet(db:SupabaseClient) {
  const table=()=>db.from("auto_deal_sources");
  const {data,error}=await table().upsert({id:source,name:"Google Sheets · Offers",configured:true},{onConflict:"id"}).select("enabled").single();
  if(error || !data) throw Error("Sheet registration");
  if(!data.enabled) return {status:"disabled"};
  const report:Record<string,unknown>={last_run:new Date().toISOString(),last_status:"error",accepted:0,rejected:0};
  try {
    const response=await fetch(url,{signal:AbortSignal.timeout(15000)});
    if(!response.ok || !response.body || response.headers.get("content-type")?.includes("text/html")) throw Error("Sheet unavailable");
    let text="";
    const decoder=new TextDecoder();
    for await(const chunk of response.body) {
      text+=decoder.decode(chunk,{stream:true});
      if(text.length>2000000) throw Error("Oversize");
    }
    const {result,rejected,reasons}=offers(csv(text+decoder.decode()),Date.now());
    const write=await db.rpc("refresh_sheet_snapshot",{p_offers:result});
    if(write.error) throw Error("Sheet write");
    Object.assign(report,{last_status:"ok",accepted:result.length,rejected,last_reasons:reasons});
  } catch { console.error("Offers sheet import failed; check access, header, dates and database"); }
  const update=await table().update(report).eq("id",source);
  if(update.error) throw Error("Sheet report");
  return report;
}
