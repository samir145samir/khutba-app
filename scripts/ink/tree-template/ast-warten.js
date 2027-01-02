/* Ast für „warten“: Auszug aus schirme-2.js des Entwurfs. Braucht malkasten.js (MAL). */
(()=>{
const M=window.MAL,{kl,mix,hex,Blatt}=M,INK=n=>n?'#ebe6dc':'#171514',GR=n=>n?'#0d0b0b':'#f5f4f2';
/* ---------- Ast für „warten“ ---------- */
const AST=[[430,132,40],[396,121,35],[360,109,30],[322,101,26],[280,99,22.5],[238,102,19],[196,108,15.5],[160,112,13],[126,112,10.6],[98,108,8.6],[70,103,6.6],[44,101,4.8],[16,104,3.2],[-14,110,2]];
const ZW=[
 {p:[[262,104,.8],[250,101,3.6],[239,92,4.8],[226,75,3.6],[204,52,2.8],[176,34,2],[150,24,1]],klar:1,n:7,g:1,von:.3,frei:1,vorn:1,o:[3]},
 {p:[[176,109,.8],[163,112,3.6],[151,121,4.4],[140,136,3.2],[120,160,2.5],[104,188,1.8],[96,214,1]],klar:1,n:7,g:1.02,von:.3,frei:1,vorn:1,o:[2,4]},
 {p:[[374,114,.8],[362,107,4],[353,92,5],[346,70,3.8],[330,40,3],[306,14,2.2],[290,-6,1]],klar:1,n:6,g:1,von:.34,frei:1,vorn:1,o:[2]},
 {p:[[72,102,3.2],[52,90,2.6],[30,72,1.8],[12,58,1]],klar:1,n:5,g:.84,von:.2,frei:1}];
const DY=124;for(const a of AST)a[1]+=DY;for(const z of ZW)for(const a of z.p)a[1]+=DY;
const astbild=(q,n)=>{const c=hex(INK(n)),B=new Blatt(420,110,q,-16,66+DY),o={rau:n?.92:.72,borst:n?.95:.9,fein:.7,ton:n?.92:.97,seite:.7,hoch:1,kant:.6},z=M.zufall(77);
 B.zug(AST,{...o,nass:1.1,trock:-.02,s:53,licht:.5,lage:-.5});
 // zweiter Strang dreht sich um den ersten
 const s2=([[430,116,15],[390,108,15],[350,101,13],[310,98,10.5],[276,99,8],[244,104,5.5],[214,110,3],[196,113,1]]).map(r=>[r[0],r[1]+DY,r[2]]);B.zug(s2.map(r=>[r[0]-1,r[1]-.5,r[2]*1.06+2.6]),{weg:1,nass:1.35,trock:.05,borst:.25,rau:.25,s:62,kant:.6});B.zug(s2,{...o,nass:1.06,trock:.2,s:61});
 const K=M.kurve(AST,3),N=K.length-1;for(let k=0;k<46;k++){const u=mix(-.42,.4,z()),f=Math.pow(z(),1.25)*.86,a=Math.round(f*N),len=(12+26*z())*(1-f*.6)/1.6,d=.35*(.5+z()),dun=z()<.35,b=(1-f)*2.1*(.4+.8*z())+.35,P=[];for(let m=0;m<=6;m++){const j=Math.round(a+len*m/6);if(j<2||j>N-2)continue;const c=K[j],e=K[j+2],g=K[j-2],t=Math.hypot(e[0]-g[0],e[1]-g[1])||1,uu=kl(u+d*(m/6-.5),-.46,.46)*c[2];P.push([c[0]-(e[1]-g[1])/t*uu,c[1]+(e[0]-g[0])/t*uu,Math.max(.3,b*Math.sin(Math.PI*(.06+.88*m/6)))])}if(P.length<4)continue;if(dun)B.feder(P,{s:k,rau:.4});else B.zug(P,{weg:1,nass:1.02,trock:.2,borst:.7,rau:.55,s:k})}
 // Papier darunter
 const C=B.bild(c),k=C.getContext('2d');k.globalCompositeOperation='destination-over';k.setTransform(q,0,0,q,16*q,-(66+DY)*q);k.fillStyle=GR(n);const a=[],b=[];K.forEach((p,i)=>{const e=K[Math.min(N,i+1)],f=K[Math.max(0,i-1)],l=Math.hypot(e[0]-f[0],e[1]-f[1])||1,w=p[2]*.46;a.push([p[0]-(e[1]-f[1])/l*w,p[1]+(e[0]-f[0])/l*w]);b.unshift([p[0]+(e[1]-f[1])/l*w,p[1]-(e[0]-f[0])/l*w])});k.beginPath();a.concat(b).forEach((p,i)=>i?k.lineTo(...p):k.moveTo(...p));k.fill();return C};

window.WARTEN={AST,ZW,DY,astbild};
})();
