import assert from 'node:assert/strict';
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { unzipSync, strFromU8 } from 'fflate';
import { chromium } from 'playwright-core';
import { attachMraid } from './src/mraid.mjs';

for(const userAgent of ['Android','iPhone','Macintosh']){
  const calls=[];
  const host={navigator:{userAgent},mraid:{
    getState:()=>'default',isViewable:()=>true,addEventListener(){},
    open:label=>calls.push(label)
  }};
  let click;
  attachMraid(exit=>{click=exit;return ()=>{};},host,'QA Android','QA iOS',false);
  assert.equal(calls.length,0);
  assert(click());
  assert.deepEqual(calls,[userAgent==='Android'?'QA Android':'QA iOS']);
}

const root=new URL('./',import.meta.url);
const evidence=new URL('evidence/',root);
mkdirSync(evidence,{recursive:true});
const sdk={
  'google-ads':'https://tpc.googlesyndication.com/pagead/gadgets/html5/api/exitapi.js',
  tiktok:'https://sf16-muse-va.ibytedtos.com/obj/union-fe-nc-i18n/Playable/sdk/Playable-sdk.js'
};
const hooks={
  'google-ads':'ExitApi.exit()',meta:'FbPlayableAd.onCTAClick()',tiktok:'window.openAppStore()',
  'unity-ads':'mraid.open(',applovin:'mraid.open('
};
function read(name) {
  const bytes=readFileSync(new URL('dist/'+name,root));
  console.log(name,bytes.length,'bytes');
  assert(bytes.length < (name.endsWith('.zip')?5000000:1500000));
  return bytes;
}
function extract(network){
  let bytes;
  if(network in sdk || network==='meta'){
    const zip=unzipSync(read(network+'.zip'));
    assert.deepEqual(Object.keys(zip).sort(),network==='tiktok'?['config.json','index.html']:['index.html']);
    if(network==='tiktok')assert.deepEqual(JSON.parse(strFromU8(zip['config.json'])),{Playable_orientation:0});
    bytes=zip['index.html'];
    if(network==='meta')assert(read('meta.html').equals(bytes));
  }else bytes=read(network+'.html');
  assert(bytes.length<1500000);
  const html=strFromU8(bytes);
  assert(html.startsWith('<!DOCTYPE html>'));
  assert(html.includes(hooks[network]),network+' exit API');
  assert(html.includes('Defeat the Runic Sentinel — Download mFlip!'));
  assert(html.includes('data:image/jpeg;base64,'));
  if(network==='google-ads')assert(html.includes('name="ad.orientation" content="portrait,landscape"'));
  assert.deepEqual([...html.matchAll(/\bsrc="([^"]+)"/g)].map(m=>m[1]),sdk[network]?[sdk[network]]:[]);
  const code=html.replace(/data:image\/jpeg;base64,[A-Za-z0-9+/=]+/g,'').replace(sdk[network]||'','');
  assert(!/fetch\(|XMLHttpRequest|sendBeacon|WebSocket|window\.open\(|location\s*=|WebAssembly|firebase|revenuecat|canvaskit|@import|\bhref=|<iframe/i.test(code));
  for(const url of code.match(/https?:[^"'\s]+/g)||[]){
    assert(['unity-ads','applovin'].includes(network));
    assert.match(url,/^https:\/\/(play\.google\.com|apps\.apple\.com)\//);
  }
  const path=new URL(network+'.html',evidence);
  writeFileSync(path,bytes);
  return path.href;
}
const pages=Object.fromEntries(Object.keys(hooks).map(name=>[name,extract(name)]));
const landscape={width:844,height:390},portrait={width:390,height:844};
const channel=process.env.PLAYABLE_BROWSER||'chrome';
const browser=await chromium.launch({channel,headless:true});
console.log('Browser',channel,browser.version());

// The browser harness only instruments time, input evidence, and host callbacks.
// The exported HTML has no test hooks. No SDK or store is contacted.
async function open(network,real,viewport) {
  const context=await browser.newContext({viewport,hasTouch:true,offline:true});
  const page=await context.newPage(),errors=[],requests=[];
  page.on('pageerror',e=>errors.push(e.message));
  page.on('request',r=>{if(/^https?:/.test(r.url()))requests.push(r.url());});
  await page.route(/^https?:/,r=>r.abort());
  const rich=network==='unity-ads'||network==='applovin';
  await page.addInitScript(({real,rich})=>{
    const qa=window.qa={random:[],calls:[],events:{},sounds:[],contexts:[],hidden:false};
    const random=Math.random;
    Math.random=()=>{const n=real?random():.999;qa.random.push(n);return n;};
    if(!real){
      let time=0,id=0;
      const frames=new Map();
      performance.now=()=>time;
      window.requestAnimationFrame=fn=>{frames.set(++id,fn);return id;};
      window.cancelAnimationFrame=i=>frames.delete(i);
      qa.advance=ms=>{
        time+=ms;
        const callbacks=[...frames.values()];frames.clear();
        for(const fn of callbacks)fn(time);
      };
      Object.defineProperty(document,'hidden',{get:()=>qa.hidden});
      qa.hide=value=>{qa.hidden=value;document.dispatchEvent(new Event('visibilitychange'));};
      if(rich)window.mraid={
        getState:()=>'loading',isViewable:()=>false,
        addEventListener:(k,fn)=>qa.events[k]=fn,
        open:url=>qa.calls.push(url)
      };
      window.FbPlayableAd={onCTAClick:()=>qa.calls.push('meta')};
      window.ExitApi={exit:()=>qa.calls.push('google-ads')};
      window.openAppStore=()=>qa.calls.push('tiktok');
    }
    const Audio=window.AudioContext;
    window.AudioContext=class extends Audio{
      constructor(){super();qa.contexts.push(this);}
      createOscillator(){const osc=super.createOscillator(),start=osc.start.bind(osc);
        osc.start=t=>{qa.sounds.push(osc.frequency.value);start(t);};return osc;}
    };
  },{real,rich});
  await page.goto(pages[network]);
  const state=()=>page.locator('#board').getAttribute('data-phase');
  const step=ms=>page.evaluate(ms=>qa.advance(ms),ms);
  const tap=async i=>{
    const {x,y,width,height}=await page.locator('#board').boundingBox();
    const cols=width>height?4:3;
    const side=.97*Math.min(width/cols,height/(12/cols),182);
    const dx=x+width/2+side*(i%cols+.5-cols/2);
    const dy=y+height/2+side*(Math.floor(i/cols)+.5-6/cols);
    if(viewport===portrait)await page.touchscreen.tap(dx,dy);else await page.mouse.click(dx,dy);
  };
  async function fit(){
    const violations=await page.evaluate(()=>[...document.querySelectorAll('button,#intro,#board,#card')].filter(e=>{
      if(!e.offsetWidth||e.closest('[inert]'))return false;
      const b=e.getBoundingClientRect();
      return b.x<0||b.y<0||b.bottom>innerHeight+1||b.right>innerWidth+1;
    }).map(e=>e.id));
    assert.deepEqual(violations,[]);
  }
  const close=async()=>{
    assert.deepEqual(errors,[]);
    assert.equal(context.pages().length,1);
    assert.equal(page.url(),pages[network]);
    assert(requests.every(url=>url===sdk[network]),'external request: '+requests.join(','));
    await context.close();
  };
  return {page,rich,step,state,tap,fit,close};
}
async function test(network){
  const {page:p,rich,step,state,tap,fit,close}=await open(network,false,portrait);
  if(rich){
    assert.equal(await state(),null);
    await p.evaluate(()=>qa.events.ready());
    await step(5000);
    assert.equal(await state(),network==='applovin'?'start':'peek');
    await p.evaluate(()=>qa.events.viewableChange(true));
  }
  if(network==='applovin'){
    await step(3000);assert.equal(await state(),'start');
    await p.locator('#start').click({force:true});
  }
  await fit();
  await tap(0);await step(2499);assert.equal(await state(),'peek');
  assert.deepEqual(await p.evaluate(()=>qa.sounds),[]);
  await step(1);assert.equal(await state(),'pick');
  await p.locator('#sound').click({force:true});
  assert.equal(await p.locator('#sound').getAttribute('aria-label'),'Enable sound');
  await p.locator('#sound').click({force:true});
  assert.deepEqual(await p.evaluate(()=>qa.sounds),[]);
  await tap(0);await tap(6);await step(180);assert.equal(await state(),'pick');
  await tap(0);assert.equal(await state(),'pick');
  const pause=flag=>p.evaluate(({flag,rich})=>rich?qa.events.viewableChange(!flag):qa.hide(flag),{flag,rich});
  await pause(true);
  await step(32000);await tap(6);
  assert.equal(await state(),'pick');
  await p.waitForFunction(()=>qa.contexts[0]?.state==='suspended',null,{polling:50,timeout:3000});
  await pause(false);
  await tap(1);await step(180);assert.equal(await state(),'miss');
  await tap(2);await step(730);assert.equal(await state(),'pick');
  assert.equal(await p.locator('#pairs').innerText(),'0 / 6 pairs');
  await p.setViewportSize(landscape);await p.waitForTimeout(100);await fit();
  for(let i=0;i<6;i++){
    await tap(i);await step(180);await tap(i+6);await step(180);
    assert.equal(await state(),'match');
    assert.equal(await p.locator('#pairs').innerText(),(i+1)+' / 6 pairs');
    assert.equal(await p.locator('#offer').isVisible(),true);
    await step(650);
    if(i<5){await tap(i);assert.equal(await state(),'pick');}
  }
  assert.equal(await state(),'end');await fit();
  const notes=await p.evaluate(()=>qa.sounds);
  assert.deepEqual(notes.filter(n=>n>500).filter((_,i)=>i%2===0),
    [523.25,587.33,659.25,783.99,880,1046.5].map(Math.fround));
  assert.deepEqual(await p.evaluate(()=>qa.calls),[]);
  await p.evaluate(()=>document.getElementById('install').click());
  assert.deepEqual(await p.evaluate(()=>qa.calls),[]);
  await p.locator('#install').click({force:true});
  const calls=await p.evaluate(()=>qa.calls);
  if(!rich)assert.deepEqual(calls,[network]);
  else if(!calls.length)assert(await p.locator('#message').isVisible());
  else assert.match(calls[0],/^https:\/\/apps\.apple\.com\//);
  await p.locator('#replay').click({force:true});
  await step(2500);await tap(1);await step(180);
  await step(22320);assert(await p.locator('#offer').isVisible());
  await step(5000);assert.equal(await state(),'end');
  assert.equal(await p.locator('#summary').innerText(),'0 of 6 pairs found');
  assert.deepEqual(await p.evaluate(()=>qa.calls),calls);
  await p.locator('#replay').click({force:true});
  await step(30000);
  assert.equal(await state(),'end');
  assert.equal(await p.locator('#install').isVisible(),false);
  assert.deepEqual(await p.evaluate(()=>qa.calls),calls);
  for(const size of [{width:320,height:480},{width:480,height:320},portrait]){
    await p.setViewportSize(size);await p.waitForTimeout(90);await fit();
  }
  await close();
  console.log(network,'PASS — offline, resize, viewability, audio, locks, six pairs, click, replay, timeout');
}
// Wall-clock QA with the unmodified shuffle, genuine browser input and no SDK.
// Observe the shuffle draws so the test can tap pairs without exposing a solver
// or a privileged action in any export.
async function capture(viewport,complete){
  const name=viewport===portrait?'portrait':'landscape';
  const {page:p,state,tap,fit,close}=await open('meta',true,viewport);
  const shot=label=>p.screenshot({path:fileURLToPath(new URL(name+'-'+label+'.png',evidence))});
  const wait=ms=>p.waitForTimeout(ms);
  await p.evaluate(()=>{
    const board=document.querySelector('#board');
    qa.start=performance.now();
    new MutationObserver(()=>{
      if(board.dataset.phase==='pick'&&!qa.peek)qa.peek=performance.now()-qa.start;
      if(board.dataset.phase==='end')qa.duration=performance.now()-qa.start;
    }).observe(board,{attributes:true,attributeFilter:['data-phase']});
  });
  const random=await p.evaluate(()=>qa.random.slice(0,11));
  assert.equal(random.length,11);
  const deck=Array.from({length:12},(_,i)=>i%6);
  for(let i=11;i>0;i--){
    const j=Math.floor(random[11-i]*(i+1));
    [deck[i],deck[j]]=[deck[j],deck[i]];
  }
  await wait(420);await shot('peek');
  await p.waitForSelector('[data-phase=pick]');
  await wait(260);await shot('guide');
  const order=[...new Set(deck)];
  for(const [i,v] of order.entries()){
    if(!complete&&i===4)break;
    await wait(470);
    await tap(deck.indexOf(v));await wait(670);
    await tap(deck.lastIndexOf(v));await wait(325);
    assert.equal(await state(),'match');
    if(i===0||i===3)await shot(i===0?'first-match':'combo');
    await wait(730);
  }
  await p.waitForSelector('#end:not([hidden])',{timeout:32000});
  await fit();await shot('end');
  const result=await p.evaluate(()=>({peekMs:Math.round(qa.peek),durationMs:Math.round(qa.duration),
    pairs:document.querySelector('#summary').textContent}));
  assert.equal(result.pairs,complete?'6 of 6 pairs found':'4 of 6 pairs found');
  assert(result.durationMs>=15000 && result.durationMs<40000);
  console.log(name,result);
  await close();
}
try{
  for(const network of Object.keys(pages))await test(network);
  if(process.argv.includes('--capture')){
    await capture(portrait,true);
    await capture(landscape,false);
  }
}finally{await browser.close();}
