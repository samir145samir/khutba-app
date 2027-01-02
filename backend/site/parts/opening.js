const SUBS=[{"s": 0.4, "e": 1.6, "ar": "عباد الله", "de": "Ihr Diener Allahs.", "tr": "Allah'ın kulları.", "en": "Servants of Allah.", "ur": "اللہ کے بندو!", "pl": "Słudzy Allaha."}, {"s": 2.1, "e": 4.8, "ar": "أوصيكم بتقوى الله عز وجل", "de": "Ich ermahne euch zur Gottesfurcht vor Allah, dem Erhabenen.", "tr": "Size, aziz ve celil olan Allah'a takvayı tavsiye ediyorum.", "en": "I urge you to be mindful of Allah, the Mighty and Majestic.", "ur": "میں تمہیں اللہ عزوجل کے تقویٰ کی نصیحت کرتا ہوں۔", "pl": "Zalecam wam bojaźń wobec Allaha, Potężnego i Wzniosłego."}, {"s": 5.4, "e": 9.0, "ar": "فهي وصية الله للأولين والآخرين", "de": "Denn sie ist Allahs Vermächtnis an die Früheren und die Späteren.", "tr": "Çünkü o, Allah'ın öncekilere ve sonrakilere vasiyetidir.", "en": "For it is Allah's counsel to the first and to the last.", "ur": "کیونکہ یہی اللہ کی وصیت ہے اگلوں اور پچھلوں کے لیے۔", "pl": "Bo to jest zalecenie Allaha dla pierwszych i dla ostatnich."}, {"s": 9.6, "e": 16.6, "q": "4:131", "ar": "وَلَقَدْ وَصَّيْنَا ٱلَّذِينَ أُوتُوا۟ ٱلْكِتَـٰبَ مِن قَبْلِكُمْ وَإِيَّاكُمْ أَنِ ٱتَّقُوا۟ ٱللَّهَ", "de": "Und Wir haben bereits denjenigen, denen vor euch die Schrift gegeben wurde, und euch anbefohlen: Fürchtet Allah!", "tr": "Sizden önce kendilerine kitap verilenlere de, size de Allah’tan korkun diye tavsiye ettik.", "en": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah.", "src": {"de": "Bubenheim", "tr": "Rowwad", "en": "Saheeh International", "ur": "Junagarhi", "pl": "Saheeh International · English"}, "ur": "اور واقعی ہم نے ان لوگوں کو جو تم سے پہلے کتاب دیئے گئے تھے اور تم کو بھی یہی حکم کیا ہے کہ اللہ سے ڈرتے رہو", "pl": "And We have instructed those who were given the Scripture before you and yourselves to fear Allah."}, {"s": 17.8, "e": 18.9, "ar": "أيها الناس", "de": "O ihr Menschen.", "tr": "Ey insanlar.", "en": "O people.", "ur": "اے لوگو!", "pl": "Ludzie."}, {"s": 20.0, "e": 22.6, "ar": "إن الدنيا حلوة خضرة", "de": "Diese Welt ist süß und grün.", "tr": "Dünya tatlı ve yemyeşildir.", "en": "This world is sweet and green.", "ur": "یہ دنیا میٹھی اور سرسبز ہے۔", "pl": "Ten świat jest słodki i zielony."}, {"s": 23.8, "e": 28.4, "ar": "وإن الله مستخلفكم فيها فينظر كيف تعملون", "de": "Allah hat euch darin eingesetzt und sieht, wie ihr handelt.", "tr": "Allah sizi orada halife kılmıştır ve nasıl amel ettiğinize bakar.", "en": "Allah has placed you in it as stewards, and sees how you act.", "ur": "اللہ نے تمہیں اس میں جانشین بنایا ہے اور دیکھتا ہے کہ تم کیسے عمل کرتے ہو۔", "pl": "Allah uczynił was na nim namiestnikami i patrzy, jak postępujecie."}, {"s": 29.5, "e": 31.4, "ar": "فاتقوا فتنة الدنيا", "de": "So hütet euch vor der Versuchung dieser Welt,", "tr": "Dünyanın fitnesinden sakının,", "en": "So beware the trial of this world,", "ur": "پس دنیا کے فتنے سے بچو،", "pl": "Strzeżcie się więc pokusy tego świata,"}, {"s": 32.5, "e": 35.0, "ar": "فإنها متاع الغرور", "de": "denn sie ist nur ein trügerischer Genuss.", "tr": "çünkü o, aldatıcı bir metadır.", "en": "for it is only the enjoyment of delusion.", "ur": "کیونکہ یہ محض دھوکے کا سامان ہے۔", "pl": "bo to tylko złudna rozkosz."}], ENV=[0.0, 0.0, 0.01, 0.01, 0.01, 0.01, 0.02, 0.24, 0.64, 0.79, 0.81, 0.62, 0.86, 0.78, 0.83, 0.67, 0.66, 0.91, 0.94, 0.86, 0.95, 0.92, 0.83, 0.83, 0.54, 0.25, 0.19, 0.15, 0.15, 0.16, 0.12, 0.12, 0.11, 0.1, 0.11, 0.07, 0.08, 0.06, 0.07, 0.06, 0.04, 0.05, 0.77, 0.93, 0.9, 0.93, 0.68, 0.27, 0.73, 0.92, 0.89, 0.97, 0.26, 0.57, 0.92, 0.81, 0.9, 0.79, 0.85, 0.68, 0.34, 0.89, 0.61, 0.2, 0.9, 0.88, 0.9, 0.81, 0.78, 0.79, 0.9, 0.83, 0.84, 0.83, 0.9, 0.81, 0.76, 0.79, 1.0, 0.64, 0.5, 0.91, 0.87, 0.92, 0.91, 0.94, 0.58, 0.87, 0.86, 0.78, 0.65, 0.59, 0.65, 0.51, 0.29, 0.16, 0.15, 0.12, 0.1, 0.12, 0.08, 0.09, 0.09, 0.07, 0.07, 0.05, 0.05, 0.05, 0.06, 0.55, 0.93, 0.95, 0.76, 0.76, 0.81, 0.85, 0.92, 0.78, 0.97, 0.72, 0.22, 0.78, 0.85, 0.91, 0.89, 0.83, 0.91, 0.65, 0.2, 0.8, 0.84, 0.84, 0.88, 0.85, 0.93, 0.83, 0.95, 0.92, 0.79, 0.69, 0.71, 0.66, 0.84, 0.81, 0.72, 0.87, 0.96, 0.99, 0.92, 0.92, 0.91, 0.8, 0.71, 0.71, 0.72, 0.8, 0.84, 0.83, 0.95, 0.91, 0.88, 0.83, 0.88, 0.76, 0.78, 0.8, 0.44, 0.24, 0.77, 0.72, 0.64, 0.79, 0.87, 0.8, 0.85, 0.82, 0.76, 0.65, 0.66, 0.43, 0.19, 0.12, 0.11, 0.1, 0.1, 0.08, 0.08, 0.07, 0.06, 0.07, 0.05, 0.12, 0.65, 1.0, 0.91, 0.84, 0.83, 0.85, 0.7, 0.15, 0.81, 0.89, 0.78, 0.79, 0.99, 1.0, 0.89, 0.62, 0.21, 0.16, 0.18, 0.74, 0.84, 0.71, 0.74, 0.85, 0.98, 0.86, 0.86, 0.74, 0.73, 0.79, 0.88, 0.89, 0.62, 0.73, 0.73, 0.76, 0.8, 0.81, 0.83, 0.82, 0.71, 0.98, 0.9, 0.95, 1.0, 0.99, 0.53, 0.21, 0.98, 0.95, 0.8, 0.81, 0.29, 0.62, 0.83, 0.62, 0.21, 0.94, 0.84, 0.82, 0.81, 0.83, 0.51, 0.94, 0.83, 0.91, 0.83, 0.81, 0.8, 0.82, 0.84, 0.72, 0.14, 0.61, 0.86, 0.92, 0.66, 0.98, 0.93, 0.89, 0.87, 0.72, 0.24, 0.65, 0.95, 0.85, 0.87, 0.91, 0.81, 0.94, 0.87, 0.85, 0.71, 0.89, 0.94, 0.94, 0.94, 0.96, 0.85, 0.85, 0.89, 0.86, 0.8, 0.86, 0.3, 0.29, 0.77, 0.97, 0.84, 0.81, 0.82, 0.75, 0.77, 0.65, 0.16, 0.74, 0.94, 0.88, 0.88, 0.84, 0.25, 0.14, 0.13, 0.29, 0.94, 0.8, 0.13, 0.74, 0.95, 1.0, 0.94, 0.98, 0.99, 0.9, 0.85, 0.88, 0.86, 0.76, 0.33, 0.23, 0.19, 0.17, 0.18, 0.13, 0.13, 0.16, 0.11, 0.1, 0.08, 0.09, 0.07, 0.06, 0.06, 0.06, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.02, 0.87, 0.84, 0.8, 0.74, 0.84, 0.93, 0.93, 0.92, 0.82, 0.93, 1.0, 1.0, 0.88, 0.85, 0.85, 0.85, 0.34, 0.14, 0.16, 0.15, 0.14, 0.16, 0.1, 0.08, 0.1, 0.09, 0.08, 0.07, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.05, 0.05, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.75, 0.82, 0.89, 1.0, 0.97, 0.86, 0.84, 0.88, 0.68, 0.41, 0.34, 0.32, 0.94, 0.91, 0.89, 0.93, 0.88, 0.77, 0.75, 0.89, 0.89, 0.81, 0.81, 0.77, 0.3, 0.59, 0.91, 1.0, 0.98, 1.0, 1.0, 0.97, 0.96, 0.68, 0.23, 0.91, 0.89, 0.84, 0.97, 0.53, 0.6, 0.85, 0.86, 0.81, 0.84, 0.82, 0.86, 0.87, 0.7, 0.41, 0.3, 0.2, 0.16, 0.14, 0.14, 0.13, 0.12, 0.09, 0.1, 0.09, 0.07, 0.06, 0.07, 0.05, 0.05, 0.05, 0.05, 0.04, 0.04, 0.04, 0.03, 0.03, 0.03, 0.03, 0.03, 0.03, 0.78, 1.0, 0.95, 0.89, 0.89, 1.0, 0.96, 0.91, 0.93, 0.93, 0.96, 0.96, 0.92, 0.92, 0.85, 0.83, 0.72, 0.92, 0.9, 0.83, 0.84, 0.58, 0.22, 0.17, 0.79, 0.92, 0.42, 0.41, 0.95, 0.89, 1.0, 0.49, 0.75, 0.98, 0.83, 0.29, 0.91, 0.87, 0.83, 0.89, 0.62, 0.63, 0.87, 0.86, 0.89, 0.93, 0.81, 0.82, 0.69, 0.8, 0.76, 0.15, 0.7, 1.0, 0.88, 0.93, 0.83, 0.83, 0.87, 0.79, 0.87, 0.93, 0.8, 0.87, 0.77, 0.19, 0.82, 0.9, 0.9, 0.72, 0.72, 0.89, 0.29, 0.66, 0.86, 0.84, 0.92, 0.98, 0.89, 0.83, 0.98, 0.9, 0.89, 0.82, 0.87, 0.86, 0.84, 0.74, 0.71, 0.68, 0.54, 0.2, 0.16, 0.11, 0.13, 0.1, 0.09, 0.11, 0.09, 0.09, 0.06, 0.06, 0.06, 0.05, 0.06, 0.04, 0.04, 0.03, 0.04, 0.03, 0.03, 0.04, 0.07, 0.75, 0.88, 0.14, 0.09, 0.09, 0.9, 0.9, 0.49, 0.29, 1.0, 1.0, 1.0, 0.8, 0.69, 0.99, 0.47, 0.4, 1.0, 0.89, 0.92, 0.27, 0.8, 0.87, 0.51, 0.33, 0.37, 1.0, 1.0, 1.0, 0.91, 0.91, 0.92, 0.85, 0.75, 0.79, 0.81, 0.6, 0.35, 0.2, 0.15, 0.14, 0.14, 0.16, 0.11, 0.1, 0.08, 0.08, 0.07, 0.06, 0.06, 0.05, 0.05, 0.06, 0.04, 0.04, 0.04, 0.04, 0.03, 0.03, 0.07, 0.8, 0.99, 0.62, 0.82, 0.84, 0.94, 0.89, 0.83, 0.84, 0.84, 0.84, 0.82, 0.83, 0.79, 0.77, 0.84, 0.82, 0.82, 0.92, 0.18, 0.63, 0.93, 0.8, 0.84, 0.75, 0.88, 0.95, 0.89, 0.78, 1.0, 0.95, 0.93, 0.94, 0.99, 0.96, 0.96, 0.88, 0.78, 0.7, 0.64, 0.51, 0.32, 0.22, 0.16, 0.11, 0.11, 0.1, 0.08, 0.06, 0.05, 0.05, 0.03, 0.03, 0.02, 0.02, 0.02, 0.01, 0.01, 0.01, 0.0, 0.0, 0.0], DUR=35.6, LANGS=["de","tr","en"], LNAME={de:"Deutsch",tr:"Türkçe",en:"English",ur:"اردو"};
const $=id=>document.getElementById(id),P=new URLSearchParams(location.search);
const reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
const LOOP=DUR+2,PAGE=document.documentElement.lang; // the phone reads in one language, as in the app
const PHONE_UP=4.4,FIRST=2; // he hears two sentences alone, then the phone comes
const story=$('story'),stage=$('stage'),room=$('room'),scene=$('scene'),man=$('man'),mhead=$('mhead'),mbody=$('mbody'),karm=$('karm'),khead=$('khead'),car=$('car'),feed=$('feed'),iph=$('iph'),scrn=$('scrn'),hands=$('hands'),dim=$('dim'),sill=$('sill'),ft=$('ft'),fb=$('fb');
/** How far the phone has come: 0 in his hands, 1 in the middle; counter.js takes .97 as "has seen the phone". */
let SCROLLP=0,A=null;
const esc=x=>String(x).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const clamp=x=>x<0?0:x>1?1:x,ease=x=>{x=clamp(x);return x*x*(3-2*x)},words=s=>s.split(' ').map(w=>'<span>'+esc(w)+'</span>').join(' ');
function segAt(t){let i=0;for(let k=0;k<SUBS.length;k++)if(t>=SUBS[k].s-.15)i=k;return i}

// The clock of the sermon: the sound when it plays, otherwise a silent loop.
const au=$('au'),play=$('play'),mute=$('mute');
let start=performance.now(),withAudio=false;
const fixed=P.has('t')?parseFloat(P.get('t')):null;
function clock(){if(fixed!==null)return fixed;if(reduce&&!withAudio)return 27; // less motion: a still picture with the text
 if(withAudio&&!au.paused)return au.currentTime;return ((performance.now()-start)/1000)%LOOP}
// The sound (350 KB) is only loaded for people who tap. iPhones allow sound only
// inside the tap, so a silent moment opens the player until the file is here.
let sound=null;
play.onclick=()=>{setMuted(false);const go=()=>au.play().then(()=>{withAudio=true;play.classList.add('gone')}).catch(()=>{});
 if(sound){au.currentTime=0;go();return}
 au.src='data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAZGF0YQAAAAA=';au.play().catch(()=>{});
 fetch('/assets/khutba.mp3').then(r=>r.blob()).then(b=>{sound=URL.createObjectURL(b);au.src=sound;go()}).catch(()=>{})};
au.onended=()=>{if(!sound||!withAudio)return;withAudio=false;start=performance.now();play.classList.remove('gone')};
// a call or the lock screen stops the sound: the story goes on without it
au.onpause=()=>{if(!withAudio||au.ended)return;withAudio=false;play.classList.remove('gone');start=performance.now()-au.currentTime*1000};
const setMuted=m=>{au.muted=m;$('wave').style.display=m?'none':'';$('nowave').style.display=m?'':'none';$('mutet').textContent=m?'{{unmute}}':'{{mute}}'};
mute.onclick=()=>setMuted(!au.muted);

// Where everything stands. Called at the start and when the window really gets another size.
const TILT=3*Math.PI/180,FULL=874/402,ROOM={tall:[470,90,980,1060],wide:[-20,90,1700,1060]}; // the cuttings of the room: x, y, width, height
function put(e,x,y,w,h){e.style.left=x+'px';e.style.top=y+'px';e.style.width=w+'px';e.style.height=h+'px'}
function layout(){const W=stage.clientWidth,S=stage.clientHeight,H=Math.round((story.clientHeight-S)/1.1),low=Math.max(0,S-H),wide=W>=H,head=$('head');
 stage.style.setProperty('--low',low+'px');
 const sb=head.offsetTop+head.offsetHeight,sr=head.offsetLeft+head.offsetWidth,foot=H-fb.offsetHeight; // end of the sentence, start of the buttons
 sill.style.height=fb.offsetHeight+62+low+'px';
 let x,y,w,kx,s,off;
 if(wide){y=H<560?56:84;w=Math.min(W*.24,340,(foot-y)*402/470);x=Math.max(sr+(H<560?20:36),W*.42);
  kx=x+w+(W-x-w)*.48;s=Math.min((foot-70)/458,Math.max(W/1600,kx/1040));off=foot+10-760*s}
 else{const free=foot-sb,lift=free>310?Math.min(150,free*.34):14; // when there is room he stands above the phone, otherwise beside it
  y=sb+lift;w=Math.min(W*(lift>60?.53:.48),340,(foot-y)*402/470);x=W-w-Math.max(18,W*.06);
  s=Math.max(W/900,Math.min(.00155*W,(foot-sb-38)/500));off=sb+38-302*s;kx=lift>60?Math.min(W*.62,x+w*.45):x-34*s*1.5}
 y=Math.max(y,foot-w*FULL-8);y+=w*Math.sin(TILT);
 const big=Math.min(H*.86,820),B={w:big/FULL,y:(H-big)/2};B.x=(W-B.w)/2;
 A={x,y,w,B,H};
 // the room: the imam stands at 1040, 470
 const[rx,ry,rw,rh]=ROOM[matchMedia('(min-aspect-ratio:1/1)').matches?'wide':'tall'],ux=kx-1040*s;
 room.style.width=W+'px';room.style.height=S+'px';put(scene,ux+rx*s,off+ry*s,rw*s,rh*s);
 const on=(e,X,Y,k,b)=>{const i=e.querySelector('img');put(e,(X-rx)*s,(Y-ry)*s,0,0);e.style.transformOrigin='0 0';put(i,b[0]*k*s,b[1]*k*s,b[2]*k*s,b[3]*k*s)};
 on(karm,1040-31*1.15,478-98*1.15,1.15,[-50,-55,70,75]);on(khead,1040,478-110*1.15,1.15,[-24,-44,52,62]);
 $('roomi').style.width=rw*s+'px';$('roomi').style.height=rh*s+'px';
 $('sky').style.height=wide?'':sb+110+'px';$('sky').style.setProperty('--sb',sb-6+'px');
 // the listener: his head below the sentence, his shoulders into the foot
 const m=Math.min(w/.393,(foot-sb-16)/.47),mx=x-(wide?.6:.56)*m,my=foot-.8*m,u=m/560;put(man,mx,my,m,m);
 put(mbody.querySelector('img'),-70*u,300*u,580*u,350*u);put(mhead.querySelector('img'),140*u,170*u,156*u,214*u);
 // what he hears stands where the phone will be: beside the niche on wide screens, under the sentence on phones
 const slot=wide?Math.max(130,kx-352*s-sr-20):W;car.style.width=slot+'px';car.style.fontSize=wide?Math.min(44,slot/5.6)+'px':'';
 car.style.transform=wide?`translate(${sr+10}px,${y+(foot-y)*.12}px)`:`translate(0,${sb+8}px)`;
 // the phone has its final size from the start and is only made smaller: in his hands the foot hides its lower end
 const k=B.w/402,a=A.w/402,seen=(foot-y)/a;iph.style.width=B.w+'px';iph.style.height=big+'px';scrn.style.transform=`scale(${k})`;
 A.lift=Math.max(0,716-(seen-128));
 const hu=B.w/226,hy=seen*k-352*hu;put(hands.querySelector('img'),-50*hu,hy+290*hu,330*hu,240*hu);
 scroll()}

// Scrolling only moves and fades finished layers.
let last=0,due=0;
function scroll(){due=0;if(!A)return;const{x,y,w,B,H}=A,d=Math.max(0,scrollY-story.offsetTop),p=clamp(d/(H*1.1)),z=ease((p-.04)/.8),f=1-z,out=clamp(1-p/.16);SCROLLP=clamp(p/.84);
 iph.style.transform=`translate3d(${x+(B.x-x)*z}px,${y+(B.y-y)*z}px,0) rotate(${-3*f}deg) scale(${(w+(B.w-w)*z)/B.w})`;
 feed.style.transform=`translate3d(0,${-A.lift*(1-ease(z*1.6))}px,0)`;
 hands.style.opacity=clamp(1.2-z*7);hands.style.transform=`translate3d(0,${z*B.w*.9}px,0)`;sill.style.opacity=clamp(1-z*2.2);dim.style.opacity=z*.86;
 room.style.transform=`scale(${1+z*.16})`;man.style.transform=`translate3d(0,${z*H*.3}px,0)`;man.style.opacity=clamp(1.15-z*1.5);car.style.visibility=p>.1?'hidden':'';
 for(const e of[ft,fb]){e.style.opacity=out;e.classList.toggle('gone',!out)}
 // whoever scrolls down early finds text on the phone
 if(p>.02&&clock()<6&&!withAudio&&fixed===null)start=performance.now()-12000}
let seen=true;
addEventListener('scroll',()=>{last=performance.now();if(!due&&seen)due=requestAnimationFrame(scroll)},{passive:true});
if('IntersectionObserver' in window)new IntersectionObserver(([e])=>{seen=e.isIntersecting;if(seen&&!due)due=requestAnimationFrame(scroll)}).observe(story);

// The story: he can't read the Arabic either -> phone -> his language, Quran recognised. Ten small steps a second, the
// stylesheet makes the movements between them; while a finger scrolls only the large things change.
let said=-1,built=-1,pose='';
function build(upto){feed.innerHTML=SUBS.slice(FIRST,upto+1).map((q,j)=>q.q?`<div class="aqb"><b>{{quran}} · An-Nisa ${esc(q.q)}</b><small>${esc(q.src[PAGE])}</small><div class="o">${esc(q.ar)}</div>${esc(q[PAGE])}</div>`
 :j===upto-FIRST?`<div class="ait cur"><div class="o">${words(q.ar)}</div><span class="w"></span><span class="rest"></span></div>`:`<div class="ait"><div class="o">${esc(q.ar)}</div>${esc(q[PAGE])}</div>`).join('');
 built=upto}
function step(){if(!seen||document.hidden)return;const t=clock(),i=segAt(t),pre=i<FIRST&&t<PHONE_UP,busy=performance.now()-last<160;
 car.style.opacity=t<PHONE_UP?1:0;
 if(pre){const q=SUBS[i];if(said!==i){said=i;car.innerHTML=words(q.ar)}const n=reduce?99:Math.ceil((t-q.s)/((q.e-q.s)*.8)*car.children.length);[...car.children].forEach((x,k)=>x.classList.toggle('on',k<n))}
 iph.classList.toggle('up',t>PHONE_UP);
 if(!reduce){ // he tilts his head, looks at his neighbour, shrugs; later he nods now and then
  const nod=t>9&&(t-9)%6.5<.7,a=t>1&&t<2.4?'rotate(-7deg)':t>2.5&&t<3.6?'translateX(2.6%) rotate(5deg)':nod?'rotate(-3.5deg)':'none',b=t>3.7&&t<4.2?'translateY(-2.4%)':'none';
  if(pose!==a+b){pose=a+b;mhead.style.transform=b!=='none'?b:a;mbody.style.transform=b}
  karm.style.transform=`rotate(${(-(ENV[Math.min(ENV.length-1,Math.floor(t*20))]||0)*20).toFixed(1)}deg)`}
 if(busy&&built>=0)return;
 const k=Math.max(i,FIRST),q=SUBS[k];if(built!==k)build(k);
 const cur=feed.querySelector('.cur');if(!cur)return;const d=q.e-q.s,sp=cur.querySelectorAll('.o span'),w=cur.querySelector('.w'),r=cur.querySelector('.rest'),txt=q[PAGE],from=Math.max(q.s,k===FIRST?PHONE_UP+.7:0);
 const wa=reduce?1:ease((t-from)/(d*.5));sp.forEach((x,j)=>x.style.opacity=j<Math.ceil(wa*sp.length)?1:.15);
 const n=Math.round((reduce?1:clamp((t-from-d*.2)/Math.max(.9,d*.6)))*txt.length);if(w.textContent.length!==n||!r.textContent&&n<txt.length){w.textContent=txt.slice(0,n);r.textContent=txt.slice(n)}}

let size='';const sized=()=>[stage.clientWidth,stage.clientHeight,story.clientHeight].join();
function resized(){const n=sized();if(n!==size){size=n;layout()}} // the toolbar of the phone changes none of these
addEventListener('resize',resized);resized();if(document.fonts)document.fonts.ready.then(layout);
step();if(fixed===null)setInterval(step,100);
