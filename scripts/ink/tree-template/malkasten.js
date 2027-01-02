/* Familie Tusche, Am Ast: Gebetsteppich und Tasbih über dem dünnen Ast eines alten Olivenbaums. Der Teppich ist ein echtes Gitter mit wandernden Falten, je Bild neu gerastert. */
(()=>{
const R=(()=>{const a=new Float32Array(4096);let s=90210;for(let i=0;i<4096;i++){s=(s*1664525+1013904223)>>>0;a[i]=s/4294967296}return a})();
const h2=(i,j)=>R[(i*157+j*1201)&4095],sm=f=>f*f*(3-2*f),kl=(v,a=0,b=1)=>v<a?a:v>b?b:v,mix=(a,b,f)=>a+(b-a)*f;
const n2=(a,b)=>{const i=Math.floor(a),j=Math.floor(b),u=sm(a-i),v=sm(b-j);return mix(mix(h2(i,j),h2(i+1,j),u),mix(h2(i,j+1),h2(i+1,j+1),u),v)};
const zufall=s=>()=>{s=(s*1664525+1013904223)>>>0;return s/4294967296};
// Papierkorn, gleichverteilt 0..1, 512x512 halbe Pixel, kachelbar
let KORN;const korn=()=>{if(KORN)return KORN;const n=512,a=new Float32Array(n*n),w=(x,y,m,o)=>{const i=Math.floor(x),j=Math.floor(y),u=sm(x-i),v=sm(y-j),g=(p,r)=>h2((p%m)+o,(r%m)+o*3);return mix(mix(g(i,j),g(i+1,j),u),mix(g(i,j+1),g(i+1,j+1),u),v)};
 for(let y=0;y<n;y++)for(let x=0;x<n;x++)a[y*n+x]=w(x/2,y/2,256,0)*.45+w(x/4,y/4,128,31)*.4+w(x/16,y/16,32,77)*.3;
 const H=new Uint32Array(1024);for(const v of a)H[kl(v/1.15*1023|0,0,1023)]++;let c=0;const L=new Float32Array(1024);for(let i=0;i<1024;i++){c+=H[i];L[i]=c/a.length}for(let i=0;i<a.length;i++)a[i]=L[kl(a[i]/1.15*1023|0,0,1023)];return KORN=a};
// Kurve durch Punkte [x,y,Breite], gleichmäßig abgetastet
const kurve=(p,st)=>{const o=[];for(let i=0;i<p.length-1;i++){const a=p[i-1]||p[i],b=p[i],c=p[i+1],d=p[i+2]||c,l=Math.hypot(c[0]-b[0],c[1]-b[1]),n=Math.max(2,Math.ceil(l/st));for(let k=0;k<n;k++){const t=k/n,t2=t*t,t3=t2*t,r=[];for(let m=0;m<3;m++)r[m]=.5*(2*b[m]+(c[m]-a[m])*t+(2*a[m]-5*b[m]+4*c[m]-d[m])*t2+(3*b[m]-a[m]-3*c[m]+d[m])*t3);r[2]=Math.max(.2,r[2]);o.push(r)}}o.push(p[p.length-1].slice());return o};
const TMP=document.createElement('canvas'),TX=TMP.getContext('2d',{willReadFrequently:true});
class Blatt{ // Bogen: eine Deckkraftebene
 constructor(w,h,q,ox=0,oy=0){this.q=q;this.ox=ox;this.oy=oy;this.cw=w;this.ch=h;this.w=Math.ceil(w*q);this.h=Math.ceil(h*q);this.a=new Float32Array(this.w*this.h)}
 _box(p,m){const q=this.q;let a=1e9,b=1e9,c=-1e9,d=-1e9;for(const r of p){const e=(r[2]||0)/2+m;a=Math.min(a,r[0]-e);b=Math.min(b,r[1]-e);c=Math.max(c,r[0]+e);d=Math.max(d,r[1]+e)}a=kl(Math.floor((a-this.ox)*q),0,this.w);b=kl(Math.floor((b-this.oy)*q),0,this.h);c=kl(Math.ceil((c-this.ox)*q),0,this.w);d=kl(Math.ceil((d-this.oy)*q),0,this.h);return[a,b,c-a,d-b]}
 _auf(i,v,weg){this.a[i]=weg?this.a[i]*(1-v):1-(1-this.a[i])*(1-v)}
 // Pinselzug: nass=Ladung am Anfang, trock=Verlust, borst=Borstenspuren, rau=Papierkorn
 zug(p,o={}){const{ton=1,nass=1.15,trock=.7,borst=.45,rau=.55,s=1,rund=0,kant=1,hoch=1.4,weg=0,licht=0,lage=-.35,fein=.5,seite=0}=o,q=this.q,K=kurve(p,.8/q),n=K.length,[bx,by,bw,bh]=this._box(K,3);if(bw<=0||bh<=0)return this;
  // Borsten laufen mit dem Zug: Rauschen je Borste vorab, entlang des Wegs nur noch gemischt
  let wm=0,ges=0;for(let i=0;i<n;i++){wm=Math.max(wm,K[i][2]*1.07);if(i)ges+=Math.hypot(K[i][0]-K[i-1][0],K[i][1]-K[i-1][1])}const J=Math.max(1,Math.ceil(wm*q*1.25)),J1=J+1,n1=Math.ceil(ges/46)+2,n9=Math.ceil(ges/90)+2,T1=new Float32Array(J1*n1),T2=new Float32Array(J1*n9);
  for(let j=0;j<=J;j++){const u=(-1+2*j/J)*wm;for(let k=0;k<n1;k++)T1[k*J1+j]=(n2(u*fein+s*19+50,k+s)-.5)*borst*2;for(let k=0;k<n9;k++)T2[k*J1+j]=(n2(u*fein*2.3+s*29+90,k+s*2)-.5)*borst*.7}
  const D=new Float32Array(bw*bh),lo=new Int32Array(bh).fill(bw),hi=new Int32Array(bh);let len=0;for(let i=0;i<n;i++){const k=K[i],e=K[Math.min(n-1,i+2)],f=K[Math.max(0,i-2)];if(i)len+=Math.hypot(k[0]-K[i-1][0],k[1]-K[i-1][1]);const tx=e[0]-f[0],ty=e[1]-f[1],l=Math.hypot(tx,ty)||1,nx=-ty/l,ny=tx/l,f0=i/n,w=rund?k[2]:k[2]*(.93+.14*n2(len/22,s*7.3)),st=Math.max(1,wm/Math.max(w,.3)),r1=1-kant*(.13*n2(len/13,s*3+11)+.09*n2(len/2.3,s*3+21)),r2=1-kant*(.13*n2(len/13,s*3+47)+.09*n2(len/2.3,s*3+57)),lad=nass-trock*Math.pow(f0,hoch)+.22*(n2(len/34,s*5+3)-.5)-seite*.12,
    a1=Math.floor(len/46),f1=sm(len/46-a1),a2=Math.floor(len/90),f2=sm(len/90-a2),o1=a1*J1,o2=a2*J1,bf=.55+.6*f0,se=seite*(ny*.78+nx*.62),lf=licht*Math.sin(Math.PI*f0),hx=nx*w/2*q,hy=ny*w/2*q,ox=(k[0]-this.ox)*q-bx,oy=(k[1]-this.oy)*q-by,rnd=w>4&&!rund;
   for(let jf=0;jf<=J+.5;jf+=st){const j=Math.min(J,jf+.5|0),u=-1+2*j/J;if(rnd&&(u>0?u>r1:-u>r2))continue;const X=ox+hx*u,Y=oy+hy*u;if(X<0||Y<0||X>=bw-1||Y>=bh-1)continue;const u2=u*u;let d=lad+(T1[o1+j]*(1-f1)+T1[o1+J1+j]*f1)*bf+T2[o2+j]*(1-f2)+T2[o2+J1+j]*f2-.25*u2*u2+se*u;if(licht){const v=(u-lage)/.2;d-=lf*Math.exp(-v*v)}
    const c=(Y|0)*bw+(X|0);if(d>D[c]){D[c]=d;const a=X|0,b=Y|0;if(a<lo[b])lo[b]=a;if(a>hi[b])hi[b]=a}}}
  const G=korn();for(let y=1;y<bh-1;y++)for(let x=Math.max(1,Math.min(lo[y-1],lo[y],lo[y+1])-1),xe=Math.min(bw-2,Math.max(hi[y-1],hi[y],hi[y+1])+1);x<=xe;x++){const c=y*bw+x;let d=D[c]*.28+(D[c-1]+D[c+1]+D[c-bw]+D[c+bw])*.13+(D[c-bw-1]+D[c-bw+1]+D[c+bw-1]+D[c+bw+1])*.05;if(d<.12)continue;const cx=(x+bx)/q+this.ox,cy=(y+by)/q+this.oy,g=G[((cy*2+4096&511)<<9)+(cx*2+4096&511)];let v=(d-g*rau-.12)/.3;if(v<=0)continue;if(v>1)v=1;v*=ton*(weg?1:.9+.1*n2(cx/9+s,cy/9)-(g>.62?.14*(g-.62):0));const i=(y+by)*this.w+x+bx;this.a[i]=weg?this.a[i]*(1-v):1-(1-this.a[i])*(1-v)}return this}
 _maske(b,f){const q=this.q;if(TMP.width<b[2]||TMP.height<b[3]){TMP.width=Math.max(TMP.width,b[2]);TMP.height=Math.max(TMP.height,b[3])}TX.setTransform(1,0,0,1,0,0);TX.clearRect(0,0,b[2],b[3]);TX.setTransform(q,0,0,q,-b[0]-this.ox*q,-b[1]-this.oy*q);TX.fillStyle='#000';TX.beginPath();f(TX);TX.fill();return TX.getImageData(0,0,b[2],b[3]).data}
 // Feder: dünner Strich mit Druck
 feder(p,{ton=1,rau=.25,s=1,weg=0}={}){const K=kurve(p,1.5),b=this._box(K,2);if(b[2]<1||b[3]<1)return this;const A=[],B=[];K.forEach((k,i)=>{const e=K[Math.min(K.length-1,i+1)],f=K[Math.max(0,i-1)],l=Math.hypot(e[0]-f[0],e[1]-f[1])||1,w=k[2]/2*(.8+.4*n2(i/5,s*9));const nx=-(e[1]-f[1])/l*w,ny=(e[0]-f[0])/l*w;A.push([k[0]+nx,k[1]+ny]);B.unshift([k[0]-nx,k[1]-ny])});
  const M=this._maske(b,x=>{A.concat(B).forEach((r,i)=>i?x.lineTo(...r):x.moveTo(...r));x.closePath()}),G=korn(),q=this.q;for(let y=0;y<b[3];y++)for(let x=0;x<b[2];x++){const m=M[(y*b[2]+x)*4+3];if(m){const g=G[(((y+b[1])*2/q+this.oy*2+4096&511)<<9)+((x+b[0])*2/q+this.ox*2+4096&511)];this._auf((y+b[1])*this.w+x+b[0],m/255*ton*(1-rau*g),weg)}}return this}
 // Lavierung: Fläche mit dunklerem, getrocknetem Rand
 lavur(P,{ton=.2,rand=.3,r=3,fleck=.5,s=1,weg=0}={}){const q=this.q,b=this._box(P.flat(),r+2);if(b[2]<1||b[3]<1)return this;const M=this._maske(b,x=>P.forEach(p=>{p.forEach((c,i)=>{const d=p[(i+1)%p.length],mx=(c[0]+d[0])/2,my=(c[1]+d[1])/2;i?x.quadraticCurveTo(c[0],c[1],mx,my):x.moveTo(mx,my)});x.quadraticCurveTo(p[0][0],p[0][1],(p[0][0]+p[1][0])/2,(p[0][1]+p[1][1])/2);x.closePath()})),W=b[2],H=b[3],k=Math.max(1,Math.round(r*q/2));
  let A=new Float32Array(W*H),B=new Float32Array(W*H);for(let i=0;i<A.length;i++)A[i]=M[i*4+3]/255;const O=A.slice();for(let z=0;z<2;z++){for(let y=0;y<H;y++){let c=0;for(let x=-k;x<W;x++){if(x+k<W)c+=A[y*W+x+k];if(x-k-1>=0)c-=A[y*W+x-k-1];if(x>=0)B[y*W+x]=c/(2*k+1)}}for(let x=0;x<W;x++){let c=0;for(let y=-k;y<H;y++){if(y+k<H)c+=B[(y+k)*W+x];if(y-k-1>=0)c-=B[(y-k-1)*W+x];if(y>=0)A[y*W+x]=c/(2*k+1)}}}
  const G=korn();for(let y=0;y<H;y++)for(let x=0;x<W;x++){const i=y*W+x,m=O[i];if(!m)continue;const cx=(x+b[0])/q+this.ox,cy=(y+b[1])/q+this.oy,g=G[((cy*2+4096&511)<<9)+(cx*2+4096&511)],e=kl((1-A[i])*2);this._auf((y+b[1])*this.w+x+b[0],kl(m*(ton*(1-fleck+fleck*2*n2(cx/38+s*3,cy/38+s)+(g-.5)*.25)+rand*e*e*(.4+.9*n2(cx/14,cy/14+s)))),weg)}return this}
 bild(c){const k=document.createElement('canvas');k.width=this.w;k.height=this.h;const x=k.getContext('2d'),I=x.createImageData(this.w,this.h),d=I.data,[r,g,b]=c;for(let i=0,j=0;i<this.a.length;i++,j+=4){d[j]=r;d[j+1]=g;d[j+2]=b;d[j+3]=this.a[i]*255+.5}x.putImageData(I,0,0);k.cw=this.w/this.q;k.ch=this.h/this.q;k.ox=this.ox;k.oy=this.oy;return k}
}
const hex=h=>[1,3,5].map(i=>parseInt(h.substr(i,2),16));
// gedämpfte Stimme, 96 Stufen Laufweg
const welle=(mem,t,k=.005)=>{const W=mem.W||(mem.W=new Float32Array(128));for(let i=0;i<128;i++){let s=0;for(let j=0;j<6;j++)s+=say(t-i*8*k-j*.13)*(6-j);W[i]=s/21}return d=>{d=kl(d/8,0,126.9);const i=d|0;return W[i]+(W[i+1]-W[i])*(d-i)}};
const neu=(mem,n,q,f)=>{const k=n+'/'+q;if(mem.k!==k){mem.k=k;Object.assign(mem,f())}};
const texte=(c,c2,y,s=50)=>T(30,74,17,460,c,'Freitag, 1. Januar')+T(28,y,s,540,c,'Übersetzen','Instrument','letter-spacing:-.035em')+T(30,y+s+10,18,440,c2,'Tippe, wenn die Khutba beginnt')+T(30,812,17,680,c,'Live')+T(92,812,17,440,c2,'Archiv');

// leeren Rand wegschneiden; kx, ky = Versatz in Bildpunkten, ap/mal malt an der alten Stelle
const knapp=(c,q)=>{const w=c.width,h=c.height,d=new Uint32Array(c.getContext('2d').getImageData(0,0,w,h).data.buffer);let a=w,b=h,e=0,f=0;for(let y=0;y<h;y++)for(let x=0;x<w;x++)if(d[y*w+x]>>>24>2){if(x<a)a=x;if(x>e)e=x;if(y<b)b=y;if(y>f)f=y}if(e<a){a=b=0;e=f=1}a=Math.max(0,a-1);b=Math.max(0,b-1);e=Math.min(w-1,e+1);f=Math.min(h-1,f+1);const k=document.createElement('canvas');k.width=e-a+1;k.height=f-b+1;k.getContext('2d').drawImage(c,-a,-b);k.cw=k.width/q;k.ch=k.height/q;k.kx=a/q;k.ky=b/q;k.ax=(c.ax||0)-k.kx;k.ay=(c.ay||0)-k.ky;k.ox=(c.ox||0)+k.kx;k.oy=(c.oy||0)+k.ky;return k};
const mal=(x,k)=>x.drawImage(k,k.ox,k.oy,k.cw,k.ch);
const leer=(w,h,q)=>{const c=document.createElement('canvas');c.width=Math.ceil(w*q);c.height=Math.ceil(h*q);return c};
const setz=(x,q,X,Y,w,f)=>{const C=Math.cos(w)*q*f,S=Math.sin(w)*q*f;x.setTransform(C,S,-S,C,X*q,Y*q)};
/* ---------- Tasbih-Stempel ---------- */
const perle=(q,c,grund,nacht,R,i,z)=>{const H=R+3,m=H,kreis=(r,dx=0,dy=0,w=.05,s=1)=>{const p=[];for(let k=0;k<26;k++){const a=k/26*TAU,e=r*(1+w*(Math.sin(a*2+s)*.5+Math.sin(a*3+s*2.3)*.5));p.push([m+dx+Math.cos(a)*e,m+dy+Math.sin(a)*e])}return p};
 const fen=g=>[[[-9.2,-2],[-8.2,-6.4],[-4.6,-9.8],[-.8,-10.6],[-2.6,-7.8],[-5.2,-5],[-6.8,-1.2]].map(p=>[m+p[0]*g*R/15,m+p[1]*g*R/15])],glanz=(S,s,g=1)=>S.lavur(fen(g),{ton:1,rand:0,fleck:.1,weg:1,r:1,s});
 const unter=C=>{const k=C.getContext('2d');k.setTransform(q*1.25,0,0,q*1.25,0,0);k.globalCompositeOperation='destination-over';k.fillStyle=grund;k.beginPath();k.arc(m,m,R+1.3,0,TAU);k.fill();return C};
 const tupf=(S,a0,o)=>{const b=[];for(let k=0;k<=11;k++){const a=a0+k/11*5.9;b.push([m+Math.cos(a)*R*.53,m+Math.sin(a)*R*.53,R*(k==0?.6:k==11?.3:.94)])}S.zug(b,{rund:1,...o})};
 const s=i*5+3,sat=[.95,.5,.74,1,.34,.84,.62,.97,.42,.7,.9][(i*7)%11],dr=z(),a0=-2.6+z()*1.2,S=new Blatt(H*2,H*2,q*1.25),N=new Blatt(H*2,H*2,q*1.25);
 if(!nacht){S.lavur([kreis(R-.6,0,0,.05,s)],{ton:.14+sat*.3,rand:.2+.3*sat,r:2.4,fleck:.8,s});tupf(S,a0,{nass:.84+sat*.34,trock:.3+.5*dr,borst:1.05,rau:.85,fein:1.05,ton:.5+.45*sat,s});glanz(S,s);tupf(N,a0,{nass:1.5,trock:.15,borst:.5,rau:.3,fein:.8,ton:.9,s});N.lavur([kreis(R,0,0,.045,s)],{ton:.8,rand:.5,r:3,fleck:.2,s});glanz(N,s,1.06)}
 else{const trocken=(T,st)=>{const G=korn(),Q=T.q;for(let y=0;y<T.h;y++)for(let X=0;X<T.w;X++){const dx=(X/Q-m)/R,dy=(y/Q-m)/R,rr=Math.hypot(dx,dy);if(rr>1.06)continue;const e=kl((Math.hypot(dx+.38,dy+.44)-.55)/.95),g=G[((Math.floor(y/Q*2.6+s*31)&511)<<9)+(Math.floor(X/Q*2.6+s*17)&511)],b=n2(Math.atan2(dy,dx)*1.5+9,rr*9+s)-.5,v=kl((e*st+b*.22*st-g*.75)/.3+.12);T.a[y*T.w+X]*=1-v*.86*sm(kl(e*3))}},saum=(T,ton)=>T.feder([...Array(10)].map((_,k)=>{const a=-.5+k/9*2.5;return[m+Math.cos(a)*(R-1),m+Math.sin(a)*(R-1),.4+1.1*Math.sin(k/9*Math.PI)]}),{s,rau:.6,ton});
  S.lavur([kreis(R-.6,0,0,.05,s)],{ton:.1+sat*.18,rand:.1,r:2.4,fleck:.8,s});tupf(S,a0,{nass:.84+sat*.3,trock:.3+.4*dr,borst:1.05,rau:.85,fein:1.05,ton:.3+.36*sat,s});trocken(S,1.15);saum(S,.3+.25*sat);N.lavur([kreis(R-.3,0,0,.045,s)],{ton:.66,rand:.1,r:3,fleck:.2,s});tupf(N,a0,{nass:1.35,trock:.25,borst:.6,rau:.45,fein:1,ton:.9,s});trocken(N,.86);saum(N,.8)}
 return{a:unter(S.bild(c)),b:unter(N.bild(c))}};
const imamSt=(q,c,n)=>{const S=new Blatt(44,76,q),p=[];for(let e=0;e<=12;e++){const u=e/12;p.push([22,8+u*56,Math.max(3,(20+3*u)*Math.pow(Math.sin(Math.PI*(.1+.82*u)),.55))])}S.zug(p,{rund:1,nass:n?1.5:1.12,trock:n?.1:.3,borst:n?.1:.45,rau:n?.2:.5,s:12});S.zug(p.slice(3,-6).map(r=>[r[0]-r[2]*.24,r[1],r[2]*.15]),{weg:1,nass:1.3,trock:.5,borst:.3,rau:.5,s:3});return S.bild(c)};
const scheibeSt=(q,c,n)=>{const S=new Blatt(16,40,q);S.zug([[8,6,3.6],[7.7,14,5.4],[8.2,26,5.4],[8,34,3.4]],{nass:n?1.4:1.1,trock:n?.1:.3,borst:.3,rau:.45,s:n+3});return S.bild(c)};
const quasteSt=(q,ca,z,n=30,d=1,neig=-14)=>{const Q=new Blatt(150,140,q,0,0),X0=85;for(let i=0;i<n;i++){const f=(i*11%n)/(n-1)-.5,l=88+30*z()-26*Math.abs(f),b=f*40+neig*(.6+.5*z()),w=(1.3+2.6*z())*d;Q.zug([[X0+f*9,12,w*.9],[X0+f*17-1,12+l*.3,w*1.2],[X0+f*28+b*.28,12+l*.66,w],[X0+b,12+l,w*.35]],{nass:1.2,trock:.5+.5*z(),borst:.5,rau:.6,s:i*3+1,ton:.7+.3*z()})}
 Q.zug([[X0-10,15,5],[X0,13,8],[X0+10,15,5]],{nass:1.3,trock:.2,s:3});Q.zug([[X0-9,26,2],[X0,28,4],[X0+10,25,2]],{weg:1,nass:1.2,trock:.3,s:8});const b=Q.bild(ca);b.X0=X0;return b};
// Perlen auf den Faden reihen; K beginnt und endet an der Imam-Perle
const reihe=(pts,sch,frei,ende,freiNach,zone)=>{const K=kurve(pts.map(p=>[p[0],p[1],1]),.7),len=[0];for(let i=1;i<K.length;i++)len[i]=len[i-1]+Math.hypot(K[i][0]-K[i-1][0],K[i][1]-K[i-1][1]);const ges=len[len.length-1],zo=zone?zone.map(m=>{let b=0,e=1e9;K.forEach((k,i)=>{const h=Math.hypot(k[0]-m[0],k[1]-m[1]);if(h<e){e=h;b=i}});return len[b]}):[0,0],bei=d=>{let i=len.findIndex(v=>v>=d);if(i<1)i=i<0?K.length-1:1;const a=K[Math.max(0,i-4)],b=K[Math.min(K.length-1,i+4)];return{x:K[i][0],y:K[i][1],w:Math.atan2(b[1]-a[1],b[0]-a[0]),d,hint:zo[0]<d&&d<zo[1]}};
 const D=(ges-2*sch-frei-2*ende)/33,P=[],Sb=[];let d=ende;for(let i=0;i<33;i++){if(i==11||i==22){Sb.push(bei(d+sch/2));d+=sch}if(i==freiNach)d+=frei;P.push({...bei(d+D/2),i});d+=D}const Fa=[];for(let e=0;e<=90;e++)Fa.push(bei(ges*e/90));return{P,Sb,Fa,ges,D,R:D/2-.15}};

// alle Stempel auf einen Bogen: ein Bild, viele Ausschnitte
const bogen=L=>{const br=Math.max(1400,...L.map(c=>c.width+2));let X=1,Y=1,h=0;const P=L.slice().sort((a,b)=>b.height-a.height).map(c=>{if(X+c.width+1>br){X=1;Y+=h+2;h=0}const p=[c,X,Y];X+=c.width+2;h=Math.max(h,c.height);return p}),A=document.createElement('canvas');A.width=br;A.height=Y+h+1;const k=A.getContext('2d');for(const[c,a,b]of P){k.drawImage(c,a,b);c.sx=a;c.sy=b;c.sw=c.width;c.sh=c.height}const M=new Map(P.map(([c,a,b])=>[c,{A,sx:a,sy:b,sw:c.width,sh:c.height,cw:c.cw,ch:c.ch,ax:c.ax,ay:c.ay,ox:c.ox,oy:c.oy}]));return c=>M.get(c)};
const druck=(x,k,X,Y,w=k.cw,h=k.ch)=>x.drawImage(k.A,k.sx,k.sy,k.sw,k.sh,X,Y,w,h);
/* ---------- Ast: Mittellinie mit Dicke ---------- */
const ASTP=[[398,500,60],[386,420,66],[374,348,62],[359,290,52],[341,249,40],[318,222,31.5],[290,207,26],[255,200,22.5],[215,198.5,19.5],[175,200.5,17],[135,205,14.6],[100,211,12.4],[84,214.5,11.2],[74,217,11.6],[64,218.6,9.6],[46,223,8.4],[36,225.4,8.6],[24,229,6.2],[-4,238,4.2],[-26,248,3]];
const ASTK=kurve(ASTP,1),AY=new Float32Array(360),AB=new Float32Array(360);
// Höhe und senkrechte Dicke je x, nur der Teil bis zum Stamm
for(let i=1;i<ASTK.length;i++){const k=ASTK[i],v=ASTK[i-1],j=Math.round(k[0])+20;if(j>=0&&j<345){const c=Math.abs(k[0]-v[0])/(Math.hypot(k[0]-v[0],k[1]-v[1])||1);AY[j]=k[1];AB[j]=k[2]/Math.max(.72,c)}}
for(let i=1;i<360;i++)if(!AY[i]){AY[i]=AY[i-1];AB[i]=AB[i-1]}
const auf=(F,x)=>{const i=kl(x+20,0,350),a=i|0;return mix(F[a],F[a+1],i-a)},astY=x=>auf(AY,x),astB=x=>auf(AB,x);
// Blick: leicht von oben (SF) und leicht von rechts (SP); z = zum Betrachter hin
const SP=.42,SF=.36,CF=.93,ANG=318; // ANG: links davon federt der Ast

/* ---------- Teppich: Muster ---------- */
const TW=300,TL=495,TF=150,HV=TL-TF; // Breite, Länge, Lage des Umschlags, Fallhöhe vorn
// Drei Masken in einem Bild: rot = waagrechte rote Züge, grün = senkrechte rote Züge, blau = schwarze Tusche
const musterbild=q=>{const C=leer(TW,TL,q),x=C.getContext('2d',{willReadFrequently:true}),z=zufall(31),RH='#f00',RV='#0f0',K='#00f',P='#000';x.scale(q,q);x.fillStyle=P;x.fillRect(0,0,TW,TL);let n=0;
 const flaeche=(p,c,r=.55)=>{n++;x.fillStyle=c;x.beginPath();p.forEach((a,i)=>{const b=p[(i+1)%p.length],l=Math.hypot(b[0]-a[0],b[1]-a[1]),m=Math.max(1,Math.round(l/4));for(let k=0;k<m;k++){const f=k/m,X=mix(a[0],b[0],f),Y=mix(a[1],b[1],f),e=r*Math.min(1,l/8);const u=X+(n2(X/5+n*3.1,Y/5)-.5)*2*e,v=Y+(n2(X/5+n*3.1+40,Y/5+9)-.5)*2*e;i||k?x.lineTo(u,v):x.moveTo(u,v)}});x.closePath();x.fill()};
 const recht=(a,b,c,d,f,r)=>flaeche([[a,b],[c,b],[c,d],[a,d]],f,r);
 // Strich mit wechselndem Druck
 const strich=(a,b,w,c)=>{n++;const l=Math.hypot(b[0]-a[0],b[1]-a[1]),m=Math.max(2,Math.ceil(l/5)),nx=-(b[1]-a[1])/l,ny=(b[0]-a[0])/l,A=[],B=[];for(let i=0;i<=m;i++){const f=i/m,X=mix(a[0],b[0],f)+nx*(n2(f*l/22+n*7,3)-.5)*1.1,Y=mix(a[1],b[1],f)+ny*(n2(f*l/22+n*7,3)-.5)*1.1,e=w/2*(.72+.56*n2(f*l/9+n*5,8));A.push([X+nx*e,Y+ny*e]);B.unshift([X-nx*e,Y-ny*e])}x.fillStyle=c;x.beginPath();A.concat(B).forEach((r,i)=>i?x.lineTo(...r):x.moveTo(...r));x.fill()};
 // gestufte Raute
 const raute=(X,Y,s,cx,cy,c,r=.35)=>{const o=[];for(let i=-s;i<s;i++){const h=i<0?s+i+1:s-i;o.push([h*cx,i*cy],[h*cx,(i+1)*cy])}flaeche(o.concat(o.map(p=>[-p[0],-p[1]])).map(p=>[X+p[0],Y+p[1]]),c,r)};
 const rahmen=(d,w,c)=>{strich([d-w/2,d],[TW-d+w/2,d],w,c);strich([TW-d,d-w/2],[TW-d,TL-d+w/2],w,c);strich([TW-d+w/2,TL-d],[d-w/2,TL-d],w,c);strich([d,TL-d+w/2],[d,d-w/2],w,c)};
 // Seiten: a = Lauf, d = Abstand vom Rand
 const seiten=[[a=>d=>[a,d],TW],[a=>d=>[a,TL-d],TW],[a=>d=>[d,a],TL],[a=>d=>[TW-d,a],TL]];
 // Webkante
 recht(0,0,TW,5.4,K);recht(0,TL-5.4,TW,TL,K);recht(0,0,5.4,TL,K);recht(TW-5.4,0,TW,TL,K);
 // Sägezahn
 for(const[f,l]of seiten){const e=8,m=Math.round((l-2*e)/10),w=(l-2*e)/m;for(let i=0;i<m;i++){const a=e+i*w,A=f(a+.6),B=f(a+w-.6),M=f(a+w/2);flaeche([A(8),B(8),M(15.5)],l==TW?RH:RV,.3)}}
 rahmen(18.4,2.4,K);
 // Hauptborte: roter Grund
 const b0=20.5,b1=56;recht(b0,b0,TW-b0,b1,RH);recht(b0,TL-b1,TW-b0,TL-b0,RH);recht(b0,b1-1,b1,TL-b1+1,RV);recht(TW-b1,b1-1,TW-b0,TL-b1+1,RV);
 const bm=(b0+b1)/2,motiv=(X,Y,i)=>{raute(X,Y,6,2.75,2.75,P);raute(X,Y,5,2.5,2.5,K);raute(X,Y,3,2.6,2.6,P);raute(X,Y,2,2,2,i&1?RH:K)};
 const zwischen=(X,Y,hor)=>{for(const s of[-1,1]){const g=(a,b)=>hor?[X+a,Y+s*b]:[X+s*b,Y+a];flaeche([g(-7.5,16.4),g(7.5,16.4),g(5,13.4),g(5,11),g(2.5,11),g(2.5,8),g(-2.5,8),g(-2.5,11),g(-5,11),g(-5,13.4)],P,.3);flaeche([g(-3,15.6),g(3,15.6),g(0,11.6)],K,.2)}raute(X,Y,2,1.7,1.7,P)};
 const nx=7,ny=12,dx=(TW-2*bm)/nx,dy=(TL-2*bm)/ny;for(let i=0;i<=nx;i++)for(const Y of[bm,TL-bm]){motiv(bm+i*dx,Y,i);if(i<nx)zwischen(bm+(i+.5)*dx,Y,1)}for(let i=1;i<ny;i++)for(const X of[bm,TW-bm])motiv(X,bm+i*dy,i);for(let i=0;i<ny;i++)for(const X of[bm,TW-bm])zwischen(X,bm+(i+.5)*dy,0);
 rahmen(58,2.4,K);
 // Perlstreifen: schräge Stiche
 for(const[f,l]of seiten){const e=62,m=Math.round((l-2*e)/6.2),w=(l-2*e)/m;for(let i=0;i<=m;i++){const a=e+i*w;flaeche([f(a-2.2)(61),f(a+.9)(61),f(a+2.2)(66),f(a-.9)(66)],K,.25)}}
 rahmen(69,2.2,K);
 const F0=70.5,F1=TW-F0,G0=70.5,G1=TL-F0;
 // Oberfeld: Rautengitter in rotem Grund, läuft über den Ast
 recht(F0+2,G0+2,F1-2,128,RH);for(let j=0;j<3;j++)for(let i=0;i<8+(j&1);i++){const X=F0+12+i*19.3-(j&1)*9.6,Y=G0+13+j*16;if(X<F0+6||X>F1-6)continue;raute(X,Y,3,2.6,2.3,P,.25);raute(X,Y,1,2.4,2.2,K,.2)}
 strich([F0,131.5],[F1,131.5],2.6,K);
 // Nische: Grund, Treppung, Füllung
 const mx=TW/2,tip=186,sh=272,bot=G1-1,hw=63,st=9,ni=(o,c,r)=>{const p=[[mx-hw-o,bot]],sx=hw/st,sy=(sh-tip)/st;for(let i=0;i<st;i++){p.push([mx-hw+i*sx-o,sh-i*sy-o*.55],[mx-hw+(i+1)*sx-o,sh-i*sy-o*.55])}p.push([mx-o*.35-.8,tip-o*.9-3],[mx+o*.35+.8,tip-o*.9-3]);for(let i=st-1;i>=0;i--){p.push([mx+hw-(i+1)*sx+o,sh-i*sy-o*.55],[mx+hw-i*sx+o,sh-i*sy-o*.55])}p.push([mx+hw+o,bot]);flaeche(p,c,r)};
 // Zwickel: versetzte Reihen, nach außen dichter
 for(let j=0;j<16;j++)for(let i=0;i<9;i++){const X=F0+9+i*17.6+(j&1)*8.8,Y=142+j*9.4;if(X>F1-7)continue;const a=Math.abs(X-mx),gr=Y<sh?hw*(Y-tip)/(sh-tip):hw;if(a<gr+17&&Y>tip-14)continue;if(Y>sh+4)continue;if((i+j)%3==0)raute(X,Y,3,2,2.1,RH,.25),raute(X,Y,1,1.6,1.7,P,.1);else if(Y<sh+4)raute(X,Y,1,2.3,2.4,K,.25)}
 // seitliche Pfosten: Winkelreihe
 for(let i=0;i<17;i++)for(const s of[-1,1]){const Y=sh+14+i*9.2,X=mx+s*(hw+12.2);if(Y>bot-5)continue;flaeche([[X-3.6,Y-2.5],[X,Y-5.8],[X+3.6,Y-2.5],[X+3.6,Y+.3],[X,Y-3],[X-3.6,Y+.3]],i&1?RH:K,.2)}
 ni(7.2,K,.5);ni(4.6,P,.4);ni(2,'#00d800',.5);
 // Haken an der Treppung
 for(let i=1;i<st;i+=2)for(const s of[-1,1]){const X=mx+s*(hw-i*hw/st+7),Y=sh-i*(sh-tip)/st-5;strich([X,Y+1],[X+s*6.5,Y+1],2.1,K);strich([X+s*6,Y+2],[X+s*6,Y-4.5],2.1,K);strich([X+s*6.6,Y-4],[X+s*2.6,Y-4],1.9,K)}
 // ruhiger Innenrand der Nische und kleine Spitze
 for(const s of[-1,1]){strich([mx+s*(hw-6),bot-8],[mx+s*(hw-6),sh+6],1.7,P)}for(let i=0;i<st-1;i++)for(const s of[-1,1]){const sx=hw/st,sy=(sh-tip)/st,X=mx+s*(hw-6-i*sx),Y=sh+6-i*sy;if(i>6)continue;strich([X+s*.8,Y],[X-s*sx,Y],1.6,P);strich([X-s*sx,Y+.8],[X-s*sx,Y-sy],1.6,P)}
 strich([mx-hw+6,bot-8],[mx+hw-6,bot-8],1.7,P);
 for(let i=0;i<7;i++)raute(mx-hw+14.5+i*16.1,bot-16,2,2,2,P,.2);
 return x.getImageData(0,0,C.width,C.height)};
// Trockenpinsel über das Muster: Borsten laufen in Zugrichtung, Papierkorn und Webrippe brechen die Farbe auf
const webe=(q,nacht)=>{const I=musterbild(q),w=I.width,h=I.height,d=I.data,T=new Int32Array((w+1)*(h+1)),W=new Uint8Array((w+1)*(h+1)),G=korn(),S=w+1,st=6,gw=Math.ceil(w/st)+2,gh=Math.ceil(h/st)+2,
  BV=new Float32Array(w*gh),BH=new Float32Array(gw*h),LA=new Float32Array(gw*gh);
 for(let j=0;j<gh;j++)for(let x=0;x<w;x++)BV[j*w+x]=(n2(x/q*.95+50,j*st/q/50)-.5)*1.1+(n2(x/q*2.6+90,j*st/q/85)-.5)*.6;
 for(let y=0;y<h;y++)for(let i=0;i<gw;i++)BH[y*gw+i]=(n2(y/q*.95+20,i*st/q/50)-.5)*1.1+(n2(y/q*2.6+70,i*st/q/85)-.5)*.6;
 for(let j=0;j<gh;j++)for(let i=0;i<gw;i++)LA[j*gw+i]=(n2(i*st/q/34+5,j*st/q/34)-.5)*.36+(n2(i*st/q/9+15,j*st/q/9)-.5)*.16;
 const bor=nacht?.62:.55,rau=nacht?.66:.6;
 for(let y=0;y<h;y++){const rib=.07*Math.cos(y/q*TAU/2.5),j=y/st|0,fy=(y%st)/st,gy=((y/q*2)&511)<<9;for(let x=0;x<w;x++){const p=(y*w+x)*4,a=d[p],b=d[p+1],k=d[p+2],o=y*S+x,i=x/st|0,fx=(x%st)/st,g=G[gy+((x/q*2)&511)],l=mix(mix(LA[j*gw+i],LA[j*gw+i+1],fx),mix(LA[j*gw+gw+i],LA[j*gw+gw+i+1],fx),fy);
   W[o]=kl(.5+l*1.1+(g-.5)*.3)*255;if(!(a|b|k))continue;const bv=mix(BV[j*w+x],BV[j*w+w+x],fy),bh=mix(BH[y*gw+i],BH[y*gw+i+1],fx);let r=0,s=0;
   if(a|b){const m=(a+b)/255;r=kl((m*(1.06+l+(a>b?bh:bv)*bor+rib)-g*rau-.12)/.3)*(.9+.14*(l+.5))}if(k){const m=k/255;s=kl((m*(1.2+l+bv*.35+rib)-g*rau-.12)/.3)}
   T[o]=(kl(r)*255)|((kl(s)*255)<<16)}}
 for(let y=0;y<=h;y++){const o=y*S+w;T[o]=T[Math.min(y,h-1)*S+w-1]}for(let x=0;x<=w;x++)T[h*S+x]=T[(h-1)*S+x];return{T,W,S,w,h,q}};
// Farbtafel: Rot (5 Bit), Schwarz (5 Bit), Schatten (5 Bit)
const tafel=(papier,schatten,rot,rotS,tinte,tinteS)=>{const L=new Uint32Array(32768);for(let s=0;s<32;s++)for(let k=0;k<32;k++)for(let r=0;r<32;r++){const e=s/31,c=[0,1,2].map(i=>{const p=mix(papier[i],schatten[i],e),a=mix(p,mix(rot[i],rotS[i],e),r/31);return Math.round(mix(a,mix(tinte[i],tinteS[i],e),k/31))});L[s<<10|k<<5|r]=(255<<24|c[2]<<16|c[1]<<8|c[0])>>>0}return L};

/* ---------- Teppich: Stoff ---------- */
const NU=44,NV=40,NB=18,NR=7,CX=201,DICK=1.3,KB=.7;
// Jeder Punkt kennt seine Bogenlänge h ab Oberkante. Die ersten NR Reihen liegen auf dem Ast (Winkel th), danach fällt der Stoff frei.
const netz=()=>{const M=(nv,hm,vorn)=>{const n=(NU+1)*(nv+1),F=()=>new Float32Array(n),m={nv,hm,vorn,X:F(),Y:F(),Z:F(),S:F(),A:F(),P:F(),E:F(),K:F(),h:F(),th:F(),R:F(),H:new Float32Array(nv+1)};
  for(let j=0;j<=nv;j++){let su=0;for(let i=0;i<=NU;i++){const o=j*(NU+1)+i,s=(i/NU-.5)*TW,bx=CX+s*KB,R=m.R[o]=astB(bx)/2+DICK,hq=R*Math.PI/2,th=m.th[o]=j<=NR?(vorn?mix(-.62,Math.PI/2,j/NR):mix(.3,Math.PI/2,j/NR)):9,h=m.h[o]=j<=NR?th*R:hq+(hm-hq)*Math.pow((j-NR)/(nv-NR),1.22),e=sm(kl(h/255)),frei=sm(kl((h-hq*.8)/46));su+=h;
    m.E[o]=e;m.A[o]=frei*(2.8+12.8*e)*(.55+.95*n2(s/82+(vorn?40:63),h/300+3+(h<0?1:0)))*(1-.62*sm(kl((Math.abs(s)-92)/50)));m.P[o]=s*.068+1.15*Math.sin(s*.019+(vorn?.5:2.2))+.4*Math.sin(s*.047+1)+h*.0036*Math.sin(s*.013+.7)+(vorn?-.6:2.6);m.K[o]=s*(KB-.03*e)}m.H[j]=Math.max(0,su/(NU+1))}return m};
 return{v:M(NV,HV,1),h:M(NB,TF,0)}};
// Gitter für den Zeitpunkt t; W = Wind (Stimme) mit Laufweg, dy = Federn des Astes
const bewege=(m,t,W,dy)=>{const mm=m.vorn?1:.8,ph=m.vorn?0:.8,N1=NU+1,zs=m.vorn?1:-1;for(let j=0;j<=m.nv;j++){const h=m.H[j],e=h/HV,g=W(e*330+20),g2=W(e*330+60),
   wx=mm*Math.pow(e,1.25)*(g*30*Math.sin(t*1.1-e*3.2+ph)+g*7+2.8*Math.sin(t*.55-e*2+ph)),fa=(g*1.25*Math.sin(t*1.1-e*3.4+ph)+.3*Math.sin(t*.37+ph-e)+g*.5)*sm(kl(h/120)),au=1+g*.28*Math.sin(t*1.5-e*4),sk=1+mm*e*(g2*.075*Math.sin(t*.95-e*2.4+1+ph)+.006*Math.sin(t*.5)),fr=j<=NR?0:1;
   for(let i=0;i<N1;i++){const o=j*N1+i,A=m.A[o]*au,s=m.K[o],q2=s*.026-t*1.35+e*4.2+ph,lauf=fr*g*e*9*mm,p=m.P[o]+fa,c=Math.cos(p),R=m.R[o],th=m.th[o],hh=m.h[o],
     yy=fr?hh-R*Math.PI/2:-R*Math.cos(th),z=zs*(fr?R:R*Math.sin(th)),bx=CX+s;
     m.X[o]=CX+s*sk-z*SP+A*Math.sin(p)+fr*(-(hh-R*1.57)*.03+wx+(m.vorn?0:6.5*(1-i/NU)*sm(kl((hh-R*1.57)/45)))+lauf*Math.sin(q2)*.5);
     m.Y[o]=astY(bx-z*SP)+dy(bx)+yy*(fr?1:CF)+z*SF+m.E[o]*9*c+e*g*4*Math.sin(t*1.05-bx*.017+ph)+lauf*.35*Math.cos(q2);
     m.Z[o]=fr?A*Math.cos(p+.55)+lauf*Math.cos(q2)+30:z*CF+R*Math.cos(th)*SF+(zs>0?0:-40);
     // Schatten: Täler, dazu die Rundung: oben Licht, unter dem Ast Schatten
     const tal=(1.06*Math.sin(p+.12)-.2*c+.06)*(.42+.58*m.E[o])*kl(A/7,0,1.3)+.35*lauf/9*-Math.cos(q2-.6);
     m.S[o]=m.vorn?tal+(fr?.66*Math.exp(-(hh-R*1.57)/13):th<.15?.62*(.15-th):.66*sm(kl((th-.45)/1.1))):.72+.35*tal+.6*Math.exp(-Math.max(0,hh-R*2.3)/15)}}};
// wo die Vorderseite sicher deckt: linker und rechter Rand je 4 px Höhe
const deckt=m=>{const L=new Float32Array(200).fill(1e9),R=new Float32Array(200).fill(-1e9),N1=NU+1;for(let j=NR;j<m.nv;j++){let a=1e9,b=-1e9,y0=1e9,y1=-1e9;for(let i=0;i<N1;i++){const o=j*N1+i;a=Math.min(a,m.X[o]);b=Math.max(b,m.X[o]);y0=Math.min(y0,m.Y[o]);y1=Math.max(y1,m.Y[o])}a+=12;b-=12;for(let k=y0/4|0;k<=(y1/4|0)&&k<200;k++){if(L[k]>1e8){L[k]=a;R[k]=b}else{L[k]=Math.max(L[k],a);R[k]=Math.min(R[k],b)}}}return{L,R}};
const puffer=(ox,oy,w,h,q)=>{const B={q,ox,oy};B.cv=leer(w,h,q);B.w=B.cv.width;B.h=B.cv.height;B.cx=B.cv.getContext('2d');B.im=B.cx.createImageData(B.w,B.h);B.D=new Uint32Array(B.im.data.buffer);B.Z=new Float32Array(B.w*B.h);return B};
// Dreiecke mit Tiefenpuffer; Textur bilinear
const raster=(B,tex,m,tx0,L,dk)=>{const{w,h,Z,D}=B,{T,W,S}=tex,N1=NU+1,q=B.q,su=tex.w/NU,X=m.X,Y=m.Y,ZZ=m.Z,SS=m.S,bx=B.ox,by=B.oy,NO=B.noi;
 const tri=(a,b,c,ua,va,ub,vb,uc,vc)=>{const ax=(X[a]-bx)*q,ay=(Y[a]-by)*q,cx1=(X[b]-bx)*q,cy1=(Y[b]-by)*q,dx1=(X[c]-bx)*q,dy1=(Y[c]-by)*q;const det=(cx1-ax)*(dy1-ay)-(dx1-ax)*(cy1-ay);if(det>-.02&&det<.02)return;
  const y0=Math.max(0,Math.ceil(Math.min(ay,cy1,dy1)-.5)),y1=Math.min(h-1,Math.floor(Math.max(ay,cy1,dy1)-.5));if(y1<y0)return;const id=1/det;
  const fb=ub-ua,fc=uc-ua,gb=vb-va,gc=vc-va,hb=ZZ[b]-ZZ[a],hc=ZZ[c]-ZZ[a],kb=(SS[b]-SS[a])*256,kc=(SS[c]-SS[a])*256,p=(dy1-ay)*id,r=(cy1-ay)*id,s=(cx1-ax)*id,v=(dx1-ax)*id,
   ux=fb*p-fc*r,uy=fc*s-fb*v,vx=gb*p-gc*r,vy=gc*s-gb*v,zx=hb*p-hc*r,zy=hc*s-hb*v,sx=kb*p-kc*r,sy=kc*s-kb*v,z00=ZZ[a],s00=SS[a]*256,m1=(cx1-ax)/(cy1-ay),m2=(dx1-cx1)/(dy1-cy1),m3=(ax-dx1)/(ay-dy1);
  for(let y=y0;y<=y1;y++){const Yc=y+.5;let lo=1e9,hi=-1e9;
   if((ay<=Yc)!==(cy1<=Yc)){const k=ax+(Yc-ay)*m1;if(k<lo)lo=k;if(k>hi)hi=k}if((cy1<=Yc)!==(dy1<=Yc)){const k=cx1+(Yc-cy1)*m2;if(k<lo)lo=k;if(k>hi)hi=k}if((dy1<=Yc)!==(ay<=Yc)){const k=dx1+(Yc-dy1)*m3;if(k<lo)lo=k;if(k>hi)hi=k}
   let x0=Math.ceil(lo-.5),x1=Math.ceil(hi-.5)-1;if(x0<0)x0=0;if(x1>=w)x1=w-1;if(x1<x0)continue;const ex=x0+.5-ax,ey=Yc-ay;let zc=z00+zx*ex+zy*ey,u=(ua+ux*ex+uy*ey)*1048576|0,vv=(va+vx*ex+vy*ey)*1048576+524288|0,sc=(s00+sx*ex+sy*ey+128)*4096|0;const du=ux*1048576|0,dv=vx*1048576|0,ds=sx*4096|0;let i=y*w+x0;const ie=i+x1-x0;
   for(;i<=ie;i++){if(zc>Z[i]){Z[i]=zc;const U=u<0?0:u>>20,V=vv<0?0:vv>>20,o=Math.imul(V,S)+U|0,f=u>>12&255,e=Math.imul(T[o],256-f)+Math.imul(T[o+1],f)|0;let sh=(sc>>12)+W[o]|0;if(sh<0)sh=0;else if(sh>1023)sh=1023;D[i]=L[STUFE[sh]<<10|(e>>>27)<<5|(e>>>11&31)]}zc+=zx;u=u+du|0;vv=vv+dv|0;sc=sc+ds|0}}};
 const lim=tex.w-.01,N=m.nv,zs=m.vorn?1:-1,tv=o=>kl((tx0+zs*m.h[o])*tex.q,0,tex.h-.01);for(let j=m.vorn?0:NR-1;j<N;j++)for(let i=0;i<NU;i++){const a=j*N1+i;
  if(dk){const k=kl(Y[a]/4|0,0,199),k2=kl(Y[a+N1]/4|0,0,199),l=Math.max(dk.L[k],dk.L[k2]),r=Math.min(dk.R[k],dk.R[k2]);if(X[a]>l&&X[a+N1]>l&&X[a+1]<r&&X[a+N1+1]<r)continue}
  const u0=i*su,u1=Math.min(lim,u0+su),c=a+N1;tri(a,a+1,c,u0,tv(a),u1,tv(a+1),u0,tv(c));tri(a+1,c+1,c,u1,tv(a+1),u1,tv(c+1),u0,tv(c))}};
// zwei Lavierungen mit weicher Kante, dazwischen Papier
const STUFE=new Uint8Array(1024);for(let i=0;i<1024;i++){const s=(i-256)/256,a=(f,b)=>sm(kl((s-f)/b));STUFE[i]=Math.round(31*kl(.27*a(-.1,.3)+.36*a(.4,.2)+.37*a(.88,.24)))}

/* ---------- Holz ---------- */
// Stränge mit Lichtseite: links oben trocken, rechts unten satt. Stamm und Ast liegen auf deckendem Papier, damit nichts durchscheint.
const holzbild=(q,c,nacht,grund)=>{const S=new Blatt(146,882,q,260,-4),L=new Blatt(344,120,q,-26,166),o={rau:nacht?.92:.72,borst:nacht?.95:.9,fein:.7,ton:nacht?.92:.97,seite:.55,hoch:1,kant:.6},U=[],
  decke=p=>U.push(kurve(p,2)),
  strang=(Bs,p,a={})=>{decke(p);for(const B of Bs){B.zug(p.map(k=>[k[0]-1,k[1]-.5,k[2]*1.06+(a.luft??2.2)]),{weg:1,nass:1.35,trock:.05,borst:.25,rau:.25,s:a.s+1,kant:.6});B.zug(p,{...o,...a})}},
  furche=(Bs,p,s,a)=>{for(const B of Bs)B.zug(p,{weg:1,nass:1.02,trock:.2,borst:.6,rau:.55,s,...a})},
  riss=(Bs,p,s,w=0)=>{for(const B of Bs)B.feder(p,{s,rau:.4,weg:w})};
 const St=[S],Be=[S,L];
 // oberer Stamm, läuft aus dem Bild
 strang(St,[[452,440,20],[428,330,40],[416,240,38],[412,150,30],[410,60,25],[414,-20,22]],{nass:1.1,trock:.2,s:8});
 strang(St,[[424,420,30],[406,330,52],[394,244,46],[389,160,31],[389,70,25],[395,-20,22]],{nass:1.14,trock:.2,s:17});
 // Grund des Stamms
 decke([[366,910,180],[382,830,146],[398,750,128],[406,650,118],[408,540,118],[406,430,118],[412,345,60]]);
 S.zug([[372,910,176],[388,830,140],[402,750,120],[406,650,112],[408,540,112],[406,430,110],[414,350,50]],{...o,nass:.7,trock:-.05,borst:1,rau:.85,seite:.15,s:91});
 strang(St,[[428,910,60],[424,800,56],[420,690,46],[424,580,50],[412,480,46],[410,400,34],[414,350,12]],{nass:1.08,trock:.3,s:23});
 strang(St,[[372,910,48],[388,838,46],[402,760,42],[398,680,38],[388,606,40],[392,520,46],[400,440,42],[402,390,24],[406,350,6]],{nass:1.12,trock:.3,s:33});
 // Wurzelanlauf
 strang(St,[[268,912,34],[290,872,30],[310,828,26],[328,780,24],[342,730,20],[352,690,8]],{nass:1.1,trock:.3,s:41});
 strang(St,[[322,912,50],[336,850,46],[354,780,42],[372,706,38],[378,640,32],[370,580,26],[372,530,8]],{nass:1.14,trock:.3,s:43});
 strang(St,[[296,905,16],[318,846,20],[337,784,24],[351,716,32],[360,640,36],[364,566,38],[366,494,42],[370,430,44],[378,385,34],[388,345,14]],{nass:1.18,trock:.26,s:47});
 // Rinde: viele kurze Furchen laufen mit dem Strang und drehen sich langsam um ihn
 const zr=zufall(77),rinde=(Bs,p,n,o2={})=>{const{von=0,bis=1,u0=-.44,u1=.4,dreh=.22,w=2.2,l=90,dunkel=.35,s=1}=o2,K=kurve(p,3),N=K.length-1;for(let k=0;k<n;k++){const r=zr(),u=mix(u0,u1,zr()),len=l*(.45+zr()*.9)/3,a=Math.round(mix(von,bis,zr())*N),d=dreh*(.5+zr()),sch=zr()<dunkel,b=w*(.35+.9*zr()*(1-.5*(u+.5))),P=[];for(let m=0;m<=6;m++){const j=Math.round(a+len*m/6);if(j<2||j>N-2)continue;const c=K[j],e=K[j+2],f=K[j-2],t=Math.hypot(e[0]-f[0],e[1]-f[1])||1,uu=kl(u+d*(m/6-.5)+.1*(n2(j/9+k*3.3,s)-.5),-.46,.46)*c[2];P.push([c[0]-(e[1]-f[1])/t*uu,c[1]+(e[0]-f[0])/t*uu,Math.max(.3,b*Math.sin(Math.PI*(.06+.88*m/6)))])}if(P.length<4)continue;
   if(sch)riss(Bs,P.map(q=>[q[0]+1,q[1],q[2]*.55]),s+k,0);else if(b<1.1)riss(Bs,P,s+k,1);else furche(Bs,P,s+k,{nass:.9+.35*r,borst:.8})}};
 // Astnarbe: schmaler Spalt in der Faser, helle Lippe zum Licht
 const narbe=(Bs,X,Y,r,h,w,s)=>{const C=Math.cos(w),Q=Math.sin(w),g=(a,b,d)=>[X+a*r*C-b*h*Q,Y+a*r*Q+b*h*C,d];for(const B of Bs){B.zug([g(.1,-1.5,.6),g(-.5,-.8,r*1.1),g(-.6,0,r*1.7),g(-.1,.8,r*1.2),g(.5,1.7,.6)],{weg:1,nass:1,trock:.1,borst:.9,rau:.6,s});B.zug([g(.5,-1.1,.5),g(.2,-.5,r*.95),g(.1,.1,r*1.35),g(.4,.7,r*.8),g(.8,1.2,.5)],{nass:1.5,trock:.1,borst:.35,rau:.4,s:s+3})}};
 // Ast: wächst aus dem Stamm, unterer Strang trägt, oberer dreht sich darum
 strang(Be,ASTP,{nass:1.08,trock:-.04,s:53,luft:3,licht:.5,lage:-.5,seite:.7});
 rinde(Be,ASTP.slice(0,7),30,{s:300,l:70,w:2.6,dreh:.35});
 rinde(Be,ASTP.slice(9),22,{s:400,l:34,w:1.5,dreh:.5});
 // Zug aus dem Stamm unter den Ast, Zug aus der Gabel auf den Ast
 strang(Be,[[372,720,8],[362,650,22],[356,570,27],[352,490,25],[352,420,23],[350,362,20],[341,308,17],[328,268,13],[312,239,9],[296,221,3]],{nass:1.12,trock:.2,s:59,luft:3});
 strang(Be,[[418,470,16],[408,390,24],[396,322,22],[380,274,18],[359,241,13],[334,217,9],[308,204,4],[290,199,1.5]],{nass:1.04,trock:.25,s:61,luft:3});
 rinde(St,[[378,850,40],[362,650,30],[356,570,27],[352,490,25],[352,420,23],[350,362,20],[340,308,13]],12,{s:500,l:80,w:1.9});
 rinde(St,[[418,470,16],[408,390,24],[396,322,22],[380,274,18],[359,241,13],[334,217,9]],7,{s:520,l:50,w:1.6});
 // Stamm: Furchen in den Strängen und in der Wurzel
 rinde(St,[[296,905,30],[318,846,30],[337,784,32],[351,716,36],[360,640,40],[366,566,42],[372,494,46],[378,430,46]],34,{s:600,l:110,w:2.5});
 rinde(St,[[350,905,60],[366,820,56],[384,740,50],[390,640,48],[392,540,48],[396,440,48]],34,{s:700,l:120,w:2.8});
 rinde(St,[[408,230,30],[401,150,26],[399,60,22],[402,-10,20]],14,{s:800,l:80,w:1.7});
 // Astnarben, Höhlung
 narbe(St,360,452,4.5,11,.1,31);narbe(St,349,742,4,10,.42,37);narbe(St,391,300,4,9,-.15,39);
 for(const B of St){B.zug([[380,668,1],[373,640,9],[369,612,16],[372,586,17],[380,560,11],[389,538,1]],{weg:1,nass:.98,trock:.1,borst:.9,rau:.6,s:5});B.zug([[384,660,2],[378,638,11],[374,612,18],[377,587,18],[384,562,11],[390,544,2]],{weg:nacht?1:0,nass:1.5,trock:.05,borst:.25,rau:.3,s:6})}
 for(const[p,w]of[[[[365,666,.3],[361,632,1.5],[361,598,1.8],[366,566,1.3],[375,540,.3]],0],[[[371,662,.3],[366,630,1.4],[365,602,1.7],[369,574,1.3],[377,552,.3]],1]])riss(St,p,66+w,w^(nacht?1:0));
 // Schatten des Stoffs auf dem Ast: rechts breit, links schmal
 const kante=(x,d,w,z2)=>{w=d<0?-w:w;const r=astB(x)/2,y=astY(x),P=[];for(let k=0;k<=6;k++){const th=mix(.12,1.45,k/6),z=r*Math.sin(th);P.push([x-z*SP+d,y-r*.6*Math.cos(th)*CF+z*SF,Math.abs(w)*(.5+.5*k/6)])}for(const B of Be)B.zug(P.map(p=>[p[0]-w*.2,p[1],p[2]*.6]),{weg:nacht?1:0,nass:1.2,trock:.2,borst:.5,rau:.5,s:z2,ton:.95});for(const B of Be)for(let k=0;k<5;k++)B.zug([0,1,2].map(i=>{const p=P[Math.min(6,k+1)],X=p[0]-2+i*w*.62*(.7+.6*zr()),f=astY(X)-astY(p[0]);return[X,p[1]+f,i==2?.5:2.6-.8*i]}),{weg:nacht?1:0,nass:1.15,trock:.4,borst:.7,rau:.6,s:z2+k})};
 for(const B of Be)B.zug([[294,astY(294)-astB(294)*.34,6],[306,astY(306)-astB(306)*.35,7],[317,astY(317)-astB(317)*.36,5],[328,astY(328)-astB(328)*.37,1]],{nass:1.3,trock:.6,borst:.5,rau:.5,s:95,kant:.3});
 kante(CX+150*KB,4,9,91);kante(CX-150*KB,-3,6,92);
 return{S,L,U}};

/* ---------- Laub: jedes Blatt einzeln gesetzt ---------- */
const BL=.44; // Maßstab der Blattstempel
const blaetter=(q,c,grund,nacht,z)=>{const St={v:[],h:[],f:[],u:[],l:[],o:[]},Q=q*BL;
 const papier=(C,p,mm)=>{const k=C.getContext('2d');k.setTransform(Q,0,0,Q,0,0);k.globalCompositeOperation='destination-over';k.fillStyle=grund;k.beginPath();const o=kurve(p.slice(1),3),e=f=>o.map(r=>[r[0],r[1]+f*(r[2]/2+mm*.5*Math.min(1,r[2]/5))]);e(-1).concat(e(1).reverse()).forEach((r,i)=>i?k.lineTo(...r):k.moveTo(...r));k.fill()};
 const mach=(art,i)=>{const L=118,H=52,S=new Blatt(L+8,H,Q,0,0),y=H/2,k=(z()-.5)*20,b=17.5+z()*4,P=w=>[[3,y,1.6*w],[13,y+k*.12,2.2*w+.6],[26,y+k*.45,b*.55*w],[50,y+k*.95,b*.98*w],[74,y+k*.95,b*.84*w],[97,y+k*.55,b*.42*w],[L,y+k*.05,.6]],rand=sg=>P(1).map(r=>[r[0],r[1]+sg*r[2]/2,2]),ader=w=>[[10,y+k*.1,w],[50,y+k*.95,w*.9],[97,y+k*.6,w*.5],[112,y+k*.2,.5]];
  if(art=='v'){S.zug(P(1),{nass:1.25-.14*z(),trock:.2+.4*z(),borst:.4,rau:.5,s:i*3+1,kant:.3});if(i%3)S.feder(ader(2.1),{weg:1,ton:.9,rau:.5,s:i})}
  if(art=='h'){const o=k>0?-1:1;S.zug(P(1).map(r=>[r[0],r[1]-o*r[2]*.25,r[2]*.52+.4]),{nass:1.25,trock:.25,borst:.3,rau:.45,s:i*5+2,kant:.3});S.feder(rand(o),{ton:.95,s:i+3});S.zug(P(1).map(r=>[r[0],r[1]+o*r[2]*.24,r[2]*.34]),{nass:.7,trock:.3,borst:.6,rau:.75,ton:.6,s:i+9})}
  if(art=='f'){S.feder(rand(1),{s:i+1});S.feder(rand(-1).map((r,j)=>[r[0],r[1],r[2]*(j<5?1.5:1)]),{s:i+2});S.feder(ader(1.7),{s:i+4});for(let j=0;j<7;j++){const u=24+j*10.5,mm=P(1),r=kurve(mm,3).reduce((a,e)=>Math.abs(e[0]-u)<Math.abs(a[0]-u)?e:a);S.feder([[u,r[1]+.5,1.2],[u+6,r[1]-r[2]*.22,1.1],[u+12,r[1]-r[2]*.36,.6]],{ton:.75,s:j+i})}}
  if(art=='u'){ // umgeschlagen: dunkle Oberseite läuft unter die helle, zur Spitze gedrehte Unterseite
   const o=i%2?1:-1,A=P(1);S.zug(A.slice(0,5).map((r,j)=>[r[0],r[1],r[2]*(j==4?.5:1)]),{nass:1.3,trock:.15,borst:.3,rau:.45,s:i*7+5,kant:.3});
   const m=[[34,y+k*.6+o*b*.36,1],[52,y+k*.95+o*b*.12,b*.5],[72,y+k+o*b*.06,b*.72],[94,y+k*.6,b*.44],[L,y+k*.05,1]];S.zug(m.map(r=>[r[0],r[1],r[2]*1.15+1.6]),{weg:1,nass:1.5,trock:0,borst:.1,rau:.1,s:i,kant:0});for(const g of[-1,1])S.feder(m.map(r=>[r[0],r[1]+g*r[2]/2,2]),{s:i+g+4});S.feder(m.slice(1).map(r=>[r[0],r[1],1.5]),{s:i+12});S.zug(m.map(r=>[r[0],r[1]+o*r[2]*.28,r[2]*.3]),{nass:.72,trock:.2,borst:.6,rau:.75,ton:.55,s:i+15})}
  if(art=='l'){const a=P(1.15);S.lavur([a.map(r=>[r[0],r[1]-r[2]/2]).concat(a.map(r=>[r[0],r[1]+r[2]/2]).reverse())],{ton:nacht?.16:.17,rand:nacht?.18:.22,r:3.5,fleck:.6,s:i+2})}
  const C=S.bild(c);C.ax=3;C.ay=y;if(art!='l')papier(C,P(1),4);return knapp(C,Q)};
 for(let i=0;i<9;i++)St.v.push(mach('v',i));for(let i=0;i<5;i++)for(const a of'hful')St[a].push(mach(a,i));
 for(let i=0;i<4;i++){const S=new Blatt(62,38,Q,0,0);S.feder([[1,19,2.6],[12,18+z()*3,2],[24,19,2.6]],{s:i});const ol=24+i%2*2.5,a=[];for(let e=0;e<=14;e++){const u=e/14;a.push([22+u*34,19,Math.max(1,ol*Math.sqrt(Math.max(0,1-Math.pow(Math.abs(u*2-.94)/1.06,2.3)))+(u>.95?1.2:0))])}S.zug(a,{nass:1.35,trock:.1,borst:.2,rau:.4,licht:1.3,lage:i%2?-.45:.42,s:i+31,rund:1});const C=S.bild(c);C.ax=1;C.ay=19;papier(C,a,4);St.o.push(knapp(C,Q))}
 return St};
// Zweig: eigenes Bild, dreht um seinen Ansatz; Blätter gegenständig, jedes mit eigener Drehung, Länge und Ansicht
const zweige=(q,c,z,Z)=>Z.map((a,ai)=>{const K=kurve(a.p,1.5),x0=Math.min(...a.p.map(r=>r[0]))-6,y0=Math.min(...a.p.map(r=>r[1]))-6,L=new Blatt(Math.max(...a.p.map(r=>r[0]))+6-x0,Math.max(...a.p.map(r=>r[1]))+6-y0,q,x0,y0),B=[],O=[];
 L.zug(a.p,{nass:1.25,trock:.25,borst:.4,rau:.5,s:ai*7+4});const n=a.n;
 for(let i=0;i<=n;i++){const u=a.von+(1-a.von)*i/n,j=Math.min(K.length-1,Math.round(u*(K.length-1))),k=K[j],k0=K[Math.max(0,j-6)],w=Math.atan2(k[1]-k0[1],k[0]-k0[0]),g=a.g*(1-.28*Math.pow(i/n,2));
  if(i==n){B.push({x:k[0],y:k[1],w:w+(z()-.5)*.2,f:g*.9,p:.9,art:'v'});if(z()<.6)B.push({x:k[0],y:k[1],w:w+.34*(z()<.5?-1:1),f:g*.66,p:.7,art:'f'});continue}
  for(const sd of[-1,1]){const r=z(),art=r<.5?'v':r<.65?'h':r<.83?'f':'u',sp=.5+.5*z()-(i/n)*.15,X=k[0]-sd*Math.sin(w)*k[2]*.3+(sd>0?Math.cos(w)*2:0),Y=k[1]+sd*Math.cos(w)*k[2]*.3+(sd>0?Math.sin(w)*2:0);if(a.ohne&&a.ohne(i,sd)){z();z();z();continue}
   let ww=w+sd*sp;ww+=.16*Math.cos(ww)*(z()+.2);B.push({x:X,y:Y,w:ww,f:g*(.78+.4*z()),p:(z()<.3?.5:.8)+.25*z(),art});if(z()<.2&&!a.klar)B.push({x:k[0],y:k[1],w:w+sd*(sp+.55),f:g*1.15,p:1,art:'l'})}
  if((a.o||[]).includes(i))for(let m=0;m<1+(i&1);m++)O.push({x:k[0],y:k[1],w:Math.PI/2+(m?-.45:.3)*(z()+.5),f:1+.2*z(),n:(z()*4)|0,ph:z()*TAU})}
 for(const b of B){b.n=(z()*99)|0;b.ph=z()*TAU}B.sort((a,b)=>'lfhuv'.indexOf(a.art)-'lfhuv'.indexOf(b.art));return{B,O,holz:knapp(L.bild(c),q),px:a.p[0][0],py:a.p[0][1],frei:a.frei||0,vorn:a.vorn,ph:ai*1.7,d:(a.d||0)+Math.abs(a.p[0][0]-390)*.5+40}});
const zweigmalen=(x,q,T,St,W,t,dy)=>{const v=T.frei?0:dy(T.px),gT=W(T.d+30),A=gT*.045*Math.sin(t*.95+T.ph)+.008*Math.sin(t*.5+T.ph),ca=Math.cos(A),sa=Math.sin(A),
 set=(X,Y,w,f,p)=>{const dx=X-T.px,dz=Y-T.py,C=Math.cos(w+A)*q*f,S=Math.sin(w+A)*q*f;x.setTransform(C,S,-S*p,C*p,(T.px+dx*ca-dz*sa)*q,(T.py+v+dx*sa+dz*ca)*q)},
 blatt=b=>{const r=Math.hypot(b.x-T.px,b.y-T.py),g=W(T.d+r*1.5),k=St[b.art],c=k[b.n%k.length],w=b.w+g*(.2*Math.sin(t*1.35-r*.02+b.ph*.35)+.09*Math.sin(b.ph))+.022*Math.sin(t*.6+b.ph);set(b.x,b.y,w,b.f*BL,b.p*(1+.12*g*Math.sin(t*1.7+b.ph)));druck(x,c,-c.ax,-c.ay)};
 let i=0;for(;i<T.B.length&&T.B[i].art=='l';i++)blatt(T.B[i]);set(T.holz.ox,T.holz.oy,0,1,1);druck(x,T.holz,0,0);
 for(const o of T.O){const g=W(T.d+30);set(o.x,o.y,o.w-A+g*.2*Math.sin(t*1.5+o.ph)+.015*Math.sin(t*.8+o.ph),o.f*BL,1);const c=St.o[o.n];druck(x,c,-c.ax,-c.ay)}for(;i<T.B.length;i++)blatt(T.B[i])};

// Zweige; im Abschnitt unter dem Teppich (x 90 bis 320) entspringt keiner
const ZWEIGE=[
 {p:[[340,-14,5],[300,8,4.2],[262,34,3.2],[226,52,2.2],[204,72,1]],n:7,g:.95,von:.05,frei:1,o:[2,4]},
 {p:[[398,92,5.5],[366,80,4.6],[332,84,3.6],[298,100,2.6],[270,122,1.2]],n:7,g:1,von:.14,frei:1,o:[2,5]},
 {p:[[30,227,3.6],[33,205,3],[45,182,2.3],[66,160,1]],klar:1,n:5,g:.86,von:.22,o:[2]},
 {p:[[14,232,3.2],[2,244,2.6],[-8,268,1.8],[-12,300,1]],klar:1,n:4,g:.9,von:.2},
 {p:[[402,34,5],[384,64,4],[370,100,3],[362,138,1.2]],n:6,g:.95,von:.1,frei:1,klar:1,vorn:1,o:[3]}];
/* ---------- Tasbih, klein und von der Seite: geschlossene Kette quer über den Ast gelegt ---------- */
const KX=58,KSP=.62,SY=186,SH=372,OX=150,OH=200; // SY..SH: Höhe, in der etwas hinter dem Stamm liegen kann
const kettenlauf=(R)=>{const r0=astB(KX)/2+R+.5,D=R*2+.2,sch=3,ende=1.6,ges=33*D+2*sch+2*ende;let a=50;const b=27;
 const bau=a=>{const P=[],n=60,wf=y=>(4.1+2.4*Math.sin(Math.PI*kl(y/a)))*Math.pow(Math.max(0,1-Math.pow(kl(y/a),7)),.6),wr=y=>(4.1+.9*Math.sin(Math.PI*kl(y/b)))*Math.sqrt(Math.max(0,1-Math.pow(kl(y/b),4)));
  const bogen=(x,v)=>{for(let k=0;k<=24;k++){const th=v*(Math.PI/2-k/24*Math.PI);P.push([x,-r0*Math.cos(th),r0*Math.sin(th)])}};
  for(let k=0;k<=n;k++){const y=a*Math.sin((1-k/n)*Math.PI/2);P.push([-wf(y),y,r0])}bogen(-4.1,1);for(let k=0;k<=n;k++){const y=b*Math.sin(k/n*Math.PI/2);P.push([-wr(y),y,-r0])}for(let k=0;k<=n;k++){const y=b*Math.cos(k/n*Math.PI/2);P.push([wr(y),y,-r0])}bogen(4.1,-1);for(let k=0;k<=n;k++){const y=a*Math.sin(k/n*Math.PI/2);P.push([wf(y),y,r0])}
  const l=[0];for(let i=1;i<P.length;i++)l[i]=l[i-1]+Math.hypot(P[i][0]-P[i-1][0],P[i][1]-P[i-1][1],P[i][2]-P[i-1][2]);return{P,l}};
 let w;for(let i=0;i<8;i++){w=bau(a);a+=(ges-w.l[w.l.length-1])/2}w=bau(a);
 const bei=d=>{let i=w.l.findIndex(v=>v>=d);if(i<0)i=w.l.length-1;i=Math.max(1,i);const f=(d-w.l[i-1])/((w.l[i]-w.l[i-1])||1),p=w.P[i-1],q=w.P[i];return{x:mix(p[0],q[0],f),y:mix(p[1],q[1],f),z:mix(p[2],q[2],f)}};
 const L=[];let d=ende;for(let i=0;i<33;i++){if(i==11||i==22){L.push({...bei(d+sch/2),sch:1,v:bei(d),n:bei(d+sch)});d+=sch}L.push({...bei(d+D/2),i});d+=D}
 for(const p of L)p.hint=p.z<0&&Math.atan2(p.z,-p.y)<-.35||p.z<-r0*.9;const F=[];for(let k=0;k<=120;k++){const p=bei(ges*k/120);p.hint=p.z<-r0*.35;F.push(p)}return{L,F,a,b,r0,R}};

/* ---------- Bild ---------- */
STILE.push({id:'tusche-ast',n:'Am Ast (Tusche)',d:'Gebetsteppich und Tasbih über dem dünnen Ast eines alten Olivenbaums. Die Stimme geht als Wind durch den Stoff.',
 h:n=>texte(n?'#f2eeea':'#171514',n?'#b8b2ad':'#4f4a47',690),
 f(x,t,l,nacht,mem,q){const F=nacht?'#ebe6dc':'#171514',G=nacht?'#0d0b0b':'#f5f4f2',A=nacht?'#d8475a':'#a81c34';
  neu(mem,nacht,q,()=>{const c=hex(F),z=zufall(29),H=holzbild(q,c,nacht,G);
   const lage=(B,cut)=>{for(let i=0;i<B.a.length;i++){const v=1-B.a[i];if(v<1)B.a[i]=1-v*Math.sqrt(v)}const C=B.bild(c),k=C.getContext('2d');k.globalCompositeOperation='destination-over';k.setTransform(q,0,0,q,-B.ox*q,-B.oy*q);k.fillStyle=G;
     for(const K of H.U){const a=[],b=[];K.forEach((p,i)=>{const e=K[Math.min(K.length-1,i+1)],f=K[Math.max(0,i-1)],l=Math.hypot(e[0]-f[0],e[1]-f[1])||1,w=p[2]*.47;a.push([p[0]-(e[1]-f[1])/l*w,p[1]+(e[0]-f[0])/l*w]);b.push([p[0]+(e[1]-f[1])/l*w,p[1]-(e[0]-f[0])/l*w])});k.beginPath();a.concat(b.reverse()).forEach((p,i)=>i?k.lineTo(...p):k.moveTo(...p));k.fill()}
     k.globalCompositeOperation='source-over';cut(k);return C};
   const stamm_=lage(H.S,k=>k.clearRect(200,0,ANG-200.5,300)),ast=lage(H.L,()=>0);
   const grund=leer(142,874,q),gk=grund.getContext('2d',{alpha:false});gk.fillStyle=G;gk.fillRect(0,0,grund.width,grund.height);gk.drawImage(stamm_,0,-4*q);const stamm=leer(104,SH-SY,q);stamm.getContext('2d').drawImage(stamm_,-38*q,-(SY+4)*q);
   const stammo=leer(142,OH,q);stammo.getContext('2d').drawImage(stamm_,0,-4*q);const ob=leer(402-OX,OH,q),ox=ob.getContext('2d',{alpha:false});
   const tex=webe(q,nacht),B=puffer(58,172,300,408,q),Bh=puffer(236,176,112,190,q);
   const St=blaetter(q,c,G,nacht,z),Zw=zweige(q,c,z,ZWEIGE);
   const r=kettenlauf(2.85),PR=5.2,Ps=[...Array(11)].map((_,i)=>perle(q*.62,c,G,nacht,PR,i,z));for(const p of r.L){p.ph=z()*TAU;if(!p.sch)Object.assign(p,{a:Ps[p.i%11].a,b:Ps[p.i%11].b})}
   const Fr=[];for(let i=0;i<58;i++)Fr.push({u:(i+.5)/58,l:20+z()*7,ph:z()*TAU,n:(z()-.5)*.16,b:[z()-.5,z()-.5,z()-.5,z()-.5]});
   const im=[0,1].map(n=>imamSt(q*.4,c,n)),alle=[...Object.values(St).flat(),...Zw.map(T=>T.holz),...Ps.flatMap(p=>[p.a,p.b]),...im],at=bogen(alle);for(const a in St)St[a]=St[a].map(at);for(const T of Zw)T.holz=at(T.holz);for(const p of r.L)if(!p.sch){p.a=at(p.a);p.b=at(p.b)}
   return{grund,stamm,stammo,ob,ox,to:1e9,ast,tex,B,Bh,M:netz(),St,Zw,r,PR,Fr,im:im.map(at),qu:quasteSt(q*.42,hex(A),z,34,2.1),
    L0:nacht?tafel([27,20,20],[7,5,5],[200,54,70],[74,12,24],[240,234,224],[124,112,106]):tafel([253,252,249],[138,136,143],[178,30,52],[84,9,26],[24,19,20],[10,6,8]),
    L1:nacht?tafel([20,15,15],[5,4,4],[120,32,44],[48,9,17],[140,132,124],[62,55,52]):tafel([196,193,192],[112,109,114],[128,26,42],[66,10,23],[34,28,29],[12,8,10])}});
  const W=welle(mem,t,.005),{B,Bh,M,tex,Zw,St,r}=mem,eins=()=>x.setTransform(q,0,0,q,0,0),N1=NU+1;
  const fed=W(120)*3.4*Math.sin(t*1.3)+.9*Math.sin(t*.6),dy=X=>X>=ANG?0:Math.pow((ANG-X)/ANG,1.5)*fed;
  const TL_=nacht?'#090607':'#171312';
  x.setTransform(1,0,0,1,0,0);x.fillStyle=G;x.fillRect(0,0,260*q,874*q);x.drawImage(mem.grund,260*q,0);eins();
  // 1. hintere Zweige
  // Zweige oben sitzen am Stamm, liegen hinter und vor ihm und berühren sonst nichts: eigener Bogen, jedes zweite Bild neu
  {const k=mem.ob,y=mem.ox;if(!(t>=mem.to&&t-mem.to<.03)){mem.to=t;y.setTransform(1,0,0,1,0,0);y.fillStyle=G;y.fillRect(0,0,k.width,k.height);y.drawImage(mem.grund,(260-OX)*q,0);const vs=(a,b,c,d,e,f)=>y.setTransform(a,b,c,d,e-OX*q,f),Y={setTransform:vs,drawImage:(...a)=>y.drawImage(...a)};for(const T of Zw)if(T.frei&&!T.vorn)zweigmalen(Y,q,T,St,W,t,dy);y.setTransform(1,0,0,1,0,0);y.drawImage(mem.stammo,(260-OX)*q,0);for(const T of Zw)if(T.vorn)zweigmalen(Y,q,T,St,W,t,dy)}x.setTransform(1,0,0,1,0,0);x.drawImage(k,OX*q,0)}
  for(const T of Zw)if(!T.frei)zweigmalen(x,q,T,St,W,t,dy);eins();
  // 2. Rückseite des Teppichs und hinterer Teil der Kette
  bewege(M.v,t,W,dy);bewege(M.h,t,W,dy);const dk=deckt(M.v);
  const fransen=(m,B,vis)=>{const J=m.nv*N1,g=W(360),hi=!m.vorn;x.fillStyle=hi?(nacht?'#8b837b':'#5b5657'):F;for(const f of mem.Fr){const u=f.u*NU,i=u|0,k=u-i,X=mix(m.X[J+i],m.X[J+i+1],k),Y=mix(m.Y[J+i],m.Y[J+i+1],k)+2,Z=mix(m.Z[J+i],m.Z[J+i+1],k);if(!vis(X,Y-4,Z))continue;const lag=g*.42*Math.sin(t*1.1-4.3+f.u*1.2)+.05*Math.sin(t*.55-2.6)+f.n;
     x.beginPath();for(let n=0;n<4;n++){const a=Math.PI/2-lag*.6+(n-1.5)*.1+f.b[n]*.1,a2=Math.PI/2-lag*1.7+(n-1.5)*.07+f.b[n]*.28,l=f.l*(.9+f.b[n]*.25)*(hi?.6:1),w=.85+f.b[n]*.4,X1=X+Math.cos(a)*l*.5,Y1=Y+Math.sin(a)*l*.5,X2=X1+Math.cos(a2)*l*.5,Y2=Y1+Math.sin(a2)*l*.5;x.moveTo(X-w,Y);x.quadraticCurveTo(X1-w,Y1,X2-.2,Y2);x.lineTo(X2+.2,Y2);x.quadraticCurveTo(X1+w,Y1,X+w,Y);x.closePath()}
     x.moveTo(X+1.7,Y+2.6);x.ellipse(X,Y+2.6,1.7,2.1,0,0,TAU);x.fill()}};
  const zieh=(p,w,f)=>{if(p.length<3)return;const A=[],B=[];for(let i=0;i<p.length;i++){const a=p[Math.max(0,i-1)],b=p[Math.min(p.length-1,i+1)],l=Math.hypot(b[0]-a[0],b[1]-a[1])||1,e=w*f(i/(p.length-1),i)*p[i][2]/2;A.push([p[i][0]-(b[1]-a[1])/l*e,p[i][1]+(b[0]-a[0])/l*e]);B.push([p[i][0]+(b[1]-a[1])/l*e,p[i][1]-(b[0]-a[0])/l*e])}x.beginPath();x.moveTo(...A[0]);for(let i=1;i<A.length-1;i++)x.quadraticCurveTo(...A[i],(A[i][0]+A[i+1][0])/2,(A[i][1]+A[i+1][1])/2);x.lineTo(...A[A.length-1]);for(let i=B.length-1;i>0;i--)x.quadraticCurveTo(...B[i],(B[i][0]+B[i-1][0])/2,(B[i][1]+B[i-1][1])/2);x.lineTo(...B[0]);x.fill()};
  Bh.D.fill(0);Bh.Z.fill(-1e9);raster(Bh,tex,M.h,TF,mem.L1,dk);Bh.cx.putImageData(Bh.im,0,0);
  fransen(M.h,Bh,(X,Y)=>{const k=kl(Y/4|0,0,199);return X>dk.R[k]});x.drawImage(Bh.cv,Bh.ox,Bh.oy,Bh.w/q,Bh.h/q);
  {const m=M.h,p=[];x.fillStyle=TL_;for(let j=NR;j<=m.nv;j++){const o=j*N1+NU;p.push([m.X[o],m.Y[o],1])}zieh(p,1.5,(f,k)=>.6+.8*n2(k/3,5))}
  const ay=astY(KX)+dy(KX),gv=W(400),sv=gv*.15*Math.sin(t*1.15+.4)+.016*Math.sin(t*.7),sh=gv*.11*Math.sin(t*1.15+1.5)+.014*Math.sin(t*.7+1),
   ort=p=>{const u=Math.max(0,p.y),th=p.z<0?sh:sv,b=gv*1.1*Math.sin(t*1.7-u*.05)*Math.min(1,u/40);return[KX+p.x-p.z*KSP+u*th+b+(p.z<0?u*.05:0),ay+p.y+p.z*SF-u*th*th*.5]};
  const kette=hint=>{x.globalAlpha=1;eins();x.strokeStyle=hint?(nacht?'#7b746c':'#8e8a88'):F;x.lineWidth=.9;x.lineJoin='round';x.beginPath();let an=0;for(const p of r.F){if(!!p.hint!=hint){an=0;continue}const o=ort(p);an?x.lineTo(...o):x.moveTo(...o);an=1}x.stroke();
   const s=r.R/mem.PR,H=mem.PR+3,P=r.L.filter(p=>!!p.hint==hint).sort((a,b)=>hint?b.y-a.y:a.z-b.z||a.y-b.y);
   for(const p of P){const o=ort(p),g=W(410+Math.max(0,p.y)*2.2),n=sm(kl((g-.1)*1.9)),al=hint?(nacht?.5:.52):1;if(p.sch){if(hint&&p.y<0)continue;const a=ort(p.v),b=ort(p.n),w=Math.atan2(b[1]-a[1],b[0]-a[0]);eins();x.translate(o[0],o[1]);x.rotate(w);x.fillStyle=G;x.fillRect(-1.5,-3.9,3,7.8);x.globalAlpha=hint?.55:1;x.fillStyle=A;x.beginPath();x.ellipse(0,0,1.05,3.3,0,0,TAU);x.fill();x.globalAlpha=1;continue}
    if(hint){eins();x.fillStyle=G;x.beginPath();x.arc(o[0],o[1],r.R+.5,0,TAU);x.fill()}for(const[k,a]of[[p.a,al],[p.b,n*al]]){if(a<.03)continue;x.globalAlpha=a;setz(x,q,o[0],o[1],0,s);druck(x,k,-H,-H)}x.globalAlpha=1}eins()};
  kette(true);
  // 3. Ast und Stamm
  {const k=mem.ast,X0=-26,b=Math.round(16*q),n=Math.round((ANG+1-X0)*q);for(let X=0;X<n;X+=b){const w=Math.min(b,n-X),a=X0+X/q,d0=dy(a),d1=dy(a+w/q);x.setTransform(1,(d1-d0)*q/w,0,1,X0*q+X,166*q+d0*q);x.drawImage(k,X,0,w,k.height,0,0,w,k.height)}x.setTransform(1,0,0,1,0,0);x.drawImage(mem.stamm,298*q,SY*q);eins()}
  // 4. Oberseite und Vorderseite des Teppichs
  let bx0=1e9,bx1=0,by0=1e9,by1=0;for(let i=0;i<M.v.X.length;i++){const a=M.v.X[i],b=M.v.Y[i];if(a<bx0)bx0=a;if(a>bx1)bx1=a;if(b<by0)by0=b;if(b>by1)by1=b}bx0=kl(Math.floor((bx0-B.ox-2)*q),0,B.w);bx1=kl(Math.ceil((bx1-B.ox+2)*q),0,B.w);by0=kl(Math.floor((by0-B.oy-2)*q),0,B.h);by1=kl(Math.ceil((by1-B.oy+2)*q),0,B.h);const bw=bx1-bx0,bh=by1-by0;
  B.D.fill(0,by0*B.w,by1*B.w);B.Z.fill(-1e9,by0*B.w,by1*B.w);raster(B,tex,M.v,TF,mem.L0);B.cx.putImageData(B.im,0,0,bx0,by0,bw,bh);
  const sicht=(X,Y,Z)=>{const a=((X-B.ox)*q)|0,b=((Y-B.oy)*q)|0;return a<0||b<0||a>=B.w||b>=B.h||B.Z[b*B.w+a]<=Z+2};
  {const m=M.v,nv=m.nv,X=m.X,Y=m.Y,Z=m.Z,L=[];
   fransen(m,B,sicht);
   // Stoffdicke an der rechten, offenen Seite
   {const a=[],b=[];for(let j=2;j<=nv;j++){const o=j*N1+NU,d=(j<3?.8:2.1)*(.9+.25*n2(j/4,3));a.push([X[o]-.6,Y[o]]);b.push([X[o]+d,Y[o]-(j<3?-.3:.4),j<3?.4:1])}x.fillStyle=nacht?'#3a2c2b':'#aaa5a2';x.beginPath();a.concat(b.slice().reverse()).forEach((p,i)=>i?x.lineTo(p[0],p[1]):x.moveTo(p[0],p[1]));x.fill();x.fillStyle=TL_;zieh(b,1,(f,k)=>.6+.7*n2(k/3,9))}
   x.setTransform(1,0,0,1,0,0);x.drawImage(B.cv,bx0,by0,bw,bh,B.ox*q+bx0,B.oy*q+by0,bw,bh);eins();
   for(let j=NR+1;j<=nv;j++)for(let i=1;i<NU;i++){const o=j*N1+i,a=X[o]-X[o-1],b=X[o+1]-X[o];if((a>0)===(b>0))continue;let tief=0;for(let k=1;k<9&&i+k<=NU&&i-k>=0;k++)tief=Math.max(tief,a>0?X[o]-X[o+k]:X[o-k]-X[o]);if(!sicht(X[o],Y[o],Z[o]))continue;if(a>0?Z[o]<Z[o+1]:Z[o]<Z[o-1])continue;let g=L.find(l=>l.j==j-1&&Math.abs(l.i-i)<4);if(!g)L.push(g={p:[]});g.j=j;g.i=i;g.p.push([X[o],Y[o],Math.min(1,tief/5)])}
   x.fillStyle=TL_;L.forEach((g,n)=>zieh(g.p,nacht?2.6:2.2,(f,i)=>Math.pow(Math.sin(Math.PI*(.08+.84*f)),.6)*(.65+.7*n2(i/3,n*3+1))));
   x.fillStyle=nacht?'#4a1a20':TL_;{const p=[];for(let j=0;j<=nv;j++){const o=j*N1;if(sicht(X[o],Y[o],Z[o]))p.push([X[o],Y[o],1])}zieh(p,1.7,(f,k)=>.6+.8*n2(k/3,2))}
   x.fillStyle=TL_;const p=[];for(let i=0;i<=NU;i++){let b=1e9,bj=0;for(let j=0;j<6;j++)if(Y[j*N1+i]<b){b=Y[j*N1+i];bj=j}p.push([X[bj*N1+i],b+.2,1])}zieh(p,1.4,(f,k)=>.5+.9*n2(k/4,7))}
  // 5. vorderer Teil der Kette, liegt auf dem Ast
  kette(false);
  {const io=ort({x:0,y:r.a,z:r.r0}),wi=-sv*1.25+.03,s=.215,k=mem.qu,il=58*s,tx=io[0]-Math.sin(wi)*il,ty=io[1]+Math.cos(wi)*il;x.setTransform(1,0,0,1,0,0);x.globalAlpha=1;const f=s*1.05*q/(q*.42);
   for(let y=0;y<k.height;y+=3){const e=y/k.height,d=Math.pow(e,1.5)*(gv*7*Math.sin(t*1.2-e*1.5)+.8*Math.sin(t*.6-e)-wi*28)*q;x.drawImage(k,0,y,k.width,3,tx*q-k.X0*s*1.05*q+d,(ty-12*s)*q+y*f,k.width*f,3*f+.6)}
   const st=(k,a)=>{if(a<.02)return;x.globalAlpha=a;setz(x,q,io[0],io[1],wi,s);druck(x,k,-22,-7)};st(mem.im[0],1);st(mem.im[1],sm(kl((gv-.1)*1.9)));x.globalAlpha=1;eins()}
 }});
window.MAL={zufall,korn,kurve,Blatt,hex,welle,neu,knapp,mal,leer,setz,perle,imamSt,scheibeSt,quasteSt,reihe,bogen,druck,TW,TL,musterbild,webe,tafel,blaetter,zweige,zweigmalen,ZWEIGE,holzbild,n2,sm,kl,mix};
})();
