// Sprites are painted once in a 100-unit coordinate space.
function makeArt() {
  let c;
  const dark='#351324', gold='#ffd77a', mint='#73ffe2';
  function sprite(draw) {
    const sheet=document.createElement('canvas');
    sheet.width=sheet.height=320;
    c=sheet.getContext('2d');
    c.scale(3.2,3.2);
    draw();
    return sheet;
  }
  function shade(...colors) {
    const fill=c.createLinearGradient(35,6,61,89);
    colors.forEach((color,i)=>fill.addColorStop(i/(colors.length-1),color));
    return fill;
  }
  function paint(color,edge,w=1) {
    c.fillStyle=color;
    c.fill();
    if(edge){ c.strokeStyle=edge; c.lineWidth=w; c.stroke(); }
  }
  function poly(coords,...ink) {
    c.beginPath();
    for(let i=0;i<coords.length;i+=2)c.lineTo(coords[i],coords[i+1]);
    c.closePath();paint(...ink);
  }
  function rect(x,y,w,h,k,...ink) {
    poly([x+k,y,x+w-k,y,x+w,y+k,x+w,y+h-k,x+w-k,y+h,x+k,y+h,x,y+h-k,x,y+k],...ink);
  }
  function dot(x,y,r,...ink) {
    c.beginPath();c.arc(x,y,r,0,Math.PI*2);paint(...ink);
  }
  const metal=()=>shade('#fffbc2','#ffcd57','#bf561b','#ffe593','#f3962a','#7d3019');
  const base=sprite(()=>{
    rect(5,20,90,75,13,shade('#5a2328','#b05323','#381128'),dark,2);
    for(const x of [18,75])rect(x,62,7,30,1,metal(),dark);
    rect(4,15,92,70,13,metal(),dark,2);
    rect(9,19,82,60,10,shade('#431929','#140c20','#382034'),'#fff2ad',1.1);
    rect(10,5,80,12,5,metal(),dark,1.5);
    for(const x of [19,71])rect(x,5,10,12,1,'#7e3723',gold);
  });
  const lid=sprite(()=>{
    rect(3,12,94,64,12,'#592028',dark,2);
    rect(3,6,94,63,12,metal(),dark,1.5);
    rect(9,12,82,51,8,shade('#ffc55b','#ce6d26','#87341c','#56162a'),gold);
    poly([28,37,50,16,72,37,50,59],'#8c3b21','#ec9b41',2);
    for(const x of [17,74]){
      rect(x,8,9,59,2,metal(),'#863920');
      for(const y of [17,57]){dot(x+4.5,y,2.1,dark);dot(x+4,y-.5,1.4,'#fff3ae');}
    }
    rect(14,7,72,2,1,'#fffac8');
    dot(50,41,18,dark);
    dot(50,37,18,metal(),'#662421',1.2);
    dot(50,37,13,shade('#16484a','#13232c'),gold,1.4);
    dot(50,34,5,mint);
    poly([48,35,52,35,55,45,45,45],mint);
  });
  const colors=['#ffce56','#68f7da','#ff9b68','#98ceff','#fa87b9','#c5a1ff'];
  const paths=[
    'M29 36L41 43 50 30 59 43 71 36 65 60H35Z M35 63H65V67H35Z',
    'M40 38Q50 21 60 38Z M48 40H39Q28 60 48 68Z M52 40H61Q72 60 52 68Z M33 43L26 38 34 48Z M67 43L74 38 66 48Z M34 53L26 59 35 57Z M66 53L74 59 65 57Z',
    'M34 30H66V34H34Z M34 63H66V67H34Z M37 36H63L52 49 63 61H37L48 49Z',
    'M50 26L56 42 73 48 56 54 50 71 44 54 27 48 44 42Z',
    'M32 69L42 52Q30 30 70 28Q68 44 60 48L51 49 58 52Q52 59 44 56L36 70Z',
    'M28 41L38 31H62L72 41 50 67Z'
  ];
  const relics=paths.map((path,i)=>sprite(()=>{
    const color=colors[i];
    const n=[6,6,4,8,3,5][i], points=[];
    for(let k=0;k<n;k++){
      const a=k*2*Math.PI/n-Math.PI/2;
      points.push(50+35*Math.cos(a),48+29*Math.sin(a));
    }
    if(n===3)dot(50,48,26,'#301524',color,1.4);
    else poly(points,'#211932',color,1.3);
    c.fillStyle=color;c.fill(new Path2D(path));
    if(i===0)dot(50,51,3,dark);
    if(i===5){poly([38,42,50,32,62,42],'#eee7ff');poly([41,44,59,44,50,62],'#8554be');}
    if(i===1||i===3)dot(50,48,3,'#fffbd8');
  }));
  const guardian=sprite(()=>{
    for(const side of [1,-1]){
      c.save();
      if(side===-1){c.translate(100,0);c.scale(-1,1);}
      poly([50,10,22,16,12,38,3,83,33,91,50,78],metal(),dark,2);
      for(let y=32;y<=79;y+=10)poly([19,y,35,y+3,36,y+9,17,y+6],'#11595d',dark);
      c.restore();
    }
    poly([50,13,76,29,68,69,50,93,32,69,24,29],shade('#3c8a89','#152337','#151020'),gold,3);
    for(const x of [28,52])poly([x,42,x+20,49,x+17,56,x+5,52],mint);
    poly([50,4,64,23,50,44,36,23],metal(),dark,2);
    poly([50,11,57,23,50,34,43,23],mint,dark);
    poly([50,54,58,75,50,87,42,75],metal());
  });
  const hand=sprite(()=>{
    c.lineJoin='round';
    c.fillStyle='#ffedc9';c.strokeStyle=dark;c.lineWidth=5;
    const path=new Path2D('M40 88L16 53Q12 41 24 44L36 53V14Q42 2 49 14V38Q56 29 62 39Q70 34 74 44Q88 40 86 59L79 88Z');
    c.fill(path);c.stroke(path);rect(37,80,46,12,3,mint,dark,4);
  });
  return {base,lid,relics,guardian,hand};
}

export { makeArt };
