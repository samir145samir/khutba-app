"""Training, step 2 (48 GB GPU, vLLM image): Gemma 4 31B (Apache 2.0) translates
the sermons for the small model to learn from.  train_teach.py heard.json taught.json"""
import sys,json,re,time,ast,random
from vllm import LLM,SamplingParams
src,dst=sys.argv[1:3]; log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True)
code=open('/tmp/w/teachers.py').read(); ns={}; exec(code[code.index("G={"):code.index("M={'hy30'")],ns); gemma=ns['gemma']
S=json.load(open(src)); J=[]
for s in S:
    for i,u in enumerate(s['units']):
        o=dict(date=s['date'],i=i,ar=u,bg=' '.join(s['units'][max(0,i-2):i])); J.append((o,'de'))
        if i%2==0: J.append((o,'en'))
random.Random(1).shuffle(J); J=J[:int(sys.argv[3])]; log('jobs',len(J))
m=LLM('google/gemma-4-31B-it-qat-w4a16-ct',max_model_len=2048,gpu_memory_utilization=.93,max_num_seqs=192,limit_mm_per_prompt={'image':0,'audio':0,'video':0}); log('teacher ready'); out=[]
for a in range(0,len(J),3000):
    part=J[a:a+3000]; R=m.chat([gemma(o,l) for o,l in part],SamplingParams(temperature=0,max_tokens=600),chat_template_kwargs=dict(enable_thinking=False),use_tqdm=False)
    for (o,l),r in zip(part,R):
        t=r.outputs[0].text.strip(); w=t.split()
        ok=r.outputs[0].finish_reason=='stop' and t and not re.search(r'[\u0600-\u06FF]',t.replace('ﷺ','')) and .5<len(t)/len(o['ar'])<3.2 and len(set(w))/len(w)>.35
        if ok: out.append(dict(o,lang=l,out=t))
    json.dump(out,open(dst,'w'),ensure_ascii=False); log(a+len(part),'done, kept',len(out),'|',out[-1]['out'][:100])
log('TEACH DONE')
