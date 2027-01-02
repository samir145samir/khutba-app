/* The tree of the start page, as on the first screen of the app: an old olive tree in ink, a woven prayer rug over
   its branch and small prayer beads. The rug is a real net of cloth, drawn anew for every picture; the voice goes
   through it as wind. Everything is painted here with a few tools (brush, pen, wash) from numbers, without pictures.
   Until the first picture is ready the page shows tree-still-*.webp, which are the same drawing at the time T0. */
(()=>{
const TAU=Math.PI*2;
const R=(()=>{const a=new Float32Array(4096);let s=90210;for(let i=0;i<4096;i++){s=(s*1664525+1013904223)>>>0;a[i]=s/4294967296}return a})();
const h2=(i,j)=>R[(i*157+j*1201)&4095],sm=f=>f*f*(3-2*f),kl=(v,a=0,b=1)=>v<a?a:v>b?b:v,mix=(a,b,f)=>a+(b-a)*f;
const n2=(a,b)=>{const i=Math.floor(a),j=Math.floor(b),u=sm(a-i),v=sm(b-j);return mix(mix(h2(i,j),h2(i+1,j),u),mix(h2(i,j+1),h2(i+1,j+1),u),v)};
// Chance that is the same on every visit
const random=s=>()=>{s=(s*1664525+1013904223)>>>0;return s/4294967296};
// Grain of the paper: 0..1, evenly spread, can be tiled
let GRAIN;const grain=()=>{if(GRAIN)return GRAIN;const n=512,a=new Float32Array(n*n),w=(x,y,m,o)=>{const i=Math.floor(x),j=Math.floor(y),u=sm(x-i),v=sm(y-j),g=(p,r)=>h2((p%m)+o,(r%m)+o*3);return mix(mix(g(i,j),g(i+1,j),u),mix(g(i,j+1),g(i+1,j+1),u),v)};
 for(let y=0;y<n;y++)for(let x=0;x<n;x++)a[y*n+x]=w(x/2,y/2,256,0)*.45+w(x/4,y/4,128,31)*.4+w(x/16,y/16,32,77)*.3;
 const H=new Uint32Array(1024);for(const v of a)H[kl(v/1.15*1023|0,0,1023)]++;let c=0;const L=new Float32Array(1024);for(let i=0;i<1024;i++){c+=H[i];L[i]=c/a.length}for(let i=0;i<a.length;i++)a[i]=L[kl(a[i]/1.15*1023|0,0,1023)];return GRAIN=a};
// A curve through points [x, y, width]
const curve=(p,st)=>{const o=[];for(let i=0;i<p.length-1;i++){const a=p[i-1]||p[i],b=p[i],c=p[i+1],d=p[i+2]||c,l=Math.hypot(c[0]-b[0],c[1]-b[1]),n=Math.max(2,Math.ceil(l/st));for(let k=0;k<n;k++){const t=k/n,t2=t*t,t3=t2*t,r=[];for(let m=0;m<3;m++)r[m]=.5*(2*b[m]+(c[m]-a[m])*t+(2*a[m]-5*b[m]+4*c[m]-d[m])*t2+(3*b[m]-a[m]-3*c[m]+d[m])*t3);r[2]=Math.max(.2,r[2]);o.push(r)}}o.push(p[p.length-1].slice());return o};
const TMP=document.createElement('canvas'),TX=TMP.getContext('2d',{willReadFrequently:true});
// One sheet: how much ink lies on every dot
class Sheet{
 constructor(w,h,q,ox=0,oy=0){this.q=q;this.ox=ox;this.oy=oy;this.cw=w;this.ch=h;this.w=Math.ceil(w*q);this.h=Math.ceil(h*q);this.a=new Float32Array(this.w*this.h)}
 _box(p,m){const q=this.q;let a=1e9,b=1e9,c=-1e9,d=-1e9;for(const r of p){const e=(r[2]||0)/2+m;a=Math.min(a,r[0]-e);b=Math.min(b,r[1]-e);c=Math.max(c,r[0]+e);d=Math.max(d,r[1]+e)}a=kl(Math.floor((a-this.ox)*q),0,this.w);b=kl(Math.floor((b-this.oy)*q),0,this.h);c=kl(Math.ceil((c-this.ox)*q),0,this.w);d=kl(Math.ceil((d-this.oy)*q),0,this.h);return[a,b,c-a,d-b]}
 _ink(i,v,cut){this.a[i]=cut?this.a[i]*(1-v):1-(1-this.a[i])*(1-v)}
 // Brush: wet = ink at the start, dry = how fast it runs out, bristle = traces of the hairs, rough = grain of the paper
 brush(p,o={}){const{tone=1,wet=1.15,dry=.7,bristle=.45,rough=.55,s=1,round=0,edge=1,pow=1.4,cut=0,light=0,at=-.35,fine=.5,side=0}=o,q=this.q,K=curve(p,.8/q),n=K.length,[bx,by,bw,bh]=this._box(K,3);if(bw<=0||bh<=0)return this;
  let wm=0,total=0;for(let i=0;i<n;i++){wm=Math.max(wm,K[i][2]*1.07);if(i)total+=Math.hypot(K[i][0]-K[i-1][0],K[i][1]-K[i-1][1])}const J=Math.max(1,Math.ceil(wm*q*1.25)),J1=J+1,n1=Math.ceil(total/46)+2,n9=Math.ceil(total/90)+2,T1=new Float32Array(J1*n1),T2=new Float32Array(J1*n9);
  for(let j=0;j<=J;j++){const u=(-1+2*j/J)*wm;for(let k=0;k<n1;k++)T1[k*J1+j]=(n2(u*fine+s*19+50,k+s)-.5)*bristle*2;for(let k=0;k<n9;k++)T2[k*J1+j]=(n2(u*fine*2.3+s*29+90,k+s*2)-.5)*bristle*.7}
  const D=new Float32Array(bw*bh),lo=new Int32Array(bh).fill(bw),hi=new Int32Array(bh);let len=0;for(let i=0;i<n;i++){const k=K[i],e=K[Math.min(n-1,i+2)],f=K[Math.max(0,i-2)];if(i)len+=Math.hypot(k[0]-K[i-1][0],k[1]-K[i-1][1]);const tx=e[0]-f[0],ty=e[1]-f[1],l=Math.hypot(tx,ty)||1,nx=-ty/l,ny=tx/l,f0=i/n,w=round?k[2]:k[2]*(.93+.14*n2(len/22,s*7.3)),st=Math.max(1,wm/Math.max(w,.3)),r1=1-edge*(.13*n2(len/13,s*3+11)+.09*n2(len/2.3,s*3+21)),r2=1-edge*(.13*n2(len/13,s*3+47)+.09*n2(len/2.3,s*3+57)),load=wet-dry*Math.pow(f0,pow)+.22*(n2(len/34,s*5+3)-.5)-side*.12,
    a1=Math.floor(len/46),f1=sm(len/46-a1),a2=Math.floor(len/90),f2=sm(len/90-a2),o1=a1*J1,o2=a2*J1,bf=.55+.6*f0,se=side*(ny*.78+nx*.62),lf=light*Math.sin(Math.PI*f0),hx=nx*w/2*q,hy=ny*w/2*q,ox=(k[0]-this.ox)*q-bx,oy=(k[1]-this.oy)*q-by,rnd=w>4&&!round;
   for(let jf=0;jf<=J+.5;jf+=st){const j=Math.min(J,jf+.5|0),u=-1+2*j/J;if(rnd&&(u>0?u>r1:-u>r2))continue;const X=ox+hx*u,Y=oy+hy*u;if(X<0||Y<0||X>=bw-1||Y>=bh-1)continue;const u2=u*u;let d=load+(T1[o1+j]*(1-f1)+T1[o1+J1+j]*f1)*bf+T2[o2+j]*(1-f2)+T2[o2+J1+j]*f2-.25*u2*u2+se*u;if(light){const v=(u-at)/.2;d-=lf*Math.exp(-v*v)}
    const c=(Y|0)*bw+(X|0);if(d>D[c]){D[c]=d;const a=X|0,b=Y|0;if(a<lo[b])lo[b]=a;if(a>hi[b])hi[b]=a}}}
  const G=grain();for(let y=1;y<bh-1;y++)for(let x=Math.max(1,Math.min(lo[y-1],lo[y],lo[y+1])-1),xe=Math.min(bw-2,Math.max(hi[y-1],hi[y],hi[y+1])+1);x<=xe;x++){const c=y*bw+x;let d=D[c]*.28+(D[c-1]+D[c+1]+D[c-bw]+D[c+bw])*.13+(D[c-bw-1]+D[c-bw+1]+D[c+bw-1]+D[c+bw+1])*.05;if(d<.12)continue;const cx=(x+bx)/q+this.ox,cy=(y+by)/q+this.oy,g=G[((cy*2+4096&511)<<9)+(cx*2+4096&511)];let v=(d-g*rough-.12)/.3;if(v<=0)continue;if(v>1)v=1;v*=tone*(cut?1:.9+.1*n2(cx/9+s,cy/9)-(g>.62?.14*(g-.62):0));const i=(y+by)*this.w+x+bx;this.a[i]=cut?this.a[i]*(1-v):1-(1-this.a[i])*(1-v)}return this}
 _mask(b,f){const q=this.q;if(TMP.width<b[2]||TMP.height<b[3]){TMP.width=Math.max(TMP.width,b[2]);TMP.height=Math.max(TMP.height,b[3])}TX.setTransform(1,0,0,1,0,0);TX.clearRect(0,0,b[2],b[3]);TX.setTransform(q,0,0,q,-b[0]-this.ox*q,-b[1]-this.oy*q);TX.fillStyle='#000';TX.beginPath();f(TX);TX.fill();return TX.getImageData(0,0,b[2],b[3]).data}
 // Pen: a thin line with pressure
 pen(p,{tone=1,rough=.25,s=1,cut=0}={}){const K=curve(p,1.5),b=this._box(K,2);if(b[2]<1||b[3]<1)return this;const A=[],B=[];K.forEach((k,i)=>{const e=K[Math.min(K.length-1,i+1)],f=K[Math.max(0,i-1)],l=Math.hypot(e[0]-f[0],e[1]-f[1])||1,w=k[2]/2*(.8+.4*n2(i/5,s*9));const nx=-(e[1]-f[1])/l*w,ny=(e[0]-f[0])/l*w;A.push([k[0]+nx,k[1]+ny]);B.unshift([k[0]-nx,k[1]-ny])});
  const M=this._mask(b,x=>{A.concat(B).forEach((r,i)=>i?x.lineTo(...r):x.moveTo(...r));x.closePath()}),G=grain(),q=this.q;for(let y=0;y<b[3];y++)for(let x=0;x<b[2];x++){const m=M[(y*b[2]+x)*4+3];if(m){const g=G[(((y+b[1])*2/q+this.oy*2+4096&511)<<9)+((x+b[0])*2/q+this.ox*2+4096&511)];this._ink((y+b[1])*this.w+x+b[0],m/255*tone*(1-rough*g),cut)}}return this}
 // Wash: an area with a darker, dried rim
 wash(P,{tone=.2,rim=.3,r=3,mottle=.5,s=1,cut=0}={}){const q=this.q,b=this._box(P.flat(),r+2);if(b[2]<1||b[3]<1)return this;const M=this._mask(b,x=>P.forEach(p=>{p.forEach((c,i)=>{const d=p[(i+1)%p.length],mx=(c[0]+d[0])/2,my=(c[1]+d[1])/2;i?x.quadraticCurveTo(c[0],c[1],mx,my):x.moveTo(mx,my)});x.quadraticCurveTo(p[0][0],p[0][1],(p[0][0]+p[1][0])/2,(p[0][1]+p[1][1])/2);x.closePath()})),W=b[2],H=b[3],k=Math.max(1,Math.round(r*q/2));
  let A=new Float32Array(W*H),B=new Float32Array(W*H);for(let i=0;i<A.length;i++)A[i]=M[i*4+3]/255;const O=A.slice();for(let z=0;z<2;z++){for(let y=0;y<H;y++){let c=0;for(let x=-k;x<W;x++){if(x+k<W)c+=A[y*W+x+k];if(x-k-1>=0)c-=A[y*W+x-k-1];if(x>=0)B[y*W+x]=c/(2*k+1)}}for(let x=0;x<W;x++){let c=0;for(let y=-k;y<H;y++){if(y+k<H)c+=B[(y+k)*W+x];if(y-k-1>=0)c-=B[(y-k-1)*W+x];if(y>=0)A[y*W+x]=c/(2*k+1)}}}
  const G=grain();for(let y=0;y<H;y++)for(let x=0;x<W;x++){const i=y*W+x,m=O[i];if(!m)continue;const cx=(x+b[0])/q+this.ox,cy=(y+b[1])/q+this.oy,g=G[((cy*2+4096&511)<<9)+(cx*2+4096&511)],e=kl((1-A[i])*2);this._ink((y+b[1])*this.w+x+b[0],kl(m*(tone*(1-mottle+mottle*2*n2(cx/38+s*3,cy/38+s)+(g-.5)*.25)+rim*e*e*(.4+.9*n2(cx/14,cy/14+s)))),cut)}return this}
 image(c){const k=document.createElement('canvas');k.width=this.w;k.height=this.h;const x=k.getContext('2d'),I=x.createImageData(this.w,this.h),d=I.data,[r,g,b]=c;for(let i=0,j=0;i<this.a.length;i++,j+=4){d[j]=r;d[j+1]=g;d[j+2]=b;d[j+3]=this.a[i]*255+.5}x.putImageData(I,0,0);k.cw=this.w/this.q;k.ch=this.h/this.q;k.ox=this.ox;k.oy=this.oy;return k}
}
const rgb=h=>[1,3,5].map(i=>parseInt(h.substr(i,2),16));
// Cuts off the empty margin
const crop=(c,q)=>{const w=c.width,h=c.height,d=new Uint32Array(c.getContext('2d').getImageData(0,0,w,h).data.buffer);let a=w,b=h,e=0,f=0;for(let y=0;y<h;y++)for(let x=0;x<w;x++)if(d[y*w+x]>>>24>2){if(x<a)a=x;if(x>e)e=x;if(y<b)b=y;if(y>f)f=y}if(e<a){a=b=0;e=f=1}a=Math.max(0,a-1);b=Math.max(0,b-1);e=Math.min(w-1,e+1);f=Math.min(h-1,f+1);const k=document.createElement('canvas');k.width=e-a+1;k.height=f-b+1;k.getContext('2d').drawImage(c,-a,-b);k.cw=k.width/q;k.ch=k.height/q;k.kx=a/q;k.ky=b/q;k.ax=(c.ax||0)-k.kx;k.ay=(c.ay||0)-k.ky;k.ox=(c.ox||0)+k.kx;k.oy=(c.oy||0)+k.ky;return k};
const blank=(w,h,q)=>{const c=document.createElement('canvas');c.width=Math.ceil(w*q);c.height=Math.ceil(h*q);return c};
const place=(x,q,X,Y,w,f)=>{const C=Math.cos(w)*q*f,S=Math.sin(w)*q*f;x.setTransform(C,S,-S,C,X*q,Y*q)};
/* ---------- Beads ---------- */
const bead=(q,c,paper,night,R,i,z)=>{const H=R+3,m=H,ring=(r,dx=0,dy=0,w=.05,s=1)=>{const p=[];for(let k=0;k<26;k++){const a=k/26*TAU,e=r*(1+w*(Math.sin(a*2+s)*.5+Math.sin(a*3+s*2.3)*.5));p.push([m+dx+Math.cos(a)*e,m+dy+Math.sin(a)*e])}return p};
 const win=g=>[[[-9.2,-2],[-8.2,-6.4],[-4.6,-9.8],[-.8,-10.6],[-2.6,-7.8],[-5.2,-5],[-6.8,-1.2]].map(p=>[m+p[0]*g*R/15,m+p[1]*g*R/15])],shine=(S,s,g=1)=>S.wash(win(g),{tone:1,rim:0,mottle:.1,cut:1,r:1,s});
 const under=C=>{const k=C.getContext('2d');k.setTransform(q*1.25,0,0,q*1.25,0,0);k.globalCompositeOperation='destination-over';k.fillStyle=paper;k.beginPath();k.arc(m,m,R+1.3,0,TAU);k.fill();return C};
 const dab=(S,a0,o)=>{const b=[];for(let k=0;k<=11;k++){const a=a0+k/11*5.9;b.push([m+Math.cos(a)*R*.53,m+Math.sin(a)*R*.53,R*(k==0?.6:k==11?.3:.94)])}S.brush(b,{round:1,...o})};
 const s=i*5+3,sat=[.95,.5,.74,1,.34,.84,.62,.97,.42,.7,.9][(i*7)%11],dr=z(),a0=-2.6+z()*1.2,S=new Sheet(H*2,H*2,q*1.25),N=new Sheet(H*2,H*2,q*1.25);
 if(!night){S.wash([ring(R-.6,0,0,.05,s)],{tone:.14+sat*.3,rim:.2+.3*sat,r:2.4,mottle:.8,s});dab(S,a0,{wet:.84+sat*.34,dry:.3+.5*dr,bristle:1.05,rough:.85,fine:1.05,tone:.5+.45*sat,s});shine(S,s);dab(N,a0,{wet:1.5,dry:.15,bristle:.5,rough:.3,fine:.8,tone:.9,s});N.wash([ring(R,0,0,.045,s)],{tone:.8,rim:.5,r:3,mottle:.2,s});shine(N,s,1.06)}
 else{const dryOut=(T,st)=>{const G=grain(),Q=T.q;for(let y=0;y<T.h;y++)for(let X=0;X<T.w;X++){const dx=(X/Q-m)/R,dy=(y/Q-m)/R,rr=Math.hypot(dx,dy);if(rr>1.06)continue;const e=kl((Math.hypot(dx+.38,dy+.44)-.55)/.95),g=G[((Math.floor(y/Q*2.6+s*31)&511)<<9)+(Math.floor(X/Q*2.6+s*17)&511)],b=n2(Math.atan2(dy,dx)*1.5+9,rr*9+s)-.5,v=kl((e*st+b*.22*st-g*.75)/.3+.12);T.a[y*T.w+X]*=1-v*.86*sm(kl(e*3))}},hem=(T,tone)=>T.pen([...Array(10)].map((_,k)=>{const a=-.5+k/9*2.5;return[m+Math.cos(a)*(R-1),m+Math.sin(a)*(R-1),.4+1.1*Math.sin(k/9*Math.PI)]}),{s,rough:.6,tone});
  S.wash([ring(R-.6,0,0,.05,s)],{tone:.1+sat*.18,rim:.1,r:2.4,mottle:.8,s});dab(S,a0,{wet:.84+sat*.3,dry:.3+.4*dr,bristle:1.05,rough:.85,fine:1.05,tone:.3+.36*sat,s});dryOut(S,1.15);hem(S,.3+.25*sat);N.wash([ring(R-.3,0,0,.045,s)],{tone:.66,rim:.1,r:3,mottle:.2,s});dab(N,a0,{wet:1.35,dry:.25,bristle:.6,rough:.45,fine:1,tone:.9,s});dryOut(N,.86);hem(N,.8)}
 return{a:under(S.image(c)),b:under(N.image(c))}};
const headBead=(q,c,n)=>{const S=new Sheet(44,76,q),p=[];for(let e=0;e<=12;e++){const u=e/12;p.push([22,8+u*56,Math.max(3,(20+3*u)*Math.pow(Math.sin(Math.PI*(.1+.82*u)),.55))])}S.brush(p,{round:1,wet:n?1.5:1.12,dry:n?.1:.3,bristle:n?.1:.45,rough:n?.2:.5,s:12});S.brush(p.slice(3,-6).map(r=>[r[0]-r[2]*.24,r[1],r[2]*.15]),{cut:1,wet:1.3,dry:.5,bristle:.3,rough:.5,s:3});return S.image(c)};
const tassel=(q,ca,z,n=30,d=1,neig=-14)=>{const Q=new Sheet(150,140,q,0,0),X0=85;for(let i=0;i<n;i++){const f=(i*11%n)/(n-1)-.5,l=88+30*z()-26*Math.abs(f),b=f*40+neig*(.6+.5*z()),w=(1.3+2.6*z())*d;Q.brush([[X0+f*9,12,w*.9],[X0+f*17-1,12+l*.3,w*1.2],[X0+f*28+b*.28,12+l*.66,w],[X0+b,12+l,w*.35]],{wet:1.2,dry:.5+.5*z(),bristle:.5,rough:.6,s:i*3+1,tone:.7+.3*z()})}
 Q.brush([[X0-10,15,5],[X0,13,8],[X0+10,15,5]],{wet:1.3,dry:.2,s:3});Q.brush([[X0-9,26,2],[X0,28,4],[X0+10,25,2]],{cut:1,wet:1.2,dry:.3,s:8});const b=Q.image(ca);b.X0=X0;return b};
// All stamps on one sheet: one picture, many cuttings
const atlas=L=>{const br=Math.max(1400,...L.map(c=>c.width+2));let X=1,Y=1,h=0;const P=L.slice().sort((a,b)=>b.height-a.height).map(c=>{if(X+c.width+1>br){X=1;Y+=h+2;h=0}const p=[c,X,Y];X+=c.width+2;h=Math.max(h,c.height);return p}),A=document.createElement('canvas');A.width=br;A.height=Y+h+1;const k=A.getContext('2d');for(const[c,a,b]of P){k.drawImage(c,a,b);c.sx=a;c.sy=b;c.sw=c.width;c.sh=c.height}const M=new Map(P.map(([c,a,b])=>[c,{A,sx:a,sy:b,sw:c.width,sh:c.height,cw:c.cw,ch:c.ch,ax:c.ax,ay:c.ay,ox:c.ox,oy:c.oy}]));return c=>M.get(c)};
const stamp=(x,k,X,Y,w=k.cw,h=k.ch)=>x.drawImage(k.A,k.sx,k.sy,k.sw,k.sh,X,Y,w,h);
// The branch: middle line and thickness, from the trunk far out to the left
const LIMB=[[398,500,60],[386,420,66],[374,348,62],[359,290,52],[341,249,40],[318,222,31.5],[290,207,26],[255,200,22.5],[215,198.5,20],[175,200.5,18],[135,205,16.4],[100,211,15],[84,214.5,14.2],[74,217,14.8],[64,218.6,13.4],[46,222,12.8],[36,224,13],[0,231,11.8],[-44,237,11.4],[-96,239,11.6],[-180,233,10.4],[-280,222,9.8],[-380,216,9.4],[-490,219,8.6],[-600,228,8.4],[-720,233,7.4],[-850,227,6.8],[-980,217,6.2],[-1120,213,5.4],[-1280,220,4.6],[-1500,236,3]];
const AX=1540,AN=AX+340,AY=new Float32Array(AN),AB=new Float32Array(AN);
for(let K=curve(LIMB,1),i=1;i<K.length;i++){const k=K[i],v=K[i-1],j=Math.round(k[0])+AX;if(j>=0&&j<AX+325){const c=Math.abs(k[0]-v[0])/(Math.hypot(k[0]-v[0],k[1]-v[1])||1);AY[j]=k[1];AB[j]=k[2]/Math.max(.72,c)}}
for(let i=AN-2;i>=0;i--)if(!AY[i]&&i<AX){AY[i]=AY[i+1];AB[i]=AB[i+1]}for(let i=1;i<AN;i++)if(!AY[i]){AY[i]=AY[i-1];AB[i]=AB[i-1]}
const lookup=(F,x)=>{const i=kl(x+AX,0,AN-2),a=i|0;return mix(F[a],F[a+1],i-a)},limbY=x=>lookup(AY,x),limbW=x=>lookup(AB,x);
// The view: a little from above (SF) and from the right (SP); z points to the viewer. Left of ANG the branch gives.
const SP=.42,SF=.36,CF=.93,ANG=318;
/* ---------- The rug: pattern ---------- */
// Width, length, where it folds over the branch, drop in front
const TW=300,TL=495,TF=150,HV=TL-TF;
// Three masks in one picture: red = red strokes across, green = red strokes down, blue = black ink
const pattern=q=>{const C=blank(TW,TL,q),x=C.getContext('2d',{willReadFrequently:true}),z=random(31),RH='#f00',RV='#0f0',K='#00f',P='#000';x.scale(q,q);x.fillStyle=P;x.fillRect(0,0,TW,TL);let n=0;
 const area=(p,c,r=.55)=>{n++;x.fillStyle=c;x.beginPath();p.forEach((a,i)=>{const b=p[(i+1)%p.length],l=Math.hypot(b[0]-a[0],b[1]-a[1]),m=Math.max(1,Math.round(l/4));for(let k=0;k<m;k++){const f=k/m,X=mix(a[0],b[0],f),Y=mix(a[1],b[1],f),e=r*Math.min(1,l/8);const u=X+(n2(X/5+n*3.1,Y/5)-.5)*2*e,v=Y+(n2(X/5+n*3.1+40,Y/5+9)-.5)*2*e;i||k?x.lineTo(u,v):x.moveTo(u,v)}});x.closePath();x.fill()};
 const rect=(a,b,c,d,f,r)=>area([[a,b],[c,b],[c,d],[a,d]],f,r);
 const line=(a,b,w,c)=>{n++;const l=Math.hypot(b[0]-a[0],b[1]-a[1]),m=Math.max(2,Math.ceil(l/5)),nx=-(b[1]-a[1])/l,ny=(b[0]-a[0])/l,A=[],B=[];for(let i=0;i<=m;i++){const f=i/m,X=mix(a[0],b[0],f)+nx*(n2(f*l/22+n*7,3)-.5)*1.1,Y=mix(a[1],b[1],f)+ny*(n2(f*l/22+n*7,3)-.5)*1.1,e=w/2*(.72+.56*n2(f*l/9+n*5,8));A.push([X+nx*e,Y+ny*e]);B.unshift([X-nx*e,Y-ny*e])}x.fillStyle=c;x.beginPath();A.concat(B).forEach((r,i)=>i?x.lineTo(...r):x.moveTo(...r));x.fill()};
 const diamond=(X,Y,s,cx,cy,c,r=.35)=>{const o=[];for(let i=-s;i<s;i++){const h=i<0?s+i+1:s-i;o.push([h*cx,i*cy],[h*cx,(i+1)*cy])}area(o.concat(o.map(p=>[-p[0],-p[1]])).map(p=>[X+p[0],Y+p[1]]),c,r)};
 const frame=(d,w,c)=>{line([d-w/2,d],[TW-d+w/2,d],w,c);line([TW-d,d-w/2],[TW-d,TL-d+w/2],w,c);line([TW-d+w/2,TL-d],[d-w/2,TL-d],w,c);line([d,TL-d+w/2],[d,d-w/2],w,c)};
 const sides=[[a=>d=>[a,d],TW],[a=>d=>[a,TL-d],TW],[a=>d=>[d,a],TL],[a=>d=>[TW-d,a],TL]];
 rect(0,0,TW,5.4,K);rect(0,TL-5.4,TW,TL,K);rect(0,0,5.4,TL,K);rect(TW-5.4,0,TW,TL,K);
 for(const[f,l]of sides){const e=8,m=Math.round((l-2*e)/10),w=(l-2*e)/m;for(let i=0;i<m;i++){const a=e+i*w,A=f(a+.6),B=f(a+w-.6),M=f(a+w/2);area([A(8),B(8),M(15.5)],l==TW?RH:RV,.3)}}
 frame(18.4,2.4,K);
 const b0=20.5,b1=56;rect(b0,b0,TW-b0,b1,RH);rect(b0,TL-b1,TW-b0,TL-b0,RH);rect(b0,b1-1,b1,TL-b1+1,RV);rect(TW-b1,b1-1,TW-b0,TL-b1+1,RV);
 const bm=(b0+b1)/2,motif=(X,Y,i)=>{diamond(X,Y,6,2.75,2.75,P);diamond(X,Y,5,2.5,2.5,K);diamond(X,Y,3,2.6,2.6,P);diamond(X,Y,2,2,2,i&1?RH:K)};
 const between=(X,Y,hor)=>{for(const s of[-1,1]){const g=(a,b)=>hor?[X+a,Y+s*b]:[X+s*b,Y+a];area([g(-7.5,16.4),g(7.5,16.4),g(5,13.4),g(5,11),g(2.5,11),g(2.5,8),g(-2.5,8),g(-2.5,11),g(-5,11),g(-5,13.4)],P,.3);area([g(-3,15.6),g(3,15.6),g(0,11.6)],K,.2)}diamond(X,Y,2,1.7,1.7,P)};
 const nx=7,ny=12,dx=(TW-2*bm)/nx,dy=(TL-2*bm)/ny;for(let i=0;i<=nx;i++)for(const Y of[bm,TL-bm]){motif(bm+i*dx,Y,i);if(i<nx)between(bm+(i+.5)*dx,Y,1)}for(let i=1;i<ny;i++)for(const X of[bm,TW-bm])motif(X,bm+i*dy,i);for(let i=0;i<ny;i++)for(const X of[bm,TW-bm])between(X,bm+(i+.5)*dy,0);
 frame(58,2.4,K);
 for(const[f,l]of sides){const e=62,m=Math.round((l-2*e)/6.2),w=(l-2*e)/m;for(let i=0;i<=m;i++){const a=e+i*w;area([f(a-2.2)(61),f(a+.9)(61),f(a+2.2)(66),f(a-.9)(66)],K,.25)}}
 frame(69,2.2,K);
 const F0=70.5,F1=TW-F0,G0=70.5,G1=TL-F0;
 rect(F0+2,G0+2,F1-2,128,RH);for(let j=0;j<3;j++)for(let i=0;i<8+(j&1);i++){const X=F0+12+i*19.3-(j&1)*9.6,Y=G0+13+j*16;if(X<F0+6||X>F1-6)continue;diamond(X,Y,3,2.6,2.3,P,.25);diamond(X,Y,1,2.4,2.2,K,.2)}
 line([F0,131.5],[F1,131.5],2.6,K);
 const mx=TW/2,tip=186,sh=272,bot=G1-1,hw=63,st=9,ni=(o,c,r)=>{const p=[[mx-hw-o,bot]],sx=hw/st,sy=(sh-tip)/st;for(let i=0;i<st;i++){p.push([mx-hw+i*sx-o,sh-i*sy-o*.55],[mx-hw+(i+1)*sx-o,sh-i*sy-o*.55])}p.push([mx-o*.35-.8,tip-o*.9-3],[mx+o*.35+.8,tip-o*.9-3]);for(let i=st-1;i>=0;i--){p.push([mx+hw-(i+1)*sx+o,sh-i*sy-o*.55],[mx+hw-i*sx+o,sh-i*sy-o*.55])}p.push([mx+hw+o,bot]);area(p,c,r)};
 for(let j=0;j<16;j++)for(let i=0;i<9;i++){const X=F0+9+i*17.6+(j&1)*8.8,Y=142+j*9.4;if(X>F1-7)continue;const a=Math.abs(X-mx),gr=Y<sh?hw*(Y-tip)/(sh-tip):hw;if(a<gr+17&&Y>tip-14)continue;if(Y>sh+4)continue;if((i+j)%3==0)diamond(X,Y,3,2,2.1,RH,.25),diamond(X,Y,1,1.6,1.7,P,.1);else if(Y<sh+4)diamond(X,Y,1,2.3,2.4,K,.25)}
 for(let i=0;i<17;i++)for(const s of[-1,1]){const Y=sh+14+i*9.2,X=mx+s*(hw+12.2);if(Y>bot-5)continue;area([[X-3.6,Y-2.5],[X,Y-5.8],[X+3.6,Y-2.5],[X+3.6,Y+.3],[X,Y-3],[X-3.6,Y+.3]],i&1?RH:K,.2)}
 ni(7.2,K,.5);ni(4.6,P,.4);ni(2,'#00d800',.5);
 for(let i=1;i<st;i+=2)for(const s of[-1,1]){const X=mx+s*(hw-i*hw/st+7),Y=sh-i*(sh-tip)/st-5;line([X,Y+1],[X+s*6.5,Y+1],2.1,K);line([X+s*6,Y+2],[X+s*6,Y-4.5],2.1,K);line([X+s*6.6,Y-4],[X+s*2.6,Y-4],1.9,K)}
 for(const s of[-1,1]){line([mx+s*(hw-6),bot-8],[mx+s*(hw-6),sh+6],1.7,P)}for(let i=0;i<st-1;i++)for(const s of[-1,1]){const sx=hw/st,sy=(sh-tip)/st,X=mx+s*(hw-6-i*sx),Y=sh+6-i*sy;if(i>6)continue;line([X+s*.8,Y],[X-s*sx,Y],1.6,P);line([X-s*sx,Y+.8],[X-s*sx,Y-sy],1.6,P)}
 line([mx-hw+6,bot-8],[mx+hw-6,bot-8],1.7,P);
 for(let i=0;i<7;i++)diamond(mx-hw+14.5+i*16.1,bot-16,2,2,2,P,.2);
 return x.getImageData(0,0,C.width,C.height)};
// A dry brush over the pattern: hairs, grain and the rib of the weave break the colour
const weave=(q,night)=>{const I=pattern(q),w=I.width,h=I.height,d=I.data,T=new Int32Array((w+1)*(h+1)),W=new Uint8Array((w+1)*(h+1)),G=grain(),S=w+1,st=6,gw=Math.ceil(w/st)+2,gh=Math.ceil(h/st)+2,
  BV=new Float32Array(w*gh),BH=new Float32Array(gw*h),LA=new Float32Array(gw*gh);
 for(let j=0;j<gh;j++)for(let x=0;x<w;x++)BV[j*w+x]=(n2(x/q*.95+50,j*st/q/50)-.5)*1.1+(n2(x/q*2.6+90,j*st/q/85)-.5)*.6;
 for(let y=0;y<h;y++)for(let i=0;i<gw;i++)BH[y*gw+i]=(n2(y/q*.95+20,i*st/q/50)-.5)*1.1+(n2(y/q*2.6+70,i*st/q/85)-.5)*.6;
 for(let j=0;j<gh;j++)for(let i=0;i<gw;i++)LA[j*gw+i]=(n2(i*st/q/34+5,j*st/q/34)-.5)*.36+(n2(i*st/q/9+15,j*st/q/9)-.5)*.16;
 const bris=night?.62:.55,rough=night?.66:.6;
 for(let y=0;y<h;y++){const rib=.07*Math.cos(y/q*TAU/2.5),j=y/st|0,fy=(y%st)/st,gy=((y/q*2)&511)<<9;for(let x=0;x<w;x++){const p=(y*w+x)*4,a=d[p],b=d[p+1],k=d[p+2],o=y*S+x,i=x/st|0,fx=(x%st)/st,g=G[gy+((x/q*2)&511)],l=mix(mix(LA[j*gw+i],LA[j*gw+i+1],fx),mix(LA[j*gw+gw+i],LA[j*gw+gw+i+1],fx),fy);
   W[o]=kl(.5+l*1.1+(g-.5)*.3)*255;if(!(a|b|k))continue;const bv=mix(BV[j*w+x],BV[j*w+w+x],fy),bh=mix(BH[y*gw+i],BH[y*gw+i+1],fx);let r=0,s=0;
   if(a|b){const m=(a+b)/255;r=kl((m*(1.06+l+(a>b?bh:bv)*bris+rib)-g*rough-.12)/.3)*(.9+.14*(l+.5))}if(k){const m=k/255;s=kl((m*(1.2+l+bv*.35+rib)-g*rough-.12)/.3)}
   T[o]=(kl(r)*255)|((kl(s)*255)<<16)}}
 for(let y=0;y<=h;y++){const o=y*S+w;T[o]=T[Math.min(y,h-1)*S+w-1]}for(let x=0;x<=w;x++)T[h*S+x]=T[(h-1)*S+x];return{T,W,S,w,h,q}};
// Colour table: red, black, shade (5 bits each)
const palette=(back,shade,rot,rotS,tinte,tinteS)=>{const L=new Uint32Array(32768);for(let s=0;s<32;s++)for(let k=0;k<32;k++)for(let r=0;r<32;r++){const e=s/31,c=[0,1,2].map(i=>{const p=mix(back[i],shade[i],e),a=mix(p,mix(rot[i],rotS[i],e),r/31);return Math.round(mix(a,mix(tinte[i],tinteS[i],e),k/31))});L[s<<10|k<<5|r]=(255<<24|c[2]<<16|c[1]<<8|c[0])>>>0}return L};
/* ---------- The rug: cloth ---------- */
const NU=44,NV=40,NB=18,NR=7,CX=201,THICK=1.3,KB=.7;
// Every point knows its way h from the top edge. The first NR rows lie on the branch, below the cloth falls free.
const cloth=()=>{const M=(nv,hm,front)=>{const n=(NU+1)*(nv+1),F=()=>new Float32Array(n),m={nv,hm,front,X:F(),Y:F(),Z:F(),S:F(),A:F(),P:F(),E:F(),K:F(),h:F(),th:F(),R:F(),H:new Float32Array(nv+1)};
  for(let j=0;j<=nv;j++){let su=0;for(let i=0;i<=NU;i++){const o=j*(NU+1)+i,s=(i/NU-.5)*TW,bx=CX+s*KB,R=m.R[o]=limbW(bx)/2+THICK,hq=R*Math.PI/2,th=m.th[o]=j<=NR?(front?mix(-.62,Math.PI/2,j/NR):mix(.3,Math.PI/2,j/NR)):9,h=m.h[o]=j<=NR?th*R:hq+(hm-hq)*Math.pow((j-NR)/(nv-NR),1.22),e=sm(kl(h/255)),free=sm(kl((h-hq*.8)/46));su+=h;
    m.E[o]=e;m.A[o]=free*(2.8+12.8*e)*(.55+.95*n2(s/82+(front?40:63),h/300+3+(h<0?1:0)))*(1-.62*sm(kl((Math.abs(s)-92)/50)));m.P[o]=s*.068+1.15*Math.sin(s*.019+(front?.5:2.2))+.4*Math.sin(s*.047+1)+h*.0036*Math.sin(s*.013+.7)+(front?-.6:2.6);m.K[o]=s*(KB-.03*e)}m.H[j]=Math.max(0,su/(NU+1))}return m};
 return{v:M(NV,HV,1),h:M(NB,TF,0)}};
// The net at the time t; W = wind (the voice) with its delay, dy = how the branch gives
const blow=(m,t,W,dy)=>{const mm=m.front?1:.8,ph=m.front?0:.8,N1=NU+1,zs=m.front?1:-1;for(let j=0;j<=m.nv;j++){const h=m.H[j],e=h/HV,g=W(e*330+20),g2=W(e*330+60),
   wx=mm*Math.pow(e,1.25)*(g*30*Math.sin(t*1.1-e*3.2+ph)+g*7+2.8*Math.sin(t*.55-e*2+ph)),fa=(g*1.25*Math.sin(t*1.1-e*3.4+ph)+.3*Math.sin(t*.37+ph-e)+g*.5)*sm(kl(h/120)),au=1+g*.28*Math.sin(t*1.5-e*4),sk=1+mm*e*(g2*.075*Math.sin(t*.95-e*2.4+1+ph)+.006*Math.sin(t*.5)),fr=j<=NR?0:1;
   for(let i=0;i<N1;i++){const o=j*N1+i,A=m.A[o]*au,s=m.K[o],q2=s*.026-t*1.35+e*4.2+ph,ripple=fr*g*e*9*mm,p=m.P[o]+fa,c=Math.cos(p),R=m.R[o],th=m.th[o],hh=m.h[o],
     yy=fr?hh-R*Math.PI/2:-R*Math.cos(th),z=zs*(fr?R:R*Math.sin(th)),bx=CX+s;
     m.X[o]=CX+s*sk-z*SP+A*Math.sin(p)+fr*(-(hh-R*1.57)*.03+wx+(m.front?0:6.5*(1-i/NU)*sm(kl((hh-R*1.57)/45)))+ripple*Math.sin(q2)*.5);
     m.Y[o]=limbY(bx-z*SP)+dy(bx)+yy*(fr?1:CF)+z*SF+m.E[o]*9*c+e*g*4*Math.sin(t*1.05-bx*.017+ph)+ripple*.35*Math.cos(q2);
     m.Z[o]=fr?A*Math.cos(p+.55)+ripple*Math.cos(q2)+30:z*CF+R*Math.cos(th)*SF+(zs>0?0:-40);
     const valley=(1.06*Math.sin(p+.12)-.2*c+.06)*(.42+.58*m.E[o])*kl(A/7,0,1.3)+.35*ripple/9*-Math.cos(q2-.6);
     m.S[o]=m.front?valley+(fr?.66*Math.exp(-(hh-R*1.57)/13):th<.15?.62*(.15-th):.66*sm(kl((th-.45)/1.1))):.72+.35*valley+.6*Math.exp(-Math.max(0,hh-R*2.3)/15)}}};
// Where the front surely hides the back
const covers=m=>{const L=new Float32Array(200).fill(1e9),R=new Float32Array(200).fill(-1e9),N1=NU+1;for(let j=NR;j<m.nv;j++){let a=1e9,b=-1e9,y0=1e9,y1=-1e9;for(let i=0;i<N1;i++){const o=j*N1+i;a=Math.min(a,m.X[o]);b=Math.max(b,m.X[o]);y0=Math.min(y0,m.Y[o]);y1=Math.max(y1,m.Y[o])}a+=12;b-=12;for(let k=y0/4|0;k<=(y1/4|0)&&k<200;k++){if(L[k]>1e8){L[k]=a;R[k]=b}else{L[k]=Math.max(L[k],a);R[k]=Math.min(R[k],b)}}}return{L,R}};
const buffer=(ox,oy,w,h,q)=>{const B={q,ox,oy};B.cv=blank(w,h,q);B.w=B.cv.width;B.h=B.cv.height;B.cx=B.cv.getContext('2d');B.im=B.cx.createImageData(B.w,B.h);B.D=new Uint32Array(B.im.data.buffer);B.Z=new Float32Array(B.w*B.h);return B};
// Triangles with a depth buffer
const raster=(B,tex,m,tx0,L,dk)=>{const{w,h,Z,D}=B,{T,W,S}=tex,N1=NU+1,q=B.q,su=tex.w/NU,X=m.X,Y=m.Y,ZZ=m.Z,SS=m.S,bx=B.ox,by=B.oy,NO=B.noi;
 const tri=(a,b,c,ua,va,ub,vb,uc,vc)=>{const ax=(X[a]-bx)*q,ay=(Y[a]-by)*q,cx1=(X[b]-bx)*q,cy1=(Y[b]-by)*q,dx1=(X[c]-bx)*q,dy1=(Y[c]-by)*q;const det=(cx1-ax)*(dy1-ay)-(dx1-ax)*(cy1-ay);if(det>-.02&&det<.02)return;
  const y0=Math.max(0,Math.ceil(Math.min(ay,cy1,dy1)-.5)),y1=Math.min(h-1,Math.floor(Math.max(ay,cy1,dy1)-.5));if(y1<y0)return;const id=1/det;
  const fb=ub-ua,fc=uc-ua,gb=vb-va,gc=vc-va,hb=ZZ[b]-ZZ[a],hc=ZZ[c]-ZZ[a],kb=(SS[b]-SS[a])*256,kc=(SS[c]-SS[a])*256,p=(dy1-ay)*id,r=(cy1-ay)*id,s=(cx1-ax)*id,v=(dx1-ax)*id,
   ux=fb*p-fc*r,uy=fc*s-fb*v,vx=gb*p-gc*r,vy=gc*s-gb*v,zx=hb*p-hc*r,zy=hc*s-hb*v,sx=kb*p-kc*r,sy=kc*s-kb*v,z00=ZZ[a],s00=SS[a]*256,m1=(cx1-ax)/(cy1-ay),m2=(dx1-cx1)/(dy1-cy1),m3=(ax-dx1)/(ay-dy1);
  for(let y=y0;y<=y1;y++){const Yc=y+.5;let lo=1e9,hi=-1e9;
   if((ay<=Yc)!==(cy1<=Yc)){const k=ax+(Yc-ay)*m1;if(k<lo)lo=k;if(k>hi)hi=k}if((cy1<=Yc)!==(dy1<=Yc)){const k=cx1+(Yc-cy1)*m2;if(k<lo)lo=k;if(k>hi)hi=k}if((dy1<=Yc)!==(ay<=Yc)){const k=dx1+(Yc-dy1)*m3;if(k<lo)lo=k;if(k>hi)hi=k}
   let x0=Math.ceil(lo-.5),x1=Math.ceil(hi-.5)-1;if(x0<0)x0=0;if(x1>=w)x1=w-1;if(x1<x0)continue;const ex=x0+.5-ax,ey=Yc-ay;let zc=z00+zx*ex+zy*ey,u=(ua+ux*ex+uy*ey)*1048576|0,vv=(va+vx*ex+vy*ey)*1048576+524288|0,sc=(s00+sx*ex+sy*ey+128)*4096|0;const du=ux*1048576|0,dv=vx*1048576|0,ds=sx*4096|0;let i=y*w+x0;const ie=i+x1-x0;
   for(;i<=ie;i++){if(zc>Z[i]){Z[i]=zc;const U=u<0?0:u>>20,V=vv<0?0:vv>>20,o=Math.imul(V,S)+U|0,f=u>>12&255,e=Math.imul(T[o],256-f)+Math.imul(T[o+1],f)|0;let sh=(sc>>12)+W[o]|0;if(sh<0)sh=0;else if(sh>1023)sh=1023;D[i]=L[TONES[sh]<<10|(e>>>27)<<5|(e>>>11&31)]}zc+=zx;u=u+du|0;vv=vv+dv|0;sc=sc+ds|0}}};
 const lim=tex.w-.01,N=m.nv,zs=m.front?1:-1,tv=o=>kl((tx0+zs*m.h[o])*tex.q,0,tex.h-.01);for(let j=m.front?0:NR-1;j<N;j++)for(let i=0;i<NU;i++){const a=j*N1+i;
  if(dk){const k=kl(Y[a]/4|0,0,199),k2=kl(Y[a+N1]/4|0,0,199),l=Math.max(dk.L[k],dk.L[k2]),r=Math.min(dk.R[k],dk.R[k2]);if(X[a]>l&&X[a+N1]>l&&X[a+1]<r&&X[a+N1+1]<r)continue}
  const u0=i*su,u1=Math.min(lim,u0+su),c=a+N1;tri(a,a+1,c,u0,tv(a),u1,tv(a+1),u0,tv(c));tri(a+1,c+1,c,u1,tv(a+1),u1,tv(c+1),u0,tv(c))}};
// Two washes with a soft edge, paper between them
const TONES=new Uint8Array(1024);for(let i=0;i<1024;i++){const s=(i-256)/256,a=(f,b)=>sm(kl((s-f)/b));TONES[i]=Math.round(31*kl(.27*a(-.1,.3)+.36*a(.4,.2)+.37*a(.88,.24)))}
// Strands of wood with a light side. Trunk and branch lie on opaque paper, nothing shines through.
// Yields between its steps, so that the page stays quick while it paints.
function*wood(q,c,night,left,low){const S=new Sheet(low>700?330:190,low+215,q,low>700?76:216,-205),L=new Sheet(ANG+2-left,130,q,left,150),o={rough:night?.92:.72,bristle:night?.95:.9,fine:.7,tone:night?.92:.97,side:.55,pow:1,edge:.6},U=[],
  cover=p=>U.push(curve(p,2)),
  strand=(Bs,p,a={})=>{cover(p);for(const B of Bs){B.brush(p.map(k=>[k[0]-1,k[1]-.5,k[2]*1.06+(a.air??2.2)]),{cut:1,wet:1.35,dry:.05,bristle:.25,rough:.25,s:a.s+1,edge:.6});B.brush(p,{...o,...a})}},
  groove=(Bs,p,s,a)=>{for(const B of Bs)B.brush(p,{cut:1,wet:1.02,dry:.2,bristle:.6,rough:.55,s,...a})},
  crack=(Bs,p,s,w=0)=>{for(const B of Bs)B.pen(p,{s,rough:.4,cut:w})};
 const St=[S],Be=[S,L];
 strand(St,[[452,440,20],[428,330,40],[416,240,38],[412,150,30],[410,60,25],[413,-60,23],[410,-215,22]],{wet:1.1,dry:.2,s:8});yield;
 strand(St,[[424,420,30],[406,330,52],[394,244,46],[389,160,31],[389,70,25],[393,-50,23],[391,-215,21]],{wet:1.14,dry:.2,s:17});yield;
 cover([[352,985,190],[362,920,176],[382,830,146],[398,750,128],[406,650,118],[408,540,118],[406,430,118],[412,345,60]]);
 S.brush([[356,988,150],[368,920,160],[388,830,140],[402,750,120],[406,650,112],[408,540,112],[406,430,110],[414,350,50]],{...o,wet:.7,dry:-.05,bristle:1,rough:.85,side:.15,s:91});yield;
 strand(St,[[424,1012,20],[428,960,52],[428,900,60],[424,800,56],[420,690,46],[424,580,50],[412,480,46],[410,400,34],[414,350,12]],{wet:1.08,dry:.3,s:23});yield;
 strand(St,[[330,1022,3],[344,1002,17],[362,966,36],[375,910,46],[388,838,46],[402,760,42],[398,680,38],[388,606,40],[392,520,46],[400,440,42],[402,390,24],[406,350,6]],{wet:1.12,dry:.3,s:33});yield;
 strand(St,[[150,1003,1.5],[190,995,7],[226,980,15],[256,956,24],[277,922,29],[295,876,28],[311,828,25],[328,780,24],[342,730,20],[352,690,8]],{wet:1.1,dry:.3,s:41});yield;
 strand(St,[[226,1019,2],[258,1009,12],[288,986,28],[311,950,42],[325,906,48],[337,850,45],[354,780,42],[372,706,38],[378,640,32],[370,580,26],[372,530,8]],{wet:1.14,dry:.3,s:43});yield;
 strand(St,[[196,1012,1.5],[238,1000,8],[272,974,14],[298,930,18],[318,870,20],[326,832,21],[337,784,24],[351,716,32],[360,640,36],[364,566,38],[366,494,42],[370,430,44],[378,385,34],[388,345,14]],{wet:1.18,dry:.26,s:47});yield;
 strand(St,[[372,1030,2],[388,1012,15],[402,972,30],[408,900,36],[404,800,22],[402,730,8]],{wet:1.1,dry:.3,s:49});yield;
 const zr=random(77),bark=(Bs,p,n,o2={})=>{const{from=0,to=1,u0=-.44,u1=.4,twist=.22,w=2.2,l=90,dark=.35,s=1}=o2,K=curve(p,3),N=K.length-1;for(let k=0;k<n;k++){const r=zr(),u=mix(u0,u1,zr()),len=l*(.45+zr()*.9)/3,a=Math.round(mix(from,to,zr())*N),d=twist*(.5+zr()),gap=zr()<dark,b=w*(.35+.9*zr()*(1-.5*(u+.5))),P=[];for(let m=0;m<=6;m++){const j=Math.round(a+len*m/6);if(j<2||j>N-2)continue;const c=K[j],e=K[j+2],f=K[j-2],t=Math.hypot(e[0]-f[0],e[1]-f[1])||1,uu=kl(u+d*(m/6-.5)+.1*(n2(j/9+k*3.3,s)-.5),-.46,.46)*c[2];P.push([c[0]-(e[1]-f[1])/t*uu,c[1]+(e[0]-f[0])/t*uu,Math.max(.3,b*Math.sin(Math.PI*(.06+.88*m/6)))])}if(P.length<4)continue;
   if(gap)crack(Bs,P.map(q=>[q[0]+1,q[1],q[2]*.55]),s+k,0);else if(b<1.1)crack(Bs,P,s+k,1);else groove(Bs,P,s+k,{wet:.9+.35*r,bristle:.8})}};
 const knot=(Bs,X,Y,r,h,w,s)=>{const C=Math.cos(w),Q=Math.sin(w),g=(a,b,d)=>[X+a*r*C-b*h*Q,Y+a*r*Q+b*h*C,d];for(const B of Bs){B.brush([g(.1,-1.5,.6),g(-.5,-.8,r*1.1),g(-.6,0,r*1.7),g(-.1,.8,r*1.2),g(.5,1.7,.6)],{cut:1,wet:1,dry:.1,bristle:.9,rough:.6,s});B.brush([g(.5,-1.1,.5),g(.2,-.5,r*.95),g(.1,.1,r*1.35),g(.4,.7,r*.8),g(.8,1.2,.5)],{wet:1.5,dry:.1,bristle:.35,rough:.4,s:s+3})}};
 strand(Be,LIMB,{wet:1.08,dry:-.04,s:53,air:3,light:.5,at:-.5,side:.7});yield;
 bark(Be,LIMB.slice(0,7),30,{s:300,l:70,w:2.6,twist:.35});yield;
 bark(Be,LIMB.slice(9,18),24,{s:400,l:34,w:1.7,twist:.5});yield;yield;
 if(left<-40)bark([L],LIMB.slice(16),110,{s:430,l:46,w:1.5,twist:.5});
 strand(Be,[[372,720,8],[362,650,22],[356,570,27],[352,490,25],[352,420,23],[350,362,20],[341,308,17],[328,268,13],[312,239,9],[296,221,3]],{wet:1.12,dry:.2,s:59,air:3});yield;
 strand(Be,[[418,470,16],[408,390,24],[396,322,22],[380,274,18],[359,241,13],[334,217,9],[308,204,4],[290,199,1.5]],{wet:1.04,dry:.25,s:61,air:3});yield;
 bark(St,[[378,850,40],[362,650,30],[356,570,27],[352,490,25],[352,420,23],[350,362,20],[340,308,13]],12,{s:500,l:80,w:1.9});yield;
 bark(St,[[418,470,16],[408,390,24],[396,322,22],[380,274,18],[359,241,13],[334,217,9]],7,{s:520,l:50,w:1.6});yield;
 bark(St,[[190,1000,7],[240,980,18],[280,944,28],[303,893,30],[320,846,30],[337,784,32],[351,716,36],[360,640,40],[366,566,42],[372,494,46],[378,430,46]],44,{s:600,l:110,w:2.5});yield;
 bark(St,[[300,1000,24],[330,960,44],[352,900,58],[366,820,56],[384,740,50],[390,640,48],[392,540,48],[396,440,48]],44,{s:700,l:120,w:2.8});yield;
 bark(St,[[408,230,30],[401,150,26],[399,60,22],[401,-90,20],[400,-210,20]],22,{s:800,l:80,w:1.7});yield;
 knot(St,360,452,4.5,11,.1,31);knot(St,349,742,4,10,.42,37);knot(St,391,300,4,9,-.15,39);yield;
 for(const B of St){B.brush([[380,668,1],[373,640,9],[369,612,16],[372,586,17],[380,560,11],[389,538,1]],{cut:1,wet:.98,dry:.1,bristle:.9,rough:.6,s:5});B.brush([[384,660,2],[378,638,11],[374,612,18],[377,587,18],[384,562,11],[390,544,2]],{cut:night?1:0,wet:1.5,dry:.05,bristle:.25,rough:.3,s:6})}yield;
 for(const[p,w]of[[[[365,666,.3],[361,632,1.5],[361,598,1.8],[366,566,1.3],[375,540,.3]],0],[[[371,662,.3],[366,630,1.4],[365,602,1.7],[369,574,1.3],[377,552,.3]],1]])crack(St,p,66+w,w^(night?1:0));
 const lip=(x,d,w,z2)=>{w=d<0?-w:w;const r=limbW(x)/2,y=limbY(x),P=[];for(let k=0;k<=6;k++){const th=mix(.12,1.45,k/6),z=r*Math.sin(th);P.push([x-z*SP+d,y-r*.6*Math.cos(th)*CF+z*SF,Math.abs(w)*(.5+.5*k/6)])}for(const B of Be)B.brush(P.map(p=>[p[0]-w*.2,p[1],p[2]*.6]),{cut:night?1:0,wet:1.2,dry:.2,bristle:.5,rough:.5,s:z2,tone:.95});for(const B of Be)for(let k=0;k<5;k++)B.brush([0,1,2].map(i=>{const p=P[Math.min(6,k+1)],X=p[0]-2+i*w*.62*(.7+.6*zr()),f=limbY(X)-limbY(p[0]);return[X,p[1]+f,i==2?.5:2.6-.8*i]}),{cut:night?1:0,wet:1.15,dry:.4,bristle:.7,rough:.6,s:z2+k})};
 for(const B of Be)B.brush([[294,limbY(294)-limbW(294)*.34,6],[306,limbY(306)-limbW(306)*.35,7],[317,limbY(317)-limbW(317)*.36,5],[328,limbY(328)-limbW(328)*.37,1]],{wet:1.3,dry:.6,bristle:.5,rough:.5,s:95,edge:.3});
 lip(CX+150*KB,4,9,91);lip(CX-150*KB,-3,6,92);yield;
 return{S,L,U}}
/* ---------- Leaves, each one set by itself ---------- */
const BL=.44;
const leaves=(q,c,paper,night,z)=>{const St={v:[],h:[],f:[],u:[],l:[],o:[]},Q=q*BL;
 const back=(C,p,mm)=>{const k=C.getContext('2d');k.setTransform(Q,0,0,Q,0,0);k.globalCompositeOperation='destination-over';k.fillStyle=paper;k.beginPath();const o=curve(p.slice(1),3),e=f=>o.map(r=>[r[0],r[1]+f*(r[2]/2+mm*.5*Math.min(1,r[2]/5))]);e(-1).concat(e(1).reverse()).forEach((r,i)=>i?k.lineTo(...r):k.moveTo(...r));k.fill()};
 const make=(art,i)=>{const L=118,H=52,S=new Sheet(L+8,H,Q,0,0),y=H/2,k=(z()-.5)*20,b=17.5+z()*4,P=w=>[[3,y,1.6*w],[13,y+k*.12,2.2*w+.6],[26,y+k*.45,b*.55*w],[50,y+k*.95,b*.98*w],[74,y+k*.95,b*.84*w],[97,y+k*.55,b*.42*w],[L,y+k*.05,.6]],rim=sg=>P(1).map(r=>[r[0],r[1]+sg*r[2]/2,2]),vein=w=>[[10,y+k*.1,w],[50,y+k*.95,w*.9],[97,y+k*.6,w*.5],[112,y+k*.2,.5]];
  if(art=='v'){S.brush(P(1),{wet:1.25-.14*z(),dry:.2+.4*z(),bristle:.4,rough:.5,s:i*3+1,edge:.3});if(i%3)S.pen(vein(2.1),{cut:1,tone:.9,rough:.5,s:i})}
  if(art=='h'){const o=k>0?-1:1;S.brush(P(1).map(r=>[r[0],r[1]-o*r[2]*.25,r[2]*.52+.4]),{wet:1.25,dry:.25,bristle:.3,rough:.45,s:i*5+2,edge:.3});S.pen(rim(o),{tone:.95,s:i+3});S.brush(P(1).map(r=>[r[0],r[1]+o*r[2]*.24,r[2]*.34]),{wet:.7,dry:.3,bristle:.6,rough:.75,tone:.6,s:i+9})}
  if(art=='f'){S.pen(rim(1),{s:i+1});S.pen(rim(-1).map((r,j)=>[r[0],r[1],r[2]*(j<5?1.5:1)]),{s:i+2});S.pen(vein(1.7),{s:i+4});for(let j=0;j<7;j++){const u=24+j*10.5,mm=P(1),r=curve(mm,3).reduce((a,e)=>Math.abs(e[0]-u)<Math.abs(a[0]-u)?e:a);S.pen([[u,r[1]+.5,1.2],[u+6,r[1]-r[2]*.22,1.1],[u+12,r[1]-r[2]*.36,.6]],{tone:.75,s:j+i})}}
  if(art=='u'){
   const o=i%2?1:-1,A=P(1);S.brush(A.slice(0,5).map((r,j)=>[r[0],r[1],r[2]*(j==4?.5:1)]),{wet:1.3,dry:.15,bristle:.3,rough:.45,s:i*7+5,edge:.3});
   const m=[[34,y+k*.6+o*b*.36,1],[52,y+k*.95+o*b*.12,b*.5],[72,y+k+o*b*.06,b*.72],[94,y+k*.6,b*.44],[L,y+k*.05,1]];S.brush(m.map(r=>[r[0],r[1],r[2]*1.15+1.6]),{cut:1,wet:1.5,dry:0,bristle:.1,rough:.1,s:i,edge:0});for(const g of[-1,1])S.pen(m.map(r=>[r[0],r[1]+g*r[2]/2,2]),{s:i+g+4});S.pen(m.slice(1).map(r=>[r[0],r[1],1.5]),{s:i+12});S.brush(m.map(r=>[r[0],r[1]+o*r[2]*.28,r[2]*.3]),{wet:.72,dry:.2,bristle:.6,rough:.75,tone:.55,s:i+15})}
  if(art=='l'){const a=P(1.15);S.wash([a.map(r=>[r[0],r[1]-r[2]/2]).concat(a.map(r=>[r[0],r[1]+r[2]/2]).reverse())],{tone:night?.16:.17,rim:night?.18:.22,r:3.5,mottle:.6,s:i+2})}
  const C=S.image(c);C.ax=3;C.ay=y;if(art!='l')back(C,P(1),4);return crop(C,Q)};
 for(let i=0;i<9;i++)St.v.push(make('v',i));for(let i=0;i<5;i++)for(const a of'hful')St[a].push(make(a,i));
 for(let i=0;i<4;i++){const S=new Sheet(62,38,Q,0,0);S.pen([[1,19,2.6],[12,18+z()*3,2],[24,19,2.6]],{s:i});const ol=24+i%2*2.5,a=[];for(let e=0;e<=14;e++){const u=e/14;a.push([22+u*34,19,Math.max(1,ol*Math.sqrt(Math.max(0,1-Math.pow(Math.abs(u*2-.94)/1.06,2.3)))+(u>.95?1.2:0))])}S.brush(a,{wet:1.35,dry:.1,bristle:.2,rough:.4,light:1.3,at:i%2?-.45:.42,s:i+31,round:1});const C=S.image(c);C.ax=1;C.ay=19;back(C,a,4);St.o.push(crop(C,Q))}
 return St};
// A twig is its own picture and turns about its foot; leaves in pairs, each with its own turn, length and side
const twigs=(q,c,z,Z)=>Z.map((a,ai)=>{const K=curve(a.p,1.5),x0=Math.min(...a.p.map(r=>r[0]))-6,y0=Math.min(...a.p.map(r=>r[1]))-6,L=new Sheet(Math.max(...a.p.map(r=>r[0]))+6-x0,Math.max(...a.p.map(r=>r[1]))+6-y0,q,x0,y0),B=[],O=[];
 L.brush(a.p,{wet:1.25,dry:.25,bristle:.4,rough:.5,s:ai*7+4});const n=a.n;
 for(let i=0;i<=n;i++){const u=a.from+(1-a.from)*i/n,j=Math.min(K.length-1,Math.round(u*(K.length-1))),k=K[j],k0=K[Math.max(0,j-6)],w=Math.atan2(k[1]-k0[1],k[0]-k0[0]),g=a.g*(1-.28*Math.pow(i/n,2));
  if(i==n){B.push({x:k[0],y:k[1],w:w+(z()-.5)*.2,f:g*.9,p:.9,art:'v'});if(z()<.6)B.push({x:k[0],y:k[1],w:w+.34*(z()<.5?-1:1),f:g*.66,p:.7,art:'f'});continue}
  for(const sd of[-1,1]){const r=z(),art=r<.5?'v':r<.65?'h':r<.83?'f':'u',sp=.5+.5*z()-(i/n)*.15,X=k[0]-sd*Math.sin(w)*k[2]*.3+(sd>0?Math.cos(w)*2:0),Y=k[1]+sd*Math.cos(w)*k[2]*.3+(sd>0?Math.sin(w)*2:0);if(a.skip&&a.skip(i,sd)){z();z();z();continue}
   let ww=w+sd*sp;ww+=.16*Math.cos(ww)*(z()+.2);B.push({x:X,y:Y,w:ww,f:g*(.78+.4*z()),p:(z()<.3?.5:.8)+.25*z(),art});if(z()<.2&&!a.plain)B.push({x:k[0],y:k[1],w:w+sd*(sp+.55),f:g*1.15,p:1,art:'l'})}
  if((a.o||[]).includes(i))for(let m=0;m<1+(i&1);m++)O.push({x:k[0],y:k[1],w:Math.PI/2+(m?-.45:.3)*(z()+.5),f:1+.2*z(),n:(z()*4)|0,ph:z()*TAU})}
 for(const b of B){b.n=(z()*99)|0;b.ph=z()*TAU}B.sort((a,b)=>'lfhuv'.indexOf(a.art)-'lfhuv'.indexOf(b.art));return{B,O,stick:crop(L.image(c),q),px:a.p[0][0],py:a.p[0][1],free:a.free||0,front:a.front,ph:ai*1.7,d:(a.d||0)+Math.abs(a.p[0][0]-390)*.5+40}});
const drawTwig=(x,q,T,St,W,t,dy)=>{const v=T.free?0:dy(T.px),gT=W(T.d+30),A=gT*.045*Math.sin(t*.95+T.ph)+.008*Math.sin(t*.5+T.ph),ca=Math.cos(A),sa=Math.sin(A),
 set=(X,Y,w,f,p)=>{const dx=X-T.px,dz=Y-T.py,C=Math.cos(w+A)*q*f,S=Math.sin(w+A)*q*f;x.setTransform(C,S,-S*p,C*p,(T.px+dx*ca-dz*sa)*q,(T.py+v+dx*sa+dz*ca)*q)},
 leaf=b=>{const r=Math.hypot(b.x-T.px,b.y-T.py),g=W(T.d+r*1.5),k=St[b.art],c=k[b.n%k.length],w=b.w+g*(.2*Math.sin(t*1.35-r*.02+b.ph*.35)+.09*Math.sin(b.ph))+.022*Math.sin(t*.6+b.ph);set(b.x,b.y,w,b.f*BL,b.p*(1+.12*g*Math.sin(t*1.7+b.ph)));stamp(x,c,-c.ax,-c.ay)};
 let i=0;for(;i<T.B.length&&T.B[i].art=='l';i++)leaf(T.B[i]);set(T.stick.ox,T.stick.oy,0,1,1);stamp(x,T.stick,0,0);
 for(const o of T.O){const g=W(T.d+30);set(o.x,o.y,o.w-A+g*.2*Math.sin(t*1.5+o.ph)+.015*Math.sin(t*.8+o.ph),o.f*BL,1);const c=St.o[o.n];stamp(x,c,-c.ax,-c.ay)}for(;i<T.B.length;i++)leaf(T.B[i])};
// Twigs; none grows from the part under the rug (x 90 to 320)
const TWIGS=[
 {p:[[352,-22,5],[326,0,4.2],[300,24,3.2],[276,42,2.2],[256,60,1]],n:6,g:.95,from:.05,free:1,o:[2,4]},
 {p:[[398,92,5.5],[366,80,4.6],[332,84,3.6],[300,99,2.6],[276,119,1.2]],n:7,g:1,from:.14,free:1,o:[2,5]},
 {p:[[30,226,3.8],[33,205,3.1],[45,182,2.3],[66,160,1]],plain:1,n:5,g:.86,from:.22,o:[2]},
 {p:[[6,233,3.4],[-12,244,2.7],[-26,260,1.9],[-36,282,1]],plain:1,n:4,g:.9,from:.2},
 {p:[[402,34,5],[384,64,4],[370,100,3],[362,138,1.2]],n:6,g:.95,from:.1,free:1,plain:1,front:1,o:[3]},
 {p:[[-92,238,4.4],[-114,220,3.6],[-150,199,2.6],[-194,186,1]],plain:1,n:6,g:.92,from:.16,o:[3]},
 {p:[[-232,228,4.2],[-262,242,3.4],[-290,268,2.4],[-306,304,1]],plain:1,n:6,g:.95,from:.18,o:[2,4]},
 {p:[[-330,219,4.4],[-352,196,3.5],[-392,176,2.5],[-440,166,1]],plain:1,n:6,g:.95,from:.16,o:[2]},
 {p:[[-500,220,4],[-534,232,3.3],[-572,254,2.3],[-600,288,1]],plain:1,n:6,g:.95,from:.16,o:[3]},
 {p:[[-610,228,4.2],[-630,204,3.4],[-666,182,2.4],[-712,172,1]],plain:1,n:6,g:.92,from:.16,o:[3]},
 {p:[[-800,229,3.8],[-826,244,3.1],[-850,270,2.1],[-862,304,1]],plain:1,n:5,g:.9,from:.18,o:[2]},
 {p:[[-900,223,3.8],[-922,200,3],[-960,182,2.1],[-1004,174,1]],plain:1,n:6,g:.9,from:.16},
 {p:[[-1130,213,3.4],[-1156,230,2.7],[-1180,258,1.9],[-1192,290,1]],plain:1,n:5,g:.85,from:.18}];
// The prayer beads, small and from the side: one closed chain laid across the branch
const KX=58,KSP=.62;
const chain=(R)=>{const r0=limbW(KX)/2+R+.5,D=R*2+.2,gap=3,tail=1.6,total=33*D+2*gap+2*tail;let a=50;const b=27;
 const make=a=>{const P=[],n=60,wf=y=>(4.1+2.4*Math.sin(Math.PI*kl(y/a)))*Math.pow(Math.max(0,1-Math.pow(kl(y/a),7)),.6),wr=y=>(4.1+.9*Math.sin(Math.PI*kl(y/b)))*Math.sqrt(Math.max(0,1-Math.pow(kl(y/b),4)));
  const arc=(x,v)=>{for(let k=0;k<=24;k++){const th=v*(Math.PI/2-k/24*Math.PI);P.push([x,-r0*Math.cos(th),r0*Math.sin(th)])}};
  for(let k=0;k<=n;k++){const y=a*Math.sin((1-k/n)*Math.PI/2);P.push([-wf(y),y,r0])}arc(-4.1,1);for(let k=0;k<=n;k++){const y=b*Math.sin(k/n*Math.PI/2);P.push([-wr(y),y,-r0])}for(let k=0;k<=n;k++){const y=b*Math.cos(k/n*Math.PI/2);P.push([wr(y),y,-r0])}arc(4.1,-1);for(let k=0;k<=n;k++){const y=a*Math.sin(k/n*Math.PI/2);P.push([wf(y),y,r0])}
  const l=[0];for(let i=1;i<P.length;i++)l[i]=l[i-1]+Math.hypot(P[i][0]-P[i-1][0],P[i][1]-P[i-1][1],P[i][2]-P[i-1][2]);return{P,l}};
 let w;for(let i=0;i<8;i++){w=make(a);a+=(total-w.l[w.l.length-1])/2}w=make(a);
 const at2=d=>{let i=w.l.findIndex(v=>v>=d);if(i<0)i=w.l.length-1;i=Math.max(1,i);const f=(d-w.l[i-1])/((w.l[i]-w.l[i-1])||1),p=w.P[i-1],q=w.P[i];return{x:mix(p[0],q[0],f),y:mix(p[1],q[1],f),z:mix(p[2],q[2],f)}};
 const L=[];let d=tail;for(let i=0;i<33;i++){if(i==11||i==22){L.push({...at2(d+gap/2),gap:1,v:at2(d),n:at2(d+gap)});d+=gap}L.push({...at2(d+D/2),i});d+=D}
 for(const p of L)p.behind=p.z<0&&Math.atan2(p.z,-p.y)<-.35||p.z<-r0*.9;const F=[];for(let k=0;k<=120;k++){const p=at2(total*k/120);p.behind=p.z<-r0*.35;F.push(p)}return{L,F,a,b,r0,R}};
// The whole picture. Units: 402 is the right edge of the window, y counts down; the rug falls from 190 to 600,
// the roots end near 1010. Only what is above LOW moves, the rest of the trunk is the still picture below the canvas.
const LOW=640,T0=7.3;
window.InkTree=canvas=>{
 const x=canvas.getContext('2d'),later=()=>new Promise(r=>setTimeout(r));let V=null,m=null,job=0,OX=0,OY=0;
 const M=cloth(),past=new Float32Array(256);let head=0,pastT=-1;
 /** The voice (0..1) of the last seconds: it runs through the cloth and the leaves as wind. */
 const hear=(t,level)=>{if(pastT<0||t<pastT)pastT=t-.03;let n=Math.min(256,Math.floor((t-pastT)/.025));pastT+=n*.025;const a=past[head&255];for(let i=1;i<=n;i++)past[++head&255]=a+(level-a)*i/n};
 const W=new Float32Array(128),wind=d=>{d=kl(d/8,0,126.9);const i=d|0;return W[i]+(W[i+1]-W[i])*(d-i)};
 const listen=()=>{for(let i=0;i<128;i++){let s=0;for(let j=0;j<6;j++)s+=past[(head-Math.round((i*.04+j*.13)/.025))&255]*(6-j);W[i]=s/21}};
 async function build(v,mine){
  const{q,night,left,low}=v,F=night?'#ebe6dc':'#171514',G=night?'#0d0b0b':'#f5f4f2',A=night?'#d8475a':'#a81c34',c=rgb(F),z=random(29),off=()=>mine!==job;
  const H=wood(q,c,night,left,low);let r;while(!(r=H.next()).done){await later();if(off())return}
  const{S,L,U}=r.value,lay=(B,after)=>{for(let i=0;i<B.a.length;i++){const v=1-B.a[i];if(v<1)B.a[i]=1-v*Math.sqrt(v)}const C=B.image(c),k=C.getContext('2d');k.globalCompositeOperation='destination-over';k.setTransform(q,0,0,q,-B.ox*q,-B.oy*q);k.fillStyle=G;
    for(const K of U){const a=[],b=[];K.forEach((p,i)=>{const e=K[Math.min(K.length-1,i+1)],f=K[Math.max(0,i-1)],l=Math.hypot(e[0]-f[0],e[1]-f[1])||1,w=p[2]*.47;a.push([p[0]-(e[1]-f[1])/l*w,p[1]+(e[0]-f[0])/l*w]);b.push([p[0]+(e[1]-f[1])/l*w,p[1]-(e[0]-f[0])/l*w])});k.beginPath();a.concat(b.reverse()).forEach((p,i)=>i?k.lineTo(...p):k.moveTo(...p));k.fill()}
    if(after)after(k);return C};
  // the branch moves, so the trunk picture ends where the branch picture begins
  const trunk=lay(S,k=>k.clearRect(100,0,ANG-100.5,300)),limb=lay(L);await later();if(off())return;
  const qr=Math.min(q,v.fine),tex=weave(qr,night);await later();if(off())return;
  const St=leaves(q,c,G,night,z);await later();if(off())return;
  const Zw=twigs(q,c,z,TWIGS.filter(a=>a.p[0][0]>left-40)),r2=chain(2.85),PR=5.2,Ps=[...Array(11)].map((_,i)=>bead(q*.62,c,G,night,PR,i,z));
  for(const p of r2.L){p.ph=z()*TAU;if(!p.gap)Object.assign(p,{a:Ps[p.i%11].a,b:Ps[p.i%11].b})}
  const Fr=[];for(let i=0;i<58;i++)Fr.push({u:(i+.5)/58,l:20+z()*7,n:(z()-.5)*.16,b:[z()-.5,z()-.5,z()-.5,z()-.5]});
  const im=[0,1].map(n=>headBead(q*.4,c,n)),at=atlas([...Object.values(St).flat(),...Zw.map(T=>T.stick),...Ps.flatMap(p=>[p.a,p.b]),...im]);
  for(const a in St)St[a]=St[a].map(at);for(const T of Zw)T.stick=at(T.stick);for(const p of r2.L)if(!p.gap){p.a=at(p.a);p.b=at(p.b)}
  const done={q,night,F,G,A,trunk,limb,S,L,tex,B:buffer(50,172,310,440,qr),Bh:buffer(236,176,112,190,qr),St,Zw,r:r2,PR,Fr,im:im.map(at),qu:tassel(q*.42,rgb(A),z,34,2.1),
   L0:night?palette([27,20,20],[7,5,5],[200,54,70],[74,12,24],[240,234,224],[124,112,106]):palette([253,252,249],[138,136,143],[178,30,52],[84,9,26],[24,19,20],[10,6,8]),
   L1:night?palette([20,15,15],[5,4,4],[120,32,44],[48,9,17],[140,132,124],[62,55,52]):palette([196,193,192],[112,109,114],[128,26,42],[66,10,23],[34,28,29],[12,8,10])};
  await later();if(off())return;canvas.width=Math.round(v.w*v.dpr);canvas.height=Math.round(v.h*v.dpr);V=v;m=done;return true}
 const sway=t=>{const give=wind(120)*3.4*Math.sin(t*1.3)+.9*Math.sin(t*.6);return X=>X>=ANG?0:Math.pow(Math.min(1.25,(ANG-X)/ANG),1.5)*give};
 const N1=NU+1;
 function draw(t){const{q,night,F,G,A,B,Bh,tex,Zw,St,r}=m,unit=()=>x.setTransform(q,0,0,q,OX,OY),dy=sway(t),DARK=night?'#090607':'#171312',W=wind;
  const X=Object.create(null);X.setTransform=(a,b,c,d,e,f)=>x.setTransform(a,b,c,d,e+OX,f+OY);X.drawImage=(...a)=>x.drawImage(...a);
  OX=Math.round(canvas.width-402*q);OY=Math.round(V.oy*V.dpr);
  x.setTransform(1,0,0,1,0,0);x.globalAlpha=1;if(V.clear)x.clearRect(0,0,canvas.width,canvas.height);else{x.fillStyle=G;x.fillRect(0,0,canvas.width,canvas.height)}
  // 1. twigs behind the trunk, twigs on the branch
  for(const T of Zw)if(!T.front)drawTwig(X,q,T,St,W,t,dy);unit();
  // 2. the back of the rug and the far side of the beads
  blow(M.v,t,W,dy);blow(M.h,t,W,dy);const dk=covers(M.v);
  const fringe=(m2,vis)=>{const J=m2.nv*N1,g=W(360),hi=!m2.front;x.fillStyle=hi?(night?'#8b837b':'#5b5657'):F;for(const f of m.Fr){const u=f.u*NU,i=u|0,k=u-i,X=mix(m2.X[J+i],m2.X[J+i+1],k),Y=mix(m2.Y[J+i],m2.Y[J+i+1],k)+2,Z=mix(m2.Z[J+i],m2.Z[J+i+1],k);if(!vis(X,Y-4,Z))continue;const lag=g*.42*Math.sin(t*1.1-4.3+f.u*1.2)+.05*Math.sin(t*.55-2.6)+f.n;
     x.beginPath();for(let n=0;n<4;n++){const a=Math.PI/2-lag*.6+(n-1.5)*.1+f.b[n]*.1,a2=Math.PI/2-lag*1.7+(n-1.5)*.07+f.b[n]*.28,l=f.l*(.9+f.b[n]*.25)*(hi?.6:1),w=.85+f.b[n]*.4,X1=X+Math.cos(a)*l*.5,Y1=Y+Math.sin(a)*l*.5,X2=X1+Math.cos(a2)*l*.5,Y2=Y1+Math.sin(a2)*l*.5;x.moveTo(X-w,Y);x.quadraticCurveTo(X1-w,Y1,X2-.2,Y2);x.lineTo(X2+.2,Y2);x.quadraticCurveTo(X1+w,Y1,X+w,Y);x.closePath()}
     x.moveTo(X+1.7,Y+2.6);x.ellipse(X,Y+2.6,1.7,2.1,0,0,TAU);x.fill()}};
  const pull=(p,w,f)=>{if(p.length<3)return;const A=[],B=[];for(let i=0;i<p.length;i++){const a=p[Math.max(0,i-1)],b=p[Math.min(p.length-1,i+1)],l=Math.hypot(b[0]-a[0],b[1]-a[1])||1,e=w*f(i/(p.length-1),i)*p[i][2]/2;A.push([p[i][0]-(b[1]-a[1])/l*e,p[i][1]+(b[0]-a[0])/l*e]);B.push([p[i][0]+(b[1]-a[1])/l*e,p[i][1]-(b[0]-a[0])/l*e])}x.beginPath();x.moveTo(...A[0]);for(let i=1;i<A.length-1;i++)x.quadraticCurveTo(...A[i],(A[i][0]+A[i+1][0])/2,(A[i][1]+A[i+1][1])/2);x.lineTo(...A[A.length-1]);for(let i=B.length-1;i>0;i--)x.quadraticCurveTo(...B[i],(B[i][0]+B[i-1][0])/2,(B[i][1]+B[i-1][1])/2);x.lineTo(...B[0]);x.fill()};
  Bh.D.fill(0);Bh.Z.fill(-1e9);raster(Bh,tex,M.h,TF,m.L1,dk);Bh.cx.putImageData(Bh.im,0,0);
  fringe(M.h,(X,Y)=>{const k=kl(Y/4|0,0,199);return X>dk.R[k]});x.drawImage(Bh.cv,Bh.ox,Bh.oy,Bh.w/Bh.q,Bh.h/Bh.q);
  {const m=M.h,p=[];x.fillStyle=DARK;for(let j=NR;j<=m.nv;j++){const o=j*N1+NU;p.push([m.X[o],m.Y[o],1])}pull(p,1.5,(f,k)=>.6+.8*n2(k/3,5))}
  const ay=limbY(KX)+dy(KX),gv=W(400),sv=gv*.15*Math.sin(t*1.15+.4)+.016*Math.sin(t*.7),sh=gv*.11*Math.sin(t*1.15+1.5)+.014*Math.sin(t*.7+1),
   spot=p=>{const u=Math.max(0,p.y),th=p.z<0?sh:sv,b=gv*1.1*Math.sin(t*1.7-u*.05)*Math.min(1,u/40);return[KX+p.x-p.z*KSP+u*th+b+(p.z<0?u*.05:0),ay+p.y+p.z*SF-u*th*th*.5]};
  const beads=behind=>{x.globalAlpha=1;unit();x.strokeStyle=behind?(night?'#7b746c':'#8e8a88'):F;x.lineWidth=.9;x.lineJoin='round';x.beginPath();let on=0;for(const p of r.F){if(!!p.behind!=behind){on=0;continue}const o=spot(p);on?x.lineTo(...o):x.moveTo(...o);on=1}x.stroke();
   const s=r.R/m.PR,H=m.PR+3,P=r.L.filter(p=>!!p.behind==behind).sort((a,b)=>behind?b.y-a.y:a.z-b.z||a.y-b.y);
   for(const p of P){const o=spot(p),g=W(410+Math.max(0,p.y)*2.2),n=sm(kl((g-.1)*1.9)),al=behind?(night?.5:.52):1;if(p.gap){if(behind&&p.y<0)continue;const a=spot(p.v),b=spot(p.n),w=Math.atan2(b[1]-a[1],b[0]-a[0]);unit();x.translate(o[0],o[1]);x.rotate(w);x.fillStyle=G;x.fillRect(-1.5,-3.9,3,7.8);x.globalAlpha=behind?.55:1;x.fillStyle=A;x.beginPath();x.ellipse(0,0,1.05,3.3,0,0,TAU);x.fill();x.globalAlpha=1;continue}
    if(behind){unit();x.fillStyle=G;x.beginPath();x.arc(o[0],o[1],r.R+.5,0,TAU);x.fill()}for(const[k,a]of[[p.a,al],[p.b,n*al]]){if(a<.03)continue;x.globalAlpha=a;place(X,q,o[0],o[1],0,s);stamp(x,k,-H,-H)}x.globalAlpha=1}unit()};
  beads(true);
  // 3. branch and trunk
  {const k=m.limb,X0=m.L.ox,Y0=m.L.oy,b=Math.round(16*q),n=Math.round((ANG+1-X0)*q);for(let u=0;u<n;u+=b){const w=Math.min(b,n-u),a=X0+u/q,d0=dy(a),d1=dy(a+w/q);X.setTransform(1,(d1-d0)*q/w,0,1,X0*q+u,(Y0+d0)*q);x.drawImage(k,u,0,w,k.height,0,0,w,k.height)}unit();x.drawImage(m.trunk,m.S.ox,m.S.oy,m.S.cw,m.S.ch)}
  for(const T of Zw)if(T.front)drawTwig(X,q,T,St,W,t,dy);unit();
  // 4. the front of the rug
  const qb=B.q;let bx0=1e9,bx1=0,by0=1e9,by1=0;for(let i=0;i<M.v.X.length;i++){const a=M.v.X[i],b=M.v.Y[i];if(a<bx0)bx0=a;if(a>bx1)bx1=a;if(b<by0)by0=b;if(b>by1)by1=b}bx0=kl(Math.floor((bx0-B.ox-2)*qb),0,B.w);bx1=kl(Math.ceil((bx1-B.ox+2)*qb),0,B.w);by0=kl(Math.floor((by0-B.oy-2)*qb),0,B.h);by1=kl(Math.ceil((by1-B.oy+2)*qb),0,B.h);const bw=bx1-bx0,bh=by1-by0;
  B.D.fill(0,by0*B.w,by1*B.w);B.Z.fill(-1e9,by0*B.w,by1*B.w);raster(B,tex,M.v,TF,m.L0);B.cx.putImageData(B.im,0,0,bx0,by0,bw,bh);
  const seen=(X,Y,Z)=>{const a=((X-B.ox)*qb)|0,b=((Y-B.oy)*qb)|0;return a<0||b<0||a>=B.w||b>=B.h||B.Z[b*B.w+a]<=Z+2};
  {const c=M.v,nv=c.nv,X=c.X,Y=c.Y,Z=c.Z,L=[];
   fringe(c,seen);
   // thickness of the cloth on its open side
   {const a=[],b=[];for(let j=2;j<=nv;j++){const o=j*N1+NU,d=(j<3?.8:2.1)*(.9+.25*n2(j/4,3));a.push([X[o]-.6,Y[o]]);b.push([X[o]+d,Y[o]-(j<3?-.3:.4),j<3?.4:1])}x.fillStyle=night?'#3a2c2b':'#aaa5a2';x.beginPath();a.concat(b.slice().reverse()).forEach((p,i)=>i?x.lineTo(p[0],p[1]):x.moveTo(p[0],p[1]));x.fill();x.fillStyle=DARK;pull(b,1,(f,k)=>.6+.7*n2(k/3,9))}
   x.drawImage(B.cv,bx0,by0,bw,bh,B.ox+bx0/qb,B.oy+by0/qb,bw/qb,bh/qb);
   // folds as ink lines
   for(let j=NR+1;j<=nv;j++)for(let i=1;i<NU;i++){const o=j*N1+i,a=X[o]-X[o-1],b=X[o+1]-X[o];if((a>0)===(b>0))continue;let deep=0;for(let k=1;k<9&&i+k<=NU&&i-k>=0;k++)deep=Math.max(deep,a>0?X[o]-X[o+k]:X[o-k]-X[o]);if(!seen(X[o],Y[o],Z[o]))continue;if(a>0?Z[o]<Z[o+1]:Z[o]<Z[o-1])continue;let g=L.find(l=>l.j==j-1&&Math.abs(l.i-i)<4);if(!g)L.push(g={p:[]});g.j=j;g.i=i;g.p.push([X[o],Y[o],Math.min(1,deep/5)])}
   x.fillStyle=DARK;L.forEach((g,n)=>pull(g.p,night?2.6:2.2,(f,i)=>Math.pow(Math.sin(Math.PI*(.08+.84*f)),.6)*(.65+.7*n2(i/3,n*3+1))));
   x.fillStyle=night?'#4a1a20':DARK;{const p=[];for(let j=0;j<=nv;j++){const o=j*N1;if(seen(X[o],Y[o],Z[o]))p.push([X[o],Y[o],1])}pull(p,1.7,(f,k)=>.6+.8*n2(k/3,2))}
   x.fillStyle=DARK;const p=[];for(let i=0;i<=NU;i++){let b=1e9,bj=0;for(let j=0;j<6;j++)if(Y[j*N1+i]<b){b=Y[j*N1+i];bj=j}p.push([X[bj*N1+i],b+.2,1])}pull(p,1.4,(f,k)=>.5+.9*n2(k/4,7))}
  // 5. the near side of the beads lies on the branch
  beads(false);
  {const io=spot({x:0,y:r.a,z:r.r0}),wi=-sv*1.25+.03,s=.215,k=m.qu,il=58*s,tx=io[0]-Math.sin(wi)*il,ty=io[1]+Math.cos(wi)*il,f=s*1.05/.42;X.setTransform(1,0,0,1,0,0);
   for(let y=0;y<k.height;y+=3){const e=y/k.height,d=Math.pow(e,1.5)*(gv*7*Math.sin(t*1.2-e*1.5)+.8*Math.sin(t*.6-e)-wi*28)*q;x.drawImage(k,0,y,k.width,3,tx*q-k.X0*s*1.05*q+d,(ty-12*s)*q+y*f,k.width*f,3*f+.6)}
   const put=(k,a)=>{if(a<.02)return;x.globalAlpha=a;place(X,q,io[0],io[1],wi,s);stamp(x,k,-22,-7)};put(m.im[0],1);put(m.im[1],sm(kl((gv-.1)*1.9)));x.globalAlpha=1;x.setTransform(1,0,0,1,0,0)}}
 const self={T0,LOW,ready:false,
  /** Paints the parts for this window in small steps. v: w, h (css px), s (px per unit), oy (top, px), dpr, night, fine (sharpness of the rug). */
  async fit(v){const mine=++job;v={clear:0,low:LOW,fine:1.8,left:402-v.w/v.s-4,...v,q:v.s*v.dpr};const ok=await build(v,mine);if(ok)self.ready=true;return ok},
  /** One picture at the time t with the voice at this level. */
  draw(t,level=0){hear(t,level);listen();if(m)draw(t)},
  /** Lower right corner of the rug, where the thread comes loose (units). */
  corner(t){if(!m||pastT<0)blow(M.v,t,wind,sway(t));const o=NV*N1+NU;return[M.v.X[o],M.v.Y[o]]}};
 return self}
})();
