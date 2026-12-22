import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { zipSync, strToU8 } from 'fflate';
import { minify } from 'terser';
import { attachMraid } from './src/mraid.mjs';

const {values} = parseArgs({options:{'android-url':{type:'string'},'ios-url':{type:'string'}}});
function store(os) {
  const value=values[os+'-url'];
  if(value===undefined)return '';
  const url=new URL(value);
  const allowed=os==='android'
    ? url.hostname==='play.google.com' && url.pathname==='/store/apps/details' &&
      url.searchParams.getAll('id').length===1 && url.searchParams.get('id')==='com.mflip.game'
    : url.hostname==='apps.apple.com' && /\/id[0-9]+$/.test(url.pathname);
  if(!allowed || url.protocol!=='https:' || url.username || url.password || url.port || url.hash)
    throw new Error('Invalid '+os+' store destination');
  return url.href;
}
const android=store('android'), ios=store('ios');
const dist=new URL('./dist/',import.meta.url);
mkdirSync(dist,{recursive:true});
const read=(name,encoding='utf8')=>readFileSync(new URL('src/'+name,import.meta.url),encoding);
const style=read('styles.css').replace('/*art*/','data:image/jpeg;base64,'+read('crypt.jpg','base64'));
const template=read('index.html').replace('/*style*/',()=>style.replace(/\s+/g,' '));
const shared=['audio.js','art.js','game.js'].map(f=>read(f)).join('\n');
const google='https://tpc.googlesyndication.com/pagead/gadgets/html5/api/exitapi.js';
const tiktok='https://sf16-muse-va.ibytedtos.com/obj/union-fe-nc-i18n/Playable/sdk/Playable-sdk.js';
function source(network){
  if(network==='unity-ads'||network==='applovin'){
    return `(${attachMraid})(game,window,${JSON.stringify(android)},${JSON.stringify(ios)},${network==='applovin'});`;
  }
  const api={'google-ads':'ExitApi.exit()',meta:'FbPlayableAd.onCTAClick()',tiktok:'window.openAppStore()'};
  return `game(()=>{${api[network]};return true;},false)(true);`;
}
function emit(name,data){
  if(data.length>=5000000)throw new Error('Package too large');
  writeFileSync(new URL(name,dist),data);
  console.log(name,data.length,'bytes', (data.length/1e6).toFixed(6),'MB');
}
for(const network of ['google-ads','unity-ads','applovin','meta','tiktok']){
  const head=network==='google-ads'
    ? `<meta name="ad.orientation" content="portrait,landscape"><script async type="text/javascript" src="${google}"></script>`:'';
  const sdk=network==='tiktok'?`<script async src="${tiktok}"></script>`:'';
  const {code}=await minify(`(()=>{'use strict';${shared}\n${source(network)}})();`,
    {compress:{passes:2},mangle:{reserved:['mraid']},format:{inline_script:true}});
  const html=strToU8(template.replace('<!--head-->',head).replace('<!--sdk-->',sdk)
    .replace('/*code*/',()=>code).replace(/>\s+</g,'><').trim());
  if(html.length>=1500000)throw new Error('HTML budget exceeded');
  if(!['google-ads','tiktok'].includes(network))emit(network+'.html',html);
  if(['meta','google-ads','tiktok'].includes(network)){
    const entries={'index.html':html};
    if(network==='tiktok')entries['config.json']=strToU8('{"Playable_orientation":0}');
    emit(network+'.zip',zipSync(entries,{level:9,mtime:new Date(2000,0,1)}));
  }
}
if(!android||!ios)console.log('MRAID preview only for platforms without an approved destination.');
