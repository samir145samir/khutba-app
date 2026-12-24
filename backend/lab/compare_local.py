import sys,json,time,io,re,wave,subprocess,urllib.request,threading,uuid,numpy as np
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0,'/w'); import lab
def log(*a): print(time.strftime('%H:%M:%S'),*a,flush=True)
def serve(args,port):
    s=subprocess.Popen(['/app/llama-server','--port',str(port),'-ngl','99','--jinja']+args,stdout=open(f'/w/s{port}.log','w'),stderr=subprocess.STDOUT)
    for _ in range(300):
        try: urllib.request.urlopen(f'http://127.0.0.1:{port}/health',timeout=2); return s
        except Exception: time.sleep(1)
    raise SystemExit('server failed')
# 1. sermons in the hall
have=[d for d,_ in lab.KHUTBAHS]; idx=lab.index(); K=[('ar','mp3'),('ar','doc'),('en','doc')]
ok=[d for d in sorted(idx) if all(k in idx[d] for k in K) and d not in have]; order=[ok[i] for i in np.random.default_rng(3).permutation(len(ok))]
def load(d):
    try:
        e=idx[d]; ref=lab.reference(lab.docx(lab.get(e[K[1]]))); en=lab.docx(lab.get(e[K[2]])); y=lab.pcm(lab.get(e[K[0]]),240)
        return (d,ref,en,y) if len(ref.split())>300 and sum(map(len,en))>1500 else None
    except Exception as x: return None
with ThreadPoolExecutor(8) as p: L=[x for x in p.map(load,have+order[:45]) if x]
L=[x for x in L if x[0] in have]+[x for x in L if x[0] not in have][:10]; log('sermons',len(L))
s=serve(['-m','/w/c.gguf','--mmproj','/w/cm.gguf','-c','8192','--parallel','1','--temp','0'],8101); rng=np.random.default_rng(5); out=[]
def hear(x):
    b=io.BytesIO(); w=wave.open(b,'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes((np.clip(x,-1,1)*32767).astype('<i2').tobytes()); w.close(); open('/w/t.wav','wb').write(b.getvalue())
    return json.loads(subprocess.run(['curl','-s','-m','300','http://127.0.0.1:8101/v1/audio/transcriptions','-F','file=@/w/t.wav','-F','language=ar','-F','response_format=json','-F','temperature=0'],capture_output=True,text=True).stdout)['text'].strip()
for d,ref,en,y in L:
    x=lab.mosque(y/np.sqrt((y**2).mean()),lab.ROOMS['hall'],rng); H=[t for t in (hear(c) for c,_,_ in lab.chunks(x)) if t]
    er=lab.errors(ref,' '.join(H)); wer=(er['sub']+er['dele']+er['ins'])/er['words']; acc=['']
    for p in re.split(r'(?<=[.!؟،])\s+',' '.join(H)):
        if len(acc[-1])<40 or (len(acc[-1])+len(p)<100 and acc[-1][-1] not in '.!؟'): acc[-1]=(acc[-1]+' '+p).strip()
        else: acc.append(p)
    out.append(dict(date=d,wer=wer,words=er['words'],ref=ref,en=en,units=acc)); log(d,f'{wer:.1%}',len(acc))
s.terminate(); s.wait()
log('units',sum(len(o['units']) for o in out)); json.dump(out,open('/w/out.json','w'),ensure_ascii=False)
G={'التقوى':'Gottesfurcht','بتقوى':'Gottesfurcht','صلى الله عليه وسلم':'Allahs Segen und Frieden auf ihm','رضي الله عنه':'möge Allah mit ihm zufrieden sein','رضي الله عنها':'möge Allah mit ihr zufrieden sein','عليه السلام':'Friede sei mit ihm','عباد الله':'Diener Allahs','أما بعد':'Nun denn','رحمكم الله':'möge Allah sich eurer erbarmen','الدعاء':'das Bittgebet','الرحمن':'der Allerbarmer','الأخلاق':'die Charaktereigenschaften','سيدنا ونبينا محمد':'unser Herr und Prophet Muhammad'}
for tag,f in (('hy3','/w/h7.gguf'),('hy3s','/w/h1.gguf')):
    s=serve(['-m',f,'-c','16384','--parallel','4'],8102); t0=time.time(); lat=[]
    def one(a):
        o,i=a; S=o['units']; x=S[i]; bg=' '.join(S[max(0,i-2):i]); g=[(k,v) for k,v in G.items() if k in x]
        t=(f'[Background Information]\nFriday sermon (khutbah) in a mosque. {bg}\n\n' if bg else '')+('Reference the following translations:\n'+'\n'.join(f'{k} translates to {v}' for k,v in g)+'\n\n' if g else '')
        t+=('Please translate the following text into German, taking the provided background information into consideration. ' if bg else 'Translate the following text into German. ')+'Note that you must ONLY output the translated result without any additional explanation:\n\n'+('[Source Text]\n' if bg else '')+x
        q=urllib.request.Request('http://127.0.0.1:8102/v1/chat/completions',json.dumps({'messages':[{'role':'user','content':t}],'max_tokens':500,'temperature':0}).encode(),{'content-type':'application/json'})
        return json.load(urllib.request.urlopen(q,timeout=300))['choices'][0]['message']['content'].strip()
    for o in out:
        with ThreadPoolExecutor(4) as p: o[tag]=list(p.map(one,[(o,i) for i in range(len(o['units']))]))
    s.terminate(); s.wait(); log(tag,'done',round(time.time()-t0),'s'); json.dump(out,open('/w/out.json','w'),ensure_ascii=False)
log('ALL DONE')
