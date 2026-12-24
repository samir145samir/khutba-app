"""Audio lab, part 5: every translator that might run on a phone, on the same
400 official sentence pairs (English) and the same 172 hall passages (German).
  python candidates.py run          needs in.json {en:[...], de:[...]} and llama-server
  python candidates.py score        COMET-22 and chrF against the official English
"""
import sys,json,time,re,subprocess,urllib.request,os
from concurrent.futures import ThreadPoolExecutor
W=os.environ.get('W','/tmp/w'); H='https://huggingface.co'; NAME={'en':'English','de':'German'}
log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True)
gemma=lambda x,l: ('/completion',dict(prompt=f"<start_of_turn>user\nYou are a professional Arabic (ar) to {NAME[l]} ({'de-DE' if l=='de' else 'en'}) translator. Your goal is to accurately convey the meaning and nuances of the original Arabic text while adhering to {NAME[l]} grammar, vocabulary, and cultural sensitivities.\nProduce only the {NAME[l]} translation, without any additional explanations or commentary. Please translate the following Arabic text into {NAME[l]}:\n\n\n{x}<end_of_turn>\n<start_of_turn>model\n",stop=['<end_of_turn>']))
milmmt=lambda x,l: ('/completion',dict(prompt=f'Translate this from Arabic to {NAME[l]}:\nArabic: {x}\n{NAME[l]}:',stop=['<end_of_turn>','\nArabic:']))
plamo=lambda x,l: ('/v1/chat/completions',dict(messages=[dict(role='user',content=x)],chat_template_kwargs=dict(source_lang='ar',target_lang=l),stop=['<|plamo:tag|>','<|plamo:bos|>']))
index=lambda x,l: ('/v1/chat/completions',dict(messages=[dict(role='user',content=f"请将以下文本翻译为{'英语' if l=='en' else '德语'}，直接输出翻译结果，不要进行任何解释。\n{x}")],chat_template_kwargs=dict(enable_thinking=False)))
jais=lambda effort: lambda x,l: ('/v1/chat/completions',dict(messages=[dict(role='user',content=f'Translate the following passage from an Arabic Friday sermon into {NAME[l]}. Reply with the translation only.\n\n{x}')],chat_template_kwargs=dict(reasoning_effort=effort),max_tokens=600 if effort=='minimal' else 4000))
M={'khutbah4':('Yacinedh/translategemma-4b-khutbah/resolve/main/model-Q4_K_M.gguf',gemma,['de']),
   'milmmt4':('mradermacher/MiLMMT-46-4B-v1.0-GGUF/resolve/main/MiLMMT-46-4B-v1.0.Q4_K_M.gguf',milmmt,['en','de']),
   'plamo2':('pfnet/plamo-3-translate-2b-GGUF/resolve/main/plamo-3-translate-2b-Q4_K_M.gguf',plamo,['en','de']),
   'jais4':('IFM/Jais-3-3.7B-GGUF/resolve/main/Jais-3-3.7B-Q4_K_M.gguf',jais('minimal'),['en']),
   'plamo8':('pfnet/plamo-3-translate-8b-GGUF/resolve/main/plamo-3-translate-8b-Q4_K_M.gguf',plamo,['en','de']),
   'index9':('IndexTeam/Index-Translate-9B-GGUF/resolve/main/Index-Translate-9B.Q4_K_M.gguf',index,['en','de'])}
def run():
    D=json.load(open(f'{W}/in.json'))
    with ThreadPoolExecutor(6) as p: list(p.map(lambda k: subprocess.run(['curl','-sfL','--retry','3','-o',f'{W}/{k}.gguf',f'{H}/{M[k][0]}']),M))
    log('models here')
    for k,(_,ask,langs) in M.items():
        try:
            s=subprocess.Popen(['/app/llama-server','--port','8102','-ngl','99','--jinja','-m',f'{W}/{k}.gguf','-c','32768','--parallel','8']+(['--no-prefill-assistant'] if 'plamo' in k else []),stdout=open(f'{W}/s-{k}.log','w'),stderr=subprocess.STDOUT)
            for _ in range(150):
                if s.poll() is not None: raise RuntimeError('server stopped: '+open(f'{W}/s-{k}.log').read()[-300:])
                try: urllib.request.urlopen('http://127.0.0.1:8102/health',timeout=2); break
                except Exception: time.sleep(1)
            def one(a):
                x,l,f=a; path,b=f(x,l); b={'temperature':0,**({'n_predict':600} if path=='/completion' else {'max_tokens':600}),**b}
                q=urllib.request.Request('http://127.0.0.1:8102'+path,json.dumps(b).encode(),{'content-type':'application/json'}); o=json.load(urllib.request.urlopen(q,timeout=600))
                return re.sub(r'<think>.*?</think>','',o['content'] if path=='/completion' else o['choices'][0]['message'].get('content') or '',flags=re.S).strip()
            for l in langs:
                t=time.time()
                with ThreadPoolExecutor(8) as p:
                    for o,r in zip(D[l],p.map(one,[(o['ar'],l,ask) for o in D[l]])): o[k]=r
                log(k,l,round(time.time()-t),'s, empty',sum(not o[k] for o in D[l]),'|',D[l][3][k][:150].replace('\n',' / '))
            if k=='jais4':
                t=time.time()
                with ThreadPoolExecutor(8) as p:
                    for o,r in zip(D['en'][:80],p.map(one,[(o['ar'],'en',jais('high')) for o in D['en'][:80]])): o['jais4-high']=r
                log('jais4-high 80 in',round(time.time()-t),'s')
        except Exception as x: log(k,'FAILED',str(x)[-400:])
        finally: s.terminate(); s.wait(); json.dump(D,open(f'{W}/out.json','w'),ensure_ascii=False)
    log('RUN DONE')
def score():
    import comet,sacrebleu; P=json.load(open(f'{W}/out.json'))['en']
    c=lambda t: re.sub(r'\s+',' ',re.sub(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFEFF﴿﴾]+|\(\s*\)','',t.replace('ﷺ',''))).strip()
    P=[p for p in P if len(c(p['en']))>30]; m=comet.load_from_checkpoint(comet.download_model('Unbabel/wmt22-comet-da')); out={}
    for k in ['server','hy3','hy3s','milmmt4','plamo2','jais4','plamo8','index9','jais4-high']:
        Q=[p for p in P if k in p]
        if not Q: continue
        h=[c(p[k]) for p in Q]; r=[c(p['en']) for p in Q]; out[k]=m.predict([dict(src=p['ar'],mt=a,ref=b) for p,a,b in zip(Q,h,r)],batch_size=32,gpus=1,progress_bar=False).scores
        log(k,len(Q),'COMET',round(100*sum(out[k])/len(Q),1),'chrF',round(sacrebleu.corpus_chrf(h,[r]).score,1))
    json.dump(out,open(f'{W}/comet.json','w')); log('SCORE DONE')
dict(run=run,score=score)[sys.argv[1]]()
