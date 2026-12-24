const W=1080,H=1920,FL=1290,CX=540,Y='#ffe23a',PI=Math.PI,TAU=PI*2;
const mk=(w,h)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c.getContext('2d')};
const out=document.getElementById('c').getContext('2d');
let TL,LN={};
const cl=(x,a=0,b=1)=>Math.min(b,Math.max(a,x)),mix=(a,b,k)=>a+(b-a)*k;
const P=(t,s,d)=>cl((t-s)/d),eo=k=>1-Math.pow(1-k,4),io=k=>k<.5?4*k*k*k:1-Math.pow(-2*k+2,3)/2;
const back=k=>{const c=1.5;return 1+(c+1)*Math.pow(k-1,3)+c*Math.pow(k-1,2)};
const rnd=i=>{const x=Math.sin(i*127.1+11.7)*43758.5453;return x-Math.floor(x)};
const fmt=n=>Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g,'\u00a0');
const wt=(id,s,nth=0)=>{const a=LN[id].w.filter(w=>w[0].toLowerCase().includes(s));if(!a[nth])throw id+' '+s;return a[nth][1]};
// ---------- primitives (g = world ctx)
let g,u;
function txt(c,s,x,y,sz,o={}){c.save();c.globalAlpha*=o.a??1;c.font=`${o.w||900} ${sz}px M`;c.textAlign=o.al||'center';c.textBaseline='middle';c.letterSpacing=(o.ls||0)+'px';c.fillStyle=o.c||'#fff';c.translate(x+(o.ls||0)/2,y);c.scale(o.s??1,o.s??1);c.fillText(s,0,0);c.restore()}
const label=(s,x,y,a=1,sz=30)=>txt(u,s,x,y,sz,{w:700,ls:sz*.2,c:'#cfcfd4',a});
function pill(s,x,y,k,sz=30,c=u){if(k<=0)return;c.save();c.globalAlpha*=cl(k*2);c.translate(x,y);const q=back(cl(k));c.scale(q,q);c.font=`800 ${sz}px M`;c.letterSpacing=sz*.12+'px';const w=c.measureText(s).width+sz*1.7;c.fillStyle='#fff';c.beginPath();c.roundRect(-w/2,-sz*.95,w,sz*1.9,sz);c.fill();txt(c,s,0,2,sz,{w:800,ls:sz*.12,c:'#0a090b'});c.restore()}
function man(x,y,s,o={}){ // y = feet line
 const b=o.b??1;g.save();g.globalAlpha*=o.a??1;g.translate(x,y);g.scale(s,s);if(o.lean)g.rotate(o.lean);
 const hx=(o.hd||0)*14,hy=(o.hd||0)*13,v=Math.round(255*b);
 const gr=g.createLinearGradient(0,-150,0,0);gr.addColorStop(0,`rgb(${v},${v},${v})`);gr.addColorStop(1,`rgb(${v*.72|0},${v*.72|0},${v*.75|0})`);
 g.fillStyle=b>.95?'#fff':gr;
 g.beginPath();g.arc(hx,-190+hy,40,0,TAU);g.fill();
 g.beginPath();g.moveTo(-66,-6);g.lineTo(-66,-92);g.quadraticCurveTo(-66,-140,-20,-140);g.lineTo(20,-140);g.quadraticCurveTo(66,-140,66,-92);g.lineTo(66,-6);g.quadraticCurveTo(66,0,60,0);g.lineTo(-60,0);g.quadraticCurveTo(-66,0,-66,-6);g.fill();
 g.strokeStyle='rgba(8,6,10,.28)';g.lineWidth=4;g.beginPath();g.moveTo(-44,0);g.lineTo(-44,-88);g.moveTo(44,0);g.lineTo(44,-88);g.stroke();
 if(o.bun){g.fillStyle=gr;g.beginPath();g.arc(hx,-236+hy,17,0,TAU);g.fill()}
 if(o.cane){g.strokeStyle=`rgb(${v},${v},${v})`;g.lineWidth=8;g.lineCap='round';g.beginPath();g.moveTo(88,0);g.lineTo(88,-84);g.arc(75,-84,13,0,PI,true);g.stroke()}
 if(o.ph){g.save();g.translate(0,-78);g.globalAlpha*=o.ph;g.fillStyle='#0a090b';g.strokeStyle='#0a090b';g.beginPath();g.roundRect(-25,-40,50,78,9);g.fill();g.fillStyle=o.pc||'#5b5b66';g.beginPath();g.roundRect(-19,-33,38,64,4);g.fill();g.restore()}
 g.restore()}
function icon(c,k,s,col='#fff'){ // centred, size s
 c.save();c.strokeStyle=c.fillStyle=col;c.lineWidth=s*.09;c.lineJoin=c.lineCap='round';c.beginPath();const q=s/2;
 if(k=='play'){c.moveTo(-q*.5,-q*.7);c.lineTo(q*.75,0);c.lineTo(-q*.5,q*.7);c.closePath();c.fill()}
 if(k=='heart'){c.moveTo(0,q*.75);c.bezierCurveTo(-q*1.5,-q*.2,-q*.7,-q*1.1,0,-q*.35);c.bezierCurveTo(q*.7,-q*1.1,q*1.5,-q*.2,0,q*.75);c.fill()}
 if(k=='bell'){c.moveTo(-q*.75,q*.45);c.quadraticCurveTo(-q*.5,q*.2,-q*.5,-q*.2);c.arc(0,-q*.2,q*.5,PI,0);c.quadraticCurveTo(q*.5,q*.2,q*.75,q*.45);c.closePath();c.stroke();c.beginPath();c.arc(0,q*.75,q*.13,0,TAU);c.fill()}
 if(k=='chat'){c.roundRect(-q*.85,-q*.7,q*1.7,q*1.15,q*.3);c.moveTo(-q*.4,q*.45);c.lineTo(-q*.45,q*.9);c.lineTo(0,q*.45);c.stroke()}
 if(k=='gym'){c.moveTo(-q*.5,0);c.lineTo(q*.5,0);for(const e of[-1,1]){c.moveTo(e*q*.55,-q*.6);c.lineTo(e*q*.55,q*.6);c.moveTo(e*q*.85,-q*.32);c.lineTo(e*q*.85,q*.32)}c.stroke()}
 if(k=='rocket'){c.moveTo(0,-q);c.quadraticCurveTo(q*.55,-q*.4,q*.38,q*.45);c.lineTo(-q*.38,q*.45);c.quadraticCurveTo(-q*.55,-q*.4,0,-q);c.moveTo(-q*.42,0);c.lineTo(-q*.8,q*.65);c.lineTo(-q*.35,q*.45);c.moveTo(q*.42,0);c.lineTo(q*.8,q*.65);c.lineTo(q*.35,q*.45);c.stroke();c.beginPath();c.arc(0,-q*.25,q*.15,0,TAU);c.fill()}
 c.restore()}
const IC=['play','heart','bell','chat'];
function phone(c,x,y,w,r,ic,a=1,b=1){const h=w*1.75;c.save();c.globalAlpha*=a;c.translate(x,y);c.rotate(r);c.fillStyle='#08070a';c.strokeStyle=`rgba(255,255,255,${.85*b})`;c.lineWidth=w*.05;c.beginPath();c.roundRect(-w/2,-h/2,w,h,w*.17);c.fill();c.stroke();c.beginPath();c.moveTo(-w*.12,-h*.41);c.lineTo(w*.12,-h*.41);c.lineWidth=w*.04;c.stroke();icon(c,ic,w*.5,`rgba(255,255,255,${.8*b})`);c.restore()}
function glow(c,x,y,r,col,a){const q=c.createRadialGradient(x,y,0,x,y,r);q.addColorStop(0,col);q.addColorStop(1,'rgba(0,0,0,0)');c.save();c.globalAlpha*=a;c.globalCompositeOperation='lighter';c.fillStyle=q;c.fillRect(x-r,y-r,2*r,2*r);c.restore()}
function floorGlow(x,y,r,a=1,col='rgba(255,255,255,.75)'){g.save();g.translate(x,y);g.scale(1,.07);glow(g,0,0,r,col,a);g.restore()}
function burst(c,x,y,t,s,col=Y,R=420){const k=P(t,s,.8);if(k<=0||k>=1)return;c.save();c.globalAlpha*=(1-k)*.8;c.strokeStyle=col;c.lineWidth=5*(1-k)+1;c.beginPath();c.arc(x,y,R*eo(k),0,TAU);c.stroke();c.restore()}
// ---------- stage
function beam(c,x,fy,a,w=1,col='255,255,255'){if(a<=0)return;c.save();c.globalCompositeOperation='lighter';for(const[k,o]of[[1,.17],[.9,.05]]){const q=c.createLinearGradient(0,0,0,fy);q.addColorStop(0,`rgba(${col},${o*a*1.5})`);q.addColorStop(.75,`rgba(${col},${o*a*.6})`);q.addColorStop(1,`rgba(${col},${o*a*.25})`);c.fillStyle=q;c.beginPath();c.moveTo(x-95*w*k,0);c.lineTo(x+95*w*k,0);c.lineTo(x+215*w*k,fy);c.lineTo(x-215*w*k,fy);c.fill()}c.restore()}
const world=mk(W,H),ui=mk(W,H),sm=mk(270,480),tmp=mk(W,H),small=mk(540,960);
function stage(c,t,cam,bm,draw,drawUI){ // cam {x,z,sh}
 const fy=FL;c.globalAlpha=1;c.filter='none';c.fillStyle='#070508';c.fillRect(0,0,W,H);
 const v=c.createRadialGradient(CX,820,50,CX,820,1000);v.addColorStop(0,'rgba(38,33,42,.55)');v.addColorStop(1,'rgba(0,0,0,0)');c.fillStyle=v;c.fillRect(0,0,W,H);
 c.fillStyle='rgba(255,255,255,.05)';const off=((-(cam.x-CX)*.3)%54+54)%54;for(let y=27;y<fy;y+=54)for(let x=off-27;x<W;x+=54)c.fillRect(x,y,3,3);
 const X=x=>(x-cam.x)*cam.z+CX;for(const b of bm)beam(c,b.sx??X(b.x),fy+8,b.a,b.w||1,b.c);
 // floor
 c.save();c.strokeStyle='rgba(255,255,255,.3)';c.lineWidth=3;c.setLineDash([18,13]);c.lineDashOffset=cam.x*cam.z;c.beginPath();c.moveTo(0,fy);c.lineTo(W,fy);c.stroke();c.restore();
 g=world;g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);g.save();g.translate(CX,fy);g.scale(cam.z,cam.z);g.translate(-cam.x,-FL);draw&&draw();g.restore();
 // reflection
 const s=small;s.setTransform(1,0,0,1,0,0);s.globalCompositeOperation='source-over';s.clearRect(0,0,540,960);s.save();s.filter='blur(4px)';s.translate(0,fy);s.scale(.5,-.5);s.drawImage(world.canvas,0,0);s.restore();s.filter='none';
 c.save();c.beginPath();c.rect(0,fy+3,W,H);c.clip();c.globalAlpha=.32;c.drawImage(small.canvas,0,0,W,H);c.restore();
 const f=c.createLinearGradient(0,fy,0,fy+260);f.addColorStop(0,'rgba(7,5,8,0)');f.addColorStop(1,'rgba(7,5,8,1)');c.fillStyle=f;c.fillRect(0,fy+3,W,H-fy);
 c.drawImage(world.canvas,0,0);
 u=ui;u.setTransform(1,0,0,1,0,0);u.clearRect(0,0,W,H);drawUI&&drawUI();c.drawImage(ui.canvas,0,0)}
// ---------- scenes
const S={};
function num(s,y,sz,col,t,hit,a=1){const p=hit?1+.14*Math.pow(1-P(t,hit,.35),3)*(t>=hit?1:0):1;txt(u,s,CX,y,sz,{c:col,s:p,a})}
S.intro=t=>{ // phones rain
 const h=wt('01','onze'),l2=LN['02'].s,full=wt('02','complètes'),jn=wt('02','jour');
 const z=mix(1.75,.98,eo(P(t,0,2.6)))-.05*P(t,2.6,8);
 stage(cur,t,{x:CX,z},[{x:CX,a:1}],()=>{
  const N=64;for(let i=0;i<N;i++){const side=i%2?1:-1,n=i>>1,row=n%3,col=Math.floor(n/3),tx=CX+side*(140+col*68+row*22),ty=FL-58-row*52;const st=-1.2+i*.095,k=P(t,st,.75);if(k<=0)continue;const q=k*k;const y=mix(-300,ty,q),r=(1-q)*(rnd(i)-.5)*3,bn=k>=1?Math.sin(P(t,st+.75,.25)*PI)*-9:0;phone(g,mix(tx+(rnd(i+9)-.5)*160,tx,q),y+bn,58,r,IC[(i*7)%4],1,[1,.6,.36][row])}
  floorGlow(CX,FL,260);man(CX,FL,1.18,{ph:1,hd:1,pc:'#8d8d99'});glow(g,CX,FL-140,190,'rgba(255,255,255,.35)',.5+.12*Math.sin(t*9)*rnd(Math.floor(t*12)))
 },()=>{label('DEVANT CET ÉCRAN',CX,400,1,34);
  const v=mix(1,11,io(P(t,.0,h-.0+.15)));num(Math.floor(v+.001)+(v<2?' AN':' ANS'),520,190,Y,t,h+.15);
  burst(u,CX,520,t,h+.15,Y,560);
  const k=eo(P(t,l2+.1,.5));if(k>0)label('SOIT '+fmt(4106*io(P(t,l2+.1,full-l2)))+' JOURS COMPLETS',CX,665,k,32);
  const jk=P(t,jn-.1,.4);pill('JOUR ET NUIT',CX,770,jk,32)})};
S.clock=t=>{const s=LN['03'].s,q=wt('03','quatre'),k=eo(P(t,s-.3,.6));
 stage(cur,t,{x:CX,z:.86},[{x:CX,a:.75}],()=>{floorGlow(CX,FL,220,.8);man(CX,FL,1,{ph:1,hd:1})},()=>{
  const R=250*mix(.8,1,k),cy=640,a=TAU*(4.5/24)*io(P(t,q-.1,1.15));u.save();u.translate(CX,cy);u.lineWidth=7;u.strokeStyle='#fff';u.fillStyle='rgba(6,5,8,.85)';u.beginPath();u.arc(0,0,R,0,TAU);u.fill();u.stroke();
  u.fillStyle=Y;u.globalAlpha=.95;u.beginPath();u.moveTo(0,0);u.arc(0,0,R-20,-PI/2,-PI/2+a);u.fill();u.globalAlpha=1;
  u.strokeStyle='#fff';for(let i=0;i<24;i++){const b=i*TAU/24;u.lineWidth=i%6?4:9;u.beginPath();u.moveTo(Math.cos(b)*(R-16),Math.sin(b)*(R-16));u.lineTo(Math.cos(b)*(R-(i%6?32:46)),Math.sin(b)*(R-(i%6?32:46)));u.stroke()}
  u.lineWidth=11;u.lineCap='round';u.beginPath();u.moveTo(0,0);u.lineTo(Math.cos(a-PI/2)*(R-60),Math.sin(a-PI/2)*(R-60));u.stroke();u.fillStyle='#fff';u.beginPath();u.arc(0,0,15,0,TAU);u.fill();u.restore();
  label('SI TU Y PASSES',CX,320,k,30);const m=Math.round(270*io(P(t,q-.1,1.15)));if(m>0)num(`${Math.floor(m/60)} H ${String(m%60).padStart(2,'0')}`,975,96,Y,t,q+1.05)})};
S.grid=t=>{const s=LN['04'].s,sj=wt('04','soixante'),v=wt('04','sur'),oz=wt('04','onze');const m=io(P(t,v-.15,.7));
 stage(cur,t,{x:CX,z:.62},[{x:CX,a:.6}],()=>{floorGlow(CX,FL,200,.7);man(CX,FL,1,{ph:1,hd:1})},()=>{
  if(m<1){u.save();u.globalAlpha=1-m;u.translate(CX,700);u.scale(1-.25*m,1-.25*m);u.translate(-CX,-700);
   const c=20,sz=30,g0=40,x0=CX-(c-1)*g0/2,n=68*io(P(t,sj,1.2));for(let i=0;i<365;i++){const x=x0+(i%c)*g0,y=440+Math.floor(i/c)*g0*.82,on=i<n,ap=P(t,s-.35+i*.0012,.2);u.globalAlpha=(1-m)*ap*(on?1:.26);u.fillStyle=on?Y:'#fff';const e=on?sz*.92:sz*.7;u.beginPath();u.roundRect(x-e/2,y-e/2,e,e*.86,5);u.fill()}
   u.globalAlpha=1-m;label('1 CASE = 1 JOUR DE TON ANNÉE',CX,225,1,26);num(Math.round(n)+' JOURS PAR AN',325,74,Y,t,sj+1.15);u.restore()}
  if(m>0){u.save();u.globalAlpha=m;const c=10,gp=74,x0=CX-(c-1)*gp/2,n=11.25*io(P(t,oz-.5,.75));label('1 CASE = 1 ANNÉE DE TA VIE (60 ANS)',CX,225,1,26);
   for(let i=0;i<60;i++){const x=x0+(i%c)*gp,y=480+Math.floor(i/c)*gp,f=cl(n-i),e=52,sc=1+.25*Math.sin(P(n-i,0,1)*PI);u.globalAlpha=m*.22;u.fillStyle='#fff';u.beginPath();u.roundRect(x-e/2,y-e/2,e,e,9);u.fill();if(f>0){u.globalAlpha=m;u.fillStyle=Y;const E=e*sc;u.save();u.beginPath();u.rect(x-E/2,y-E/2,E*f,E);u.clip();u.beginPath();u.roundRect(x-E/2,y-E/2,E,E,9);u.fill();u.restore()}}
   u.globalAlpha=m;num(Math.floor(n)+(n<2?' AN':' ANS'),340,120,Y,t,oz+.2);u.restore()}})};
S.feed=t=>{const s=LN['05'].s,s6=LN['06'].s,tr=wt('06','troisième'),e6=LN['06'].e;
 stage(cur,t,{x:CX,z:.8},[{x:CX,a:.9-.45*P(t,e6,.8)}],()=>{floorGlow(CX,FL,220,.8);man(CX,FL,1,{ph:1-P(t,s6-.1,.4),hd:1-io(P(t,s6-.1,.5))})},()=>{
  const x=CX,cw=400,ch=560,cy=690;const k=eo(P(t,s-.3,.6));u.save();u.translate(x,cy);u.scale(mix(.85,1,k),mix(.85,1,k));u.fillStyle='#08070a';u.strokeStyle='#fff';u.lineWidth=8;u.beginPath();u.roundRect(-cw/2,-ch/2,cw,ch,48);u.fill();u.stroke();u.clip();
  // swiping: position in videos
  const sp=P(t,s-.3,s6-s+.3);let pos=16*sp;pos=Math.floor(pos)+io(pos%1);const q=io(P(t,s6,tr-s6+.1));pos=mix(pos,-14,0);
  if(t<s6){for(const i of[Math.floor(pos),Math.floor(pos)+1]){const y=(i-pos)*ch;const v=40+rnd(i)*45|0;u.fillStyle=`rgb(${v},${v},${v+6})`;u.fillRect(-cw/2+4,y-ch/2+4,cw-8,ch-8);u.save();u.translate(0,y-10);icon(u,IC[i%4],150,'rgba(255,255,255,.9)');u.restore();u.fillStyle='rgba(255,255,255,.55)';u.fillRect(-cw/2+38,y+ch/2-90,230,14);u.fillStyle='rgba(255,255,255,.3)';u.fillRect(-cw/2+38,y+ch/2-62,150,12)}}
  else{const n=t<tr?Math.max(1,Math.min(3,1+Math.floor(3*q))):3;const st=t*30|0;for(let i=0;i<150;i++){const v=rnd(i+st*7)*70|0;u.fillStyle=`rgba(${v},${v},${v},.5)`;u.fillRect(-cw/2+rnd(i*3+st)*cw,-ch/2+rnd(i*5+st)*ch,60*rnd(i+st),4)}txt(u,'VIDÉO N° '+n,0,-ch/2+75,30,{w:700,ls:5,c:'#cfcfd4'});const b=P(t,tr,.3);txt(u,'?',0,20,280,{c:Y,a:b,s:1+.03*Math.sin(t*6)})}
  u.restore();
  if(t<s6){const n=Math.floor(pos)+1;label('VIDÉOS',CX,250,k,28);num(String(n),325,90,'#fff',t,0)}
  else{const d=P(t,e6+.1,1.6);if(d>0){for(let i=0;i<3;i++)if(d>i/3){txt(u,'•',CX+(i-1)*60,1040,80,{a:.9})}}}})};
S.sand=t=>{const s=LN['07'].s,e=LN['07'].e,k=eo(P(t,s-.3,.5)),d=P(t,wt('07','échangé'),e-wt('07','échangé'));
 stage(cur,t,{x:CX,z:.8},[{x:CX,a:.7}],()=>{floorGlow(CX,FL,200,.6);man(CX,FL,1,{b:mix(1,.55,d),hd:.6})},()=>{
  label('CE QU’IL T’EN RESTE',CX,250,k,30);num('0 SOUVENIR',345,100,'#fff',t,s+.1,k);
  u.save();u.translate(CX,740);const w=170,h=250;const half=(sgn)=>{u.beginPath();u.moveTo(-w,sgn*h);u.lineTo(w,sgn*h);u.bezierCurveTo(w,sgn*90,14,sgn*60,10,0);u.lineTo(-10,0);u.bezierCurveTo(-14,sgn*60,-w,sgn*90,-w,sgn*h)};
  u.save();half(-1);u.clip();u.fillStyle=Y;const y0=mix(-200,-6,Math.pow(d,1.3));u.beginPath();u.moveTo(-w,y0);u.quadraticCurveTo(0,y0+40*(1-d),w,y0);u.lineTo(w,0);u.lineTo(-w,0);u.fill();u.restore();
  // stream falls through the broken bottom and dissolves
  if(d<1)for(let i=0;i<110;i++){const p=(rnd(i)+t*1.1)%1,sp=Math.max(0,p-.45)*230;u.globalAlpha=(1-p)*(.95);u.fillStyle=Y;const y=p*420;u.fillRect((rnd(i+50)-.5)*(8+sp*1.5),y,5,8)}
  u.globalAlpha=1;u.strokeStyle='#fff';u.lineWidth=8;half(-1);u.stroke();u.beginPath();u.moveTo(-10,0);u.bezierCurveTo(-14,60,-w,90,-w,h-60);u.moveTo(10,0);u.bezierCurveTo(14,60,w,90,w,h-60);u.stroke();u.setLineDash([16,14]);u.globalAlpha=.45;u.beginPath();u.moveTo(-w,h);u.lineTo(w,h);u.stroke();u.setLineDash([]);u.globalAlpha=1;u.lineWidth=16;u.lineCap='round';u.beginPath();u.moveTo(-w-20,-h);u.lineTo(w+20,-h);u.stroke();u.restore()})};
S.life=t=>{const s=LN['08'].s,a=wt('09','parents')-.25,b=wt('09','amis')-.25,c=wt('09','projets')-.25,e=LN['09'].e;
 const xs=[CX,1300,2150,2950];let x=mix(xs[0],xs[1],io(P(t,a-.45,.8)));x=mix(x,xs[2],io(P(t,b-.45,.8)));x=mix(x,xs[3],io(P(t,c-.45,.8)));
 const lit=(i)=>1-P(Math.abs(x-xs[i]),120,480);const tt=t-s;
 stage(cur,t,{x,z:1.02},[{x:CX,a:.45},{x:xs[1],a:lit(1)},{x:xs[2],a:lit(2)*1.0,w:1.45},{x:xs[3],a:lit(3)}],()=>{
  // you, still ; crowd passes behind
  for(let i=0;i<9;i++){const px=-250+((i*185+tt*(150+20*(i%3)))%1500),al=cl((px+250)/200)*cl((1150-px)/200);man(px,FL-4,.72,{b:.42,a:al*.9,lean:.03*Math.sin(tt*9+i)})}
  man(CX,FL,1.15,{ph:1,hd:1});glow(g,CX,FL-140,170,'rgba(255,255,255,.4)',.5);
  const ag=P(t,a,1.3);man(xs[1]-95,FL,mix(1.08,.94,ag),{b:mix(1,.66,ag),cane:ag>.35?1:0,hd:ag*.9});man(xs[1]+115,FL,mix(1,.88,ag),{b:mix(1,.66,ag),bun:1,hd:ag*.9});
  const up=io(P(t,b,1.7));g.fillStyle='#0a090c';g.strokeStyle='#fff';g.lineWidth=5;for(let i=0;i<4;i++){const sx=xs[2]-300+i*150,h=70*(i+1);g.beginPath();g.rect(sx,FL-h,150,h);g.fill();g.stroke()}
  for(let i=0;i<3;i++){const p=cl(up*2.2+i*.8-.2,0,3),f=Math.floor(p),r=p-f;const st=Math.min(3,f+io(r));man(xs[2]-225+Math.min(p,3)*150,FL-70*(st+1)-Math.sin(r*PI)*16,.62,{b:.95})}
  // project box
  g.save();g.translate(xs[3],FL);const dust=P(t,c,1.2);g.globalAlpha=mix(1,.75,dust);g.save();g.translate(0,-215);icon(g,'rocket',210,'#fff');g.restore();g.fillStyle='#0a090c';g.strokeStyle='#fff';g.lineWidth=7;g.beginPath();g.rect(-150,-170,300,170);g.fill();g.stroke();g.beginPath();g.moveTo(-150,-170);g.lineTo(-200,-225);g.moveTo(150,-170);g.lineTo(200,-225);g.stroke();txt(g,'PLUS TARD',0,-82,36,{w:800,ls:4});g.lineWidth=2.5;g.globalAlpha=.7*dust;g.beginPath();for(let i=0;i<5;i++){const an=i*PI/8;g.moveTo(-150,-170);g.lineTo(-150+110*Math.cos(an),-170+110*Math.sin(an))}for(const r of[40,72,100]){for(let i=0;i<5;i++){const an=i*PI/8;g[i?'lineTo':'moveTo'](-150+r*Math.cos(an),-170+r*Math.sin(an))}}g.stroke();g.restore();
 },()=>{const L=(txt_,st,en)=>{const k=P(t,st,.35)*(1-P(t,en,.25));if(k>0)pill(txt_,CX,770,k,36)};label('PENDANT CE TEMPS',CX,400,eo(P(t,s,.5)),32);L('TOI',s+.5,a-.4);L('TES PARENTS',a,b-.35);L('TES AMIS',b,c-.35);L('TES PROJETS',c,99)})};
S.hour=t=>{const s=LN['10'].s,q=wt('10','seule'),q2=wt('10','seule',1),b=LN['11'].s,c=wt('11','trois'),on=io(P(t,s+.2,.8)),m=io(P(t,b-.2,.6));
 stage(cur,t,{x:CX,z:mix(1,.9,m)},[{x:CX,a:.5+.6*on,w:1+.25*m,c:`255,${mix(255,240,m)|0},${mix(255,170,m)|0}`}],()=>{floorGlow(CX,FL,280,.6+.4*on);man(CX,FL,1.12,{ph:1-P(t,s+.2,.4),hd:1-on});
  if(m>0)for(let i=0;i<70;i++){const st=b+i*.03,k=P(t,st,1);if(k>0&&k<1){const an=rnd(i)*TAU;g.fillStyle=Y;g.globalAlpha=Math.sin(k*PI);const R=700*(1-io(k));g.beginPath();g.arc(CX+Math.cos(an)*R,FL-110-Math.abs(Math.sin(an))*R,6,0,TAU);g.fill()}}g.globalAlpha=1;glow(g,CX,FL-110,330,'rgba(255,226,58,.5)',P(t,b+.3,1.8)*.8)
 },()=>{if(m<1){u.save();u.globalAlpha=1-m;u.translate(CX,620);const R=250;u.strokeStyle='rgba(255,255,255,.35)';u.lineWidth=46;u.beginPath();u.arc(0,0,R-23,0,TAU);u.stroke();const k=back(P(t,q-.45,.5)),a=TAU/24,o=26*k;if(k>0){u.save();u.rotate(a/2-PI/2);u.translate(o,0);u.strokeStyle=Y;u.lineWidth=60;u.beginPath();u.arc(0,0,R-20,-a/2*k,a/2*k);u.stroke();u.restore()}u.restore();u.save();u.globalAlpha=1-m;num('1 H',600,150,k>0?Y:'#fff',t,q2,eo(P(t,q-.45,.4)));label('PAR JOUR',CX,705,eo(P(t,q-.45,.4)),28);u.restore()}
  if(m>0){u.save();u.globalAlpha=m;label('REPRISES EN 1 AN',CX,470,1,34);const n=365*io(P(t,b,c-b+1.0));num('+ '+fmt(n)+' H',600,180,Y,t,c+1);burst(u,CX,600,t,c+1,Y,560);u.restore()}})};
S.doors=t=>{const s=LN['12'].s,w=[wt('12','sport')-.2,wt('12','langue')-.25,wt('12','projet')-.25],ic=['gym','chat','rocket'],lb=['LE SPORT','UNE LANGUE','TON PROJET'];
 stage(cur,t,{x:CX,z:.98-.03*P(t,s,5)},[{x:CX,a:.45}],()=>{for(let i=0;i<3;i++){const x=CX+(i-1)*325,k=eo(P(t,s-.3+i*.08,.6)),op=eo(P(t,w[i],.7)),dw=230,dh=430;g.save();g.globalAlpha=k;g.translate(x,FL+(1-k)*60);
   if(op>0){g.save();g.beginPath();g.rect(-dw/2,-dh,dw,dh);g.clip();const q=g.createLinearGradient(0,-dh,0,0);q.addColorStop(0,'#fff3a0');q.addColorStop(1,Y);g.fillStyle=q;g.globalAlpha=k*op;g.fillRect(-dw/2,-dh,dw,dh);g.restore();g.save();g.translate(6,-dh*.56);g.scale(back(op),back(op));icon(g,ic[i],122,'#0a090b');g.restore();glow(g,0,-dh/2,420,'rgba(255,226,58,.5)',op*.55);floorGlow(0,0,280,op,'rgba(255,226,58,.9)')}
   g.strokeStyle='#fff';g.lineWidth=7;g.strokeRect(-dw/2,-dh,dw,dh);
   // leaf swinging toward viewer
   const lw=dw*Math.cos(op*1.38),sk=46*Math.sin(op*1.38);g.fillStyle='#0b0a0d';g.beginPath();g.moveTo(-dw/2,-dh);g.lineTo(-dw/2+lw,-dh-sk);g.lineTo(-dw/2+lw,sk*.6);g.lineTo(-dw/2,0);g.closePath();g.fill();g.stroke();if(op<.85){g.save();g.globalAlpha*=1-op;g.translate(-dw/2+lw/2,-dh*.56);g.scale(lw/dw,1);icon(g,ic[i],110,'rgba(255,255,255,.55)');g.restore();g.fillStyle='#fff';g.beginPath();g.arc(-dw/2+lw*.86,-dh*.46,8,0,TAU);g.fill()}g.restore()}},
 ()=>{label('365 HEURES, C’EST…',CX,470,eo(P(t,s-.2,.5)),36);for(let i=0;i<3;i++)pill(lb[i],CX+(i-1)*325*.97,775,P(t,w[i]+.1,.35),25)})};
S.two=t=>{const s=LN['13'].s,q=LN['14'].s,e=LN['14'].e,r=io(P(t,q-.1,1.3));
 stage(cur,t,{x:CX,z:.95},[{x:CX,a:1-r},{x:265,a:r*.4,w:.85},{x:800,a:r*1.15,w:.95,c:'255,243,190'}],()=>{
  const st=4;for(let i=0;i<st;i++){const h=78*(i+1)*r;if(h<2)continue;g.fillStyle='#0a090c';g.strokeStyle='#fff';g.lineWidth=5;g.globalAlpha=r;g.beginPath();g.rect(590+i*105,FL-h,i==3?170:105,h);g.fill();g.stroke()}g.globalAlpha=1;
  const xr=mix(CX,985,r),hy=78*4*r;const X=mix(CX,830,0);floorGlow(mix(CX,265,r),FL,190,.8-.4*r);
  man(mix(CX,265,r),FL,1.05,{b:mix(1,.6,r),ph:r,hd:r});
  const p=r*4.0,px=mix(CX,985,r);man(px,FL-Math.min(hy,78*4*r),1.05*mix(1,.86,r),{});glow(g,px,FL-hy-110,320,'rgba(255,226,58,.55)',r*.8)},
 ()=>{label('DANS',CX,365,eo(P(t,s-.1,.5)),32);num('1 AN',470,150,Y,t,wt('13','plus'),eo(P(t,s-.1,.5)));
  pill('LE MÊME',265,925,P(t,q+1.1,.4),28);pill('UN AUTRE TOI',800,640,P(t,q+1.4,.4),28)})};
S.end=t=>{const s=LN['15'].s,sv=wt('15','suivante')-.2,f=LN['16'].s,ch=wt('16','choisis'),e=LN['16'].e;
 const nx=eo(P(t,sv,.7)),aw=io(P(t,f+.1,.8)),off=P(t,e+2.0,.12);
 stage(cur,t,{x:CX,z:mix(1,1.18,io(P(t,f,e+1-f)))},[{x:CX,a:1.05*(1-off)}],()=>{floorGlow(CX,FL,280,1);man(CX,FL,1.15,{ph:1-aw,hd:1-aw});glow(g,CX,FL-130,300,'rgba(255,226,58,.45)',aw*.8)},
 ()=>{const a=1-P(t,f-.1,.35);if(a>0){u.globalAlpha=a;label('FIN DE LA VIDÉO DANS',CX,400,eo(P(t,s,.4)),32);const T0=wt('15','trois');const n=t<T0+.9?3:t<T0+1.8?2:1;num(String(n),560,260,Y,t,n==3?T0:n==2?T0+.9:T0+1.8,eo(P(t,s,.4)));u.globalAlpha=1}
  // next video sliding in from the bottom, then rejected
  const y=mix(H+40,1500,nx)+aw*560+Math.sin(t*4)*8*nx;if(y<H){u.save();u.translate(CX,y);u.fillStyle='#17151a';u.strokeStyle='#fff';u.lineWidth=6;u.beginPath();u.roundRect(-420,0,840,700,50);u.fill();u.stroke();u.fillStyle='#fff';u.beginPath();u.roundRect(-50,24,100,9,5);u.fill();u.save();u.translate(-290,120);icon(u,'play',90,'#fff');u.restore();txt(u,'VIDÉO SUIVANTE',-205,100,38,{al:'left',w:800,ls:3});txt(u,'encore une…',-205,150,32,{al:'left',w:500,c:'#b5b5bd'});u.restore()}
  const k=P(t,wt('16','c\'est')-.05,.35),k2=P(t,ch-.05,.3);if(k>0)txt(u,'À TOI',CX,480,150,{a:cl(k*2),s:mix(1.25,1,eo(k))});if(k2>0)txt(u,'DE CHOISIR.',CX,608,108,{c:Y,a:cl(k2*2),s:mix(1.25,1,eo(k2))});burst(u,CX,560,t,ch,Y,650)});
 if(off>0){cur.fillStyle=`rgba(0,0,0,${off})`;cur.fillRect(0,0,W,H)}};
// ---------- compose
const A=mk(W,H),B=mk(W,H);let cur;let CUTS;
function setup(tl){TL=tl;for(const l of tl.lines)LN[l.id]=l;const at=i=>LN[i].s-.3;CUTS=[['intro',0],['clock',at('03')],['grid',at('04')],['feed',at('05')],['sand',at('07')],['life',at('08')],['hour',at('10')],['doors',at('12')],['two',at('13')],['end',at('15')]];
 CH=[];for(const l of tl.lines){let c=[],n=0;const fl=()=>{if(c.length)CH.push({s:c[0][1],w:c});c=[];n=0};for(const w of l.w){if(n+w[0].length>19)fl();c.push(w);n+=w[0].length+1;if(/[.,?!]$/.test(w[0])&&n>5)fl()}fl();}
 CH.forEach((c,i)=>{const l=tl.lines.find(l=>c.s>=l.s-.001&&c.s<=l.e);c.e=Math.min(CH[i+1]?.s??99,l.e+.35)})}
let CH;const KEY=/^(onze|ans|soixante-huit|jours|pire|rien|vide|sans|toi|seule|heure|trois|cent|soixante-cinq|heures|troisième|choisis|quatre|demie|années|complètes|souviendras)\W*$/i;
function caps(c,t){const h=CH.find(h=>t>=h.s-.04&&t<h.e);if(!h||(t>=LN['16'].s))return;const y=1455,sz=62;c.save();c.font=`800 ${sz}px M`;c.textBaseline='middle';c.textAlign='left';const sp=18,ws=h.w.map(w=>c.measureText(w[0]).width),tot=ws.reduce((a,b)=>a+b,0)+sp*(ws.length-1);const f=Math.min(1,900/tot);c.translate(CX,y);c.scale(f,f);let x=-tot/2;h.w.forEach((w,i)=>{const k=P(t,w[1]-.05,.12);c.globalAlpha=mix(.22,1,k);c.fillStyle=k>0&&KEY.test(w[0])?Y:'#fff';c.shadowColor='#000';c.shadowBlur=18;c.fillText(w[0],x,(1-k)*6);x+=ws[i]+sp});c.restore()}
function frame(t){let i=CUTS.findLastIndex(c=>t>=c[1]);const D=.42;cur=A;S[CUTS[i][0]](t);const k=i?P(t,CUTS[i][1],D):1;
 out.globalAlpha=1;out.filter='none';out.globalCompositeOperation='source-over';
 if(k<1){cur=B;S[CUTS[i-1][0]](t);const b=Math.sin(k*PI)*16;out.save();out.filter=`blur(${b.toFixed(1)}px)`;const z=(c,s,a)=>{out.globalAlpha=a;out.setTransform(s,0,0,s,CX*(1-s),900*(1-s));out.drawImage(c.canvas,0,0)};z(B,1+.1*k,1);z(A,.92+.08*eo(k),io(k));out.restore()}
 else out.drawImage(A.canvas,0,0);
 // bloom
 sm.globalCompositeOperation='copy';sm.filter='blur(7px) contrast(1.25)';sm.drawImage(out.canvas,0,0,270,480);out.save();out.globalCompositeOperation='lighter';out.globalAlpha=.42;out.imageSmoothingQuality='high';out.drawImage(sm.canvas,0,0,W,H);out.restore();
 const v=out.createRadialGradient(CX,900,600,CX,900,1250);v.addColorStop(0,'rgba(0,0,0,0)');v.addColorStop(1,'rgba(0,0,0,.6)');out.fillStyle=v;out.fillRect(0,0,W,H);
 const last=LN['16'].e+2.0;if(t<last)caps(out,t)}
