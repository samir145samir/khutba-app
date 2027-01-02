// anonymous website counter: no cookie, no ID, nothing stored on the device
{const P0=new URLSearchParams(location.search),K=P0.get('k');
 const src=(()=>{if(K&&/^(w|i|qr|t|f|y)$/.test(K)){history.replaceState(null,'',location.pathname+location.hash);return K}
  let h='';try{h=new URL(document.referrer).hostname}catch(e){}
  if(!h||/openkhutbah\.com$/.test(h))return 'direct';
  if(/(^|\.)google\./.test(h))return 'google';if(/bing\.|duckduckgo|ecosia|yahoo|qwant|startpage|brave/.test(h))return 'search';
  if(/instagram/.test(h))return 'instagram';if(/facebook|(^|\.)fb\./.test(h))return 'facebook';if(/tiktok/.test(h))return 'tiktok';
  if(/youtube|youtu\.be/.test(h))return 'youtube';if(/(^|\.)x\.com$|twitter|(^|\.)t\.co$/.test(h))return 'x';return 'other'})();
 const sent={},post=b=>{try{const j=JSON.stringify(b);if(navigator.sendBeacon&&navigator.sendBeacon('/v1/web',new Blob([j],{type:'application/json'})))return;fetch('/v1/web',{method:'POST',headers:{'content-type':'application/json'},body:j,keepalive:true}).catch(()=>{})}catch(e){}};
 const send=(e,x)=>{if(sent[e])return;sent[e]=1;post(Object.assign({e,src},x||{}))};
 let cta='{{ctaState}}';
 const LBL={soon:'{{soon}}',beta:'{{beta}}',preorder:'{{pre}}',live:'{{get}}'};
 function applyCta(c){if(!c)return;cta=c.state||'soon';document.getElementById('beta').hidden=cta!=='beta';document.querySelectorAll('[data-cta]').forEach(a=>{a.dataset.state=cta;a.querySelector('.ctl').textContent=LBL[cta]||LBL.soon;if(cta!=='soon'&&c.url){a.href=c.url;a.target='_blank';a.rel='noopener'}else a.removeAttribute('href')})}
 sent.view=1;fetch('/v1/web',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({e:'view',src})}).then(r=>r.json()).then(d=>applyCta(d.cta)).catch(()=>{});
 let vis=0,last=document.visibilityState==='visible'?performance.now():0;
 const tick=()=>{if(last){vis+=performance.now()-last;last=performance.now()}if(vis>=10000)send('engaged');else setTimeout(tick,1000)};setTimeout(tick,1000);
 document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible')last=performance.now();else{if(last)vis+=performance.now()-last;last=0;vitals()}});
 document.querySelectorAll('[data-cta]').forEach(a=>a.addEventListener('click',()=>{post({e:'cta',src,state:cta})}));
 document.querySelectorAll('a[href="#moscheen"]').forEach(a=>a.addEventListener('click',()=>send('mosque')));
 document.querySelectorAll('a[href^="mailto:"]').forEach(a=>a.addEventListener('click',()=>send('mail')));
 $('play').addEventListener('click',()=>send('audio'));au.addEventListener('ended',()=>{if(sound)send('audio_end')});
 addEventListener('scroll',()=>{if(SCROLLP>=.97)send('phone')},{passive:true});
 const foot=document.querySelector('.fbar');if(foot&&'IntersectionObserver' in window){const io=new IntersectionObserver(es=>{if(es.some(x=>x.isIntersecting)){send('bottom');io.disconnect()}});io.observe(foot)}
 let lcp=0,inp=0;try{new PerformanceObserver(l=>{for(const e of l.getEntries())lcp=e.startTime}).observe({type:'largest-contentful-paint',buffered:true})}catch(e){}
 try{new PerformanceObserver(l=>{for(const e of l.getEntries())if(e.interactionId)inp=Math.max(inp,e.duration)}).observe({type:'event',buffered:true,durationThreshold:40})}catch(e){}
 function vitals(){if(lcp||inp)send('vitals',{lcp:Math.round(lcp),inp:Math.round(inp)})}
 addEventListener('pagehide',vitals);}
