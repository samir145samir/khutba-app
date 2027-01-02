/* Gemeinsame Basis. Jede Familie (linie.js, punkte.js, tusche.js) ruft STILE.push({...}) auf. */
window.STILE=[];
window.TAU=Math.PI*2;
window.N=x=>{const s=Math.sin(x*127.1)*43758.5453;return s-Math.floor(s)};            // Zufall 0..1, fest
window.V=x=>{const i=Math.floor(x),f=x-i,u=f*f*(3-2*f);return N(i)*(1-u)+N(i+1)*u};    // weiches Rauschen 0..1
window.say=t=>Math.min(1,Math.max(0,(V(t*.42)-.2)*4))*(.35+.65*V(t*4))*(.55+.45*V(t+40)); // nachgespielte Predigtstimme 0..1; say(t-weg*.005) = Welle, die sich ausbreitet
window.T=(x,y,s,w,c,t,f='Instrument',e='')=>`<i style="left:${x}px;top:${y}px;font:${w} ${s}px/1.08 ${f};color:${c};${e}">${t}</i>`;
/* Aufhängen: w = Rahmen, s = Stil, q = Auflösung, nacht 0/1 */
window.mount=(w,s,q,nacht)=>{w.innerHTML='<span class="p"><canvas></canvas><span class="h">'+s.h(nacht)+'</span></span>';const p=w.firstChild,c=p.firstChild,fit=()=>p.style.transform='scale('+w.clientWidth/402+')';new ResizeObserver(fit).observe(w);fit();c.width=402*q;c.height=874*q;const x=s.webgl?null:c.getContext('2d'),mem={};
 return{w,s,nacht,v:false,night(n){this.nacht=n;p.lastChild.innerHTML=s.h(n)},draw(t,l){if(x){x.setTransform(q,0,0,q,0,0);x.globalAlpha=1;s.f(x,t,l,this.nacht,mem,q)}else s.f(c,t,l,this.nacht,mem,q)}}};
