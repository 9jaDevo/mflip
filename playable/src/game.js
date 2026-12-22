function game(exit, waitForTap) {
  const el=id=>document.getElementById(id);
  const board=el('board'), c=board.getContext('2d'), sound=soundEngine(), art=makeArt();
  const peek=2500, limit=30000, flip=180;
  const gold='#ffdf76', mint='#80ffe8';
  const deck=[], matched=new Set();
  let width,height,cols,size,left,top,phase,first,second,at,now,combo,taps;
  let visible=false, running=false, last=0, frame, reportTimer, clickedAt=-Infinity;
  function setText(id,s) { if(el(id).textContent!==s)el(id).textContent=s; }
  function enter(state) { phase=state; at=now; board.dataset.phase=phase; }
  function reset(wait) {
    now=combo=taps=0;
    first=second=-1;
    matched.clear();
    // Keep the board stable across orientation changes. Replay reshuffles.
    deck.length=0;
    for(let i=0;i<12;i++)deck.push(i%6);
    for(let i=11;i>0;i--){
      const j=Math.floor(Math.random()*(i+1));
      [deck[i],deck[j]]=[deck[j],deck[i]];
    }
    enter(wait?'start':'peek');
    el('message').hidden=el('end').hidden=true;
    el('start').hidden=!wait;
    el('intro').inert=el('controls').inert=el('stage').inert=false;
    updateHud();
    last=performance.now();
  }
  function updateHud() {
    const pairs=matched.size/2;
    setText('clock',Math.ceil((limit-now)/1000)+'s');
    setText('pairs',pairs+' / 6 pairs');
    const offer=taps>0 && (taps>=4 || now>=25000);
    el('offer').hidden=!offer;el('goal').hidden=offer;
    const hint=phase==='start'?'Open the vaults':phase==='peek'?'Remember the relics':
      phase==='miss'?'Try another pair':phase==='match'? (combo>1?'Combo ×'+Math.min(3.5,1+(combo-1)*.5)+'!':'A perfect pair!'):
      !pairs?(first<0?'Tap a vault':'Find its twin'):pairs===5?'One pair left!':'Keep matching!';
    setText('hint',hint);
  }
  function end() {
    enter('end');
    el('end').hidden=false;
    el('intro').inert=el('controls').inert=el('stage').inert=true;
    setText('outcome',matched.size===12?'Vault cleared!':"Time’s up");
    setText('summary',matched.size/2+' of 6 pairs found');
    el('install').hidden=taps===0;
  }
  function advance(time) {
    if(!running || phase==='start' || phase==='end')return;
    now=Math.min(limit,now+Math.max(0,time-last));
    last=time;
    if(now>=limit && matched.size<12){end();return;}
    const age=now-at;
    if(phase==='peek' && age>=peek)enter('pick');
    else if(phase==='open' && age>=flip){
      if(second<0)enter('pick');
      else if(deck[first]===deck[second]){
        matched.add(first);matched.add(second);
        sound.match(++combo);enter('match');
      }else{combo=0;sound.miss();enter('miss');}
    }else if(phase==='match' && (age>=650 || now===limit)){
      if(matched.size===12){end();return;}
      first=second=-1;enter('pick');
    }else if(phase==='miss' && age>=550+flip){
      first=second=-1;enter('pick');
    }
    updateHud();
  }
  function bounds() {
    width=board.clientWidth;height=board.clientHeight;
    const ratio=Math.min(devicePixelRatio||1,2);
    board.width=Math.round(width*ratio);board.height=Math.round(height*ratio);
    c.setTransform(ratio,0,0,ratio,0,0);
    cols=width>height?4:3;
    size=Math.min(width/cols,height/(12/cols),182)*.97;
    left=(width-cols*size)/2;top=(height-12/cols*size)/2;
    draw();
  }
  function index(event) {
    const box=board.getBoundingClientRect();
    const x=(event.clientX-box.left-left)/size,y=(event.clientY-box.top-top)/size;
    if(x<0||x>=cols||y<0||y>=12/cols)return -1;
    return Math.floor(y)*cols+Math.floor(x);
  }
  board.addEventListener('pointermove',e=>{
    const i=index(e);
    board.style.cursor=phase==='pick'&&i>=0&&i!==first&&!matched.has(i)?'pointer':'default';
  });
  board.addEventListener('pointerdown',e=>{
    if(!running || !e.isPrimary || e.button!==0)return;
    advance(performance.now());
    const i=index(e);
    if(phase!=='pick'||i<0||i===first||matched.has(i))return;
    if(first<0)first=i;else second=i;
    taps++; sound.activate();sound.flip();enter('open');
    updateHud();
  });
  function drawVault(i,age) {
    const done=matched.has(i), selected=i===first||i===second;
    let open=done||selected||phase==='peek'?1:0;
    if(phase==='peek')open=Math.max(0,Math.min(1,(peek-age)/flip));
    if(phase==='open'&&i===(second<0?first:second))open=1-(1-age/flip)**3;
    if(phase==='miss'&&selected)open=Math.min(1,1-(age-550)/flip);
    c.save();
    c.translate(left+(i%cols)*size,top+Math.floor(i/cols)*size);
    c.scale(size/100,size/100);
    if(selected&&phase==='miss'&&age<380)c.translate(3*Math.sin(age*.055),0);
    if(done||selected){
      c.shadowColor=done?'#ffbd31':mint;c.shadowBlur=done?15:9;
    }
    c.drawImage(art.base,0,0,100,100);
    c.shadowBlur=0;
    if(open>0)c.drawImage(art.relics[deck[i]],0,0,100,100);
    if(open<.96){
      c.save();c.translate(0,6);c.scale(1,1-.9*open);
      c.drawImage(art.lid,0,-6,100,100);
      c.restore();
    }
    if(done){
      c.fillStyle=gold;c.beginPath();c.arc(80,77,10,0,7);c.fill();
      c.strokeStyle='#4b2016';c.lineWidth=3;c.beginPath();
      c.moveTo(75,77);c.lineTo(79,81);c.lineTo(86,73);c.stroke();
    }
    c.restore();
  }
  function burst(i,t) {
    c.save();
    c.translate(left+(i%cols+.5)*size,top+(Math.floor(i/cols)+.5)*size);
    c.globalAlpha=1-t;
    for(let j=0;j<18;j++){
      const a=j*2.4,d=size*(.24+t*(.5+j%3*.21));
      c.fillStyle=j%2?gold:'#fffce5';
      c.fillRect(Math.sin(a)*d,Math.cos(a)*d+t*t*28,size*.05,size*.05);
    }
    c.restore();
  }
  function draw() {
    if(!size)return;
    c.clearRect(0,0,width,height);
    const age=now-at;
    for(let i=0;i<12;i++)drawVault(i,age);
    if(phase==='peek'){
      const x=width/2,y=height/2,r=Math.max(16,size*.19);
      c.fillStyle='#240f20';c.beginPath();c.arc(x,y,r+3,0,7);c.fill();
      c.strokeStyle=gold;c.lineWidth=3;c.beginPath();
      c.arc(x,y,r,-Math.PI/2,Math.PI*(1.5-2*age/peek));c.stroke();
      c.font='bold '+r*1.2+'px Arial';c.textAlign='center';c.fillStyle=gold;
      c.fillText(Math.ceil((peek-age)/1000),x,y+r*.4);
    }
    if(phase==='pick'&&!matched.size){
      const i=first<0?cols+1:deck.findIndex((v,k)=>v===deck[first]&&k!==first);
      const x=left+(i%cols+.5)*size,y=top+(Math.floor(i/cols)+.5)*size;
      c.strokeStyle=mint;c.lineWidth=2;c.beginPath();
      c.arc(x,y,size*(.21+.03*Math.sin(now*.009)),0,7);c.stroke();
      c.drawImage(art.hand,x-size*.13,y+Math.sin(now*.009)*5,size*.44,size*.44);
    }
    if(phase==='match'){
      const t=Math.min(1,age/650);
      burst(first,t);burst(second,t);
      c.save();c.translate(width/2,height/2-t*size*.22);
      c.globalAlpha=Math.min(1,(1-t)*4);
      c.font='900 '+Math.min(42,size*.34)+'px Arial';
      c.textAlign='center';c.lineJoin='round';c.lineWidth=6;c.strokeStyle='#351126';
      c.fillStyle=gold;
      const label=combo>=4?'Unstoppable!':combo>=2?'Combo ×'+(1+(combo-1)*.5):'Match!';
      c.strokeText(label,0,0);c.fillText(label,0,0);c.restore();
    }
  }
  function tick(t) {
    if(!running)return;
    advance(Math.max(last,t));draw();
    if(phase!=='end'&&phase!=='start')frame=requestAnimationFrame(tick);
  }
  function resume() {
    cancelAnimationFrame(frame);
    running=visible&&!document.hidden;
    sound.visible(running);
    if(running){last=performance.now();frame=requestAnimationFrame(tick);}
  }
  function view(value){visible=value;resume();}
  document.addEventListener('visibilitychange',resume);
  window.addEventListener('pagehide',()=>{running=false;sound.visible(false);cancelAnimationFrame(frame);});
  window.addEventListener('pageshow',resume);
  window.addEventListener('resize',bounds);
  function begin(){
    if(!running)return;
    sound.activate();reset(false);resume();
  }
  function install(e) {
    if(!e.isTrusted||!running||!taps||performance.now()-clickedAt<1000)return;
    clickedAt=performance.now();
    try{if(exit())return;}catch{/* SDK not present in offline preview */}
    el('message').hidden=false;
    setText('message','Preview only · Store unavailable');
    clearTimeout(reportTimer);reportTimer=setTimeout(()=>el('message').hidden=true,2000);
  }
  el('offer').onclick=el('install').onclick=install;
  el('start').onclick=el('replay').onclick=begin;
  const speaker=document.createElement('canvas');
  speaker.width=speaker.height=48;speaker.style.width='24px';
  el('sound').append(speaker);
  function icon(off) {
    const p=speaker.getContext('2d');p.clearRect(0,0,48,48);
    p.fillStyle=p.strokeStyle=gold;p.lineWidth=4;
    p.fill(new Path2D('M3 18H12L23 7V41L12 30H3Z'));
    p.stroke(new Path2D(off?'M29 17L43 31M29 31L43 17':'M29 16Q37 24 29 32M35 10Q49 24 35 38'));
    el('sound').setAttribute('aria-label',off?'Enable sound':'Mute sound');
  }
  icon(false);
  el('sound').onclick=()=>{if(running){icon(sound.toggle());sound.activate();}};
  el('guardian').getContext('2d').drawImage(art.guardian,30,0,260,260);
  el('loading').hidden=true;
  document.querySelector('main').hidden=false;
  reset(waitForTap);bounds();
  return view;
}
