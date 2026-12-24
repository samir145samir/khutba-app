import sys,re
src=open('/tmp/lab/tr_h/tr_run.py').read(); exec(src[:src.index("def main()")])
try:
    for k,x in lab.nonspeech(np.random.default_rng(5)).items():
        T=[hear(x[i:i+240000]) for i in range(0,len(x),240000)]; print('NOISE',name,k,sum(bool(t) for t in T),'of',len(T),[t[:90] for t in T],flush=True)
finally:
    if srv: srv.terminate()
