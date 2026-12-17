import assert from 'node:assert/strict';
import { chromium } from 'playwright';
const site=process.env.ARCADE_SITE || 'http://127.0.0.1:8765';
const browser=await chromium.launch();
try {
  for (const mobile of [false,true]) {
    const page=await browser.newPage({viewport:{width:mobile?390:1440,height:mobile?844:1000},isMobile:mobile,hasTouch:mobile,locale:mobile?'ar-EG':'en-US'});
    const errors=[];
    page.on('pageerror',e=>errors.push(String(e)));
    await page.goto(site+'/arcade/');
    await page.locator('.game-card').first().waitFor();
    assert.equal(await page.locator('.game-card').count(),11);
    assert.equal(await page.locator('.game-card[data-game]').count(),6);
    assert.equal(await page.locator('.game-card.classic').first().getAttribute('href'),'/?games=1&play=snake');
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
    const totals=await page.evaluate(()=>[Array(12).fill(10),Array(21).fill(5),Array(20).fill(4),Array(20).fill(0)].map(r=>window.QetaatakBowlingScore(r).total));
    assert.deepEqual(totals,[300,150,80,0]);
    for(const name of ['race','build','dash','soccer','speedball','bowling']){
      await page.locator('.game-card[data-game="'+name+'"]').click();
      await page.waitForTimeout(100);
      assert.ok(await page.locator('#player').isVisible());
      assert.ok(await page.locator('#hud .stat').count()>=2);
      if(name==='build'){
        await page.locator('#game').click({position:{x:80,y:80}});
        assert.equal(await page.locator('#hud .stat strong').first().textContent(),'1');
        await page.locator('#game-tools button').nth(8).click();
        await page.locator('#restart').click();
        await page.locator('#game-tools button').nth(9).click();
        assert.equal(await page.locator('#hud .stat strong').first().textContent(),'1');
      }else{
        await page.keyboard.down('ArrowLeft');await page.waitForTimeout(130);await page.keyboard.up('ArrowLeft');
        await page.keyboard.down('Space');await page.waitForTimeout(220);await page.keyboard.up('Space');
        if(name==='bowling'){await page.keyboard.down('Space');await page.waitForTimeout(850);await page.keyboard.up('Space');await page.waitForFunction(()=>{const stats=document.querySelectorAll('#hud .stat strong');return stats[0]?.textContent!=='1/10'||stats[1]?.textContent!=='1'},null,{timeout:12000})}
      }
      if(mobile){
        await page.locator('#controls button').first().tap();
        assert.equal(await page.locator('#controls button').first().evaluate(b=>getComputedStyle(b).userSelect||getComputedStyle(b).webkitUserSelect),'none');
        assert.equal(await page.locator('#game-nav a').count(),5);
      }
      await page.locator('#restart').click();
      await page.locator('#pause').click();
      assert.ok(await page.locator('#overlay').isVisible());
      await page.locator('#overlay-action').click();
      await page.locator('#home').click();
      console.log(name,mobile?'mobile':'desktop','OK');
    }
    await page.goto(site+'/arcade/?game=bowling');
    await page.locator('#player').waitFor({state:'visible'});
    assert.equal(await page.locator('#game-nav button[data-game=bowling]').getAttribute('aria-pressed'),'true');
    assert.deepEqual(errors,[]);
    await page.close();
  }
}finally{await browser.close()}
