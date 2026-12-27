// Paste into the console of the look-dev page served by export_server.py.
(async () => {
// WS: pixels per world unit for the town (buildings, ground); CS: scale of characters and the parked bike.
// The game reads WS from map.json, so world units (speeds, ranges, positions) stay as they are.
const D=window.__DS,CW=80,CH=64,AX=40,AY=42,WS=1.3,CS=0.75;
const post=async(name,data)=>{const b=data instanceof HTMLCanvasElement?await new Promise(r=>data.toBlob(r)):new Blob([data]);const r=await fetch('/save/'+name,{method:'POST',body:b});if(!r.ok)throw name;};
const mk=(w,h)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c;};
const meta={cell:[CW,CH],anchor:[AX,AY],chars:{}};
const FOLK_MOVES=['idle','walk','run','crouch','aim','shoot','crawl']; // all the people at the base ever do
for(const S of [D.HERO,...D.HERO_ARMOR,...D.FOLK,...Object.values(D.ZS)]){const id=S.id;meta.chars[id]={};
 for(const a of D.FOLK.includes(S)?FOLK_MOVES:D.animsOf(S)){const n=D.nOf(S,a),c=mk(CW*n,CH*8),g=c.getContext('2d');
  for(let k=0;k<8;k++)for(let f=0;f<n;f++){const s=D.sprite(S,a,f,k,CS);g.drawImage(s.cv,f*CW+AX-s.ax,k*CH+AY-s.ay);}
  await post(`chars/${id}_${a}.png`,c);meta.chars[id][a]=n;}}
{const c=mk(CW,CH*8),g=c.getContext('2d');for(let k=0;k<8;k++){const s=D.render(D.bicycle(D.BIKE_COL),{rot:D.DROT[k],scale:CS});g.drawImage(s.cv,AX-s.ax,k*CH+AY-s.ay);}await post('chars/bike.png',c);}
await post('chars/meta.json',JSON.stringify(meta));
const props=[];
for(let i=0;i<D.GOBJ.length;i++){const o=D.GOBJ[i];o.s=D.render(o.P,{rot:Math.PI/4,scale:WS,shadow:true});let x0=1e9,y0=1e9,x1=-1e9,y1=-1e9,zt=0;
 for(const p of o.P){const b=D.pbox(p);zt=Math.max(zt,b[5]);if(p.e||b[2]>1.5)continue;x0=Math.min(x0,b[0]);y0=Math.min(y0,b[1]);x1=Math.max(x1,b[3]);y1=Math.max(y1,b[4]);}
 await post(`props/p${i}.png`,o.s.cv);await post(`props/p${i}_sh.png`,o.s.sh);
 props.push({i,x:o.x,y:o.y,ax:o.s.ax,ay:o.s.ay,fp:[x0,y0,x1,y1],h:zt,lamp:!!(o.lamp||o.lampS),lo:o.lo||[0,14],loot:o.loot?[o.x+(x0+x1)/2,o.y+y1+6]:null,fire:!!o.fire,tl:!!o.tl,win:o.win||null,bike:o.bike?(o.by?2:1):0,lk:o.lk||null});}
await post('props/props.json',JSON.stringify(props));
// what the player builds or drops: one sprite each way round, and where it stands on the ground
{const B={wood:D.jersey(),steel:D.steel(),spikes:D.spikes(0),bent:D.spikes(1)},bm={};
 for(const [id,P] of [...Object.entries(B).flatMap(([k,P])=>[[k+'_h',P],[k+'_v',D.swapXY(P)]]),['flood',D.floodRig()],['sack',D.sack()],['bed',D.cot()],['grave',D.grave()]]){const r=D.render(P,{rot:Math.PI/4,scale:WS,shadow:true});
  await post(`props/${id}.png`,r.cv);await post(`props/${id}_sh.png`,r.sh);bm[id]=[r.ax,r.ay];}
 await post('props/build.json',JSON.stringify(bm));}
const SQ=Math.SQRT2,W=Math.ceil(WS*2*(D.MAP+300)/SQ/16)*16,H=Math.ceil(WS*((2*D.MAP+150)/(2*SQ)+190)/16)*16,OX=W/2,OY=Math.round(110*WS),c=mk(W,H),g=c.getContext('2d'),im=g.createImageData(W,H);
for(let py=0;py<H;py++)for(let px=0;px<W;px++){const u=(px-OX)/WS,v=(py-OY)*2/WS,x=(u*SQ+v*SQ)/2,y=(v*SQ-u*SQ)/2,col=D.rgb(D.gAtGame(x,y)),k=(py*W+px)*4;im.data[k]=col[0];im.data[k+1]=col[1];im.data[k+2]=col[2];im.data[k+3]=255;}
g.putImageData(im,0,0);await post('ground.png',c);
await post('map.json',JSON.stringify({ox:OX,oy:OY,w:W,h:H,gmin:-150,gmax:D.MAP+150,map:D.MAP,town:6,scale:WS}));
console.log('export done',props.length,'props');
})();
