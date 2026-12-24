"""Audio lab, part 6: large open models that could teach a phone-sized one.
Same 172 hall passages into German (with the two passages before and the word
list, like Hy-MT3-7B had) and the same 400 official pairs into English."""
import sys,json,time,re,subprocess,urllib.request,os
from concurrent.futures import ThreadPoolExecutor
W='/tmp/w'; H='https://huggingface.co'; log=lambda *a: print(time.strftime('%H:%M:%S'),*a,flush=True)
G={'التقوى':'Gottesfurcht','بتقوى':'Gottesfurcht','صلى الله عليه وسلم':'Allahs Segen und Frieden auf ihm','رضي الله عنه':'möge Allah mit ihm zufrieden sein','رضي الله عنها':'möge Allah mit ihr zufrieden sein','عليه السلام':'Friede sei mit ihm','عباد الله':'Diener Allahs','أما بعد':'Nun denn','رحمكم الله':'möge Allah sich eurer erbarmen','الدعاء':'das Bittgebet','الرحمن':'der Allerbarmer','الأخلاق':'die Charaktereigenschaften','سيدنا ونبينا محمد':'unser Herr und Prophet Muhammad'}
def hy(o,l):
    x,bg=o['ar'],o.get('bg'); g=[(k,v) for k,v in G.items() if k in x] if l=='de' else []; L=dict(de='German',en='English')[l]
    t=(f'[Background Information]\nFriday sermon (khutbah) in a mosque. {bg}\n\n' if bg else '')+('Reference the following translations:\n'+'\n'.join(f'{k} translates to {v}' for k,v in g)+'\n\n' if g else '')
    t+=(f'Please translate the following text into {L}, taking the provided background information into consideration. ' if bg else f'Translate the following text into {L}. ')+'Note that you must ONLY output the translated result without any additional explanation:\n\n'+('[Source Text]\n' if bg else '')+x
    return [dict(role='user',content=t)]
def gemma(o,l):
    x,bg=o['ar'],o.get('bg'); g=[(k,v) for k,v in G.items() if k in x] if l=='de' else []; L=dict(de='German',en='English')[l]
    return [dict(role='system',content=f'You translate a Friday sermon (khutbah) from Arabic into {L} for Muslims in a mosque. The Arabic may come from speech recognition and contain small mistakes; use the context to understand what was meant. Translate faithfully and completely into natural {L}, add nothing, keep who does what, and keep Quran and hadith quotations separate from the words of the imam. Reply with the translation of the text only.'+(' Terms: '+'; '.join(f'{k} = {v}' for k,v in g) if g else '')),
            dict(role='user',content=(f'Text before (context only, do not translate): {bg}\n\n' if bg else '')+f'Text: {x}')]
M={'hy30':('tencent/Hy-MT3-30B-A3B-GGUF',sys.argv[1],hy),'gemma31':('google/gemma-4-31B-it-qat-q4_0-gguf',sys.argv[2],gemma)}
D=json.load(open(f'{W}/in.json'))
with ThreadPoolExecutor(2) as p: list(p.map(lambda k: subprocess.run(['curl','-sfL','--retry','3','-o',f'{W}/{k}.gguf',f'{H}/{M[k][0]}/resolve/main/{M[k][1]}']),M))
log('models here',[round(os.path.getsize(f'{W}/{k}.gguf')/1e9,1) for k in M])
for k,(_,_,ask) in M.items():
    s=subprocess.Popen(['/app/llama-server','--port','8102','-ngl','99','--jinja','-m',f'{W}/{k}.gguf','-c','32768','--parallel','8'],stdout=open(f'{W}/s-{k}.log','w'),stderr=subprocess.STDOUT)
    try:
        for _ in range(200):
            if s.poll() is not None: raise RuntimeError(open(f'{W}/s-{k}.log').read()[-400:])
            try: urllib.request.urlopen('http://127.0.0.1:8102/health',timeout=2); break
            except Exception: time.sleep(1)
        def one(a):
            o,l=a; q=urllib.request.Request('http://127.0.0.1:8102/v1/chat/completions',json.dumps(dict(messages=ask(o,l),temperature=0,max_tokens=700,chat_template_kwargs=dict(enable_thinking=False))).encode(),{'content-type':'application/json'})
            return (json.load(urllib.request.urlopen(q,timeout=600))['choices'][0]['message'].get('content') or '').strip()
        for l in ('de','en'):
            t=time.time()
            with ThreadPoolExecutor(8) as p:
                for o,r in zip(D[l],p.map(one,[(o,l) for o in D[l]])): o[k]=r
            log(k,l,round(time.time()-t),'s, empty',sum(not o[k] for o in D[l]),'|',D[l][2][k][:120].replace('\n',' / '))
    except Exception as x: log(k,'FAILED',str(x)[-500:])
    finally: s.terminate(); s.wait(); json.dump(D,open(f'{W}/out.json','w'),ensure_ascii=False)
log('RUN DONE')
