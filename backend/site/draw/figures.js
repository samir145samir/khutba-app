// The imam on the pulpit. Units: feet at (0,0), about 150 high. body, arm and head are pictures of their own.
const smooth=p=>{const o=[];p.forEach((a,i)=>{const b=p[(i+1)%p.length];o.push(a,[(a[0]+b[0])/2,(a[1]+b[1])/2])});return o};
const rim=(s,p,w,o={})=>s.brush(p.map((c,i)=>[c[0],c[1],w*(i===0||i===p.length-1?.5:1)]),{wet:1.15,dry:.35,...o});
function imamBody(S){const{lay,paper,poly,night,INK}=S,T=night?1:1;
 const robe=[[-36,0],[-34,-40],[-31,-76],[-27,-98],[-12,-110],[12,-110],[27,-98],[31,-76],[34,-40],[38,0]];
 paper(poly(smooth(robe)));
 lay(s=>{ // white robe with folds
  s.wash([smooth([[-16,0],[-14,-60],[-8,-108],[8,-108],[13,-60],[17,0]])],{tone:.1,rim:.35,r:2,mottle:.7,s:3});
  for(const[a,b]of[[-7,-9],[0,1],[7,10]])s.brush([[a*.5,-98,.8],[a,-50,1.8],[b,-3,.7]],{tone:.75,wet:1,dry:.6,s:a+9});
  // the cloak over it
  for(const m of[-1,1]){const p=[[m*6,-111],[m*15,-110],[m*27,-98],[m*32,-76],[m*35,-40],[m*38,1],[m*18,1],[m*14,-50],[m*9,-90]];
   if(night){s.brush([...p,p[0]].map(c=>[c[0],c[1],2.1]),{wet:1.15,dry:.35,s:m+4});for(let k=0;k<3;k++)s.brush([[m*(17+k*4),-96,.8],[m*(20+k*5),-50,2],[m*(22+k*5.5),-4,.8]],{tone:.5,wet:.95,dry:.7,rough:.8,s:k+m*5})}
   else s.wash([smooth(p)],{tone:1,rim:.1,r:2,mottle:.12,s:m+4})}
  s.brush([[35,-88,1.6],[39,-40,2.2],[43,0,2.6]],{wet:1.3,dry:.1,s:8});s.brush([[31,-90,2.6],[39,-91,2.6]],{wet:1.3,dry:.1,s:9}); // the staff
 });
 if(!night)lay(s=>{for(const m of[-1,1]){s.brush([[m*9,-106,1.2],[m*15,-52,1.3],[m*19,0,1.2]],{tone:.85,wet:1.1,dry:.4,s:m});for(let k=0;k<2;k++)s.brush([[m*(21+k*5),-92,.7],[m*(25+k*4.5),-48,1.5],[m*(27+k*5),-4,.6]],{tone:.5,wet:.9,dry:.8,rough:.8,s:k+m*5})}},[245,244,242]);
}
function imamArm(S){const{lay,paper,poly,night}=S; // shoulder at (0,0), hand up to the left
 const sl=[[6,-4],[-6,10],[-22,2],[-34,-16],[-26,-24],[-14,-12],[0,-16]];paper(poly(smooth(sl)));
 lay(s=>{if(night){s.brush([...sl,sl[0]].map(c=>[c[0],c[1],2]),{wet:1.15,dry:.3,s:3});for(const d of[0,5])s.brush([[-2,-4+d,.8],[-16,-3+d*.6,1.8],[-27,-17+d*.3,.8]],{tone:.5,wet:.9,dry:.7,s:d})}else s.wash([smooth(sl)],{tone:1,rim:.1,r:2,mottle:.12,s:3});
  s.brush([[-29,-20,5],[-33,-27,5.4],[-36,-32,3]],{wet:1.3,dry:.1,round:1,s:4,tone:night?.9:1});s.pen([[-35,-29,2],[-38,-38,1.8],[-38.5,-45,1.2]],{s:5});s.pen([[-32,-29,1.8],[-31,-35,1]],{s:6})});
}
function imamHead(S){const{lay,paper,poly,night}=S; // neck at (0,0)
 const cloth=[[-12,-14],[-13,-26],[-7,-35],[3,-37],[12,-31],[15,-20],[17,-4],[20,8],[8,5],[2,12],[-10,6],[-17,7],[-13,-4]];paper(poly(smooth(cloth)));
 lay(s=>{s.wash([smooth([[-11,-26],[-4,-29],[5,-27],[7,-16],[4,-6],[-3,-3],[-9,-7]])],{tone:night?.3:.55,rim:.4,r:1.5,mottle:.5,s:2}); // face
  s.brush([[-9,-12,3],[-6,-5,5],[-2,0,4]],{wet:1.3,dry:.2,s:3}); // beard
  s.brush([...cloth,cloth[0]].map(c=>[c[0],c[1],1.7]),{wet:1.15,dry:.35,s:4});for(const[a,b]of[[9,-26],[12,-14],[6,-8]])s.brush([[a-2,b,.7],[a+1,b+12,1.5],[a+3,b+22,.6]],{tone:.7,wet:1,dry:.6,s:a});
  for(const d of[0,3.2])s.brush([[-13,-25+d,2.2],[0,-28+d,2.6],[14,-24+d,2.2]],{wet:1.3,dry:.1,s:d+6})});
}
// The listener, seen from behind: a box of 560 x 560, as in the old film.
function manBody(S){const{lay,paper,poly,night}=S;
 const b=[[-60,640],[-52,560],[-38,500],[4,436],[80,398],[150,380],[184,352],[186,320],[250,320],[252,352],[286,380],[356,398],[432,436],[474,500],[490,560],[496,640]];
 paper(poly(smooth(b)));
 lay(s=>{if(!night)s.wash([smooth(b)],{tone:1,rim:.05,r:5,mottle:.1,s:7});
  else{rim(s,[[-50,560],[-38,498],[4,434],[80,397],[150,379],[184,352]],9,{rough:.75,dry:.45,s:3});rim(s,[[486,560],[474,498],[432,434],[356,397],[286,379],[252,352]],8,{rough:.8,dry:.55,s:5})}});
 // folds of the shirt, dry strokes of light
 lay(s=>{const f=[[120,402,96,470,84,560],[60,424,30,490,20,560],[176,396,172,470,160,560],[262,396,268,470,280,560],[318,402,342,470,352,560],[378,424,408,490,420,560],[218,392,220,470,216,560]];
  f.forEach((p,i)=>s.brush([[p[0],p[1],2],[p[2],p[3],7],[p[4],p[5],3]],{tone:night?.5:.34,wet:.86,dry:.7,rough:.95,bristle:.9,s:i*3+1}));
  s.brush([[166,366,3],[218,384,5],[270,366,3]],{tone:night?.8:.6,wet:1,dry:.4,rough:.8,s:31});s.brush([[162,374,2],[218,393,3],[274,374,2]],{tone:night?.6:.45,wet:.95,dry:.5,rough:.85,s:33})},night?[235,230,220]:[245,244,242]);
}
function manHead(S){const{lay,paper,poly,night}=S,EL=(cx,cy,rx,ry,n=26,a=0,z=6.2832)=>[...Array(n)].map((_,i)=>{const t=a+i/(n-(z<6?1:0))*z;return[cx+Math.cos(t)*rx,cy+Math.sin(t)*ry]});
 const neck=[[184,290],[180,372],[256,372],[252,290]],hd=[[166,240],[172,210],[218,196],[264,210],[270,240],[268,280],[254,318],[236,332],[200,332],[182,318],[168,280]];
 paper(poly(neck));paper(poly(smooth(hd)));const ears=[[[165,262],[155,258],[155,280],[163,296],[170,292]],[[271,262],[281,258],[281,280],[273,296],[266,292]]];for(const e of ears)paper(poly(smooth(e)));
 const cap=[[163,246],[166,214],[184,192],[218,183],[252,192],[270,214],[273,246],[246,256],[218,259],[190,256]];
 lay(s=>{if(!night){s.wash([smooth(neck.flatMap(p=>[p,p]))],{tone:1,rim:0,mottle:.1});s.wash([smooth(hd)],{tone:1,rim:.05,r:3,mottle:.1,s:2});for(const e of ears)s.wash([smooth(e)],{tone:1,rim:0,mottle:.1})}
  else{rim(s,[[169,262],[170,286],[182,318],[196,330]],5,{rough:.8,s:3});rim(s,[[267,262],[266,286],[254,318],[240,330]],5,{rough:.8,s:4});rim(s,[[184,334],[183,352],[176,368]],5,{rough:.8,s:5});rim(s,[[252,334],[253,352],[260,368]],5,{rough:.8,s:6});for(const e of ears)rim(s,e,3.4,{s:7})}});
 // short hair under the cap
 lay(s=>{for(let i=0;i<46;i++){const a=i/45,x=172+a*92,y=262+Math.sin(a*3.14)*6+(i*7%5)*3;s.pen([[x,y,1],[x+(a-.5)*-5,y+14+(i*5%7)*3,1.5],[x+(a-.5)*-9,y+26+(i*3%5)*5,.5]],{tone:night?.5:.42,s:i})}},night?[235,230,220]:[245,244,242]);
 // knitted cap
 paper(poly(smooth(cap)));
 lay(s=>{s.wash([smooth(cap)],{tone:night?.05:.07,rim:.4,r:4,mottle:.7,s:9});rim(s,[[163,248],[165,216],[184,192],[218,183],[252,192],[271,216],[273,248]],5.5,{s:11});
  s.brush([[163,247,4],[190,257,5.5],[218,260,5.5],[246,257,5.5],[273,247,4]],{wet:1.2,dry:.25,s:12});s.brush([[164,232,2.4],[190,241,3],[218,244,3],[246,241,3],[272,232,2.4]],{wet:1.15,dry:.3,s:13});
  for(let k=-6;k<7;k++){const x=218+k*8.3,y=250-Math.abs(k)*Math.abs(k)*.18;s.pen([[x-4,y-3,1.7],[x,y+4,1.7],[x+4,y-3,1.7]],{s:k+20})}
  for(let r=0;r<4;r++)for(let k=-6;k<7;k++){const u=(k+(r%2?.5:0))/6.5;if(Math.abs(u)>.97)continue;const w=50-r*r*3.2,x=218+u*w,y=232-r*11-Math.abs(u)*Math.abs(u)*(10-r)+1,d=3.6;s.pen([[x-d,y,1.3],[x,y-d*1.2,1.3],[x+d,y,1.3],[x,y+d*1.2,1.3],[x-d,y,1.3]],{tone:.85,s:r*9+k})}});
}
// Hands round the lower end of the phone. Box 226 x 420, the phone is its whole width.
function hands(S){const{lay,paper,poly,night}=S,C=night?[235,230,220]:[245,244,242];
 const L=[[-26,560],[-34,430],[-26,360],[-10,326],[10,318],[24,330],[26,352],[20,392],[34,440],[60,486],[70,560]],R=[[252,560],[262,430],[250,366],[234,334],[216,324],[202,334],[200,356],[206,396],[192,444],[166,490],[156,560]];
 for(const[p,m]of[[L,0],[R,1]]){paper(poly(smooth(p)));lay(s=>{if(!night)s.wash([smooth(p)],{tone:1,rim:.05,r:3,mottle:.1,s:m});else rim(s,p,4.4,{rough:.6,s:m+2})});
  lay(s=>{const f=x=>m?226-x:x;s.brush([[f(-22),404,1],[f(-8),374,2.4],[f(6),352,1.2]],{tone:night?.6:.5,wet:1,dry:.6,rough:.8,s:m+4});s.pen([[f(6),329,1.4],[f(14),326,1.8],[f(21),334,1.2]],{tone:night?.9:.7,s:m});s.brush([[f(-20),440,1],[f(2),430,2.6],[f(24),446,1]],{tone:night?.5:.4,wet:.9,dry:.7,rough:.9,s:m+6});s.brush([[f(-16),480,1],[f(14),470,2.6],[f(44),494,1]],{tone:night?.5:.4,wet:.9,dry:.7,rough:.9,s:m+7})},C)}
}
// draws a figure at x, y with the scale k
function put(S,x,y,k,f){const s=scene('',S.night,S.q*k,[-60,-130,120,140]);f(s);S.X.setTransform(1,0,0,1,0,0);S.X.drawImage(s.C,(x-60*k-S.X0)*S.q,(y-130*k-S.Y0)*S.q)}
const PARTS={room(S){room(S);put(S,1040,478,1.15,imamBody);pulpit(S);people(S)},room0(S){room(S);pulpit(S)},people,imamBody,imamArm,imamHead,manBody,manHead,hands,
 man(S){manBody(S);manHead(S)}};
