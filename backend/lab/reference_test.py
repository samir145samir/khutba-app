"""Audio lab, part 4: translators against the authority's own English
translation. No AI judge: known measuring programs compare each output with
the official text. Runs on a rented GPU in two steps:
  python reference_test.py make     official texts -> sentence pairs, phone translators
  python reference_test.py score    adds chrF, COMET-22 and MetricX-24 for every system in out-en.json
"""
import sys,json,time,re,subprocess,urllib.request,os,numpy as np
from concurrent.futures import ThreadPoolExecutor
W=os.environ.get('W','/tmp/w'); sys.path.insert(0,W)
log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True)

def make():
    import lab; from sentence_transformers import SentenceTransformer
    lab.KHUTBAHS=[(f'{y}-01-01',None) for y in (2024,2025,2026)]
    idx=lab.index(); ok=[d for d in sorted(idx) if ('ar','doc') in idx[d] and ('en','doc') in idx[d]]; ok=[ok[i] for i in np.random.default_rng(8).permutation(len(ok))][:60]
    def load(d):
        try: return d,lab.docx(lab.get(idx[d][('ar','doc')])),lab.docx(lab.get(idx[d][('en','doc')]))
        except Exception: return None
    with ThreadPoolExecutor(8) as p: L=[x for x in p.map(load,ok) if x]
    plain=lambda t: re.sub(r'\s+',' ',re.sub(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]','',t)).strip()
    cut=lambda ps,r: [s.strip() for p in ps for s in re.split(r,p) if len(s.strip())>12]
    m=SentenceTransformer('sentence-transformers/LaBSE',device='cuda'); out=[]
    for d,a,e in L:
        A=cut([plain(x) for x in a],r'(?<=[.؟!:])\s+'); E=cut(e,r'(?<=[.?!:])\s+')
        if len(A)<8 or len(E)<8: continue
        ja=lambda i,n:' '.join(A[i:i+n]); je=lambda j,n:' '.join(E[j:j+n]); M=4
        va={(i,n):None for n in range(1,M+1) for i in range(len(A)-n+1)}; ve={(j,n):None for n in range(1,M+1) for j in range(len(E)-n+1)}
        for v,f in ((va,ja),(ve,je)):
            k=list(v); x=m.encode([f(*q) for q in k],normalize_embeddings=True,batch_size=128); v.update(zip(k,x))
        # best monotone pairing; joining several sentences or skipping one costs a little
        B=np.full((len(A)+1,len(E)+1),-1e9); B[0,0]=0; T={}
        for i in range(len(A)+1):
            for j in range(len(E)+1):
                if B[i,j]<-1e8: continue
                for n,k in [(1,0),(0,1)]+[(n,k) for n in range(1,M+1) for k in range(1,M+1) if n==1 or k==1 or (n==2 and k==2)]:
                    if i+n>len(A) or j+k>len(E): continue
                    s=-.05 if n*k==0 else (float(va[i,n]@ve[j,k])-.35)*(n+k)/2-.04*(n+k-2)
                    if B[i,j]+s>B[i+n,j+k]: B[i+n,j+k]=B[i,j]+s; T[i+n,j+k]=(n,k)
        i,j=len(A),len(E)
        while i or j:
            n,k=T[i,j]; i-=n; j-=k
            if n*k:
                x,y,s=ja(i,n),je(j,k),float(va[i,n]@ve[j,k])
                if s>.72 and 50<len(x)<420 and .8<len(y)/len(x)<2.2: out.append(dict(date=d,ar=x,en=y,sim=round(s,3)))
    seen=set(); out=[o for o in out if not (o['ar'][:60] in seen or seen.add(o['ar'][:60]))]
    log('pairs',len(out),'sermons',len({o['date'] for o in out})); out=[out[i] for i in sorted(np.random.default_rng(9).permutation(len(out))[:400])]
    del m
    for tag,f in (('hy3','h7.gguf'),('hy3s','h1.gguf')):
        s=subprocess.Popen(['/app/llama-server','--port','8102','-ngl','99','--jinja','-m',f'{W}/{f}','-c','16384','--parallel','8'],stdout=open(f'{W}/s.log','w'),stderr=subprocess.STDOUT)
        for _ in range(200):
            if s.poll() is not None: raise SystemExit('server failed')
            try: urllib.request.urlopen('http://127.0.0.1:8102/health',timeout=2); break
            except Exception: time.sleep(1)
        def one(o):
            t='Translate the following text into English. Note that you must ONLY output the translated result without any additional explanation:\n\n'+o['ar']
            q=urllib.request.Request('http://127.0.0.1:8102/v1/chat/completions',json.dumps({'messages':[{'role':'user','content':t}],'max_tokens':600,'temperature':0}).encode(),{'content-type':'application/json'})
            return json.load(urllib.request.urlopen(q,timeout=300))['choices'][0]['message']['content'].strip()
        with ThreadPoolExecutor(8) as p:
            for o,r in zip(out,p.map(one,out)): o[tag]=r
        s.terminate(); s.wait(); log(tag,'done')
    json.dump(out,open(f'{W}/pairs.json','w'),ensure_ascii=False); log('ALL DONE')

if __name__=='__main__': make()
