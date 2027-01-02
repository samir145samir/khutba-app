const SUBS=[{"s": 0.4, "e": 1.6, "ar": "عباد الله", "de": "Ihr Diener Allahs.", "tr": "Allah'ın kulları.", "en": "Servants of Allah.", "ur": "اللہ کے بندو!", "pl": "Słudzy Allaha."}, {"s": 2.1, "e": 4.8, "ar": "أوصيكم بتقوى الله عز وجل", "de": "Ich ermahne euch zur Gottesfurcht vor Allah, dem Erhabenen.", "tr": "Size, aziz ve celil olan Allah'a takvayı tavsiye ediyorum.", "en": "I urge you to be mindful of Allah, the Mighty and Majestic.", "ur": "میں تمہیں اللہ عزوجل کے تقویٰ کی نصیحت کرتا ہوں۔", "pl": "Zalecam wam bojaźń wobec Allaha, Potężnego i Wzniosłego."}, {"s": 5.4, "e": 9.0, "ar": "فهي وصية الله للأولين والآخرين", "de": "Denn sie ist Allahs Vermächtnis an die Früheren und die Späteren.", "tr": "Çünkü o, Allah'ın öncekilere ve sonrakilere vasiyetidir.", "en": "For it is Allah's counsel to the first and to the last.", "ur": "کیونکہ یہی اللہ کی وصیت ہے اگلوں اور پچھلوں کے لیے۔", "pl": "Bo to jest zalecenie Allaha dla pierwszych i dla ostatnich."}, {"s": 9.6, "e": 16.6, "q": "4:131", "ar": "وَلَقَدْ وَصَّيْنَا ٱلَّذِينَ أُوتُوا۟ ٱلْكِتَـٰبَ مِن قَبْلِكُمْ وَإِيَّاكُمْ أَنِ ٱتَّقُوا۟ ٱللَّهَ", "de": "Und Wir haben bereits denjenigen, denen vor euch die Schrift gegeben wurde, und euch anbefohlen: Fürchtet Allah!", "tr": "Sizden önce kendilerine kitap verilenlere de, size de Allah’tan korkun diye tavsiye ettik.", "en": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah.", "src": {"de": "Bubenheim", "tr": "Rowwad", "en": "Saheeh International", "ur": "Junagarhi", "pl": "Saheeh International · English"}, "ur": "اور واقعی ہم نے ان لوگوں کو جو تم سے پہلے کتاب دیئے گئے تھے اور تم کو بھی یہی حکم کیا ہے کہ اللہ سے ڈرتے رہو", "pl": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah."}, {"s": 17.8, "e": 18.9, "ar": "أيها الناس", "de": "O ihr Menschen.", "tr": "Ey insanlar.", "en": "O people.", "ur": "اے لوگو!", "pl": "Ludzie."}, {"s": 20.0, "e": 22.6, "ar": "إن الدنيا حلوة خضرة", "de": "Diese Welt ist süß und grün.", "tr": "Dünya tatlı ve yemyeşildir.", "en": "This world is sweet and green.", "ur": "یہ دنیا میٹھی اور سرسبز ہے۔", "pl": "Ten świat jest słodki i zielony."}, {"s": 23.8, "e": 28.4, "ar": "وإن الله مستخلفكم فيها فينظر كيف تعملون", "de": "Allah hat euch darin eingesetzt und sieht, wie ihr handelt.", "tr": "Allah sizi orada halife kılmıştır ve nasıl amel ettiğinize bakar.", "en": "Allah has placed you in it as stewards, and sees how you act.", "ur": "اللہ نے تمہیں اس میں جانشین بنایا ہے اور دیکھتا ہے کہ تم کیسے عمل کرتے ہو۔", "pl": "Allah uczynił was na nim namiestnikami i patrzy, jak postępujecie."}, {"s": 29.5, "e": 31.4, "ar": "فاتقوا فتنة الدنيا", "de": "So hütet euch vor der Versuchung dieser Welt,", "tr": "Dünyanın fitnesinden sakının,", "en": "So beware the trial of this world,", "ur": "پس دنیا کے فتنے سے بچو،", "pl": "Strzeżcie się więc pokusy tego świata,"}, {"s": 32.5, "e": 35.0, "ar": "فإنها متاع الغرور", "de": "denn sie ist nur ein trügerischer Genuss.", "tr": "çünkü o, aldatıcı bir metadır.", "en": "for it is only the enjoyment of delusion.", "ur": "کیونکہ یہ محض دھوکے کا سامان ہے۔", "pl": "bo to tylko złudna rozkosz."}], ENV=[0.0, 0.0, 0.01, 0.01, 0.01, 0.01, 0.02, 0.24, 0.64, 0.79, 0.81, 0.62, 0.86, 0.78, 0.83, 0.67, 0.66, 0.91, 0.94, 0.86, 0.95, 0.92, 0.83, 0.83, 0.54, 0.25, 0.19, 0.15, 0.15, 0.16, 0.12, 0.12, 0.11, 0.1, 0.11, 0.07, 0.08, 0.06, 0.07, 0.06, 0.04, 0.05, 0.77, 0.93, 0.9, 0.93, 0.68, 0.27, 0.73, 0.92, 0.89, 0.97, 0.26, 0.57, 0.92, 0.81, 0.9, 0.79, 0.85, 0.68, 0.34, 0.89, 0.61, 0.2, 0.9, 0.88, 0.9, 0.81, 0.78, 0.79, 0.9, 0.83, 0.84, 0.83, 0.9, 0.81, 0.76, 0.79, 1.0, 0.64, 0.5, 0.91, 0.87, 0.92, 0.91, 0.94, 0.58, 0.87, 0.86, 0.78, 0.65, 0.59, 0.65, 0.51, 0.29, 0.16, 0.15, 0.12, 0.1, 0.12, 0.08, 0.09, 0.09, 0.07, 0.07, 0.05, 0.05, 0.05, 0.06, 0.55, 0.93, 0.95, 0.76, 0.76, 0.81, 0.85, 0.92, 0.78, 0.97, 0.72, 0.22, 0.78, 0.85, 0.91, 0.89, 0.83, 0.91, 0.65, 0.2, 0.8, 0.84, 0.84, 0.88, 0.85, 0.93, 0.83, 0.95, 0.92, 0.79, 0.69, 0.71, 0.66, 0.84, 0.81, 0.72, 0.87, 0.96, 0.99, 0.92, 0.92, 0.91, 0.8, 0.71, 0.71, 0.72, 0.8, 0.84, 0.83, 0.95, 0.91, 0.88, 0.83, 0.88, 0.76, 0.78, 0.8, 0.44, 0.24, 0.77, 0.72, 0.64, 0.79, 0.87, 0.8, 0.85, 0.82, 0.76, 0.65, 0.66, 0.43, 0.19, 0.12, 0.11, 0.1, 0.1, 0.08, 0.08, 0.07, 0.06, 0.07, 0.05, 0.12, 0.65, 1.0, 0.91, 0.84, 0.83, 0.85, 0.7, 0.15, 0.81, 0.89, 0.78, 0.79, 0.99, 1.0, 0.89, 0.62, 0.21, 0.16, 0.18, 0.74, 0.84, 0.71, 0.74, 0.85, 0.98, 0.86, 0.86, 0.74, 0.73, 0.79, 0.88, 0.89, 0.62, 0.73, 0.73, 0.76, 0.8, 0.81, 0.83, 0.82, 0.71, 0.98, 0.9, 0.95, 1.0, 0.99, 0.53, 0.21, 0.98, 0.95, 0.8, 0.81, 0.29, 0.62, 0.83, 0.62, 0.21, 0.94, 0.84, 0.82, 0.81, 0.83, 0.51, 0.94, 0.83, 0.91, 0.83, 0.81, 0.8, 0.82, 0.84, 0.72, 0.14, 0.61, 0.86, 0.92, 0.66, 0.98, 0.93, 0.89, 0.87, 0.72, 0.24, 0.65, 0.95, 0.85, 0.87, 0.91, 0.81, 0.94, 0.87, 0.85, 0.71, 0.89, 0.94, 0.94, 0.94, 0.96, 0.85, 0.85, 0.89, 0.86, 0.8, 0.86, 0.3, 0.29, 0.77, 0.97, 0.84, 0.81, 0.82, 0.75, 0.77, 0.65, 0.16, 0.74, 0.94, 0.88, 0.88, 0.84, 0.25, 0.14, 0.13, 0.29, 0.94, 0.8, 0.13, 0.74, 0.95, 1.0, 0.94, 0.98, 0.99, 0.9, 0.85, 0.88, 0.86, 0.76, 0.33, 0.23, 0.19, 0.17, 0.18, 0.13, 0.13, 0.16, 0.11, 0.1, 0.08, 0.09, 0.07, 0.06, 0.06, 0.06, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.02, 0.87, 0.84, 0.8, 0.74, 0.84, 0.93, 0.93, 0.92, 0.82, 0.93, 1.0, 1.0, 0.88, 0.85, 0.85, 0.85, 0.34, 0.14, 0.16, 0.15, 0.14, 0.16, 0.1, 0.08, 0.1, 0.09, 0.08, 0.07, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.75, 0.82, 0.89, 1.0, 0.97, 0.86, 0.84, 0.88, 0.68, 0.41, 0.34, 0.32, 0.94, 0.91, 0.89, 0.93, 0.88, 0.77, 0.75, 0.89, 0.89, 0.81, 0.81, 0.77, 0.3, 0.59, 0.91, 1.0, 0.98, 1.0, 1.0, 0.97, 0.96, 0.68, 0.23, 0.91, 0.89, 0.84, 0.97, 0.53, 0.6, 0.85, 0.86, 0.81, 0.84, 0.82, 0.86, 0.87, 0.7, 0.41, 0.3, 0.2, 0.16, 0.14, 0.14, 0.13, 0.12, 0.09, 0.1, 0.09, 0.07, 0.06, 0.07, 0.05, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.03, 0.03, 0.03, 0.78, 1.0, 0.95, 0.89, 0.89, 1.0, 0.96, 0.91, 0.93, 0.93, 0.96, 0.96, 0.92, 0.92, 0.85, 0.83, 0.72, 0.92, 0.9, 0.83, 0.84, 0.58, 0.22, 0.17, 0.79, 0.92, 0.42, 0.41, 0.95, 0.89, 1.0, 0.49, 0.75, 0.98, 0.83, 0.29, 0.91, 0.87, 0.83, 0.89, 0.62, 0.63, 0.87, 0.86, 0.89, 0.93, 0.81, 0.82, 0.69, 0.8, 0.76, 0.15, 0.7, 1.0, 0.88, 0.93, 0.83, 0.83, 0.87, 0.79, 0.87, 0.93, 0.8, 0.87, 0.77, 0.19, 0.82, 0.9, 0.9, 0.72, 0.72, 0.89, 0.29, 0.66, 0.86, 0.84, 0.92, 0.98, 0.89, 0.83, 0.98, 0.9, 0.89, 0.82, 0.87, 0.86, 0.84, 0.74, 0.71, 0.68, 0.54, 0.2, 0.16, 0.11, 0.13, 0.1, 0.09, 0.11, 0.09, 0.09, 0.06, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.03, 0.04, 0.03, 0.03, 0.04, 0.07, 0.75, 0.88, 0.14, 0.09, 0.09, 0.9, 0.9, 0.49, 0.29, 1.0, 1.0, 1.0, 0.8, 0.69, 0.99, 0.47, 0.4, 1.0, 0.89, 0.92, 0.27, 0.8, 0.87, 0.51, 0.33, 0.37, 1.0, 1.0, 1.0, 0.91, 0.91, 0.92, 0.85, 0.75, 0.79, 0.81, 0.6, 0.35, 0.2, 0.15, 0.14, 0.14, 0.16, 0.11, 0.1, 0.08, 0.08, 0.07, 0.06, 0.06, 0.05, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.07, 0.8, 0.99, 0.62, 0.82, 0.84, 0.94, 0.89, 0.83, 0.84, 0.84, 0.84, 0.82, 0.83, 0.79, 0.77, 0.84, 0.82, 0.82, 0.92, 0.18, 0.63, 0.93, 0.8, 0.84, 0.75, 0.88, 0.95, 0.89, 0.78, 1.0, 0.95, 0.93, 0.94, 0.99, 0.96, 0.96, 0.88, 0.78, 0.7, 0.64, 0.51, 0.32, 0.22, 0.16, 0.11, 0.11, 0.1, 0.08, 0.06, 0.05, 0.05, 0.03, 0.03, 0.02, 0.02, 0.02, 0.01, 0.01, 0.01, 0.0, 0.0, 0.0], DUR=35.6, LANGS=["de","tr","en"], LNAME={de:"Deutsch",tr:"Türkçe",en:"English",ur:"اردو"};
const $=id=>document.getElementById(id),P=new URLSearchParams(location.search);
const calm=matchMedia('(prefers-reduced-motion: reduce)'),reduce=calm.matches,nightly=matchMedia('(prefers-color-scheme: dark)'),broad=matchMedia('(min-aspect-ratio: 1/1)');
const END=35.2,LOOP=DUR+6,PAGE=document.documentElement.lang; // the phone reads in one language, as in the app
const CUTS={3:[0,5,8],6:[0,4]}; // long sentences stand on the first screen in parts
const stage=$('story').firstElementChild,first=$('first'),car=$('car'),feed=$('feed'),iph=$('iph'),scrn=$('scrn'),yarn=$('yarn');
/** How far the visitor is from the tree (0) to the phone (1); counter.js takes .97 as "has seen the phone". */
let SCROLLP=0;
const esc=x=>String(x).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const ease=x=>x<0?0:x>1?1:x*x*(3-2*x),words=(s,a,b)=>s.split(' ').slice(a,b).map(w=>'<span>'+esc(w)+'</span>').join(' ');
function segAt(t){let i=0;for(let k=0;k<SUBS.length;k++)if(t>=SUBS[k].s-.15)i=k;return i}

// The clock of the sermon: the sound when it plays, otherwise a silent loop.
const au=$('au'),play=$('play'),mute=$('mute');
let start=performance.now(),withAudio=false;
const fixed=P.has('t')?parseFloat(P.get('t')):null;
function clock(){if(fixed!==null)return fixed;if(reduce&&!withAudio)return 27; // less motion: a still picture with the text
 if(withAudio&&!au.paused)return au.currentTime;return ((performance.now()-start)/1000)%LOOP}
$('again').onclick=()=>{if(sound&&!au.muted){au.currentTime=0;au.play().then(()=>{withAudio=true;play.classList.add('gone')}).catch(()=>{start=performance.now()})}else start=performance.now()};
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

// The words on the first screen and the phone
let said='',built=-1;
function buildFeed(upto){const room=feed.parentNode.offsetHeight,top=()=>room-feed.offsetHeight-(parseFloat(feed.style.bottom)||0),old=top();
 feed.innerHTML=SUBS.slice(0,upto+1).map((q,k)=>q.q?`<div class="aqb"><b>{{quran}} · An-Nisa ${esc(q.q)}</b><small>${esc(q.src[PAGE])}</small><div class="o">${esc(q.ar)}</div>${esc(q[PAGE])}</div>`
  :k===upto?`<div class="ait cur"><div class="o">${words(q.ar)}</div><span class="w"></span><span class="rest"></span></div>`:`<div class="ait"><div class="o">${esc(q.ar)}</div>${esc(q[PAGE])}</div>`).join('');
 // the older text moves up, it does not jump
 feed.style.bottom=Math.max(0,room-feed.offsetHeight)+'px';const by=old-top();if(built===upto-1&&!reduce&&feed.animate)feed.animate([{transform:`translateY(${by}px)`},{transform:'none'}],{duration:650,easing:'cubic-bezier(.3,0,.2,1)'});built=upto}
function story(t){const i=segAt(t),q=SUBS[i],over=t>=END;
 {const n=q.ar.split(' ').length,f=reduce?1:Math.min(1,Math.max(0,(t-q.s)/((q.e-q.s)*.88))),on=Math.ceil(f*n),cut=[...(CUTS[i]||[0]),n];let c=0;while(c<cut.length-2&&on>cut[c+1])c++;
  const id=i+'/'+c;if(said!==id){said=id;car.classList.toggle('q',!!q.q);car.innerHTML=words(q.ar,cut[c],cut[c+1]);fitWords()}
  car.style.opacity=over?0:1;car.querySelectorAll('span').forEach((x,k)=>x.classList.toggle('on',k+cut[c]<on))}
 if(built!==i)buildFeed(i);
 const cur=feed.querySelector('.cur');if(!cur)return;
 const sp=cur.querySelectorAll('.o span'),w=cur.querySelector('.w'),r=cur.querySelector('.rest'),txt=q[PAGE],d=q.e-q.s;
 const wa=reduce?1:ease((t-q.s)/(d*.5));sp.forEach((x,j)=>x.style.opacity=j<Math.ceil(wa*sp.length)?1:.15);
 const n=Math.round((reduce?1:Math.min(1,Math.max(0,(t-q.s-d*.25)/Math.max(.9,d*.6))))*txt.length);
 if(w.textContent.length!==n||!r.textContent&&n<txt.length){w.textContent=txt.slice(0,n);r.textContent=txt.slice(n)}}

// Where everything stands. A is the drawing: s px per unit, its top oy, the words' place.
let A=null,slot=null,phone=null;
function layout(){const W=stage.clientWidth,H=first.clientHeight,wide=broad.matches,head=$('head'),act=$('act'),bar=first.querySelector('.top'),nb=bar.offsetTop+bar.offsetHeight;
 const pad=head.offsetLeft;let s,oy;
 if(wide){s=Math.min((H-nb-20)/457*.94,W*.37/310);oy=nb+2-123*s; // the leaves on the branch begin below the links
  stage.style.setProperty('--col',Math.round(Math.min(W-321*s-pad-24,W*.46))+'px');head.style.top=H-act.offsetHeight-head.offsetHeight-Math.min(20,H*.015)+'px'}
 else{const col=x=>Math.round(W-154*x-pad-12);s=.62;for(let k=0;k<4;k++){stage.style.setProperty('--col',col(s)+'px');const navR=bar.offsetLeft+bar.offsetWidth+2,free=H-act.offsetHeight-head.offsetHeight-nb-16,room=c=>Math.min(free/(584-c),W*.62/310);let cut=free<300?120:free<380?120*(380-free)/80:0;
   if(W-162*room(cut)<navR)cut=-16; // no leaves behind the links
   s=room(cut);oy=nb+2-cut*s+Math.max(0,free-(584-cut)*s)*.5}
  head.style.top=H-act.offsetHeight-head.offsetHeight-4+'px'}
 // small windows show the roots: they take the place of the hint
 $('hint').style.visibility=!wide&&W-256*s<act.offsetLeft+act.offsetWidth&&oy+965*s<H-8?'hidden':'';
 stage.style.setProperty('--s',s);stage.style.setProperty('--oy',oy+'px');
 const side=W-(wide?330:326)*s,top=oy+(wide?335:324)*s,ht=head.offsetTop,right=wide?side-28*Math.min(1,s):side-6;
 const big=Math.min(54,H*.056),above=!wide||ht-top>big*3.3; // over the sentence, or beside it where the window is low
 slot={w:above?Math.min(right-16,W*.44):Math.max(120,right-pad-head.offsetWidth-20),h:(above?ht-8:H-20)-top,max:wide?big:34};
 car.style.width=slot.w+'px';car.style.left=right-slot.w+'px';car.style.top=top+'px';
 const w=wide?Math.max(200,Math.min(H*.86,840)/2.174):Math.max(264,Math.min(H*.93/2.174,W-64,390));iph.style.width=w+'px';iph.style.height=w*2.174+'px';scrn.style.transform=`scale(${w/402})`;
 stage.style.setProperty('--roots',Math.round(Math.max(wide?0:140,wide?0:1040*s+oy-H+24))+'px');
 const a=iph.getBoundingClientRect(),b=stage.getBoundingClientRect();phone={x:a.left-b.left,y:a.top-b.top,w,k:w/402,text:$('end').offsetTop+$('end').firstElementChild.offsetTop};
 A={W,H,s,oy,wide};yarn.setAttribute('viewBox',`0 0 ${W} ${stage.clientHeight}`);fitWords();onScroll();paintTree()}
function fitWords(){if(!slot)return;let f=Math.min(slot.max,slot.w/4.4);const q=car.classList.contains('q');if(q)f*=.9;for(let k=0;k<8;k++){car.style.fontSize=f+'px';if(car.scrollHeight<=slot.h&&car.scrollWidth<=slot.w+1)break;f*=.9}}
function onScroll(){if(!A)return;const y=Math.max(0,-stage.getBoundingClientRect().top),way=Math.max(1,phone.y+phone.w*1.087-A.H/2);SCROLLP=Math.min(1,y/way);
 // whoever comes down early finds text on the phone
 if(SCROLLP>.4&&clock()<6&&!withAudio&&fixed===null)start=performance.now()-12000}

// The red thread: twisted wool along a soft curve, from the corner of the rug to the newest line on the phone.
let drawn=0,lineY=0,wool='';const [yBody,yTwist,yHair]=yarn.children,fibre=i=>{const v=Math.sin(i*127.1)*43758.5453;return v-Math.floor(v)};
function thread(t,dt){const{W,H,s,oy,wide}=A,c=tree?tree.corner(t):[280,529],x0=W-(402-c[0])*s,y0=oy+c[1]*s-3,k=phone.k,px=phone.x+13*k;
 const cur=feed.lastElementChild;let goal=phone.y+(cur?123+feed.parentNode.offsetHeight-(parseFloat(feed.style.bottom)||0):500)*k;lineY=lineY&&!reduce?lineY+(goal-lineY)*Math.min(1,dt*5):goal;
 const xr=W-154*s,pts=[[x0,y0]];
 if(wide)pts.push([px,phone.y-4]);else pts.push([xr,Math.max(y0+40,H-4)],[14,phone.text-26],[14,phone.y-86],[px,phone.y+4]);
 pts.push([px,lineY]);
 const way=[];for(let i=0;i<pts.length-1;i++){const[a,b]=pts[i],[e,f]=pts[i+1],g=(f-b)*.5,n=Math.max(2,Math.ceil((Math.abs(e-a)+f-b)/3));for(let j=i?1:0;j<=n;j++){const u=j/n,v=1-u;way.push([v*v*v*a+3*v*v*u*a+3*v*u*u*e+u*u*u*e,v*v*v*b+3*v*v*u*(b+g)+3*v*u*u*(f-g)+u*u*u*f])}}
 const want=reduce?1:Math.min(1,SCROLLP/.86);drawn=reduce?1:drawn+(want-drawn)*Math.min(1,dt*7);
 const tip=y0+30+(lineY-y0-30)*drawn,f=n=>n.toFixed(1);let body='',twist='',hair='',len=0,next=3,i=0,L=way[0];
 for(let n=0;n<way.length;n++){const p=way[n];if(p[1]>tip+.5)break;const dx=p[0]-L[0],dy=p[1]-L[1],d=Math.hypot(dx,dy);body+=(n?'L':'M')+f(p[0])+' '+f(p[1]);
  while(d&&next<=len+d){const u=(next-len)/d,X=L[0]+dx*u,Y=L[1]+dy*u,tx=dx/d,ty=dy/d;twist+=`M${f(X-ty*2-tx*1.9)} ${f(Y+tx*2-ty*1.9)}L${f(X+ty*2+tx*1.9)} ${f(Y-tx*2+ty*1.9)}`;
   if(fibre(i)<.3){const m=fibre(i+9)<.5?-1:1,l=2.3+1.7*fibre(i+5),b=(fibre(i+3)-.5)*5;hair+=`M${f(X+ty*1.4*m)} ${f(Y-tx*1.4*m)}L${f(X+ty*l*m+tx*b)} ${f(Y-tx*l*m+ty*b)}`}next+=5.1;i++}
  len+=d;L=p}
 if(body===wool)return;wool=body;yBody.setAttribute('d',body);yTwist.setAttribute('d',twist);yHair.setAttribute('d',hair)}

// The tree: a still picture first, then the living one (tree.js), loaded when the page stands.
let tree=null,ink=null,shown='',t0=0,fine=1.8,slow=[];const canvas=$('tree');
async function paintTree(){if(!window.InkTree)return;const{W,H,s,oy}=A,key=[W,H,s.toFixed(3),oy.toFixed(1),nightly.matches,fine].join();if(key===shown)return;
 if(shown.split(',').slice(0,5).join()!==key.split(',').slice(0,5).join())canvas.classList.remove('on');shown=key;
 const made=ink||(ink=InkTree(canvas)), // one only: a new size stops the work on the old one
  h=Math.ceil(made.LOW*s+oy);let dpr=Math.min(devicePixelRatio||1,fine>1.5?2.5:1.6);dpr=Math.min(dpr,Math.sqrt(5.5e6/(W*h)));
 if(!await made.fit({w:W,h,s,oy,dpr,night:nightly.matches,fine}))return;
 canvas.style.height=h+'px';if(!tree){tree=made;t0=performance.now()/1000-made.T0}tree.draw(reduce||fixed!==null?made.T0:performance.now()/1000-t0,0);canvas.classList.add('on')}
let lastT=0,lastDraw=0;
function frame(now){if(fixed===null&&!reduce)requestAnimationFrame(frame);if(!A||document.hidden||now-lastDraw<30)return;
 const dt=Math.min(.1,(now-lastDraw)/1000);lastDraw=now;const y=-stage.getBoundingClientRect().top;if(y>stage.clientHeight)return; // nothing of it is on the screen
 const t=clock();story(t);const T=tree?reduce?tree.T0:now/1000-t0:0;
 if(tree&&canvas.classList.contains('on')&&y<canvas.clientHeight&&!reduce){const a=performance.now();tree.draw(T,t<DUR?(ENV[Math.min(ENV.length-1,Math.floor(t*20))]||0)*.72:0);
  slow.push(performance.now()-a);if(slow.length>=24){const m=slow.sort((a,b)=>a-b)[12];slow=[];if(m>20&&fine>1){fine-=.4;paintTree()}}}
 thread(T,dt)}
addEventListener('scroll',()=>{onScroll();if(reduce||fixed!==null)frame(performance.now()+99)},{passive:true});
let wait=0;addEventListener('resize',()=>{clearTimeout(wait);wait=setTimeout(()=>{layout();still()},60)});nightly.addEventListener('change',()=>paintTree());
const still=()=>{if(reduce||fixed!==null){lastDraw=0;frame(performance.now()+99)}};
layout();if(document.fonts)document.fonts.ready.then(()=>{layout();still()});
addEventListener('load',()=>{const s=document.createElement('script');s.src='/assets/tree.js';s.onload=()=>paintTree().then(still);document.head.append(s)});
frame(performance.now()+99);
if(reduce)['play','pause','ended','timeupdate'].forEach(e=>au.addEventListener(e,still));
