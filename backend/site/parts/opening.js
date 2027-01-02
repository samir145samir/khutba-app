const SUBS=[{"s": 0.4, "e": 1.6, "ar": "عباد الله", "de": "Ihr Diener Allahs.", "tr": "Allah'ın kulları.", "en": "Servants of Allah.", "ur": "اللہ کے بندو!", "pl": "Słudzy Allaha."}, {"s": 2.1, "e": 4.8, "ar": "أوصيكم بتقوى الله عز وجل", "de": "Ich ermahne euch zur Gottesfurcht vor Allah, dem Erhabenen.", "tr": "Size, aziz ve celil olan Allah'a takvayı tavsiye ediyorum.", "en": "I urge you to be mindful of Allah, the Mighty and Majestic.", "ur": "میں تمہیں اللہ عزوجل کے تقویٰ کی نصیحت کرتا ہوں۔", "pl": "Zalecam wam bojaźń wobec Allaha, Potężnego i Wzniosłego."}, {"s": 5.4, "e": 9.0, "ar": "فهي وصية الله للأولين والآخرين", "de": "Denn sie ist Allahs Vermächtnis an die Früheren und die Späteren.", "tr": "Çünkü o, Allah'ın öncekilere ve sonrakilere vasiyetidir.", "en": "For it is Allah's counsel to the first and to the last.", "ur": "کیونکہ یہی اللہ کی وصیت ہے اگلوں اور پچھلوں کے لیے۔", "pl": "Bo to jest zalecenie Allaha dla pierwszych i dla ostatnich."}, {"s": 9.6, "e": 16.6, "q": "4:131", "ar": "وَلَقَدْ وَصَّيْنَا ٱلَّذِينَ أُوتُوا۟ ٱلْكِتَـٰبَ مِن قَبْلِكُمْ وَإِيَّاكُمْ أَنِ ٱتَّقُوا۟ ٱللَّهَ", "de": "Und Wir haben bereits denjenigen, denen vor euch die Schrift gegeben wurde, und euch anbefohlen: Fürchtet Allah!", "tr": "Sizden önce kendilerine kitap verilenlere de, size de Allah’tan korkun diye tavsiye ettik.", "en": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah.", "src": {"de": "Bubenheim", "tr": "Rowwad", "en": "Saheeh International", "ur": "Junagarhi", "pl": "Saheeh International · English"}, "ur": "اور واقعی ہم نے ان لوگوں کو جو تم سے پہلے کتاب دیئے گئے تھے اور تم کو بھی یہی حکم کیا ہے کہ اللہ سے ڈرتے رہو", "pl": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah."}, {"s": 17.8, "e": 18.9, "ar": "أيها الناس", "de": "O ihr Menschen.", "tr": "Ey insanlar.", "en": "O people.", "ur": "اے لوگو!", "pl": "Ludzie."}, {"s": 20.0, "e": 22.6, "ar": "إن الدنيا حلوة خضرة", "de": "Diese Welt ist süß und grün.", "tr": "Dünya tatlı ve yemyeşildir.", "en": "This world is sweet and green.", "ur": "یہ دنیا میٹھی اور سرسبز ہے۔", "pl": "Ten świat jest słodki i zielony."}, {"s": 23.8, "e": 28.4, "ar": "وإن الله مستخلفكم فيها فينظر كيف تعملون", "de": "Allah hat euch darin eingesetzt und sieht, wie ihr handelt.", "tr": "Allah sizi orada halife kılmıştır ve nasıl amel ettiğinize bakar.", "en": "Allah has placed you in it as stewards, and sees how you act.", "ur": "اللہ نے تمہیں اس میں جانشین بنایا ہے اور دیکھتا ہے کہ تم کیسے عمل کرتے ہو۔", "pl": "Allah uczynił was na nim namiestnikami i patrzy, jak postępujecie."}, {"s": 29.5, "e": 31.4, "ar": "فاتقوا فتنة الدنيا", "de": "So hütet euch vor der Versuchung dieser Welt,", "tr": "Dünyanın fitnesinden sakının,", "en": "So beware the trial of this world,", "ur": "پس دنیا کے فتنے سے بچو،", "pl": "Strzeżcie się więc pokusy tego świata,"}, {"s": 32.5, "e": 35.0, "ar": "فإنها متاع الغرور", "de": "denn sie ist nur ein trügerischer Genuss.", "tr": "çünkü o, aldatıcı bir metadır.", "en": "for it is only the enjoyment of delusion.", "ur": "کیونکہ یہ محض دھوکے کا سامان ہے۔", "pl": "bo to tylko złudna rozkosz."}], ENV=[0.0, 0.0, 0.01, 0.01, 0.01, 0.01, 0.02, 0.24, 0.64, 0.79, 0.81, 0.62, 0.86, 0.78, 0.83, 0.67, 0.66, 0.91, 0.94, 0.86, 0.95, 0.92, 0.83, 0.83, 0.54, 0.25, 0.19, 0.15, 0.15, 0.16, 0.12, 0.12, 0.11, 0.1, 0.11, 0.07, 0.08, 0.06, 0.07, 0.06, 0.04, 0.05, 0.77, 0.93, 0.9, 0.93, 0.68, 0.27, 0.73, 0.92, 0.89, 0.97, 0.26, 0.57, 0.92, 0.81, 0.9, 0.79, 0.85, 0.68, 0.34, 0.89, 0.61, 0.2, 0.9, 0.88, 0.9, 0.81, 0.78, 0.79, 0.9, 0.83, 0.84, 0.83, 0.9, 0.81, 0.76, 0.79, 1.0, 0.64, 0.5, 0.91, 0.87, 0.92, 0.91, 0.94, 0.58, 0.87, 0.86, 0.78, 0.65, 0.59, 0.65, 0.51, 0.29, 0.16, 0.15, 0.12, 0.1, 0.12, 0.08, 0.09, 0.09, 0.07, 0.07, 0.05, 0.05, 0.05, 0.06, 0.55, 0.93, 0.95, 0.76, 0.76, 0.81, 0.85, 0.92, 0.78, 0.97, 0.72, 0.22, 0.78, 0.85, 0.91, 0.89, 0.83, 0.91, 0.65, 0.2, 0.8, 0.84, 0.84, 0.88, 0.85, 0.93, 0.83, 0.95, 0.92, 0.79, 0.69, 0.71, 0.66, 0.84, 0.81, 0.72, 0.87, 0.96, 0.99, 0.92, 0.92, 0.91, 0.8, 0.71, 0.71, 0.72, 0.8, 0.84, 0.83, 0.95, 0.91, 0.88, 0.83, 0.88, 0.76, 0.78, 0.8, 0.44, 0.24, 0.77, 0.72, 0.64, 0.79, 0.87, 0.8, 0.85, 0.82, 0.76, 0.65, 0.66, 0.43, 0.19, 0.12, 0.11, 0.1, 0.1, 0.08, 0.08, 0.07, 0.06, 0.07, 0.05, 0.12, 0.65, 1.0, 0.91, 0.84, 0.83, 0.85, 0.7, 0.15, 0.81, 0.89, 0.78, 0.79, 0.99, 1.0, 0.89, 0.62, 0.21, 0.16, 0.18, 0.74, 0.84, 0.71, 0.74, 0.85, 0.98, 0.86, 0.86, 0.74, 0.73, 0.79, 0.88, 0.89, 0.62, 0.73, 0.73, 0.76, 0.8, 0.81, 0.83, 0.82, 0.71, 0.98, 0.9, 0.95, 1.0, 0.99, 0.53, 0.21, 0.98, 0.95, 0.8, 0.81, 0.29, 0.62, 0.83, 0.62, 0.21, 0.94, 0.84, 0.82, 0.81, 0.83, 0.51, 0.94, 0.83, 0.91, 0.83, 0.81, 0.8, 0.82, 0.84, 0.72, 0.14, 0.61, 0.86, 0.92, 0.66, 0.98, 0.93, 0.89, 0.87, 0.72, 0.24, 0.65, 0.95, 0.85, 0.87, 0.91, 0.81, 0.94, 0.87, 0.85, 0.71, 0.89, 0.94, 0.94, 0.94, 0.96, 0.85, 0.85, 0.89, 0.86, 0.8, 0.86, 0.3, 0.29, 0.77, 0.97, 0.84, 0.81, 0.82, 0.75, 0.77, 0.65, 0.16, 0.74, 0.94, 0.88, 0.88, 0.84, 0.25, 0.14, 0.13, 0.29, 0.94, 0.8, 0.13, 0.74, 0.95, 1.0, 0.94, 0.98, 0.99, 0.9, 0.85, 0.88, 0.86, 0.76, 0.33, 0.23, 0.19, 0.17, 0.18, 0.13, 0.13, 0.16, 0.11, 0.1, 0.08, 0.09, 0.07, 0.06, 0.06, 0.06, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.02, 0.87, 0.84, 0.8, 0.74, 0.84, 0.93, 0.93, 0.92, 0.82, 0.93, 1.0, 1.0, 0.88, 0.85, 0.85, 0.85, 0.34, 0.14, 0.16, 0.15, 0.14, 0.16, 0.1, 0.08, 0.1, 0.09, 0.08, 0.07, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.75, 0.82, 0.89, 1.0, 0.97, 0.86, 0.84, 0.88, 0.68, 0.41, 0.34, 0.32, 0.94, 0.91, 0.89, 0.93, 0.88, 0.77, 0.75, 0.89, 0.89, 0.81, 0.81, 0.77, 0.3, 0.59, 0.91, 1.0, 0.98, 1.0, 1.0, 0.97, 0.96, 0.68, 0.23, 0.91, 0.89, 0.84, 0.97, 0.53, 0.6, 0.85, 0.86, 0.81, 0.84, 0.82, 0.86, 0.87, 0.7, 0.41, 0.3, 0.2, 0.16, 0.14, 0.14, 0.13, 0.12, 0.09, 0.1, 0.09, 0.07, 0.06, 0.07, 0.05, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.03, 0.03, 0.03, 0.78, 1.0, 0.95, 0.89, 0.89, 1.0, 0.96, 0.91, 0.93, 0.93, 0.96, 0.96, 0.92, 0.92, 0.85, 0.83, 0.72, 0.92, 0.9, 0.83, 0.84, 0.58, 0.22, 0.17, 0.79, 0.92, 0.42, 0.41, 0.95, 0.89, 1.0, 0.49, 0.75, 0.98, 0.83, 0.29, 0.91, 0.87, 0.83, 0.89, 0.62, 0.63, 0.87, 0.86, 0.89, 0.93, 0.81, 0.82, 0.69, 0.8, 0.76, 0.15, 0.7, 1.0, 0.88, 0.93, 0.83, 0.83, 0.87, 0.79, 0.87, 0.93, 0.8, 0.87, 0.77, 0.19, 0.82, 0.9, 0.9, 0.72, 0.72, 0.89, 0.29, 0.66, 0.86, 0.84, 0.92, 0.98, 0.89, 0.83, 0.98, 0.9, 0.89, 0.82, 0.87, 0.86, 0.84, 0.74, 0.71, 0.68, 0.54, 0.2, 0.16, 0.11, 0.13, 0.1, 0.09, 0.11, 0.09, 0.09, 0.06, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.03, 0.04, 0.03, 0.03, 0.04, 0.07, 0.75, 0.88, 0.14, 0.09, 0.09, 0.9, 0.9, 0.49, 0.29, 1.0, 1.0, 1.0, 0.8, 0.69, 0.99, 0.47, 0.4, 1.0, 0.89, 0.92, 0.27, 0.8, 0.87, 0.51, 0.33, 0.37, 1.0, 1.0, 1.0, 0.91, 0.91, 0.92, 0.85, 0.75, 0.79, 0.81, 0.6, 0.35, 0.2, 0.15, 0.14, 0.14, 0.16, 0.11, 0.1, 0.08, 0.08, 0.07, 0.06, 0.06, 0.05, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.07, 0.8, 0.99, 0.62, 0.82, 0.84, 0.94, 0.89, 0.83, 0.84, 0.84, 0.84, 0.82, 0.83, 0.79, 0.77, 0.84, 0.82, 0.82, 0.92, 0.18, 0.63, 0.93, 0.8, 0.84, 0.75, 0.88, 0.95, 0.89, 0.78, 1.0, 0.95, 0.93, 0.94, 0.99, 0.96, 0.96, 0.88, 0.78, 0.7, 0.64, 0.51, 0.32, 0.22, 0.16, 0.11, 0.11, 0.1, 0.08, 0.06, 0.05, 0.05, 0.03, 0.03, 0.02, 0.02, 0.02, 0.01, 0.01, 0.01, 0.0, 0.0, 0.0], DUR=35.6, LANGS=["de","tr","en"], LNAME={de:"Deutsch",tr:"Türkçe",en:"English",ur:"اردو"};
const NS="http://www.w3.org/2000/svg", $=id=>document.getElementById(id);
const el=(t,a,p)=>{const e=document.createElementNS(NS,t);for(const k in a)e.setAttribute(k,a[k]);p&&p.appendChild(e);return e};
let seed=7;const rnd=()=>(seed=(seed*16807)%2147483647)/2147483647;
const reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
const P=new URLSearchParams(location.search);

// arcade: columns and arches behind
const arc=$('arcade');
for(let x=-60;x<1700;x+=230){ if(Math.abs(x+115-800)<170) continue;
 el('path',{d:`M${x+30} 640V330q0-70 85-110q85 40 85 110v310z`,fill:'#111916'},arc);
 el('path',{d:`M${x+30} 330q0-70 85-110q85 40 85 110`,fill:'none',stroke:'#2a3630','stroke-width':2},arc);
 el('rect',{x:x+6,y:200,width:24,height:440,fill:'#0b100e'},arc);
 el('rect',{x:x,y:196,width:36,height:10,fill:'#0b100e'},arc);
}
el('rect',{x:-1600,y:-900,width:4800,height:1050,fill:'#080c0b'},arc);
for(let x=40;x<1600;x+=120) el('path',{d:`M${x} 150v-40q20-28 40 0v40z`,fill:'#0f1613'},arc);
// windows + light shafts
const sh=$('shafts');
[[180,118],[420,118],[1180,118],[1420,118]].forEach(([x,y],i)=>{
 el('path',{d:`M${x} ${y}v-26q16-22 32 0v26z`,fill:'#e9dcb8','fill-opacity':.55},arc);
 const g=el('path',{d:`M${x} ${y}L${x+32} ${y}L${x+32+260} ${y+620}L${x+20+150} ${y+620}Z`,fill:'url(#shaft)'},sh);
 g.dataset.ph=i;
});
// lamps
const lp=$('lamps');
[[360,300],[560,250],[1120,260],[1300,310],[800,170]].forEach(([x,y])=>{
 el('line',{x1:x,y1:150,x2:x,y2:y,stroke:'#2b322d','stroke-width':1.5},lp);
 el('circle',{cx:x,cy:y+8,r:60,fill:'url(#lamp)'},lp);
 el('path',{d:`M${x-9} ${y}h18l-4 14h-10z`,fill:'#f7dba0'},lp);
});
// carpet rows with perspective
const rw=$('rows');[652,668,688,714,746,786,836,896].forEach(y=>el('line',{x1:-1600,y1:y,x2:3200,y2:y,'stroke-width':y>700?3:2},rw));
// stairs
const st=$('stairs');for(let i=0;i<8;i++){const x=908+i*12,y=618-i*18;el('rect',{x,y,width:14,height:648-y,fill:'#0a0e0c'},st)}
// congregation
const pp=$('people'), HEAD=['kufi','ghutra','none','turban','kufi','none','ghutra','cap'];
const people=[];
function person(x,y,s,kind,child){
 const g=el('g',{transform:`translate(${x} ${y}) scale(${s})`},pp);
 const b=el('g',{},g);
 const w=child?30:44,h=child?50:66;
 const hr=child?11:15;
 el('path',{d:`M${-w} 0C${-w} ${-h*.45} ${-w*.9} ${-h*.78} ${-w*.45} ${-h*.86}L${-hr*.55} ${-h*.95}L${hr*.55} ${-h*.95}L${w*.45} ${-h*.86}C${w*.9} ${-h*.78} ${w} ${-h*.45} ${w} 0Z`,fill:'#040706'},b);
 const hy=-h-hr*.8;
 const hd=el('g',{transform:`translate(0 ${hy})`},b);
 el('ellipse',{cx:0,cy:0,rx:hr*.86,ry:hr,fill:'#040706'},hd);
 if(kind==='kufi') el('path',{d:`M${-hr} -2a${hr} ${hr*.8} 0 0 1 ${hr*2} 0z`,fill:'#0b0f0d'},hd);
 if(kind==='ghutra'){el('path',{d:`M${-hr-2} -4Q0 ${-hr-13} ${hr+2} -4L${hr+9} ${hr+20}Q0 ${hr+10} ${-hr-9} ${hr+20}Z`,fill:'#060908'},hd);el('path',{d:`M${-hr} -6h${hr*2}`,stroke:'#0f1412','stroke-width':4},hd)}
 if(kind==='turban') el('ellipse',{cx:0,cy:-6,rx:hr+5,ry:hr*.75,fill:'#060908'},hd);
 if(kind==='cap') el('path',{d:`M${-hr} -3q${hr} -${hr*1.4} ${hr*2} 0z`,fill:'#060908'},hd);
 el('path',{d:`M${-hr*.8} ${-hr*.55}Q0 ${-hr*1.25} ${hr*.8} ${-hr*.55}`,fill:'none',stroke:'#f2d9a2','stroke-opacity':.16+rnd()*.12,'stroke-width':2},hd);
 el('path',{d:`M${-w*.92} ${-h*.6}C${-w*.85} ${-h*.8} ${-w*.6} ${-h*.85} ${-w*.45} ${-h*.86}`,fill:'none',stroke:'#f2d9a2','stroke-opacity':.08,'stroke-width':2},b);
 people.push({b,hd,ph:rnd()*6.28,turn:rnd()<.25,hy});
}
[[700,.78,13],[790,1,11],[900,1.32,8]].forEach(([y,s,n],r)=>{
 const step=1600/n; for(let i=0;i<=n;i++){
  let x=i*step+(r%2?step/2:0)+(rnd()-.5)*24;
  if(r===0 && x>860 && x<1080) continue;
  person(x,y,s*(0.92+rnd()*.14),HEAD[Math.floor(rnd()*HEAD.length)],r>0&&rnd()<.1);
 }});
// dust
const du=$('dust'),motes=[];for(let i=0;i<46;i++){const m=el('circle',{r:(rnd()*1.6+.6).toFixed(1),'fill-opacity':0},du);motes.push({m,x:150+rnd()*1400,y:140+rnd()*500,v:.2+rnd()*.5,p:rnd()*6.28})}

// story: the visitor can't read the Arabic either -> phone -> his language, Quran recognised
const GONE=.09, PHONE_UP=4.4, SCREEN_ON=5.1, FIRST_PHONE=2, END=35.2, LOOP=DUR+6;
// One phone reads in one language, as in the app.
const PAGE=document.documentElement.lang, langOf=()=>PAGE;let lang=langOf(FIRST_PHONE);
const car=$('car'),cine=$('cine'),glow=$('glow'),feed=$('feed'),endc=$('end'),iph=$('iph'),scrn=$('scrn');stage=$('story').firstElementChild;let SCROLLP=0,UP=0;
const esc=x=>String(x).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
function segAt(t){let i=0;for(let k=0;k<SUBS.length;k++)if(t>=SUBS[k].s-.15)i=k;return i}
const ease=x=>x<0?0:x>1?1:x*x*(3-2*x);
let built=-1,builtLang='';
const BOOK='<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="#30d158" stroke-width="2"><path d="M5 3h11a3 3 0 0 1 3 3v15H8a3 3 0 0 1-3-3z"/><path d="M5 18a3 3 0 0 1 3-3h11"/></svg>';
function buildFeed(upto){lang=langOf(upto);feed.innerHTML=SUBS.slice(FIRST_PHONE,upto+1).map((q,j)=>{const k=FIRST_PHONE+j,cur=k===upto,lg=langOf(k);
 if(q.q)return `<div class="aqb"><div class="h">${BOOK}<span>{{quran}} · An-Nisa ${esc(q.q)}</span><span class="tr">${esc(q.src[lg])}</span></div><div class="o">${esc(q.ar)}</div><div class="t">${esc(q[lg])}</div></div>`;
 return cur?`<div class="ait cur"><div class="o">${q.ar.split(' ').map(w=>'<span>'+esc(w)+'</span>').join(' ')}</div><div class="t"><span class="w"></span><i class="caret"></i><span class="rest"></span></div></div>`:`<div class="ait"><div class="o">${esc(q.ar)}</div><div class="t">${esc(q[lg])}</div></div>`}).join('');
 built=upto;builtLang=lang;}
function story(t){
 const ended=t>=END&&SCROLLP<GONE; endc.classList.toggle('on',ended);stage.classList.toggle('ended',ended); if(ended)return;
 const i=segAt(t),s=SUBS[i],pre=i<FIRST_PHONE;
 // act 1: large Arabic, no help
 cine.style.opacity=pre?1:0;
 if(pre){ if(car.dataset.i!=i){car.dataset.i=i;car.innerHTML=s.ar.split(' ').map(w=>'<span>'+esc(w)+'</span>').join(' ')}
  const f=Math.min(1,Math.max(0,(t-s.s)/((s.e-s.s)*.8)));const sp=car.querySelectorAll('span');sp.forEach((x,k)=>x.classList.toggle('on',reduce||k<Math.ceil(f*sp.length)))}
 // the man: tilts, looks at his neighbour, shrugs; later nods now and then
 let rot=0,dx=0,shr=0;
 if(!reduce){ rot=ease((t-1.0)/.6)*-7*(1-ease((t-2.4)/.5)); const lk=ease((t-2.5)/.5)*(1-ease((t-3.6)/.5)); dx=lk*16; rot+=lk*9;
  const sk=t-3.7; shr=(sk>0&&sk<.9)?Math.sin(sk/.9*Math.PI)*12:0;
  if(t>9){const n=(t-9)%6.5;rot+= n<.8?Math.sin(n/.8*Math.PI)*-4:0}}
 $('mhead').setAttribute('transform',`translate(${dx} ${-shr}) rotate(${rot} 218 350)`);
 $('shoulders').setAttribute('transform',`translate(0 ${-shr*.7})`);
 UP=SCROLLP>0||(reduce&&t>PHONE_UP)?1:ease((t-PHONE_UP)/.8);
 const on=t>SCREEN_ON; iph.classList.toggle('on',UP>0); glow.style.opacity=on?1:0; placePhone();
 $('rim1').setAttribute('stroke-opacity',on?.55:0);$('rim2').setAttribute('stroke-opacity',on?.4:0);
 if(on){ const k=Math.max(i,FIRST_PHONE),q=SUBS[k];
  if(built!==k||builtLang!==lang)buildFeed(k);
  const cur=feed.querySelector('.ait.cur');
  if(cur){const st=Math.max(q.s,SCREEN_ON+.1),sp=cur.querySelectorAll('.o span'),w=cur.querySelector('.w'),r=cur.querySelector('.rest'),c=cur.querySelector('.caret'),txt=q[langOf(k)];
   const wa=reduce?1:ease((t-st)/((q.e-st)*.4)); sp.forEach((x,j)=>x.style.opacity=j<Math.ceil(wa*sp.length)?1:.15);
   const p=reduce?1:Math.min(1,Math.max(0,(t-st-(q.e-st)*.3)/Math.max(.9,(q.e-st)*.55))), n=Math.round(p*txt.length);
   if(w.textContent.length!==n){w.textContent=txt.slice(0,n);r.textContent=txt.slice(n)}
   c.style.opacity=(p>0&&p<1)?1:0}
 }
}
$('again').onclick=()=>{endc.classList.remove('on');if(sound&&!au.muted){au.currentTime=0;au.play().then(()=>{withAudio=true;play.classList.add('gone')}).catch(()=>{start=performance.now()})}else start=performance.now()};
// neighbours read along in their own languages
const NL=['Türkçe','English','Deutsch','Türkçe','English'];
const nphones=[];people.slice(0,14).forEach((p,k)=>{if(k%3)return;const r=el('rect',{x:-9,y:-40,width:18,height:28,rx:3,fill:'#bff3d0',opacity:0},p.b);
 const tx=el('text',{x:0,y:-48,'text-anchor':'middle',class:'nl',opacity:0},p.b);tx.textContent=NL[nphones.length%NL.length];nphones.push({r,tx,at:10+nphones.length*1.4})});
const svg=$('scene');
// loop
const au=$('au'),play=$('play'),mute=$('mute');
let start=performance.now(),withAudio=false;
const fixed=P.has('t')?parseFloat(P.get('t')):null;
function clock(){if(fixed!==null)return fixed;if(reduce&&!withAudio)return 27; // less motion: a still picture with the text
 if(withAudio&&!au.paused)return au.currentTime;return ((performance.now()-start)/1000)%LOOP}
function frame(){const t=clock(),T=performance.now()/1000;
 story(t);nphones.forEach(n=>{const v=t>n.at&&t<END;n.r.setAttribute("opacity",v?.55:0);n.tx.setAttribute("opacity",v?.9:0)});
 const e=ENV[Math.min(ENV.length-1,Math.floor(t*20))]||0;
 const ka=$('karm'),kh=$('khead');
 ka.setAttribute('transform',`translate(-41 -60) rotate(${(reduce?0:-e*16+Math.sin(T*1.1)*3).toFixed(1)})`);
 kh.setAttribute('transform',`translate(0 -126) rotate(${(reduce?0:Math.sin(T*.9)*2-e*4).toFixed(1)})`);
 if(!reduce){
  people.forEach(p=>{const s=1+Math.sin(T*.8+p.ph)*.006;p.b.setAttribute('transform',`scale(1 ${s.toFixed(4)})`);
   if(p.turn)p.hd.setAttribute('transform',`translate(${(Math.sin(T*.25+p.ph)*2).toFixed(2)} ${p.hy})`)});
  motes.forEach(o=>{o.y+= -o.v*.12;o.x+=Math.sin(T*.4+o.p)*.15;if(o.y<120)o.y=640;o.m.setAttribute('cx',o.x.toFixed(1));o.m.setAttribute('cy',o.y.toFixed(1));o.m.setAttribute('fill-opacity',(.25+.25*Math.sin(T+o.p)).toFixed(2))});
  document.querySelectorAll('#shafts path').forEach(p=>p.setAttribute('opacity',(.75+.25*Math.sin(T*.3+ +p.dataset.ph)).toFixed(2)));
 }
 if(fixed===null)requestAnimationFrame(frame)}
// The sound (350 KB) is only loaded for people who tap. iPhones allow sound only
// inside the tap, so a silent moment opens the player until the file is here.
let sound=null;
play.onclick=()=>{setMuted(false);const go=()=>au.play().then(()=>{withAudio=true;play.classList.add('gone')}).catch(()=>{});
 if(sound){au.currentTime=0;go();return}
 au.src='data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAZGF0YQAAAAA=';au.play().catch(()=>{});
 fetch('/assets/khutba.mp3').then(r=>r.blob()).then(b=>{sound=URL.createObjectURL(b);au.src=sound;go()}).catch(()=>{})};
au.onended=()=>{if(!sound||!withAudio)return;withAudio=false;start=performance.now()-END*1000;play.classList.remove('gone')};
// a call or the lock screen stops the sound: the story goes on without it
au.onpause=()=>{if(!withAudio||au.ended)return;withAudio=false;play.classList.remove('gone');start=performance.now()-au.currentTime*1000};
const setMuted=m=>{au.muted=m;$('wave').style.display=m?'none':'';$('nowave').style.display=m?'':'none';$('mutet').textContent=m?'{{unmute}}':'{{mute}}'};
mute.onclick=()=>setMuted(!au.muted);

// The room between the sentence and the foot, measured; everything in the film is placed by it.
// One app, two places: in his hand, where the dark foot swallows its lower end, then whole in the middle while you scroll.
const TILT=3*Math.PI/180,FULL=874/402;let A=null;
function layout(){const W=innerWidth,S=stage.clientHeight,H=$('story').clientHeight-S,low=S-H,wide=W>=H,head=$('head'),act=$('act'),fg=$('fg');
 const sb=head.offsetTop+head.offsetHeight,sr=head.offsetLeft+head.offsetWidth,foot=H-act.offsetHeight; // end of the sentence, start of the buttons
 stage.style.setProperty('--foot',act.offsetHeight+'px');stage.style.setProperty('--low',low+'px');$('sill').style.height=act.offsetHeight+80+low+'px';
 let x,y,w,kx,s,off;
 if(wide){y=H<560?56:84;w=Math.min(W*.24,340,(foot-y)*402/470);x=Math.max(sr+(H<560?20:36),W*.42);
  kx=x+w+(W-x-w)*.48;s=Math.min((foot-70)/458,Math.max(W/1600,kx/1040));off=foot+10-760*s}
 else{const free=foot-sb,lift=free>310?Math.min(140,free*.31):14; // when there is room he stands above the phone, otherwise beside it
  y=sb+lift;w=Math.min(W*(lift>60?.53:.48),340,(foot-y)*402/470);x=W-w-Math.max(18,W*.06);
  s=Math.max(W/900,Math.min(lift>60?9:.0012*W,(foot-sb-38)/500));off=sb+38-302*s;kx=lift>60?Math.min(W*.62,x+w*.45):x-34*s*1.5}
 y=Math.max(y,foot-w*FULL-8);
 const vis=foot-y-4; A={x,y:y+w*Math.sin(TILT),w,vis:vis-w*Math.sin(TILT),foot};
 svg.setAttribute('viewBox',`${1040-kx/s} ${-off/s} ${W/s} ${S/s}`);
 // the listener: his head below the sentence, his shoulders into the foot
 const m=Math.min(w/.393,(foot+20-sb-16)/.34);fg.style.width=fg.style.height=m+'px';fg.style.transform=`translate(${x-(wide?.6:.56)*m}px,${foot+20-.71*m}px)`;
 // what he hears stands where the phone will be: beside the niche on wide screens, under the sentence on phones
 const slot=wide?Math.max(130,kx-352*s-sr-20):W;cine.style.width=slot+'px';cine.style.padding=wide?0:'';car.style.fontSize=wide?Math.min(44,slot/5.6)+'px':'';
 cine.style.transform=wide?`translate(${sr+10}px,${y+A.vis*.12}px)`:`translate(0,${sb+8}px)`;
 placePhone()}
function rectBig(){const W=innerWidth,H=$('story').clientHeight-stage.clientHeight;const h=Math.min(H*.84,820),w=h/FULL;return{x:(W-w)/2,y:(H-h)/2,w}}
function placePhone(){if(!A)return;const B=rectBig(),p=Math.min(1,Math.max(0,(SCROLLP-GONE)/(1-GONE))),z=ease(p),mix=(a,b)=>a+(b-a)*z;
 const w=mix(A.w,B.w),k=w/402,full=w*FULL,open=Math.min(1,z*2.5);
 const seen=Math.min(full,A.vis+(full-A.vis)*open),h=seen*UP; // only the part above the foot exists: nothing lies under the buttons
 iph.style.width=w+'px';iph.style.height=h+'px';iph.style.transform=`translate(${mix(A.x,B.x)}px,${mix(A.y,B.y)+(1-UP)*A.vis}px) rotate(${-3*(1-z)}deg)`;
 scrn.style.transform=`scale(${k})`;scrn.style.boxShadow=z>.02?'':'0 0 0 9px #1a201e';
 const cut=874-h/k;scrn.style.clipPath=cut>1?`inset(-12px -12px ${cut}px -12px)`:'none';
 const hn=iph.querySelector('.hands');hn.style.height=w*420/226+'px';hn.style.transform=`translateY(${seen-w*420/226+w*.17+(1-UP)*20}px)`;hn.style.opacity=UP<1?UP:1-z*2;
 feed.style.bottom=Math.max(200,874-seen/k+50/k*(1-open))+'px'} // the last line stays above the dark edge
{const story=$('story'),dim=$('dim'),fg=$('fg'),sill=$('sill');
 function onScroll(){SCROLLP=Math.min(1,Math.max(0,-story.getBoundingClientRect().top/(story.clientHeight-stage.clientHeight)));const z=ease((SCROLLP-GONE)/(1-GONE));
  if(SCROLLP>0&&clock()<6&&!withAudio)start=performance.now()-12000;
  // first the words and the buttons go, only then the phone grows
  stage.style.setProperty('--out',Math.max(0,1-SCROLLP/(GONE-.01)));stage.classList.toggle('sc',SCROLLP>0);stage.classList.toggle('away',SCROLLP>=GONE-.01);
  dim.style.opacity=z*.8;svg.style.transformOrigin='70% 70%';svg.style.transform=z?`scale(${1+z*.3})`:'';
  fg.style.opacity=1-z;sill.style.opacity=Math.max(0,1-z*2.5);placePhone()}
 addEventListener('scroll',onScroll,{passive:true});addEventListener('resize',()=>{layout();onScroll()});layout();onScroll();
 if(document.fonts)document.fonts.ready.then(layout);
 if('ResizeObserver' in window){const ro=new ResizeObserver(layout);ro.observe($('head'));ro.observe($('act'))}}
frame();

