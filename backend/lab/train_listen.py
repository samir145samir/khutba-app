"""Training, step 1 (cheap GPU, llama.cpp image): Arabic text to learn from.
Sermons of the tests are never used (dates in test.json). Old sermons exist
only as sound; Cohere writes them down, like the phone will later."""
import sys,json,time,re,subprocess,urllib.request,os,io,wave,uuid,numpy as np
from concurrent.futures import ThreadPoolExecutor
W='/tmp/w'; OUT=sys.argv[1]; LIMIT=int(sys.argv[2]); sys.path.insert(0,W); import lab
log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True)
lab.KHUTBAHS=[(f'{y}-01-01',None) for y in range(2018,2027)]; idx=lab.index(); T=set(json.load(open(f'{W}/test.json'))['dates'])
plain=lambda t: re.sub(r'\s+',' ',re.sub(r'\(\s*\)|[﴿﴾«»]','',re.sub(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]','',t))).strip()
def units(text):
    acc=['']
    for p in re.split(r'(?<=[.!؟،:؛])\s+',text):
        if len(acc[-1])<40 or (len(acc[-1])+len(p)<110 and acc[-1][-1] not in '.!؟'): acc[-1]=(acc[-1]+' '+p).strip()
        else: acc.append(p)
    return [a for a in acc if 15<len(a)<500]
def en(d):
    try: return lab.docx(lab.get(idx[d][('en','doc')]))
    except Exception: return []
def written(d):
    try: return dict(date=d,kind='text',units=units(plain(' '.join(lab.docx(lab.get(idx[d][('ar','doc')]))[2:]))),en=en(d))
    except Exception: return None
free=[d for d in sorted(idx) if d not in T]
with ThreadPoolExecutor(8) as p: out=[x for x in p.map(written,[d for d in free if ('ar','doc') in idx[d]]) if x and len(x['units'])>10]
log('written sermons',len(out),'units',sum(len(o['units']) for o in out)); json.dump(out,open(OUT,'w'),ensure_ascii=False)
s=subprocess.Popen(['/app/llama-server','-m',f'{W}/c.gguf','--mmproj',f'{W}/cm.gguf','--port','8101','-ngl','99','-c','16384','--parallel','4','--temp','0'],stdout=open(f'{W}/s.log','w'),stderr=subprocess.STDOUT)
for _ in range(120):
    if s.poll() is not None: raise SystemExit(open(f'{W}/s.log').read()[-300:])
    try: urllib.request.urlopen('http://127.0.0.1:8101/health',timeout=2); break
    except Exception: time.sleep(1)
def hear(x):
    f=f'{W}/{uuid.uuid4().hex}.wav'; w=wave.open(f,'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes((np.clip(x,-1,1)*32767).astype('<i2').tobytes()); w.close()
    r=subprocess.run(['curl','-s','-m','300','http://127.0.0.1:8101/v1/audio/transcriptions','-F',f'file=@{f}','-F','language=ar','-F','response_format=json','-F','temperature=0'],capture_output=True,text=True).stdout; os.remove(f)
    try: return json.loads(r)['text'].strip()
    except Exception: return ''
have={o['date'] for o in out}; old=[d for d in free if d not in have and ('ar','mp3') in idx[d]]; old=[old[i] for i in np.random.default_rng(6).permutation(len(old))][:LIMIT]; log('only sound',len(old))
def sound(d):
    try: y=lab.pcm(lab.get(idx[d][('ar','mp3')]),1200); return d,y/np.sqrt((y**2).mean())*.06,en(d)
    except Exception: return d,None,None
with ThreadPoolExecutor(6) as dl, ThreadPoolExecutor(4) as p:
    for n,(d,y,e) in enumerate(dl.map(sound,old)):
        if y is None: continue
        t=' '.join(x for x in p.map(hear,[c for c,_,_ in lab.chunks(y)]) if x); u=units(t)
        if len(u)>10: out.append(dict(date=d,kind='sound',units=u,en=e))
        if n%10==9: log(n+1,'heard, units',sum(len(o['units']) for o in out)); json.dump(out,open(OUT,'w'),ensure_ascii=False)
s.terminate(); json.dump(out,open(OUT,'w'),ensure_ascii=False); log('LISTEN DONE',len(out),sum(len(o['units']) for o in out))
