import sys,os,json,time,io,re,wave,subprocess,urllib.request,glob,numpy as np
sys.path.insert(0,'/tmp/lab/lab'); import lab
D='/tmp/lab/tr_h/'; name=sys.argv[1]; jobs=[(a.split(':')[0],int(a.split(':')[1])) for a in sys.argv[2:]]
def ref(d):
    L=[l.strip() for l in open(D+f'd/{d}.txt',encoding='utf-8-sig').read().split('\n') if l.strip()]
    i=next(i for i,l in enumerate(L) if re.search(r'M[üu]sl[üu]man|M[üu]min|Karde',l)); return ' '.join(L[i:])
def norm(t):
    t=re.sub(r'\(\s*[sSaArR]\.\s*[aA]?\.?\s*[sSvV]?\.?\s*\)',' ',t).replace('İ','i').replace('I','ı').lower()
    t=t.translate(str.maketrans('âîûÂÎÛ','aiuaiu')).replace('’','').replace("'",'').replace('‘','').replace('i̇','i')
    t=re.sub(r'sallall?ah[uü]\s+(teala\s+)?aleyhi\s+ve\s*sell?em',' ',t); t=re.sub(r'-',' ',t)
    return re.sub(r'[^a-zçğıöşü ]',' ',t).split()
def errors(r,h):
    r,h=norm(r),norm(h); n,m=len(r),len(h); D_=np.zeros((n+1,m+1),int); D_[:,0]=range(n+1)   # words before and after the sermon text are free
    for i in range(1,n+1):
        for j in range(1,m+1): D_[i,j]=min(D_[i-1,j-1]+(r[i-1]!=h[j-1]),D_[i-1,j]+1,D_[i,j-1]+1)
    j=int(np.argmin(D_[n])); end=j; i=n; s=de=ins=0; bad=[]
    while i:
        if j and D_[i,j]==D_[i-1,j-1]+(r[i-1]!=h[j-1]):
            if r[i-1]!=h[j-1]: s+=1; bad.append((r[i-1],h[j-1]))
            i-=1;j-=1
        elif D_[i,j]==D_[i-1,j]+1: de+=1; bad.append((r[i-1],'')); i-=1
        else: ins+=1; bad.append(('',h[j-1])); j-=1
    return dict(words=n,sub=s,dele=de,ins=ins,before=' '.join(h[:j]),after=' '.join(h[end:]),bad=bad[::-1])
def wavfile(x,f):
    w=wave.open(f,'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(16000); w.writeframes((np.clip(x,-1,1)*32767).astype('<i2').tobytes()); w.close()
srv=None
if name=='nano':
    P='8131'; srv=subprocess.Popen(['/tmp/lab/llama.cpp/build/bin/llama-server','-m','/tmp/lab/m/nano-tr-Q8_0.gguf','--mmproj','/tmp/lab/m/mmproj-nano-tr-Q8_0.gguf','--port',P,'-t','2','-c','4096','--parallel','1','--temp','0'],stdout=open(D+'srv.log','w'),stderr=subprocess.STDOUT)
    for _ in range(60):
        try: urllib.request.urlopen(f'http://127.0.0.1:{P}/health',timeout=2); break
        except Exception: time.sleep(1)
    def hear(x):
        wavfile(x,D+'n.wav'); r=subprocess.run(['curl','-s','-m','300',f'http://127.0.0.1:{P}/v1/audio/transcriptions','-F',f'file=@{D}n.wav','-F','language=tr','-F','response_format=json','-F','temperature=0'],capture_output=True,text=True).stdout
        return json.loads(r)['text'].strip()
else:
    from faster_whisper import WhisperModel
    M=WhisperModel(D+'bitig' if name=='bitig' else name,device='cpu',compute_type='int8',cpu_threads=2)
    def hear(x):
        s,_=M.transcribe(x.astype('f4'),language='tr',beam_size=int(os.environ.get('BEAM','5')),without_timestamps=True,condition_on_previous_text=False,temperature=0); return ' '.join(q.text.strip() for q in s)
def main():
    days=sorted((f[2:12] for f in (os.path.relpath(p,D) for p in glob.glob(D+'d/*.mp3'))),reverse=True)
    for room,n in jobs:
        res=[]
        for k,d in enumerate(days[:n]):
            f=D+f'a-{room}-{d}.npy'
            if not os.path.exists(f):
                y=lab.pcm(open(D+f'd/{d}.mp3','rb').read(),400); np.save(f,lab.mosque(y/np.sqrt((y**2).mean()),lab.ROOMS[room],np.random.default_rng(100+k)))
            x=np.load(f); t=time.time(); H=[hear(c) for c,_,_ in lab.chunks(x)]; dt=(time.time()-t)/(len(x)/16000)
            e=errors(ref(d),' '.join(H)); res.append(dict(date=d,heard=H,speed=dt,**e)); print(f"{name} {room} {d} {(e['sub']+e['dele']+e['ins'])/e['words']:.1%} wrong {e['sub']} missing {e['dele']} extra {e['ins']} of {e['words']} speed {dt:.2f}",flush=True)
            json.dump(res,open(D+f'r-{name}-{room}.json','w'),ensure_ascii=False)
        s=lambda k:sum(r[k] for r in res); print(f"TOTAL {name} {room} n={len(res)} {(s('sub')+s('dele')+s('ins'))/s('words'):.1%} (wrong+missing {(s('sub')+s('dele'))/s('words'):.1%})",flush=True)
if __name__=='__main__':
    try: main()
    finally:
        if srv: srv.terminate()
