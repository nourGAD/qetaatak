#!/usr/bin/env python3
import base64, json, os, subprocess, tempfile, time, urllib.error, urllib.parse, urllib.request
API="https://api.appstoreconnect.apple.com/v1"
def b64url(d): return base64.urlsafe_b64encode(d).rstrip(b"=").decode()
def token():
    now=int(time.time())
    h={"alg":"ES256","kid":os.environ["ASC_KEY_ID"],"typ":"JWT"}
    p={"iss":os.environ["ASC_ISSUER_ID"],"iat":now,"exp":now+900,"aud":"appstoreconnect-v1"}
    si=".".join([b64url(json.dumps(x,separators=(",",":")).encode()) for x in (h,p)]).encode()
    pk=os.environ["ASC_KEY_P8"]
    with tempfile.NamedTemporaryFile("w",suffix=".p8",delete=False) as f:
        f.write(pk if pk.endswith("\n") else pk+"\n"); kp=f.name
    try: der=subprocess.check_output(["openssl","dgst","-sha256","-sign",kp],input=si)
    finally: os.unlink(kp)
    pos=2
    if der[1]&0x80: pos+=der[1]&0x7F
    rl=der[pos+1]; r=der[pos+2:pos+2+rl].lstrip(b"\x00").rjust(32,b"\x00"); pos+=2+rl
    sl=der[pos+1]; s=der[pos+2:pos+2+sl].lstrip(b"\x00").rjust(32,b"\x00")
    return si.decode()+"."+b64url(r+s)
TOKEN=token()
def req(method,path,body=None):
    r=urllib.request.Request(API+path,data=json.dumps(body).encode() if body else None,method=method,
        headers={"Authorization":f"Bearer {TOKEN}","Content-Type":"application/json"})
    try:
        with urllib.request.urlopen(r,timeout=30) as resp:
            raw=resp.read().decode(); return resp.status,json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw=e.read().decode(errors="replace")
        try: return e.code,json.loads(raw)
        except Exception: return e.code,{"raw":raw[:1000]}
for bid,name in [("com.nourgad.sahtein","Sahtein"),("app.cvmatch.resume","CV Match")]:
    q="?"+urllib.parse.urlencode({"filter[identifier]":bid,"limit":5})
    st,data=req("GET","/bundleIds"+q)
    rows=data.get("data",[]) if st==200 else []
    if rows:
        print("ALREADY_REGISTERED",bid,rows[0]["id"],rows[0]["attributes"]); continue
    body={"data":{"type":"bundleIds","attributes":{"identifier":bid,"name":name,"platform":"IOS"}}}
    st,data=req("POST","/bundleIds",body)
    print("REGISTER",bid,"HTTP",st,json.dumps(data,ensure_ascii=False)[:2000])
