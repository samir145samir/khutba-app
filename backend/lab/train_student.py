"""Training, step 3: Hy-MT3-1.8B learns from the teacher and from the
authority's own English. Measured before and after on sermons it never saw."""
import sys,json,re,time,random,math,os,numpy as np,torch
from transformers import AutoTokenizer,AutoModelForCausalLM
W='/tmp/w'; log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True); rnd=random.Random(7); EPOCHS=float(os.environ.get('EPOCHS','2')); LR=float(os.environ.get('LR','2e-5'))
code=open(f'{W}/teachers.py').read(); ns={}; exec(code[code.index("G={"):code.index("def gemma(")],ns); hy=ns['hy']
heard=json.load(open(sys.argv[1])); taught=json.load(open(sys.argv[2])); T=json.load(open(f'{W}/in.json')); bad=set(json.load(open(f'{W}/test.json'))['dates'])
assert not bad&{s['date'] for s in heard}
norm=lambda t: re.sub(r'[^\u0621-\u064A ]','',re.sub(r'[أإآ]','ا',t)).split()
grams={tuple(w[i:i+7]) for o in T['de']+T['en'] for w in [norm(re.sub(r'[\u064B-\u065F]','',o['ar']))] for i in range(len(w)-6)}
def seen(t): w=norm(t); g=[tuple(w[i:i+7]) for i in range(len(w)-6)]; return bool(g) and sum(x in grams for x in g)/len(g)>.3
# the authority's English, paired with the Arabic sentence by sentence
def pairs():
    from sentence_transformers import SentenceTransformer
    m=SentenceTransformer('sentence-transformers/LaBSE',device='cuda'); P=[]
    for s in heard:
        A=s['units']; E=[x.strip() for p in s['en'] for x in re.split(r'(?<=[.?!:])\s+',p) if len(x.strip())>12 and not re.search(r'[\u0600-\u06FF]{8}',x)]
        if len(E)<8 or len(A)<8: continue
        N=5; ja=lambda i,n:' '.join(A[i:i+n]); je=lambda j,n:' '.join(E[j:j+n]); K=[(0,i,1) for i in range(len(A))]+[(0,i,2) for i in range(len(A)-1)]+[(1,j,n) for n in range(1,N+1) for j in range(len(E)-n+1)]
        v=dict(zip(K,m.encode([ja(i,n) if k==0 else je(i,n) for k,i,n in K],normalize_embeddings=True,batch_size=256,show_progress_bar=False))); B=np.full((len(A)+1,len(E)+1),-1e9); B[0,0]=0; tr={}
        for i in range(len(A)+1):
            for j in range(len(E)+1):
                if B[i,j]<-1e8: continue
                for n,k in [(1,0),(0,1)]+[(1,k) for k in range(1,N+1)]+[(2,k) for k in range(1,N+1)]:
                    if i+n>len(A) or j+k>len(E): continue
                    c=-.05 if n*k==0 else (float(v[0,i,n]@v[1,j,k])-.35)*(n+k)/2-.04*(n+k-2)
                    if B[i,j]+c>B[i+n,j+k]: B[i+n,j+k]=B[i,j]+c; tr[i+n,j+k]=(n,k)
        i,j=len(A),len(E)
        while i or j:
            n,k=tr[i,j]; i-=n; j-=k
            if n*k and float(v[0,i,n]@v[1,j,k])>.74 and .8<len(je(j,k))/len(ja(i,n))<2.1: P.append(dict(ar=ja(i,n),bg='',lang='en',out=je(j,k),src='official'))
    del m; torch.cuda.empty_cache(); return P
off=pairs(); X=[o for o in taught+off if not seen(o['ar'])]; log('taught',len(taught),'official',len(off),'after removing test overlaps',len(X))
name='tencent/Hy-MT3-1.8B'; tok=AutoTokenizer.from_pretrained(name); tok.padding_side='left'; model=AutoModelForCausalLM.from_pretrained(name,dtype=torch.float32,attn_implementation='sdpa').cuda()
chat=lambda msg: tok.apply_chat_template(msg,tokenize=False,add_generation_prompt=True); end=tok.convert_tokens_to_ids('<｜hy_place▁holder▁no▁2｜>'); assert end is not None and end>=0; pad=tok.pad_token_id if tok.pad_token_id is not None else end
def translate(L,l):
    model.eval(); idx=sorted(range(len(L)),key=lambda i:len(L[i]['ar'])); out=['']*len(L)
    for a in range(0,len(idx),48):
        b=idx[a:a+48]; t=tok([chat(hy(L[i],l)) for i in b],return_tensors='pt',padding=True,add_special_tokens=False).to('cuda')
        with torch.no_grad(),torch.autocast('cuda',torch.bfloat16): g=model.generate(input_ids=t.input_ids,attention_mask=t.attention_mask,max_new_tokens=500,do_sample=False,temperature=None,top_p=None,top_k=None,repetition_penalty=1.0,eos_token_id=[end,tok.eos_token_id],pad_token_id=pad)
        for i,s in zip(b,g[:,t.input_ids.shape[1]:]): out[i]=tok.decode(s,skip_special_tokens=True).strip()
    return out
def measure(tag):
    for l in ('en','de'):
        for o,r in zip(T[l],translate(T[l],l)): o[tag]=r
    log(tag,'|',T['de'][2][tag][:140],'|',T['en'][3][tag][:140]); json.dump(T,open(f'{W}/out.json','w'),ensure_ascii=False)
if EPOCHS==0: X=X[:200]
measure('base')
D=[]
for o in X:
    q=dict(ar=o['ar'],bg=o['bg'] if rnd.random()<.6 else '')
    msg=hy(q,o['lang'])
    if o['lang']=='de' and rnd.random()<.4: g=ns['G']; ns['G']={}; msg=hy(q,'de'); ns['G']=g
    a=tok(chat(msg),add_special_tokens=False).input_ids; b=tok(o['out'],add_special_tokens=False).input_ids+[end]
    if len(a)+len(b)<900: D.append((a,b))
val=D[:200]; D=D[200:]
def batches(D,size=9000):
    D=D[:]; rnd.shuffle(D); chunk=[sorted(D[i:i+2000],key=lambda x:len(x[0])+len(x[1])) for i in range(0,len(D),2000)]; B=[]
    for c in chunk:
        cur=[]; 
        for x in c:
            if cur and (len(cur)+1)*(len(x[0])+len(x[1]))>size: B.append(cur); cur=[]
            cur.append(x)
        if cur: B.append(cur)
    rnd.shuffle(B); return B
def loss(b):
    n=max(len(x)+len(y) for x,y in b); I=torch.full((len(b),n),pad); L=torch.full((len(b),n),-100); M=torch.zeros((len(b),n),dtype=torch.long)
    for k,(x,y) in enumerate(b): z=torch.tensor(x+y); I[k,:len(z)]=z; M[k,:len(z)]=1; L[k,len(x):len(z)]=torch.tensor(y)
    with torch.autocast('cuda',torch.bfloat16): return model(input_ids=I.cuda(),attention_mask=M.cuda(),labels=L.cuda()).loss
def check():
    model.eval()
    with torch.no_grad(): v=[float(loss(b)) for b in batches(val,6000)]
    return sum(v)/len(v)
if EPOCHS>0:
    B=[b for _ in range(math.ceil(EPOCHS)) for b in batches(D)]; B=B[:int(len(B)*EPOCHS/math.ceil(EPOCHS))]; opt=torch.optim.AdamW(model.parameters(),lr=LR,weight_decay=.01,fused=True); model.gradient_checkpointing_enable() if os.environ.get('CKPT') else None
    log('examples',len(D),'steps',len(B),'check before',round(check(),3)); t=time.time()
    for n,b in enumerate(B):
        model.train(); f=min(1,(n+1)/60)*(.5+.5*math.cos(math.pi*n/len(B)))
        for g in opt.param_groups: g['lr']=LR*max(f,.03)
        l=loss(b); l.backward(); torch.nn.utils.clip_grad_norm_(model.parameters(),1.0); opt.step(); opt.zero_grad(set_to_none=True)
        if n%100==0: log(n,'loss',round(float(l),3),round(time.time()-t),'s')
        if n and n%500==0: log('check',round(check(),3))
    del opt; torch.cuda.empty_cache(); log('check after',round(check(),3)); measure('trained'); model.to(torch.bfloat16).save_pretrained(f'{W}/student'); tok.save_pretrained(f'{W}/student')
log('STUDENT DONE')
