import fs from 'node:fs'; import crypto from 'node:crypto';
let kid=process.env.ASC_KEY_ID?.trim(), iss=process.env.ASC_ISSUER_ID?.trim(), p8=process.env.ASC_KEY_P8?.trim();
if(kid && kid.includes('-') && iss && !iss.includes('-')) [kid,iss]=[iss,kid];
if(p8 && !p8.includes('BEGIN')) p8=Buffer.from(p8,'base64').toString();
const b64u=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
const now=Math.floor(Date.now()/1000);
const unsigned=`${b64u({alg:'ES256',kid,typ:'JWT'})}.${b64u({iss,iat:now,exp:now+1100,aud:'appstoreconnect-v1'})}`;
const sig=crypto.sign('sha256',Buffer.from(unsigned),{key:p8,dsaEncoding:'ieee-p1363'}).toString('base64url');
const H={Authorization:`Bearer ${unsigned}.${sig}`,'Content-Type':'application/json'};
const API='https://api.appstoreconnect.apple.com/v1';
async function req(m,path,body){const r=await fetch(API+path,{method:m,headers:H,body:body?JSON.stringify(body):undefined});const t=await r.text();let j;try{j=JSON.parse(t)}catch{j={raw:t}} if(!r.ok){console.log('ERR',m,path,r.status,JSON.stringify(j).slice(0,4000));} return {s:r.status,j};}
const meta=JSON.parse(fs.readFileSync('tools/metadata.json','utf8'));
const PRIV='https://nourgad.github.io/sahtein-privacy/';
let r=await req('GET',`/apps?filter[bundleId]=com.nourgad.sahtein`);
const app=r.j.data[0]; console.log('APP',app.id,app.attributes.name);
r=await req('GET',`/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=5&include=preReleaseVersion`);
for(const b of r.j.data) console.log('BUILD',b.id,b.attributes.version,b.attributes.processingState,b.attributes.uploadedDate);
const build=r.j.data.find(b=>b.attributes.version==='13'&&b.attributes.processingState==='VALID')||r.j.data.find(b=>b.attributes.processingState==='VALID')||r.j.data[0];
const pre=(r.j.included||[]).find(x=>x.id===build.relationships.preReleaseVersion.data.id);
const verStr=pre.attributes.version; console.log('LATEST BUILD',build.attributes.version,'VERSION',verStr);
r=await req('GET',`/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`);
for(const v of (r.j.data||[])) console.log('EXISTING VERSION',v.id,v.attributes.versionString,v.attributes.appStoreState);
const EDITABLE=['PREPARE_FOR_SUBMISSION','DEVELOPER_REJECTED','REJECTED','METADATA_REJECTED','INVALID_BINARY'];
let ver=(r.j.data||[]).find(v=>v.attributes.versionString===verStr&&EDITABLE.includes(v.attributes.appStoreState))
  ||(r.j.data||[]).find(v=>EDITABLE.includes(v.attributes.appStoreState))
  ||(r.j.data||[]).find(v=>v.attributes.versionString===verStr);
if(!ver){r=await req('POST','/appStoreVersions',{data:{type:'appStoreVersions',attributes:{platform:'IOS',versionString:verStr,releaseType:'MANUAL'},relationships:{app:{data:{type:'apps',id:app.id}}}}});ver=r.j.data;}
if(!ver){console.log('::notice::SUBMIT RESULT no editable version found');process.exit(1);}
if(ver.attributes.versionString!==verStr||ver.attributes.releaseType!=='MANUAL'){
  const pr=await req('PATCH',`/appStoreVersions/${ver.id}`,{data:{type:'appStoreVersions',id:ver.id,attributes:{versionString:verStr,releaseType:'MANUAL'}}});
  console.log('VERSION PATCH',pr.s);
  if(pr.j.data) ver=pr.j.data;
}
console.log('VERSION ID',ver.id,ver.attributes.versionString,ver.attributes.appStoreState);
if(!ver.attributes.copyright){const cr=await req('PATCH',`/appStoreVersions/${ver.id}`,{data:{type:'appStoreVersions',id:ver.id,attributes:{copyright:'2026 Nour Gad'}}});console.log('COPYRIGHT PATCH',cr.s);}
const br=await req('PATCH',`/appStoreVersions/${ver.id}/relationships/build`,{data:{type:'builds',id:build.id}});console.log('BUILD LINK',br.s,'build',build.attributes.version);
// version localizations
r=await req('GET',`/appStoreVersions/${ver.id}/appStoreVersionLocalizations?limit=20`);
for(const [locale,L] of Object.entries(meta.localizations)){
  const attrs={description:L.description,keywords:L.keywords,promotionalText:L.promotionalText,supportUrl:meta.app.supportUrl,marketingUrl:meta.app.marketingUrl};
  const ex=r.j.data.find(x=>x.attributes.locale===locale);
  if(ex) await req('PATCH',`/appStoreVersionLocalizations/${ex.id}`,{data:{type:'appStoreVersionLocalizations',id:ex.id,attributes:attrs}});
  else await req('POST','/appStoreVersionLocalizations',{data:{type:'appStoreVersionLocalizations',attributes:{locale,...attrs},relationships:{appStoreVersion:{data:{type:'appStoreVersions',id:ver.id}}}}});
  console.log('VLOC',locale,'done');
}
// app info localizations + categories
r=await req('GET',`/apps/${app.id}/appInfos?limit=5`);
const info=r.j.data.find(i=>['PREPARE_FOR_SUBMISSION','DEVELOPER_REJECTED','REJECTED'].includes(i.attributes.state))||r.j.data[0];
console.log('APPINFO',info.id,info.attributes.state);
await req('PATCH',`/appInfos/${info.id}`,{data:{type:'appInfos',id:info.id,relationships:{primaryCategory:{data:{type:'appCategories',id:'HEALTH_AND_FITNESS'}},secondaryCategory:{data:{type:'appCategories',id:'LIFESTYLE'}}}}});
r=await req('GET',`/appInfos/${info.id}/appInfoLocalizations?limit=20`);
for(const [locale,L] of Object.entries(meta.localizations)){
  const attrs={name:L.name,subtitle:L.subtitle,privacyPolicyUrl:PRIV};
  const ex=r.j.data.find(x=>x.attributes.locale===locale);
  if(ex) await req('PATCH',`/appInfoLocalizations/${ex.id}`,{data:{type:'appInfoLocalizations',id:ex.id,attributes:attrs}});
  else await req('POST','/appInfoLocalizations',{data:{type:'appInfoLocalizations',attributes:{locale,...attrs},relationships:{appInfo:{data:{type:'appInfos',id:info.id}}}}});
  console.log('ILOC',locale,'done');
}
// age rating declaration: complete explicit set (nulls in GET must be answered;
// never send deprecated ageRatingOverride together with ageRatingOverrideV2)
r=await req('GET',`/appInfos/${info.id}/ageRatingDeclaration`);
if(r.j.data){const id=r.j.data.id;const cur=r.j.data.attributes||{};
  const freq=['alcoholTobaccoOrDrugUseOrReferences','contests','gamblingSimulated','gunsOrOtherWeapons','horrorOrFearThemes','matureOrSuggestiveThemes','medicalOrTreatmentInformation','profanityOrCrudeHumor','sexualContentGraphicAndNudity','sexualContentOrNudity','violenceCartoonOrFantasy','violenceRealistic','violenceRealisticProlongedGraphicOrSadistic'];
  const bools={advertising:false,ageAssurance:false,gambling:false,healthOrWellnessTopics:true,lootBox:false,messagingAndChat:false,parentalControls:false,socialMedia:false,socialMediaAgeRestricted:false,unrestrictedWebAccess:false,userGeneratedContent:false};
  const a={};
  for(const k of freq) a[k]='NONE';
  Object.assign(a,bools);
  for(const k of ['datingAndRelationships','sharedLocation']) if(k in cur) a[k]=false;
  a.ageRatingOverrideV2='NONE';
  const rr=await req('PATCH',`/ageRatingDeclarations/${id}`,{data:{type:'ageRatingDeclarations',id,attributes:a}});console.log('::notice::AGE',rr.s,JSON.stringify(rr.j).slice(0,1500).replaceAll('%','%25'));}
// content rights + free pricing (both gate the version item)
{
  const cr=await req('PATCH',`/apps/${app.id}`,{data:{type:'apps',id:app.id,attributes:{contentRightsDeclaration:'USES_THIRD_PARTY_CONTENT'}}});
  console.log('::notice::CONTENT RIGHTS',cr.s,JSON.stringify(cr.j).slice(0,500).replaceAll('%','%25'));
  const ps=await req('GET',`/apps/${app.id}/appPriceSchedule`);
  console.log('::notice::PRICE SCHEDULE existing',ps.s,JSON.stringify(ps.j).slice(0,300).replaceAll('%','%25'));
  if(!ps.j.data){
    const pp=await req('GET',`/apps/${app.id}/appPricePoints?filter[territory]=USA&limit=200`);
    const free=(pp.j.data||[]).find(x=>parseFloat(x.attributes.customerPrice)===0);
    console.log('::notice::FREE PRICE POINT',free?.id||'none');
    if(free){
      const pr2=await req('POST','/appPriceSchedules',{data:{type:'appPriceSchedules',relationships:{app:{data:{type:'apps',id:app.id}},baseTerritory:{data:{type:'territories',id:'USA'}},manualPrices:{data:[{type:'appPrices',id:'${price-1}'}]}}},included:[{type:'appPrices',id:'${price-1}',attributes:{startDate:null,endDate:null},relationships:{appPricePoint:{data:{type:'appPricePoints',id:free.id}}}}]});
      console.log('::notice::PRICE CREATE',pr2.s,JSON.stringify(pr2.j).slice(0,800).replaceAll('%','%25'));
    }
  }
}
// review detail
r=await req('GET',`/appStoreVersions/${ver.id}/appStoreReviewDetail`);
const rdAttrs={contactFirstName:'Nour',contactLastName:'Gad',contactPhone:'+201111200148',contactEmail:'nour0gad@gmail.com',demoAccountRequired:false,notes:meta.review.notes};
if(r.j.data) await req('PATCH',`/appStoreReviewDetails/${r.j.data.id}`,{data:{type:'appStoreReviewDetails',id:r.j.data.id,attributes:rdAttrs}});
else await req('POST','/appStoreReviewDetails',{data:{type:'appStoreReviewDetails',attributes:rdAttrs,relationships:{appStoreVersion:{data:{type:'appStoreVersions',id:ver.id}}}}});
console.log('REVIEW DETAIL done');
// screenshots
r=await req('GET',`/appStoreVersions/${ver.id}/appStoreVersionLocalizations?limit=20`);
const locs=r.j.data;
for(const [locale,dirs] of [['ar-SA',{APP_IPHONE_67:'ar',APP_IPAD_PRO_3GEN_129:'ar-ipad'}],['en-US',{APP_IPHONE_67:'en',APP_IPAD_PRO_3GEN_129:'en-ipad'}]]){
  const loc=locs.find(x=>x.attributes.locale===locale); if(!loc){console.log('SKIP no localization',locale);continue;}
  let sr=await req('GET',`/appStoreVersionLocalizations/${loc.id}/appScreenshotSets?limit=20`);
  for(const [type,dir] of Object.entries(dirs)){
    let set=sr.j.data.find(s=>s.attributes.screenshotDisplayType===type);
    if(!set){const cr=await req('POST','/appScreenshotSets',{data:{type:'appScreenshotSets',attributes:{screenshotDisplayType:type},relationships:{appStoreVersionLocalization:{data:{type:'appStoreVersionLocalizations',id:loc.id}}}}});set=cr.j.data;}
    let er=await req('GET',`/appScreenshotSets/${set.id}/appScreenshots?limit=20`);
    const existing=new Set((er.j.data||[]).map(s=>s.attributes.fileName));
    for(let i=1;i<=10;i++){ if(!fs.existsSync(`asc-screenshots/${dir}/0${i}.jpg.b64`)) continue;
      const name=`0${i}.jpg`; if(existing.has(name)) continue;
      const buf=Buffer.from(fs.readFileSync(`asc-screenshots/${dir}/0${i}.jpg.b64`,'utf8'),'base64');
      const rr=await req('POST','/appScreenshots',{data:{type:'appScreenshots',attributes:{fileName:name,fileSize:buf.length},relationships:{appScreenshotSet:{data:{type:'appScreenshotSets',id:set.id}}}}});
      const shot=rr.j.data;
      for(const op of shot.attributes.uploadOperations){
        const chunk=buf.subarray(op.offset,op.offset+op.length);
        const headers={}; for(const h of op.requestHeaders) headers[h.name]=h.value;
        const up=await fetch(op.url,{method:op.method,headers,body:chunk});
        if(!up.ok) console.log('UPLOAD ERR',name,up.status);
      }
      const md5=crypto.createHash('md5').update(buf).digest('hex');
      await req('PATCH',`/appScreenshots/${shot.id}`,{data:{type:'appScreenshots',id:shot.id,attributes:{uploaded:true,sourceFileChecksum:md5}}});
    }
    er=await req('GET',`/appScreenshotSets/${set.id}/appScreenshots?limit=20`);
    console.log('::notice::SET RESULT',locale,type,'count',(er.j.data||[]).length,(er.j.data||[]).map(s=>`${s.attributes.fileName}:${s.attributes.assetDeliveryState?.state}`).join(' '));
  }
}
// submit: reuse an existing draft submission if present, add version 0.8.0 as an item, then submit
r=await req('GET',`/apps/${app.id}/reviewSubmissions?filter[platform]=IOS&include=appStoreVersionForReview,items&limit=20`);
let sub=null;
for(const x of (r.j.data||[])){console.log('EXISTING SUBMISSION',x.id,x.attributes.state,x.relationships?.appStoreVersionForReview?.data?.id||'-');}
sub=(r.j.data||[]).find(x=>x.attributes.state==='READY_FOR_REVIEW'&&x.relationships?.appStoreVersionForReview?.data?.id===ver.id)
  ||(r.j.data||[]).find(x=>x.attributes.state==='READY_FOR_REVIEW');
if(!sub){
  r=await req('POST','/reviewSubmissions',{data:{type:'reviewSubmissions',attributes:{platform:'IOS'},relationships:{app:{data:{type:'apps',id:app.id}}}}});
  console.log('SUBMISSION CREATE',r.s,JSON.stringify(r.j).slice(0,1000));
  sub=r.j.data;
  if(!sub){ // a draft may already exist (409): re-fetch and reuse it
    r=await req('GET',`/apps/${app.id}/reviewSubmissions?filter[platform]=IOS&include=appStoreVersionForReview,items&limit=20`);
    sub=(r.j.data||[]).find(x=>x.attributes.state==='READY_FOR_REVIEW');
    console.log('SUBMISSION REUSED AFTER 409',sub?.id);
  }
}
if(sub){
  let ir=await req('GET',`/reviewSubmissions/${sub.id}/items?limit=20`);
  const hasVersion=(ir.j.data||[]).some(it=>it.relationships?.appStoreVersion?.data?.id===ver.id);
  console.log('::notice::ITEMS existing',(ir.j.data||[]).length,'hasVersion',hasVersion,JSON.stringify(ir.j).slice(0,800).replaceAll('%','%25'));
  let itemOk=hasVersion;
  if(!hasVersion){
    ir=await req('POST','/reviewSubmissionItems',{data:{type:'reviewSubmissionItems',relationships:{reviewSubmission:{data:{type:'reviewSubmissions',id:sub.id}},appStoreVersion:{data:{type:'appStoreVersions',id:ver.id}}}}});
    console.log('::notice::ITEM',ir.s,JSON.stringify(ir.j).slice(0,2500).replaceAll('%','%25'));
    itemOk=!!ir.j.data;
  }
  if(!itemOk){console.log('::notice::SUBMIT RESULT version item failed, not submitted');}
  else{
    let sr2=await req('PATCH',`/reviewSubmissions/${sub.id}`,{data:{type:'reviewSubmissions',id:sub.id,attributes:{submitted:true}}});
    console.log('::notice::SUBMIT RESULT',sr2.s,sr2.j.data?.attributes?.state||'',JSON.stringify(sr2.j).slice(0,3000));
  }
} else console.log('::notice::SUBMIT RESULT no submission available');
console.log('DONE');
