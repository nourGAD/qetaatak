'use strict';
(() => {
  const W=900,H=540,$=id=>document.getElementById(id);
  const cv=$('game'),ctx=cv.getContext('2d');
  const clamp=(x,a,b)=>Math.max(a,Math.min(b,x)), rnd=(a,b)=>a+Math.random()*(b-a);
  const hit=(a,b)=>a.x<b.x+b.w&&a.x+a.w>b.x&&a.y<b.y+b.h&&a.y+a.h>b.y;
  const circle=(c,x,y,r,color)=>{c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.fillStyle=color;c.fill()};
  const rect=(c,x,y,w,h,color)=>{c.fillStyle=color;c.fillRect(x,y,w,h)};
  const rounded=(c,x,y,w,h,r,color)=>{c.beginPath();c.roundRect(x,y,w,h,r);c.fillStyle=color;c.fill()};
  const line=(c,x,y,X,Y,color,width=2)=>{c.strokeStyle=color;c.lineWidth=width;c.beginPath();c.moveTo(x,y);c.lineTo(X,Y);c.stroke()};
  const text=(c,t,x,y,size=20,color='#fff',align='left')=>{c.fillStyle=color;c.font='700 '+size+'px system-ui';c.textAlign=align;c.textBaseline='middle';c.fillText(String(t),x,y)};
  const get=(k,f)=>{try{return JSON.parse(localStorage.getItem('qetaatak.arcade.'+k))??f}catch{return f}};
  const put=(k,v)=>{try{localStorage.setItem('qetaatak.arcade.'+k,JSON.stringify(v));return true}catch{return false}};
  let lang=get('lang',navigator.language.startsWith('ar')?'ar':'en');if(!['ar','en'].includes(lang))lang='en';
  const t=k=>window.QETAATAK_ARCADE_STRINGS['arcade_'+k]?.[lang]??k;
  let sound=get('sound',true),audio;
  function beep(freq=440,duration=.12,type='sine',volume=.07){
    if(!sound)return;
    try{const A=window.AudioContext||window.webkitAudioContext;if(!A)return;
      audio??=new A();if(audio.state==='suspended')audio.resume().catch(()=>{});
      const o=audio.createOscillator(),g=audio.createGain();o.type=type;o.frequency.value=freq;g.gain.setValueAtTime(volume,audio.currentTime);g.gain.exponentialRampToValueAtTime(.001,audio.currentTime+duration);o.connect(g);g.connect(audio.destination);o.start();o.stop(audio.currentTime+duration);
    }catch{}
  }
  const held=new Set(),pressed=new Set();
  const keyMap={ArrowLeft:'left',KeyA:'left',ArrowRight:'right',KeyD:'right',ArrowUp:'up',KeyW:'up',ArrowDown:'down',KeyS:'down',Space:'action',KeyQ:'aimLeft',KeyE:'aimRight',KeyX:'remove',KeyF:'action',Enter:'action'};
  const down=k=>{if(!held.has(k)){pressed.add(k);game?.press?.(k)}held.add(k)};
  const up=k=>{if(held.delete(k)&&!paused&&!finished)game?.release?.(k)};
  const clear=()=>{held.clear();pressed.clear();document.querySelectorAll('.controls .active').forEach(b=>b.classList.remove('active'))};
  const active=k=>held.has(k);
  const once=k=>pressed.has(k);
  let game=null,id=null,paused=false,finished=false,last=0,hudTime=0;
  let lastStats='';
  function setStatus(k){$('status').textContent=t(k)}
  function record(score){

    const n=Math.max(0,Math.floor(score));if(n>get('best.'+id,0))put('best.'+id,n);
  }
  function metrics(){
    if(!game)return;
    const list=game.stats();list.push(['best',get('best.'+id,0)]);
    const key=JSON.stringify([lang,list]);if(key===lastStats)return;lastStats=key;
    $('hud').replaceChildren(...list.map(([label,value])=>{
      const el=document.createElement('div');el.className='stat';
      const a=document.createElement('span');a.textContent=t(label);const b=document.createElement('strong');b.textContent=value;
      el.append(a,b);return el;
    }));
  }
  function showOverlay(title,info,button,fn){
    $('signup').hidden=true;$('saved').hidden=true;$('overlay-action').hidden=false;
    $('overlay-title').textContent=t(title);$('overlay-info').textContent=t(info);$('overlay-action').textContent=t(button);$('overlay-action').onclick=fn;$('overlay').hidden=false;
  }
  // After every result: a signed-in player's score and game points are saved straight away.
  // Anyone else gets the sign-in prompt (email) so the score goes on the account and the gift doors open, or skips and plays on.
  // The app's Games page saves the score after sign-in and opens today's gift when it is still unclaimed.
  const SB='https://bzwowgnodhctdygdbrip.supabase.co',SB_KEY='sb_publishable_5LjZ39HVVf6Ovwd50PIkEg_2vZRV5Vt';
  // The website (Flutter) keeps its sign-in in this browser's storage; the arcade is on the same site, so it can read it.
  function session(){
    for(const k of ['sb-bzwowgnodhctdygdbrip-auth-token','flutter.sb-bzwowgnodhctdygdbrip-auth-token']){
      try{let v=localStorage.getItem(k);if(!v)continue;v=JSON.parse(v);if(typeof v==='string')v=JSON.parse(v);if(v&&v.access_token)return v}catch(e){}
    }
    return null;
  }
  async function rpc(token,name,body){
    const r=await fetch(SB+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:SB_KEY,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(body)});
    if(!r.ok)throw new Error('rpc '+r.status);const txt=await r.text();return txt?JSON.parse(txt):null;
  }
  const appSave=r=>'/?games=1&save='+encodeURIComponent(r.game)+'&score='+r.score;
  let lastResult=null;
  function renderSaved(){
    const r=lastResult,s=r.save;
    $('saved-score').textContent=t('score')+': '+r.score;
    $('saved-note').textContent=s==='saving'?t('saving'):s==='link'?t('save_note'):s>0?t('score_saved_points').replace('{n}',s):t(s===0?'score_saved_limit':'score_saved');
    $('save-go').href=appSave(r);$('save-go').hidden=s!=='link';
  }
  async function saveScore(s,r){
    r.save='saving';renderSaved();
    try{
      // An expired sign-in is left to the website, which renews it; the player saves through it with one tap.
      if(!(Number(s.expires_at)*1000>Date.now()+30000))throw new Error('expired');
      await rpc(s.access_token,'submit_score',{p_game:'arcade_'+r.game,p_score:r.score});
      let added='ok';
      try{const j=await rpc(s.access_token,'claim_game_points',{p_game:r.game});if(typeof j?.added==='number')added=j.added}catch(e){}
      r.save=added;
    }catch(e){r.save='link'}
    if(lastResult===r&&!$('saved').hidden)renderSaved();
  }
  function showSignup(score,won,again=false){
    if(!again)lastResult={score,won,game:id};
    showOverlay(won?'won':'gameover',won?'win_note':'tryagain','restart',restart);
    const s=again?null:session();
    if(lastResult.save!==undefined||s){
      $('saved').hidden=false;
      if(lastResult.save===undefined)saveScore(s,lastResult);else renderSaved();
      return;
    }
    $('signup-score').textContent=t('score')+': '+score;
    $('signup-go').href=appSave(lastResult);
    $('overlay-action').hidden=true;$('signup').hidden=false;
  }
  $('signup-skip').onclick=()=>restart();
  function finish(score,won=false){
    if(finished)return;finished=true;record(score);metrics();clear();
    beep(won?880:120,.3,won?'sine':'triangle');showSignup(Math.max(0,Math.floor(score)),won);
    setStatus(won?'won':'gameover');
  }
  function togglePause(){
    if(!game||finished)return;paused=!paused;clear();
    $('pause').textContent=t(paused?'resume':'pause');
    if(paused){showOverlay('paused','pause_note','resume',togglePause);setStatus('paused')}
    else{$('overlay').hidden=true;cv.focus({preventScroll:true});setStatus('playing')}
  }
  function restart(){
    if(!id)return;clear();paused=false;finished=false;lastStats='';$('overlay').hidden=true;$('pause').textContent=t('pause');
    game=definitions[id].factory();game.reset();renderTools();metrics();setStatus('playing');cv.focus({preventScroll:true});
  }
  function openGame(next){
    if(!definitions[next])return;
    if(game&&!finished)record(game.score?.()??0);id=next;$('lobby').hidden=true;$('player').hidden=false;
    $('title').textContent=t(definitions[id].title);$('instruction').textContent=t(definitions[id].hint);cv.setAttribute('aria-label',t(definitions[id].title));
    for(const b of $('game-nav').children)b.setAttribute('aria-pressed',String(b.dataset.game===id));
    restart();renderControls();window.scrollTo({top:0,behavior:'auto'});
  }
  function home(){
    if(game&&!finished)record(game.score?.()??0);game=null;id=null;clear();$('player').hidden=true;$('lobby').hidden=false;renderCards();
  }
  document.addEventListener('keydown',e=>{
    if(!game||e.target instanceof HTMLButtonElement||e.target instanceof HTMLInputElement)return;
    if(e.code==='Escape'||e.code==='KeyP'){e.preventDefault();if(!e.repeat)togglePause();return}
    const k=keyMap[e.code];if(k){e.preventDefault();if(!paused&&!finished)down(k)}
  });
  document.addEventListener('keyup',e=>{const k=keyMap[e.code];if(k)up(k)});
  window.addEventListener('blur',()=>{if(game&&!paused&&!finished)togglePause();clear()});
  document.addEventListener('visibilitychange',()=>{if(document.hidden&&game&&!paused&&!finished)togglePause()});
  function coords(e){const r=cv.getBoundingClientRect();return {x:(e.clientX-r.left)*W/r.width,y:(e.clientY-r.top)*H/r.height}}
  let painting=false;
  cv.addEventListener('pointerdown',e=>{if(!game||paused||finished)return;e.preventDefault();cv.focus({preventScroll:true});painting=true;cv.setPointerCapture(e.pointerId);game.pointer?.(coords(e),e.button===2);});
  cv.addEventListener('pointermove',e=>{if(painting&&!paused&&!finished)game?.drag?.(coords(e),e.buttons===2)});
  for(const event of ['pointerup','pointercancel','lostpointercapture'])cv.addEventListener(event,()=>{painting=false});
  cv.addEventListener('contextmenu',e=>e.preventDefault());
  // iPhone Safari: a long press would select text or open Copy / Look Up and cancel the hold.
  // Pointer events still fire after touchstart is cancelled, so steering and boost keep working.
  const noTouchDefault=e=>{if(e.cancelable)e.preventDefault()};
  cv.addEventListener('touchstart',noTouchDefault,{passive:false});
  for(const zone of [$('controls'),$('stage')]){
    zone.addEventListener('contextmenu',e=>e.preventDefault());
    zone.addEventListener('selectstart',e=>e.preventDefault());
  }
  function control(label,k){
    const b=document.createElement('button');b.textContent=t(label);b.type='button';b.setAttribute('aria-label',t(label));
    const start=e=>{e.preventDefault();if(paused||finished)return;try{b.setPointerCapture(e.pointerId)}catch{};down(k);b.classList.add('active')};
    const stop=e=>{e.preventDefault();up(k);b.classList.remove('active')};
    b.addEventListener('pointerdown',start);for(const event of ['pointerup','pointercancel','lostpointercapture'])b.addEventListener(event,stop);
    for(const event of ['touchstart','touchmove','touchend'])b.addEventListener(event,noTouchDefault,{passive:false});
    b.addEventListener('contextmenu',e=>e.preventDefault());
    b.addEventListener('keydown',e=>{if(['Space','Enter'].includes(e.code)){e.preventDefault();down(k)}});
    b.addEventListener('keyup',e=>{if(['Space','Enter'].includes(e.code)){e.preventDefault();up(k)}});
    return b;
  }
  function renderControls(){if(!id)return;$('controls').replaceChildren(...definitions[id].controls.map(([label,k])=>control(label,k)))}
  function renderTools(){const root=$('game-tools');root.replaceChildren();game?.tools?.(root)}
  function button(root,k,fn,selected=null){
    const b=document.createElement('button');b.type='button';b.textContent=t(k);if(selected!==null)b.setAttribute('aria-pressed',String(selected));b.onclick=()=>{fn();cv.focus({preventScroll:true})};root.append(b);return b;
  }
  function tick(now){
    const dt=Math.min(.035,Math.max(0,(now-(last||now))/1000));last=now;
    if(game){if(!paused&&!finished){game.update(dt);pressed.clear();hudTime+=dt;if(hudTime>.15){hudTime=0;record(game.score?.()??0);metrics()}}game.draw(ctx)}
    requestAnimationFrame(tick);
  }

  // Highway Rush: continuous steering, traffic, collectibles, increasing difficulty.
  function car(c,x,y,w,h,body){
    rounded(c,x-4,y+8,7,h-16,3,'#0b1422');rounded(c,x+w-3,y+8,7,h-16,3,'#0b1422');
    rounded(c,x,y,w,h,10,body);rounded(c,x+5,y+12,w-10,h*.28,7,'#172a44');rounded(c,x+6,y+h*.66,w-12,h*.20,5,'#263b52');
    rounded(c,x+5,y+3,9,5,2,'#fff5c7');rounded(c,x+w-14,y+3,9,5,2,'#fff5c7');rect(c,x+5,y+h-6,10,4,'#fe5261');rect(c,x+w-15,y+h-6,10,4,'#fe5261');
  }
  function racer(){
    let p,objects,time,dist,coins,nitro,speed,spawn,road;
    const L=235,R=665,lanes=4,lw=(R-L)/lanes;
    function reset(){p={x:W/2-22,y:421,w:44,h:77};objects=[];time=dist=coins=road=0;nitro=40;speed=160;spawn=.5;}
    function spawnRow(){
      const slot=Math.floor(rnd(0,lanes)),cx=L+lw*(slot+.5);
      objects.push({type:'traffic',x:cx-22,y:-100,w:44,h:76,rel:rnd(-45,55),color:['#f7804c','#62b5df','#a99cf2','#eef4fa'][Math.floor(rnd(0,4))]});
      if(Math.random()<.8){let i=(slot+1+Math.floor(rnd(0,3)))%lanes;objects.push({type:Math.random()<.24?'nitro':'coin',x:L+lw*(i+.5)-13,y:-135,w:26,h:26,rel:0})}
    }
    function update(dt){
      time+=dt;const boost=active('action')&&nitro>0;
      if(boost)nitro=Math.max(0,nitro-25*dt);
      speed=clamp(165+time*7+(active('up')?55:0)-(active('down')?60:0)+(boost?160:0),110,640);
      p.x=clamp(p.x+(Number(active('right'))-Number(active('left')))*(boost?350:275)*dt,L+8,R-p.w-8);
      road+=speed*dt;dist+=speed*dt/12;spawn-=dt;
      if(spawn<=0){spawnRow();spawn=clamp(1.1-time*.012,.43,1.1)}
      for(const o of objects){o.y+=(speed+o.rel)*dt;
        if(hit({x:p.x+5,y:p.y+4,w:p.w-10,h:p.h-8},o)){
          if(o.type==='traffic'){finish(score());return}
          if(o.type==='coin'){coins++;beep(760,.08)}else{nitro=Math.min(100,nitro+40);beep(980,.12)}
          o.y=H+200;
        }
      }
      objects=objects.filter(o=>o.y<H+110);
    }
    function score(){return Math.floor(dist)+coins*50}
    function draw(c){
      rect(c,0,0,W,H,'#243747');rect(c,L-12,0,R-L+24,H,'#e7e6d2');rect(c,L,0,R-L,H,'#323d4b');
      for(let y=-50+(road%70);y<H;y+=70){rect(c,L-12,y,9,35,'#db6e49');rect(c,R+3,y,9,35,'#db6e49');
        for(let i=1;i<lanes;i++)rect(c,L+lw*i-2,y,4,31,'#d5dfdd88');
        for(const x of [L-85,R+82]){circle(c,x,y+5,13,'#588a78');rect(c,x-3,y+12,6,13,'#754c32')}
      }
      for(const o of objects)if(o.type==='traffic')car(c,o.x,o.y,o.w,o.h,o.color);else if(o.type==='coin'){circle(c,o.x+13,o.y+13,13,'#e89a32');circle(c,o.x+13,o.y+13,9,'#ffdd71');text(c,'+',o.x+13,o.y+13,16,'#926019','center')}else{rounded(c,o.x,o.y,26,26,7,'#64dbe9');text(c,'N',o.x+13,o.y+13,15,'#183b65','center')}
      if(active('action')&&nitro>0){circle(c,p.x+p.w/2,p.y+p.h+8,15,'#43b4f2');circle(c,p.x+p.w/2,p.y+p.h+10,6,'#f5fbff')}
      car(c,p.x,p.y,p.w,p.h,'#ff9b50');
      rounded(c,22,22,175,85,12,'#152233');text(c,Math.round(speed/2)+' km/h',36,45,25);text(c,t('nitro'),36,78,13,'#c5d3e6');rect(c,90,69,90,10,'#394b66');rect(c,90,69,90*nitro/100,10,'#69dddf');
      text(c,Math.floor(dist)+' m',W-20,36,24,'#fff','right');
    }
    return {reset,update,draw,score,stats:()=>[['score',score()],['coins',coins],['nitro',Math.round(nitro)+'%'],['speed',Math.round(speed/2)+' km/h']]};
  }

  // Block Studio: original tile-building sandbox with local persistence.
  const palette=[['grass','#6fba72'],['stone','#a3a8b3'],['wood','#b7814b'],['brick','#ce775d'],['glass','#9ddce8'],['water','#4d94df']];
  const COL=30,ROW=18,TILE=30;
  function sandbox(){
    let cells,selected,remove,night,cursor,repeat,occupied,lastCell;
    function reset(){cells=Array(COL*ROW).fill(-1);selected=0;remove=false;night=false;cursor={x:15,y:8};repeat=0;occupied=0;lastCell=-1}
    function paint(x,y,erase=remove){
      x=clamp(Math.floor(x),0,COL-1);y=clamp(Math.floor(y),0,ROW-1);const i=y*COL+x;cursor={x,y};
      const v=erase?-1:selected;if(cells[i]===v)return;
      if(cells[i]===-1&&v!==-1)occupied++;if(cells[i]!==-1&&v===-1)occupied--;
      cells[i]=v;beep(erase?220:480,.045,'triangle',.045);metrics();
    }
    function pointer(p,erase){lastCell=-1;paintPoint(p,erase)}
    function paintPoint(p,erase){
      if(p.x<0||p.x>=W||p.y<0||p.y>=H)return;
      const x=Math.floor(p.x/TILE),y=Math.floor(p.y/TILE),i=y*COL+x;if(i===lastCell)return;lastCell=i;paint(x,y,erase||remove);
    }
    function update(dt){
      repeat-=dt;
      if(repeat<=0&&(active('left')||active('right')||active('up')||active('down'))){
        cursor.x=clamp(cursor.x+Number(active('right'))-Number(active('left')),0,COL-1);
        cursor.y=clamp(cursor.y+Number(active('down'))-Number(active('up')),0,ROW-1);repeat=.11;
      }
      if(once('action'))paint(cursor.x,cursor.y);
      if(once('remove'))paint(cursor.x,cursor.y,true);
    }
    function block(c,id,x,y){
      const col=palette[id][1];rect(c,x+1,y+1,29,29,col);rect(c,x+1,y+1,29,5,'#ffffff35');rect(c,x+25,y+6,5,24,'#00000025');rect(c,x+1,y+25,24,5,'#00000020');
      if(id===0){rect(c,x+1,y+23,29,6,'#9b744e');for(let i=0;i<3;i++)rect(c,x+5+i*8,y+6,3,6,'#4d9960')}
      if(id===1){line(c,x+5,y+17,x+21,y+8,'#737d8a',2);line(c,x+16,y+23,x+27,y+22,'#d7dce5',2)}
      if(id===2){for(let i=0;i<3;i++)line(c,x+5+i*8,y+3,x+5+i*8,y+26,'#79512f',2)}
      if(id===3){line(c,x+1,y+15,x+29,y+15,'#8e4b43',2);line(c,x+14,y+1,x+14,y+15,'#8e4b43',2);line(c,x+9,y+15,x+9,y+29,'#8e4b43',2)}
      if(id===4){line(c,x+5,y+20,x+21,y+4,'#ffffffbe',3);line(c,x+11,y+24,x+24,y+11,'#ffffff55',2)}
      if(id===5){line(c,x+4,y+9,x+25,y+9,'#77c0ff',3);line(c,x+7,y+20,x+23,y+20,'#2465b2',2)}
    }
    function draw(c){
      rect(c,0,0,W,H,night?'#17253e':'#d5e4e5');
      for(let y=0;y<ROW;y++)for(let x=0;x<COL;x++){const i=cells[y*COL+x];if(i>=0)block(c,i,x*TILE,y*TILE);else{c.strokeStyle=night?'#37516b88':'#8eaab552';c.lineWidth=1;c.strokeRect(x*TILE+.5,y*TILE+.5,TILE,TILE)}}
      if(night){rect(c,0,0,W,H,'#07152c42')}
      c.strokeStyle='#ff9b50';c.lineWidth=3;c.strokeRect(cursor.x*TILE+1.5,cursor.y*TILE+1.5,TILE-3,TILE-3);
    }
    function tools(root){
      for(let i=0;i<palette.length;i++){
        const b=button(root,palette[i][0],()=>{selected=i;remove=false;renderTools()},selected===i&&!remove);
        const sw=document.createElement('span');sw.className='swatch';sw.style.background=palette[i][1];b.prepend(sw);
      }
      button(root,'erase',()=>{remove=!remove;renderTools()},remove);
      button(root,night?'day':'night',()=>{night=!night;renderTools()});
      button(root,'save',()=>{setStatus(put('build.save',{v:1,cells,night})?'saved':'storage_fail');beep(650)});
      button(root,'load',()=>{
        const data=get('build.save',null);
        if(!data||data.v!==1||!Array.isArray(data.cells)||data.cells.length!==COL*ROW||data.cells.some(x=>!Number.isInteger(x)||x<-1||x>=palette.length)){setStatus('no_save');return}
        cells=data.cells.slice();night=data.night===true;occupied=cells.filter(x=>x>=0).length;renderTools();metrics();setStatus('loaded');beep(580);
      });
    }
    return {reset,update,draw,tools,pointer,drag:paintPoint,stats:()=>[['blocks',occupied],['score',occupied*10],['mode',t(night?'night':'day')]],score:()=>occupied*10};
  }

  // Oasis Dash: an original side-scrolling platform adventure.
  function platformer(){
    const LENGTH=3860,FLOOR=475;
    const ground=[[0,670],[775,1470],[1580,2250],[2360,3140],[3250,LENGTH]];
    const platforms=[
      {x:260,y:365,w:114,h:21},{x:480,y:320,w:108,h:21},{x:900,y:370,w:132,h:21},
      {x:1210,y:306,w:108,h:21},{x:1635,y:360,w:130,h:21},{x:1860,y:300,w:132,h:21},
      {x:2130,y:370,w:70,h:105},{x:2470,y:350,w:140,h:21},{x:2740,y:310,w:115,h:21},
      {x:2915,y:398,w:75,h:77},{x:3330,y:350,w:118,h:21}
    ];
    let p,enemies,coins,crates,cam,lives,power,invul,checkpoint,sc,collected;
    const solids=()=>[...ground.map(([a,b])=>({x:a,y:FLOOR,w:b-a,h:100})),...platforms,...crates];
    function reset(){
      p={x:70,y:FLOOR-43,w:34,h:43,vx:0,vy:0,ground:true};
      enemies=[[402,500],[980,1170],[1720,1900],[2540,2710],[3400,3520]].map(([a,b])=>({x:a,y:FLOOR-32,w:36,h:32,a,b,v:90,dead:false}));
      crates=[{x:145,y:332},{x:1070,y:320},{x:1995,y:330},{x:2650,y:325},{x:3490,y:326}].map((o,i)=>({...o,w:48,h:45,used:false,shield:i===1||i===3}));
      coins=[[220,425],[320,324],[520,280],[600,425],[850,425],[950,332],[1280,265],[1370,425],[1650,322],[1730,425],[1900,255],[2100,425],[2430,425],[2540,310],[2790,270],[3080,425],[3380,310],[3600,425]].map(([x,y])=>({x,y,w:22,h:22,got:false}));
      cam=0;lives=3;power=false;invul=0;checkpoint=70;sc=collected=0;
    }
    function hurt(){
      if(invul>0)return;
      if(power){power=false;invul=1.3;beep(180,.14,'triangle');return}
      lives--;beep(120,.23,'triangle');if(lives<=0){finish(sc);return}
      p.x=checkpoint;p.y=FLOOR-p.h-1;p.vx=p.vy=0;p.ground=true;invul=1.6;
    }
    function fall(){invul=0;power=false;hurt()}
    function update(dt){
      if(invul>0)invul-=dt;
      p.vx=(Number(active('right'))-Number(active('left')))*273;
      if((once('action')||once('up'))&&p.ground){p.vy=-574;p.ground=false;beep(420,.09,'triangle')}
      const blocks=solids();p.x=clamp(p.x+p.vx*dt,0,LENGTH-p.w);
      for(const s of blocks){if(hit(p,s)){if(p.vx>0)p.x=s.x-p.w;else if(p.vx<0)p.x=s.x+s.w}}
      const prevY=p.y,prevBottom=prevY+p.h;
      p.vy=Math.min(740,p.vy+1270*dt);p.y+=p.vy*dt;p.ground=false;
      for(const s of blocks){
        if(!hit(p,s))continue;
        if(p.vy>0&&prevBottom<=s.y+12){p.y=s.y-p.h;p.vy=0;p.ground=true;}
        else if(p.vy<0&&prevY>=s.y+s.h-12){
          p.y=s.y+s.h;p.vy=0;
          if('used' in s&&!s.used){s.used=true;if(s.shield){power=true;sc+=150;beep(880,.18,'triangle')}else{sc+=100;collected++;beep(840,.10)}}
        }
      }
      if(p.y>H+100){fall();return}
      if(p.ground&&Math.abs(p.y+p.h-FLOOR)<2){
        for(const [a,b] of ground)if(p.x>a+60&&p.x<b-70&&a+55>checkpoint)checkpoint=a+55;
      }
      for(const e of enemies){
        if(e.dead)continue;e.x+=e.v*dt;if(e.x<e.a||e.x>e.b){e.x=clamp(e.x,e.a,e.b);e.v*=-1}
        if(hit(p,e)){
          if(p.vy>0&&prevBottom<=e.y+15){e.dead=true;p.vy=-350;sc+=200;beep(550,.09,'triangle')}
          else{hurt();if(finished)return}
        }
      }
      for(const co of coins)if(!co.got&&hit(p,co)){co.got=true;collected++;sc+=50;beep(760,.07)}
      if(p.x>3690&&p.y<FLOOR){sc+=lives*250;finish(sc,true)}
      cam=clamp(p.x-250,0,LENGTH-W);
    }
    function draw(c){
      const grad=c.createLinearGradient(0,0,0,H);grad.addColorStop(0,'#183458');grad.addColorStop(.72,'#e3ac76');grad.addColorStop(1,'#f6d3a0');rect(c,0,0,W,H,grad);
      circle(c,720-(cam*.055)%240,91,45,'#ffe5a1');
      for(let i=-1;i<6;i++){let x=i*245-(cam*.2)%245;c.fillStyle='#8f8397';c.beginPath();c.moveTo(x,435);c.lineTo(x+120,220+(i%2)*25);c.lineTo(x+245,435);c.fill()}
      c.save();c.translate(-cam,0);
      for(const [a,b] of ground){rect(c,a,FLOOR,b-a,100,'#83603d');rect(c,a,FLOOR,b-a,11,'#7ec393');for(let x=a+4;x<b;x+=36)rect(c,x,FLOOR+22,17,6,'#b98657')}
      for(const s of platforms){
        if(s.h>40){rounded(c,s.x,s.y,s.w,s.h,5,'#397e91');rect(c,s.x-5,s.y,s.w+10,15,'#67b3a8');rect(c,s.x+8,s.y+22,8,s.h-22,'#75aead66')}
        else{rounded(c,s.x,s.y,s.w,s.h,5,'#c99359');rect(c,s.x,s.y,s.w,6,'#82bb97')}
      }
      for(const b of crates){rounded(c,b.x,b.y,b.w,b.h,7,b.used?'#896e61':'#eea750');rect(c,b.x+4,b.y+4,b.w-8,b.h-8,b.used?'#a98d7b':'#d58a36');text(c,b.used?'·':'?',b.x+b.w/2,b.y+b.h/2,27,'#fff5c7','center')}
      for(const co of coins)if(!co.got){circle(c,co.x+11,co.y+11,10,'#ffcf54');circle(c,co.x+11,co.y+11,6,'#ffe9a6')}
      for(const e of enemies)if(!e.dead){rounded(c,e.x,e.y,e.w,e.h,12,'#b35c84');circle(c,e.x+10,e.y+10,4,'#fff');circle(c,e.x+25,e.y+10,4,'#fff');circle(c,e.x+10,e.y+10,2,'#273248');circle(c,e.x+25,e.y+10,2,'#273248');rect(c,e.x+4,e.y+26,9,7,'#462b53');rect(c,e.x+23,e.y+26,9,7,'#462b53')}
      line(c,3710,FLOOR,3710,255,'#eff5fd',6);c.fillStyle='#5fddc3';c.beginPath();c.moveTo(3713,258);c.lineTo(3782,282);c.lineTo(3713,305);c.fill();
      if(invul<=0||Math.floor(invul*12)%2===0){
        if(power)circle(c,p.x+p.w/2,p.y+p.h/2,31,'#74e5db55');
        rounded(c,p.x+5,p.y+13,p.w-10,23,5,'#e9a45d');rounded(c,p.x+3,p.y,p.w-6,18,8,'#55c4b2');rect(c,p.x+9,p.y+7,17,9,'#293752');rounded(c,p.x+6,p.y+36,10,9,3,'#25334c');rounded(c,p.x+19,p.y+36,10,9,3,'#25334c');
      }
      c.restore();
      rounded(c,18,18,205,44,9,'#112339c9');text(c,t('lives')+' '+lives+'    '+t('coins')+' '+collected,32,40,16);
      rect(c,700,22,180,8,'#23384c');rect(c,700,22,180*p.x/LENGTH,8,'#72dbc2');
    }
    return {reset,update,draw,score:()=>sc,stats:()=>[['score',sc],['coins',collected],['lives',lives],['progress',Math.floor(p.x/LENGTH*100)+'%']]};
  }

  // Penalty Arena: charge a kick, pick a direction, and beat a reactive keeper.
  function soccer(){
    const GX=250,GW=400,GY=82,MIN=110,MAX=790;
    let player,keeper,ball,aim,charge,charging,flight,goals,saves,time,delay,lastResult;
    function newBall(){player={x:450,y:444};ball={x:450,y:413,r:10};keeper={x:450,y:GY+14,w:78,h:33};aim=450;charge=0;charging=false;flight=null;delay=0}
    function reset(){goals=saves=0;time=60;lastResult='';newBall()}
    function release(k){
      if(k!=='action'||!charging||flight||delay>0)return;
      const speed=340+charge*660,target=aim;
      const dx=target-ball.x,dy=GY-ball.y,len=Math.hypot(dx,dy)||1;
      flight={vx:dx/len*speed,vy:dy/len*speed,prevY:ball.y};charging=false;charge=0;beep(190,.10,'triangle');
    }
    function update(dt){
      time=Math.max(0,time-dt);
      if(time<=0){finish(score(),goals>saves);return}
      if(delay>0){delay-=dt;if(delay<=0){newBall();lastResult=''}return}
      if(!flight){
        const movement=Number(active('right'))-Number(active('left'));
        player.x=clamp(player.x+movement*250*dt,MIN,MAX);
        player.y=clamp(player.y+(Number(active('down'))-Number(active('up')))*155*dt,330,476);
        ball.x=player.x;ball.y=player.y-27;
        aim=clamp(aim+(Number(active('aimRight'))-Number(active('aimLeft')))*290*dt,GX-55,GX+GW+55);

        if(charging)charge=clamp(charge+dt*.85,.12,1);
        const anticipation=player.x*.35+aim*.65;
        keeper.x=clamp(keeper.x+clamp(anticipation-keeper.x,-118*dt,118*dt),GX+keeper.w/2,GX+GW-keeper.w/2);
      }else{
        const oldY=ball.y;ball.x+=flight.vx*dt;ball.y+=flight.vy*dt;
        const predict=ball.x+(GY-ball.y)*flight.vx/flight.vy;
        // Keeper anticipates the projected shot, with finite acceleration and reach.
        const seek=clamp(predict,GX+keeper.w/2,GX+GW-keeper.w/2);
        keeper.x+=clamp(seek-keeper.x,-210*dt,210*dt);
        if(oldY>=keeper.y-17&&ball.y<=keeper.y+20&&Math.abs(ball.x-keeper.x)<keeper.w/2+ball.r){
          saves++;lastResult='saved_shot';delay=.85;flight=null;beep(150,.18,'triangle');return;
        }
        if(ball.y<=GY){
          if(ball.x>GX+10&&ball.x<GX+GW-10){goals++;lastResult='goal';beep(880,.18)}
          else{saves++;lastResult='miss';beep(180,.18,'triangle')}
          delay=.85;flight=null;
        }
      }
    }
    function score(){return goals*100}
    function pointer(p){aim=clamp(p.x,GX-55,GX+GW+55)}
    function draw(c){
      for(let y=0;y<H;y+=60)rect(c,0,y,W,60,(y/60)%2===0?'#287c61':'#247459');
      c.strokeStyle='#e6f4edb8';c.lineWidth=3;c.strokeRect(72,45,756,470);c.strokeRect(184,45,532,153);c.strokeRect(305,45,290,82);
      c.beginPath();c.arc(450,198,70,0,Math.PI);c.stroke();circle(c,450,199,3,'#fff');
      rect(c,GX,GY-55,GW,55,'#c8e0ea33');
      for(let x=GX;x<=GX+GW;x+=18)line(c,x,GY-55,x,GY,'#e1edee55',1);
      for(let y=GY-55;y<=GY;y+=12)line(c,GX,y,GX+GW,y,'#e1edee55',1);
      line(c,GX,GY,GX,GY-55,'#fff',6);line(c,GX,GY-55,GX+GW,GY-55,'#fff',6);line(c,GX+GW,GY-55,GX+GW,GY,'#fff',6);
      rounded(c,keeper.x-keeper.w/2,keeper.y-10,keeper.w,keeper.h,13,'#ffc060');circle(c,keeper.x,keeper.y-14,12,'#ffe4ab');circle(c,keeper.x-keeper.w/2,keeper.y+7,8,'#fcf8da');circle(c,keeper.x+keeper.w/2,keeper.y+7,8,'#fcf8da');
      if(!flight&&delay<=0){c.save();c.setLineDash([9,9]);line(c,ball.x,ball.y,aim,GY,'#ffffffb9',2);c.restore();circle(c,aim,GY,14,'#ffb65a95');line(c,aim-9,GY,aim+9,GY,'#fff',2);line(c,aim,GY-9,aim,GY+9,'#fff',2)}
      circle(c,player.x+6,player.y+10,24,'#163a3ea0');circle(c,player.x,player.y-14,12,'#c99872');rounded(c,player.x-19,player.y-4,38,37,10,'#254d98');rect(c,player.x-14,player.y+28,12,12,'#e8f3ff');rect(c,player.x+2,player.y+28,12,12,'#e8f3ff');rect(c,player.x-14,player.y+38,12,7,'#202c40');rect(c,player.x+2,player.y+38,12,7,'#202c40');
      circle(c,ball.x,ball.y,ball.r,'#fff');circle(c,ball.x+2,ball.y-2,4,'#27354a');
      rounded(c,20,H-72,170,44,9,'#13322c');text(c,t('power'),32,H-50,14,'#fff');rect(c,87,H-55,87,12,'#315b50');rect(c,87,H-55,87*charge,12,'#ffb65a');
      if(lastResult){rounded(c,350,238,200,50,14,'#152d3ce6');text(c,t(lastResult),450,263,22,'#fff','center')}
    }
    return {reset,update,draw,release,pointer,press:k=>{if(k==='action'&&!flight&&delay<=0){charging=true;charge=Math.max(charge,.12)}},score,stats:()=>[['goals',goals],['saves',saves],['time',Math.ceil(time)+'s'],['power',Math.round(charge*100)+'%']]};
  }

  // Tetherball: angular motion, shrinking free rope, opposing racket timing.
  function tetherball(){
    const tau=Math.PI*2,cx=450,cy=270,dist=(a,b)=>Math.abs(Math.atan2(Math.sin(a-b),Math.cos(a-b)));
    let theta,wrap,velocity,player,ai,points,opponent,missP,missA,cooldown,aiSwing,pSwing,passedP,passedA,roundDelay;
    function prepare(){theta=0;wrap=0;velocity=2.15;player=Math.PI/2;ai=-Math.PI/2;missP=missA=0;cooldown=0;aiSwing=pSwing=0;passedP=passedA=false;roundDelay=.7}
    function reset(){points=opponent=0;prepare()}
    function radius(){return 205-Math.min(1,Math.abs(wrap)/2.8)*144}
    function point(win){if(win)points++;else opponent++;beep(win?680:150,.2);if(points>=5||opponent>=5){finish(points*100,points>=5);return}prepare()}
    function swing(user){if(user)pSwing=.24;else aiSwing=.24;if(cooldown>0||roundDelay>0)return;
      if(dist(theta,user?player:ai)<.41){velocity=-Math.sign(velocity)*Math.min(6.2,Math.abs(velocity)+.33);cooldown=.36;beep(user?480:320,.08,'triangle');if(user){missP=0;passedP=true}else{missA=0;passedA=true}}}
    function press(k){if(k==='action')swing(true)}
    function update(dt){
      pSwing=Math.max(0,pSwing-dt);aiSwing=Math.max(0,aiSwing-dt);cooldown=Math.max(0,cooldown-dt);
      if(roundDelay>0){roundDelay-=dt;return}
      player=clamp(player+((active('right')?-1:0)+(active('left')?1:0))*dt*2.2,.48,Math.PI-.48);
      const target=-Math.PI/2+Math.sin(theta*.7)*.55;ai+=(target-ai)*Math.min(1,dt*2.3);
      let delta=velocity*dt*(205/radius())**.35;theta+=delta;wrap+=delta/tau;
      let nearP=dist(theta,player),nearA=dist(theta,ai);
      if(nearA<.28&&!passedA&&cooldown<=0){passedA=true;if(Math.random()<.82)swing(false);else missA++}
      if(nearP<.25&&!passedP&&cooldown<=0){passedP=true;missP++}
      if(nearP>.78)passedP=false;if(nearA>.78)passedA=false;
      if(missP>=2&&nearP>.55){point(false);return}if(missA>=2&&nearA>.55){point(true);return}
      if(Math.abs(wrap)>=2.8)point(velocity<0);
    }
    function draw(c){
      rect(c,0,0,W,H,'#122b3b');for(let i=0;i<4;i++){c.strokeStyle='#33546b';c.lineWidth=2;c.beginPath();c.arc(cx,cy,62+i*48,0,tau);c.stroke()}
      line(c,80,cy,820,cy,'#54768b',2);text(c,t('opponent'),35,35,17,'#ffb679');text(c,t('player'),35,H-35,17,'#76ebd4');
      const r=radius(),bx=cx+Math.cos(theta)*r,by=cy+Math.sin(theta)*r;
      c.strokeStyle='#f1d7a4';c.lineWidth=3;c.beginPath();for(let j=0;j<=140;j++){let f=j/140,a=theta-wrap*tau*(1-f),rad=13+f*12,x=cx+Math.cos(a)*rad,y=cy+Math.sin(a)*rad;if(j===0)c.moveTo(x,y);else c.lineTo(x,y)}c.lineTo(bx,by);c.stroke();
      circle(c,cx,cy,16,'#9baebc');circle(c,cx-4,cy-5,8,'#d4e1e7');circle(c,bx+4,by+6,15,'#08152366');circle(c,bx,by,13,'#ffe079');circle(c,bx-4,by-5,4,'#fff3bd');
      for(const [a,colour,flash] of [[player,'#5ce5c7',pSwing],[ai,'#ffa65d',aiSwing]]){c.strokeStyle=colour;c.lineWidth=flash>0?14:6;c.beginPath();c.arc(cx,cy,r,a-.4,a+.4);c.stroke();let x=cx+Math.cos(a)*(r+25),y=cy+Math.sin(a)*(r+25);circle(c,x,y,13,colour);line(c,x,y,cx+Math.cos(a)*(r-9),cy+Math.sin(a)*(r-9),colour,7)}
      text(c,t(dist(theta,player)<.4?'hit_now':'wait_ball'),450,510,19,'#d7f7ef','center');
    }
    return {reset,update,draw,press,score:()=>points*100,stats:()=>[['player',points],['opponent',opponent],['wrap',Math.abs(wrap).toFixed(2)],['misses',missP+'/2'],['ball_speed',Math.round(Math.abs(velocity)*20)]]};
  }

  // Bowling: ten frames including tenth-frame fill balls and strike/spare bonuses.
  function bowlingScore(rolls){
    let i=0,total=0,frames=[];
    for(let f=0;f<10;f++){
      if(rolls[i]===undefined)break;
      let a=rolls[i],b=rolls[i+1],value=null,label=String(a||'–');
      if(f===9){let n=a===10||a+(b??0)===10?3:2;let group=rolls.slice(i,i+n);label=group.map((r,j)=>r===10?'X':j>0&&group[j-1]!==10&&group[j-1]+r===10?'/':String(r||'–')).join(' ');if(group.length===n)value=group.reduce((s,r)=>s+r,0);}
      else if(a===10){label='X';if(rolls[i+2]!==undefined)value=10+b+rolls[i+2];i++}
      else if(b!==undefined){label+=' '+(a+b===10?'/':String(b||'–'));if(a+b===10){if(rolls[i+2]!==undefined)value=10+rolls[i+2]}else value=a+b;i+=2}
      else i++;
      if(value!==null)total+=value;frames.push({label,value,total:value===null?null:total});
    }
    return {total,frames};
  }
  window.QetaatakBowlingScore=bowlingScore;
  function bowling(){
    let pins,rolls,frame,within,first,second,pos,angle,spin,power,phase,ball,settle,standingBefore,delay,message;
    function rack(){pins=[];for(let row=0;row<4;row++)for(let i=0;i<=row;i++)pins.push({x:(i-row/2)*1.27,z:51+row*1.22,vx:0,vz:0,down:false})}
    function reset(){rack();rolls=[];frame=1;within=0;first=second=0;pos=angle=spin=0;power=.08;phase='aim_phase';ball=null;settle=delay=0;message='';standingBefore=10}
    function press(k){if(k==='action'&&phase==='charge_phase'&&!ball)power=.08}
    function release(k){if(k!=='action'||ball||delay>0)return;if(phase==='aim_phase'){phase='charge_phase';setStatus(phase);beep(350,.07);return}
      if(phase==='charge_phase'){standingBefore=pins.filter(p=>!p.down).length;const strength=.35+.65*power;ball={x:pos,z:1,vx:Math.tan(angle*Math.PI/180)*strength*30,vz:strength*37,side:spin,gutter:false};phase='rolling';settle=0;setStatus(phase);beep(130,.15,'triangle')}}
    function completeRoll(){
      let n=standingBefore-pins.filter(p=>!p.down).length;rolls.push(n);within++;message=n===10?'strike':n===0?'gutter':n===standingBefore?'spare':'pins';
      if(within===1)first=n;else if(within===2)second=n;
      let terminal=false;
      if(frame<10){if(first===10||within===2){frame++;within=0;first=second=0;rack()}}
      else if(within===1&&first===10)rack();
      else if(within===2){if(first===10){if(second===10)rack()}else if(first+second===10)rack();else terminal=true}
      else if(within===3)terminal=true;
      ball=null;delay=.8;phase='aim_phase';power=.08;
      if(terminal){finish(bowlingScore(rolls).total,true);return}
      setStatus(message);beep(n>=10?720:240,.2,'triangle');
    }
    function update(dt){
      if(delay>0){delay-=dt;return}
      if(!ball){if(phase==='aim_phase'){pos=clamp(pos+((active('right')?1:0)-(active('left')?1:0))*dt*5,-4.5,4.5);angle=clamp(angle+((active('up')?1:0)-(active('down')?1:0))*dt*10,-9,9);spin=clamp(spin+((active('aimRight')?1:0)-(active('aimLeft')?1:0))*dt*1.7,-1,1)}else if(active('action'))power=Math.min(1,power+dt*.88);return}
      let b=ball;b.vx+=b.side*dt*.8*(b.z/50);b.vz*=Math.exp(-dt*.15);b.x+=b.vx*dt;b.z+=b.vz*dt;
      if(Math.abs(b.x)>5.35){b.gutter=true;b.x=Math.sign(b.x)*5.65;b.vx=0}
      for(const p of pins){if(!p.down&&!b.gutter&&Math.hypot(b.x-p.x,b.z-p.z)<1.0){p.down=true;p.vx=b.vx*.65+(p.x-b.x)*5;p.vz=b.vz*.23;beep(160+Math.random()*180,.09,'triangle');b.vz*=.91}}
      for(const p of pins){if(p.down){p.x+=p.vx*dt;p.z+=p.vz*dt;p.vx*=Math.exp(-dt*2);p.vz*=Math.exp(-dt*2);for(const q of pins){if(!q.down&&Math.hypot(p.x-q.x,p.z-q.z)<.91&&Math.hypot(p.vx,p.vz)>1){q.down=true;q.vx=p.vx*.5+(q.x-p.x)*4;q.vz=p.vz*.65;beep(230,.07,'triangle')}}}}
      if(b.z>60||b.vz<1){settle+=dt;if(settle>1.1)completeRoll()}
    }
    function project(x,z){let scale=clamp(1-z/78,.19,1);return {x:450+x*61*scale,y:480-z*6.8,s:scale}}
    function draw(c){
      rect(c,0,0,W,H,'#142234');const a=project(-5.5,0),b=project(5.5,0),d=project(5.5,62),e=project(-5.5,62);
      c.fillStyle='#dbac69';c.beginPath();c.moveTo(a.x,a.y);c.lineTo(b.x,b.y);c.lineTo(d.x,d.y);c.lineTo(e.x,e.y);c.closePath();c.fill();
      for(let x=-5.5;x<=5.5;x+=.55){let p=project(x,0),q=project(x,62);line(c,p.x,p.y,q.x,q.y,'#8b63384b',1)}
      for(const x of [-5.75,5.75]){let p=project(x,0),q=project(x,62);line(c,p.x,p.y,q.x,q.y,'#4d6478',10)}
      for(let x=-3;x<=3;x++){let p=project(x,17);circle(c,p.x,p.y,3,'#a47d4e')}
      for(const p of [...pins].sort((a,b)=>b.z-a.z)){let q=project(p.x,p.z),s=q.s;if(p.down){rounded(c,q.x-13*s,q.y-4*s,26*s,8*s,4,'#9ca6bc');continue}circle(c,q.x,q.y+2,12*s,'#7d5e3e55');rounded(c,q.x-9*s,q.y-34*s,18*s,35*s,7*s,'#f4f6ee');rect(c,q.x-7*s,q.y-24*s,14*s,4*s,'#ed586a');circle(c,q.x,q.y-35*s,7*s,'#f4f6ee')}
      if(!ball){let p=project(pos,0),q=project(pos+Math.tan(angle*Math.PI/180)*45+spin*.8,48);c.save();c.setLineDash([7,6]);line(c,p.x,p.y,q.x,q.y,'#fff5ce',3);c.restore();circle(c,p.x,p.y-10,17,'#4d69d8');circle(c,p.x-4,p.y-15,3,'#1b275b')}
      else if(ball.z<62){let p=project(ball.x,ball.z);circle(c,p.x,p.y-10*p.s,17*p.s,'#4d69d8');circle(c,p.x-3*p.s,p.y-14*p.s,3*p.s,'#1b275b')}
      const fs=bowlingScore(rolls).frames;for(let i=0;i<10;i++){let x=18+i*86;rounded(c,x,9,79,43,6,i===frame-1?'#345d73':'#233a50');text(c,i+1,x+9,20,10,'#b3d4e0');text(c,fs[i]?.label??'·',x+39,23,15,'#fff','center');text(c,fs[i]?.total??'',x+39,39,11,'#8ce9cf','center')}
      rounded(c,22,488,180,28,6,'#20374c');rect(c,26,492,172*power,20,'#52d8af');text(c,t(phase),450,510,17,'#fff','center');
    }
    return {reset,update,draw,press,release,score:()=>bowlingScore(rolls).total,stats:()=>[['frame',frame+'/10'],['roll',within+1],['score',bowlingScore(rolls).total],['angle',angle.toFixed(1)+'°'],['spin',spin.toFixed(1)],['power',Math.round(power*100)+'%']]};
  }

  const left=['left','left'],right=['right','right'],upControl=['up','up'],downControl=['down','down'];
  const definitions={
    race:{title:'race',desc:'race_desc',hint:'race_hint',factory:racer,controls:[left,right,upControl,downControl,['boost','action']]},
    build:{title:'build',desc:'build_desc',hint:'build_hint',factory:sandbox,controls:[left,right,upControl,downControl,['place','action'],['erase','remove']]},
    dash:{title:'dash',desc:'dash_desc',hint:'dash_hint',factory:platformer,controls:[left,right,['jump','action']]},
    soccer:{title:'soccer',desc:'soccer_desc',hint:'soccer_hint',factory:soccer,controls:[left,right,upControl,downControl,['aim_left','aimLeft'],['aim_right','aimRight'],['shoot','action']]},
    speedball:{title:'speedball',desc:'speedball_desc',hint:'speedball_hint',factory:tetherball,controls:[left,right,['swing','action']]},
    bowling:{title:'bowling',desc:'bowling_desc',hint:'bowling_hint',factory:bowling,controls:[left,right,upControl,downControl,['spin_left','aimLeft'],['spin_right','aimRight'],['lock_throw','action']]}
  };
  // The app's classic games (Flutter). They open inside the app's Games page, so every game shows in one menu.
  // An array keeps the order: '2048' would jump first as an object key.
  const classicList=[
    ['snake',{title:'classic_snake',desc:'classic_snake_desc',color:'#2b8a3e'}],
    ['2048',{title:'classic_2048',desc:'classic_2048_desc',color:'#e8590c'}],
    ['xo',{title:'classic_xo',desc:'classic_xo_desc',color:'#1c4fb8'}],
    ['memory',{title:'classic_memory',desc:'classic_memory_desc',color:'#862e9c'}],
    ['chess',{title:'classic_chess',desc:'classic_chess_desc',color:'#5d4037'}]
  ];
  const classics=Object.fromEntries(classicList);
  const classicUrl=key=>'/?games=1&play='+encodeURIComponent(key);
  function classicThumbnail(canvas,key){
    const d=canvas.getContext('2d'),w=canvas.width,h=canvas.height,color=classics[key].color;
    const g=d.createLinearGradient(0,0,w,h);g.addColorStop(0,'#172743');g.addColorStop(1,color);rect(d,0,0,w,h,g);
    if(key==='snake'){const cells=[[6,3],[7,3],[8,3],[9,3],[9,4],[9,5],[10,5],[11,5]];for(const [x,y] of cells)rounded(d,x*26+40,y*26+12,23,23,6,'#69db7c');circle(d,14*26+52,5*26+24,10,'#ff6b6b')}
    if(key==='2048'){const n=[2,4,8,16,32,64,128,2048];for(let i=0;i<8;i++){const x=w/2-130+(i%4)*66,y=h/2-62+Math.floor(i/4)*66;rounded(d,x,y,58,58,10,i===7?'#ffa94d':'#f8e6cf');text(d,n[i],x+29,y+30,n[i]>999?16:22,'#3b2a1a','center')}}
    if(key==='xo'){for(let i=1;i<3;i++){line(d,w/2-90+i*60,h/2-90,w/2-90+i*60,h/2+90,'#e7f0ff',5);line(d,w/2-90,h/2-90+i*60,w/2+90,h/2-90+i*60,'#e7f0ff',5)}text(d,'X',w/2-60,h/2-60,40,'#74c0fc','center');text(d,'O',w/2,h/2,40,'#ffd43b','center');text(d,'X',w/2+60,h/2+60,40,'#74c0fc','center')}
    if(key==='memory'){for(let i=0;i<6;i++){const x=w/2-150+(i%3)*104,y=h/2-88+Math.floor(i/3)*92;rounded(d,x,y,92,80,12,i===1||i===5?'#f3d9fa':'#da77f2');if(i===1||i===5)text(d,'★',x+46,y+42,34,'#862e9c','center')}}
    if(key==='chess'){const s=26,x0=w/2-4*s,y0=h/2-4*s;for(let y=0;y<8;y++)for(let x=0;x<8;x++)rect(d,x0+x*s,y0+y*s,s,s,(x+y)%2?'#8d6e63':'#efe3d0');text(d,'♞',w/2-s*1.5,h/2-s*.5,34,'#1b1b1b','center');text(d,'♛',w/2+s*1.5,h/2+s*1.5,34,'#1b1b1b','center')}
  }
  function thumbnail(canvas,id){
    const d=canvas.getContext('2d'),w=canvas.width,h=canvas.height;
    const g=d.createLinearGradient(0,0,w,h);g.addColorStop(0,'#172743');g.addColorStop(1,'#35516b');rect(d,0,0,w,h,g);
    if(id==='race'){rect(d,w*.22,0,w*.56,h,'#354251');for(let i=1;i<=2;i++)for(let y=0;y<h;y+=45)rect(d,w*.22+w*.56*i/3,y,3,23,'#e7e3d899');
      car(d,w*.48,h*.37,40,66,'#ff9b50');car(d,w*.32,h*.05,34,59,'#71c5ee');circle(d,w*.68,h*.57,11,'#ffda68')}
    if(id==='build'){const size=33;for(let y=0;y<3;y++)for(let x=0;x<7;x++){let a=(w-7*size)/2+x*size,b=22+y*size;rect(d,a,b,size-2,size-2,palette[(x+y)%6][1]);rect(d,a,b,size-2,5,'#ffffff40');rect(d,a+size-6,b+5,4,size-7,'#00000030')}d.strokeStyle='#fff';d.lineWidth=3;d.strokeRect(w/2-size/2,22+size,size,size)}
    if(id==='dash'){circle(d,w*.76,h*.23,26,'#ffd584');for(let i=0;i<5;i++){d.fillStyle='#a38c88';d.beginPath();d.moveTo(i*100,h);d.lineTo(i*100+50,65);d.lineTo(i*100+100,h);d.fill()}rect(d,0,h-28,w,28,'#9a754a');rect(d,0,h-30,w,6,'#7cc093');rounded(d,w*.4,60,32,31,6,'#e8a456');rounded(d,w*.4,46,32,16,6,'#58c4ac');for(let i=0;i<3;i++)circle(d,w*.46+i*28,31,8,'#ffd761');line(d,w*.83,h-30,w*.83,35,'#fff',3);rect(d,w*.83,35,32,14,'#5fddc3')}
    if(id==='speedball'){circle(d,w/2,h/2,103,'#274b60');circle(d,w/2,h/2,16,'#bdc7c9');line(d,w/2,h/2,w*.72,h*.27,'#f9e1ac',3);circle(d,w*.72,h*.27,14,'#ffe079');circle(d,w*.45,h*.86,18,'#60e6c9');circle(d,w*.55,h*.13,18,'#ffa65d')}
    if(id==='bowling'){d.fillStyle='#c99559';d.beginPath();d.moveTo(w*.12,h);d.lineTo(w*.88,h);d.lineTo(w*.64,15);d.lineTo(w*.36,15);d.fill();for(let r=0;r<4;r++)for(let i=0;i<=r;i++){let x=w/2+(i-r/2)*25,y=22+r*18;rounded(d,x-6,y,12,27,5,'#f4f6ee');rect(d,x-5,y+6,10,4,'#ef6579')}circle(d,w/2,h*.79,27,'#526be4')}
    if(id==='soccer'){rect(d,0,0,w,h,'#2c805f');d.strokeStyle='#e5f5e8';d.lineWidth=2;d.strokeRect(22,10,w-44,h-20);d.strokeRect(w*.25,10,w*.5,50);line(d,w*.33,10,w*.67,10,'#fff',4);rounded(d,w*.43,25,w*.14,22,8,'#ffb75a');circle(d,w*.50,h*.79,19,'#2761ac');circle(d,w*.50,h*.60,9,'#fff')}
  }
  function renderCards(){
    const root=$('cards');root.replaceChildren();
    for(const [key,def] of Object.entries(definitions)){
      const b=document.createElement('button');b.className='game-card';b.dataset.game=key;b.type='button';b.onclick=()=>openGame(key);
      const can=document.createElement('canvas');can.width=540;can.height=240;can.setAttribute('aria-hidden','true');thumbnail(can,key);
      const copy=document.createElement('div');copy.className='game-copy';
      const title=document.createElement('strong');title.textContent=t(def.title);
      const desc=document.createElement('p');desc.textContent=t(def.desc);
      const row=document.createElement('div');row.className='play';const label=document.createElement('span');label.textContent=t('play')+' →';const best=document.createElement('span');best.textContent=t('best')+' '+get('best.'+key,0);row.append(label,best);copy.append(title,desc,row);b.append(can,copy);root.append(b);
    }
    for(const [key,def] of classicList){
      const a=document.createElement('a');a.className='game-card classic';a.dataset.classic=key;a.href=classicUrl(key);
      const can=document.createElement('canvas');can.width=540;can.height=240;can.setAttribute('aria-hidden','true');classicThumbnail(can,key);
      const copy=document.createElement('div');copy.className='game-copy';
      const title=document.createElement('strong');title.textContent=t(def.title);const badge=document.createElement('span');badge.className='badge';badge.textContent=t('classic_badge');title.append(badge);
      const desc=document.createElement('p');desc.textContent=t(def.desc);
      const row=document.createElement('div');row.className='play';const label=document.createElement('span');label.textContent=t('play')+' →';row.append(label);copy.append(title,desc,row);a.append(can,copy);root.append(a);
    }
  }
  function renderNav(){
    $('game-nav').replaceChildren(...Object.entries(definitions).map(([key,def])=>{
      const b=document.createElement('button');b.dataset.game=key;b.textContent=t(def.title);b.setAttribute('aria-pressed',String(key===id));b.onclick=()=>openGame(key);return b;
    }),...classicList.map(([key,def])=>{
      const a=document.createElement('a');a.dataset.classic=key;a.href=classicUrl(key);a.textContent=t(def.title);return a;
    }));
  }
  function translate(){
    document.documentElement.lang=lang;document.documentElement.dir=lang==='ar'?'rtl':'ltr';
    document.querySelectorAll('[data-i18n]').forEach(el=>{el.textContent=window.QETAATAK_ARCADE_STRINGS[el.dataset.i18n]?.[lang]??el.textContent});
    $('language').textContent=lang==='ar'?'EN':'عربي';$('sound').textContent=t(sound?'sound':'muted');renderCards();renderNav();
    if(game){$('title').textContent=t(definitions[id].title);$('instruction').textContent=t(definitions[id].hint);$('pause').textContent=t(paused?'resume':'pause');renderControls();renderTools();lastStats='';metrics();
      if(paused&&!finished)showOverlay('paused','pause_note','resume',togglePause);
      if(finished&&lastResult)showSignup(lastResult.score,lastResult.won,true);
    }
  }
  $('language').onclick=()=>{lang=lang==='ar'?'en':'ar';put('lang',lang);translate()};
  $('sound').onclick=()=>{sound=!sound;put('sound',sound);$('sound').textContent=t(sound?'sound':'muted');if(sound)beep(500)};
  $('restart').onclick=restart;$('pause').onclick=togglePause;$('home').onclick=home;
  translate();const selected=new URLSearchParams(location.search).get("game");if(selected && Object.hasOwn(definitions,selected))openGame(selected);requestAnimationFrame(tick);
})();
