const quad=(a,c,b,n=12)=>[...Array(n+1)].map((_,i)=>{const t=i/n,u=1-t;return[u*u*a[0]+2*u*t*c[0]+t*t*b[0],u*u*a[1]+2*u*t*c[1]+t*t*b[1]]});
// pointed arch over cx, springing at y, half width w, height h
const pointed=(cx,y,w,h)=>{const l=quad([cx-w,y],[cx-w*1.02,y-h*.62],[cx,y-h]);return[...l,...l.slice(0,-1).reverse().map(p=>[2*cx-p[0],p[1]])]};
function room(S){
 const{lay,paper,r,line,poly,wd,night,INK,RED,X,q,X0,Y0}=S,Z=night?.62:1; // Z: the far wall is quieter at night
 const cols=[];for(let k=-5;k<=5;k++)if(k)cols.push(800+Math.sign(k)*(15+230*Math.abs(k)));
 /* openings of the arches: dusk behind them */
 lay(s=>{for(const c of cols){const p=[...pointed(c,338,68,96),[c+68,636],[c+68,640],[c+68,640],[c-68,640],[c-68,640],[c-68,636]];s.wash([p],{tone:night?.1:.17,rim:.12,r:10,mottle:.75,s:c});
  for(let i=0;i<30;i++){const x=c-64+i*4.4+r()*2,t=338-88*(1-Math.pow(Math.abs(x-c)/68,1.5))+r()*14;s.pen(line(x,t,x+(r()-.5)*2,t+70+r()*170,1.1,.4),{tone:.5*Z,rough:.8,s:i+c})}
  // a second, smaller arcade further back
  s.brush(wd(pointed(c,430,30,44),3),{tone:.5*Z,wet:1,dry:.5,s:c+3});for(const d of[-30,30])s.brush(line(c+d,430,c+d,638,4,3),{tone:.45*Z,wet:1,dry:.6,s:c+d})}});
 /* the red and white stones of the arches are ink and paper here */
 for(const c of cols){paper(x=>{poly([...pointed(c,338,86,120),...pointed(c,338,66,92).reverse()])(x)});
  lay(s=>{const a=pointed(c,338,86,120),b=pointed(c,338,66,92);for(let i=0;i<a.length-1;i+=2){if(i===12)continue;const j=i+1;s.wash([[a[i],a[i],a[j],a[j],b[j],b[j],b[i],b[i]]],{tone:.8*Z,rim:.2,r:1,mottle:.35,s:i+c})}
   s.brush(wd(a,3.4),{tone:.95*Z,wet:1.15,dry:.35,s:c});s.brush(wd(b,2.6),{tone:.9*Z,wet:1.1,dry:.4,s:c+1})})}
 /* columns */
 const posts=[...new Set(cols.flatMap(c=>[c-115,c+115]))].filter(x=>Math.abs(x-800)>120);
 lay(s=>{for(const x of posts){s.brush(line(x,352,x,636,21,23),{tone:.94*Z,wet:1.02,dry:.35,bristle:.9,rough:.75,s:x,light:.9,at:-.3});
  s.brush([[x-20,344,9],[x,345,11],[x+20,344,9]],{tone:Z,wet:1.2,dry:.2,s:x});s.brush([[x-15,355,5],[x+15,355,5]],{tone:Z,wet:1.1,dry:.3,s:x+1});s.brush([[x-18,634,9],[x+18,634,9]],{tone:Z,wet:1.2,dry:.2,s:x+2});
  // fields between the arches
  s.pen([[x-22,332,1.4],[x,276,1.6],[x+22,332,1.4]],{tone:.8*Z});s.pen([[x-12,322,1],[x,290,1],[x+12,322,1]],{tone:.7*Z})}});
 /* frieze */
 lay(s=>{for(const y of[196,152])s.brush([[-420,y,3.6],[300,y-1,4],[1100,y+1,3.8],[2020,y,3.4]],{tone:.85*Z,wet:1.1,dry:.5,bristle:.7,s:y});
  for(let x=-400;x<2000;x+=22){s.pen([[x,193,1.4],[x+11,174,1.6],[x+22,193,1.4]],{tone:.75*Z,s:x});s.pen([[x,155,1.4],[x+11,174,1.6],[x+22,155,1.4]],{tone:.75*Z,s:x+1});s.pen([[x+6,174,2.6],[x+16,174,2.6]],{tone:.7*Z,s:x+2})}});
 /* the niche: a frame of pattern, a dark hollow with ribs, never a slit of light */
 paper(poly([[684,640],[684,214],[916,214],[916,640]]));
 lay(s=>{const o=pointed(800,372,92,140),i=pointed(800,378,74,116);
  s.wash([[...i,[874,636],[874,640],[874,640],[726,640],[726,640],[726,636]]],{tone:night?.2:.74,rim:.25,r:12,mottle:.5,s:5});
  s.brush([[690,640,8],[689,420,9],[690,220,8]],{tone:.95,wet:1.15,dry:.35,s:1,bristle:.7});s.brush([[910,640,8],[911,430,9],[910,220,8]],{tone:.95,wet:1.15,dry:.35,s:2,bristle:.7});s.brush([[686,218,9],[800,216,9],[914,218,9]],{tone:.95,wet:1.15,dry:.3,s:3});
  s.brush(wd(o,6),{tone:1,wet:1.15,dry:.3,s:4});s.brush(wd(i,3),{tone:.9,wet:1.1,dry:.4,s:6});for(const x of[708,892])s.brush(line(x,374,x,638,7),{tone:1,wet:1.15,dry:.3,s:x});
  for(let k=1;k<o.length-1;k++){const a=o[k],b=i[k];s.pen(line(a[0],a[1],b[0],b[1],2.2),{tone:.9,s:k})}
  // corner fields: small leaves
  for(const m of[-1,1])for(let k=0;k<9;k++){const a=.25+k*.15,R=30+(k%3)*13,x=800+m*(100-R*Math.cos(a)),y=226+R*Math.sin(a);if(y<262+ (100-Math.abs(x-800))*-.2)s.brush([[x,y,1],[x+m*3,y+4,4.5],[x+m*7,y+9,.8]],{tone:.9,wet:1.1,dry:.3,s:k+m*9})}},INK);
 // ribs of the hollow, scratched out of the dark (drawn at night)
 const ribs=s=>{for(let k=0;k<5;k++)s.pen(wd(pointed(800,404+k*20,60-k*11,84-k*15),1.8),{tone:night?.75:.95,s:k});
  for(let x=742;x<=858;x+=11.6)s.pen(line(x,470,x,626,1.2),{tone:night?.4:.55,s:x,rough:.7});for(const y of[462,470])s.pen([[738,y,1.6],[862,y,1.6]],{tone:night?.75:.95});
  for(let x=744;x<856;x+=14){s.pen([[x,486,1.2],[x+7,476,1.2],[x+14,486,1.2]],{tone:night?.6:.9,s:x});s.pen([[x,486,1.2],[x+7,496,1.2],[x+14,486,1.2]],{tone:night?.6:.9,s:x})}};
 lay(ribs,night?INK:[245,244,242]);
 /* lamps of glass on long chains */
 lay(s=>{for(const[x,y,k]of[[372,300,1],[568,262,.9],[1132,262,.9],[1330,300,1],[1560,280,1],[60,290,1]]){for(const d of[-5,5])s.pen([[x,120,.9],[x+d*.3,y-50,1],[x+d*1.8,y-16,1]],{tone:.8,s:x+d});
   s.wash([[[x-9*k,y-16],[x+9*k,y-16],[x+5*k,y-4],[x+15*k,y+10],[x+9*k,y+24],[x-9*k,y+24],[x-15*k,y+10],[x-5*k,y-4]]],{tone:night?.5:.3,rim:.6,r:2,s:x});
   s.brush([[x-10*k,y-16,2.4],[x+10*k,y-16,2.4]],{s:x,wet:1.2,dry:.3});s.brush([[x-14*k,y+10,2],[x+14*k,y+10,2]],{s:x+1,wet:1.2,dry:.3});s.brush([[x-5*k,y+27,3],[x+5*k,y+27,3]],{s:x+2,wet:1.2,dry:.3});
   for(let i=-2;i<3;i++)s.pen(line(x+i*4.4*k,y+1,x+i*5*k,y+20,1.2),{tone:.8,s:i+x})}});
 if(night){X.setTransform(q,0,0,q,-X0*q,-Y0*q);for(const[x,y]of[[372,304],[568,266],[1132,266],[1330,304],[1560,284],[60,294]]){const g=X.createRadialGradient(x,y,2,x,y,92);g.addColorStop(0,'rgba(235,226,205,.30)');g.addColorStop(.35,'rgba(235,226,205,.09)');g.addColorStop(1,'rgba(235,226,205,0)');X.fillStyle=g;X.fillRect(x-95,y-95,190,190)}}
 /* carpet: rows of woven niches in red, in perspective */
 const VX=800,rows=[644,662,686,720,768,836,930,1050,1200];
 paper(poly([[-420,642],[2020,642],[2020,1200],[-420,1200]]));
 const at=(x,y)=>VX+(x-VX)*(y-470)/(770-470);
 lay(s=>{for(let i=0;i<rows.length-1;i++){const a=rows[i],b=rows[i+1],h=b-a;for(let n=-16;n<=16;n++){const x0=VX+n*92-43,x1=x0+86,A=a+h*.1,B=b-h*.08;if(at(x1,B)<X0-60||at(x0,B)>X0+S.W+60)continue;
   s.wash([[[at(x0,A),A],[at(x0,A),A],[at(x1,A),A],[at(x1,A),A],[at(x1,B),B],[at(x1,B),B],[at(x0,B),B],[at(x0,B),B]]],{tone:night?.6:.84,rim:.25,r:2,mottle:.4,s:n*3+i})}}},RED);
 lay(s=>{for(let i=0;i<rows.length-1;i++){const a=rows[i],b=rows[i+1],h=b-a,T=Math.min(1,.45+i*.12)*(night?.8:1);s.brush([[-420,a,1+i*.8],[800,a+.6,1.2+i*.9],[2020,a,1+i*.8]],{tone:.95*T,wet:1.15,dry:.4,bristle:.7,s:i});
   for(let n=-16;n<=16;n++){const c=VX+n*92,P=(x,v)=>[at(c+x,a+h*v),a+h*v,.6+i*.34],g=at(c,b);if(g<X0-90||g>X0+S.W+90)continue;
    for(const[w,t,b]of i>1?[[28,.16,.5],[19,.32,.56]]:[[28,.18,.5]]){s.pen([P(-w,.9),P(-w,b)],{tone:T,s:n+i});s.pen([P(-w,b),P(-w*.45,(t+b)/2-.02),P(0,t)],{tone:T,s:n+i+1});s.pen([P(0,t),P(w*.45,(t+b)/2-.02),P(w,b)],{tone:T,s:n+i+2});s.pen([P(w,b),P(w,.9)],{tone:T,s:n+i+3})}if(i>1)s.wash([[P(-7,.66),P(0,.52),P(7,.66),P(0,.8)]],{tone:T,rim:.1,r:1,s:n});
    if(i>1)for(let k=-5;k<5;k++)s.pen([P(k*8+1,.97),P(k*8+4,.93),P(k*8+7,.97)],{tone:T,s:k})}}},night?[13,11,11]:INK);
}
function pulpit(S){const{lay,paper,line,poly,wd,night,INK,r}=S,Z=night?.9:1;
 const side=[[872,646],[872,632],[1006,474],[1006,646]];
 paper(poly(side));paper(poly([[866,646],[866,522],[912,522],[912,646]]));paper(poly([[1000,646],[1000,470],[1078,470],[1078,646]]));
 lay(s=>{ // body: dark wood, pattern cut out of it
  if(!night){s.wash([side.flatMap(p=>[p,p])],{tone:.9,rim:.15,r:3,mottle:.25,s:3});s.wash([[[1002,646],[1002,646],[1002,472],[1002,472],[1076,472],[1076,472],[1076,646],[1076,646]]],{tone:.93,rim:.1,r:3,mottle:.25,s:4})}
  s.brush([[866,640,9],[936,556,10],[1006,468,9]],{tone:Z,wet:1.2,dry:.25,s:5});s.brush([[866,612,4],[936,529,4],[1004,444,4]],{tone:Z,wet:1.15,dry:.35,s:6});
  for(let i=0;i<=9;i++){const x=874+i*14.4,y=632-i*17.6;s.pen(line(x,y,x,y-26,2.4),{tone:Z,s:i})}
  for(const x of[868,910])s.brush(line(x,646,x,520,7),{tone:Z,wet:1.2,dry:.25,s:x});s.brush(wd(pointed(889,540,20,28),4),{tone:Z,wet:1.2,dry:.3,s:9});s.brush([[862,518,8],[916,518,8]],{tone:Z,wet:1.2,dry:.2,s:8});
  for(const[x,y]of[[868,508],[910,508]])s.brush([[x-5,y,5],[x+1,y-2,8],[x+5,y,4]],{tone:Z,wet:1.3,dry:.2,s:x});
  for(const x of[1003,1075])s.brush(line(x,646,x,470,8),{tone:Z,wet:1.2,dry:.25,s:x});s.brush([[996,470,9],[1082,470,9]],{tone:Z,wet:1.25,dry:.2,s:12});s.brush([[868,646,7],[970,647,7],[1080,646,7]],{tone:Z,wet:1.2,dry:.3,s:13})});
 const cutc=night?INK:[245,244,242];
 lay(s=>{const inside=(x,y)=>x<1000&&x>880&&y<638&&y>646-(x-872)*1.18+14;
  for(let x=886;x<1002;x+=17)for(let y=480;y<640;y+=17){const o=(Math.round((y-480)/17)%2)*8.5;const a=x+o,b=y;if(!inside(a-6,b)||!inside(a+6,b+6))continue;s.pen([[a,b-8,1.3],[a+8,b,1.3]],{tone:.8});s.pen([[a+8,b,1.3],[a,b+8,1.3]],{tone:.8});s.pen([[a,b+8,1.3],[a-8,b,1.3]],{tone:.8});s.pen([[a-8,b,1.3],[a,b-8,1.3]],{tone:.8})}
  s.brush(wd(pointed(1039,560,24,34),2.6),{tone:.9,wet:1.1,dry:.4});for(const d of[-24,24])s.brush(line(1039+d,560,1039+d,636,2.6),{tone:.9,wet:1.1,dry:.4});
  for(let k=0;k<3;k++)s.pen(wd(pointed(1039,570+k*7,17-k*5,24-k*6),1.3),{tone:.8,s:k});for(const y of[490,498])s.pen([[1008,y,1.4],[1071,y,1.4]],{tone:.85});for(let x=1010;x<1068;x+=10)s.pen([[x,512,1.2],[x+5,504,1.2],[x+10,512,1.2]],{tone:.8})},cutc);
}
// A person from behind, sitting. Units: y=0 is the floor.
function person(S,x,y,k,kind,child,seed,turn=0){const{lay,paper,poly,night,INK,RED,wd}=S;const w=child?30:44,h=child?50:66,hr=child?11.5:15.5,P=(a,b,c)=>[x+a*k,y+b*k,c===undefined?undefined:c*k];
 const body=[[-w*1.04,2],[-w*1.02,-h*.42],[-w*.86,-h*.74],[-w*.42,-h*.87],[-hr*.5,-h*.98],[hr*.5,-h*.98],[w*.42,-h*.87],[w*.86,-h*.74],[w*1.02,-h*.42],[w*1.04,2]].map(p=>P(...p)),hy=-h-hr*.72;
 paper(c=>{poly(body)(c);const e=P(turn*3,hy);c.moveTo(e[0]+hr*k,e[1]);c.ellipse(e[0],e[1],hr*.95*k,hr*1.06*k,0,0,7)});
 const tone=night?1:.96,light=seed%3===0; // every third wears a light robe
 const smooth=p=>{const o=[];p.forEach((a,i)=>{const b=p[(i+1)%p.length];o.push(a,[(a[0]+b[0])/2,(a[1]+b[1])/2])});return o};
 const sh=(a,b,rr,rs)=>[...Array(18)].map((_,i)=>{const t=i/18*6.283;return P(turn*3+a+Math.cos(t)*rr,hy+b+Math.sin(t)*rs)});
 if(!night){lay(s=>{s.wash([smooth(body)],{tone:light?.16:1,rim:light?.5:.1,r:2.5,mottle:light?.7:.12,s:seed});
   if(light){for(let i=-3;i<=3;i++)s.brush([P(i*w*.24,-h*.7+Math.abs(i)*4,1.2),P(i*w*.28+2,-h*.3,2.4),P(i*w*.3,-2,1)],{tone:.75,wet:1,dry:.7,s:i+seed});s.brush([P(-w*1.02,1,2),P(-w,-h*.42,3),P(-w*.84,-h*.73,3),P(-w*.4,-h*.86,2.4)],{s:seed,wet:1.1,dry:.4});s.brush([P(w*1.02,1,2),P(w,-h*.42,3),P(w*.84,-h*.73,3),P(w*.4,-h*.86,2.4)],{s:seed+1,wet:1.1,dry:.4})}
   s.wash([sh(0,0,hr*.9,hr*1.04)],{tone:1,rim:.1,r:2,mottle:.1,s:seed});s.brush([P(-hr*.35,-h*.95,hr*.7),P(hr*.35,-h*.95,hr*.7)],{tone:light?.9:1,wet:1.3,dry:.1,s:seed})});
  if(!light)lay(s=>{for(const[a,b]of[[-.55,.2],[.1,-.05],[.6,.15]])s.brush([P(w*a,-h*.72,1.2),P(w*(a+b*.3),-h*.35,2.6),P(w*(a+b*.5),-3,1)],{tone:.5,wet:.9,dry:.8,rough:.8,s:seed+a*9})},[245,244,242])}
 // light from the lamps: a dry rim on head and shoulders
 else lay(s=>{s.brush([P(-w*1.0,-h*.38,1.4),P(-w*.86,-h*.72,3),P(-w*.4,-h*.86,2.6),P(-hr*.5,-h*.95,1.4)],{tone:.85,wet:1.05,dry:.45,rough:.7,s:seed});s.brush([P(w*1.0,-h*.3,1),P(w*.87,-h*.72,2.4),P(w*.42,-h*.86,2.2),P(hr*.5,-h*.95,1.2)],{tone:.7,wet:1,dry:.55,rough:.75,s:seed+1});
   for(let i=-2;i<=2;i++)s.brush([P(i*w*.3,-h*.68+Math.abs(i)*5,1),P(i*w*.34+2,-h*.3,2),P(i*w*.36,-3,.8)],{tone:light?.5:.26,wet:.9,dry:.8,rough:.8,s:i+seed});
   s.brush([P(turn*3-hr*.86,hy+hr*.2,1.4),P(turn*3-hr*.7,hy-hr*.66,2.6),P(turn*3,hy-hr*1.02,3),P(turn*3+hr*.7,hy-hr*.66,2.2),P(turn*3+hr*.88,hy+hr*.1,1)],{tone:.9,wet:1.05,dry:.45,rough:.7,s:seed+2})});
 const capc=night?INK:[245,244,242];
 if(kind==='kufi'){paper(poly([...Array(13)].map((_,i)=>{const t=Math.PI+i/12*Math.PI;return P(turn*3+Math.cos(t)*hr*1.0,hy-hr*.12+Math.sin(t)*hr*1.0)})));
  lay(s=>{const dome=[...Array(13)].map((_,i)=>{const t=Math.PI+i/12*Math.PI;return P(turn*3+Math.cos(t)*hr*1.0,hy-hr*.12+Math.sin(t)*hr*1.0,1.7)});s.brush(dome,{wet:1.15,dry:.3,s:seed});for(const v of[.02,.28])s.brush([P(turn*3-hr*(1-v*.3),hy-hr*(.12+v),1.5),P(turn*3,hy-hr*(.05+v),1.7),P(turn*3+hr*(1-v*.3),hy-hr*(.12+v),1.5)],{wet:1.1,dry:.35,s:seed+v});for(let i=-3;i<=3;i++)s.pen([P(turn*3+i*hr*.27,hy-hr*.33,1),P(turn*3+i*hr*.2,hy-hr*(.95-Math.abs(i)*.08),.9)],{tone:.8,s:i})})}
 if(kind==='ghutra'){const g=[[-hr*1.05,-hr*.25],[-hr*.7,-hr*1.0],[0,-hr*1.2],[hr*.7,-hr*1.0],[hr*1.05,-hr*.25],[hr*1.5,hr*1.5],[hr*.7,hr*1.25],[0,hr*1.8],[-hr*.7,hr*1.25],[-hr*1.5,hr*1.5]].map(p=>P(turn*3+p[0],hy+p[1]));paper(poly(g));
  lay(s=>{s.wash([smooth(g)],{tone:night?.1:.12,rim:.5,r:2,mottle:.6,s:seed});s.brush([...g,g[0]].map(p=>[p[0],p[1],1.9*k]),{wet:1.1,dry:.35,s:seed});for(const a of[-.55,-.15,.25,.6])s.brush([P(turn*3+hr*a,hy-hr*.3,1),P(turn*3+hr*a*1.3,hy+hr*.5,1.8),P(turn*3+hr*a*1.5,hy+hr*1.2,.8)],{tone:.7,wet:1,dry:.6,s:a*9+seed});
   for(const d of[0,3.4])s.brush([P(turn*3-hr*1.0,hy-hr*.42+d,2.3),P(turn*3,hy-hr*.3+d,2.7),P(turn*3+hr*1.0,hy-hr*.42+d,2.3)],{wet:1.3,dry:.1,s:seed+d})})}
 if(kind==='turban'){const g=[...Array(16)].map((_,i)=>{const t=i/16*6.283;return P(turn*3+Math.cos(t)*hr*1.28,hy-hr*.42+Math.sin(t)*hr*.78)});paper(poly(g));lay(s=>{s.brush([...g,g[0],g[1]].map(p=>[p[0],p[1],2*k]),{wet:1.15,dry:.3,s:seed});for(let i=-2;i<=2;i++)s.brush([P(turn*3-hr*1.2,hy-hr*(.3-i*.1),1.2),P(turn*3,hy-hr*(.5-i*.26),2.4),P(turn*3+hr*1.2,hy-hr*(.5-i*.1),1.2)],{tone:.9,wet:1.05,dry:.5,s:i+seed})})}
 if(kind==='hijab'){const g=[[-hr*1.0,-hr*.1],[-hr*.75,-hr*.95],[0,-hr*1.18],[hr*.75,-hr*.95],[hr*1.0,-hr*.1],[hr*1.1,hr*.9],[hr*1.9,hr*1.9],[0,hr*2.7],[-hr*1.9,hr*1.9],[-hr*1.1,hr*.9]].map(p=>P(p[0],hy+p[1]));paper(poly(g));lay(s=>{s.wash([smooth(g)],{tone:night?.15:.55,rim:.4,r:2,mottle:.6,s:seed});s.brush([...g,g[0]].map(p=>[p[0],p[1],1.6*k]),{wet:1.1,dry:.4,s:seed})})}
}
function people(S){let sd=7;const rnd=()=>(sd=(sd*16807)%2147483647)/2147483647,K=['kufi','ghutra','none','turban','kufi','none','ghutra','kufi'];let id=0;
 [[706,.78,13],[796,1,11],[906,1.32,8],[1046,1.75,6]].forEach(([y,k,n],row)=>{const st=1600/n;for(let i=-4;i<=n+4;i++){const x=i*st+(row%2?st/2:0)+(rnd()-.5)*24,kk=k*(.94+rnd()*.12),kind=K[Math.floor(rnd()*8)],child=row>0&&rnd()<.12,turn=rnd()<.25?(rnd()<.5?-1:1):0;id++;if(row===0&&x>846&&x<1094)continue;if(x<S.X0-80||x>S.X0+S.W+80)continue;person(S,x,y,kk,kind,child,id*5+3,turn)}})}
