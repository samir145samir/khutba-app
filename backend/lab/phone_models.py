"""Phone-sized translators on a free CPU runner. in.json: requests; out.json: German per key.
   python3 phone_models.py hy|gemma|qq SHARD SHARDS model.gguf llama-server in.json out.json"""
import json, os, subprocess, sys, time, urllib.request
kind, shard, shards, model, server, src, dst = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), *sys.argv[4:]
jobs = [j for j in json.load(open(src)) if kind in j][shard::shards]; out = {}
log = open('server.log', 'w')
p = subprocess.Popen([server, '--port', '8102', '--jinja', '-m', model, '-c', '4096', '-t', '4', '--parallel', '1', *os.environ.get('SERVER_ARGS', '').split()], stdout=log, stderr=log)
try:
    for _ in range(300):
        if p.poll() is not None: sys.exit('server stopped: ' + open('server.log').read()[-600:])
        try: urllib.request.urlopen('http://127.0.0.1:8102/health', timeout=2); break
        except Exception: time.sleep(1)
    start = time.time()
    for i, j in enumerate(jobs):
        body = dict(messages=j[kind], temperature=0, max_tokens=800)
        if kind == 'hy': body.update(repeat_penalty=1.05, repeat_last_n=64)
        else: body.update(repeat_penalty=1.05 if kind == 'qq' else 1.0, chat_template_kwargs=dict(enable_thinking=False))
        r = urllib.request.Request('http://127.0.0.1:8102/v1/chat/completions', json.dumps(body).encode(), {'content-type': 'application/json'})
        a = json.load(urllib.request.urlopen(r, timeout=900)); c = a['choices'][0]
        out[j['key']] = dict(de=(c['message'].get('content') or '').strip(), stop=c['finish_reason'], tokens=a['usage']['completion_tokens'], timings=a.get('timings'))
        if i % 10 == 9: json.dump(out, open(dst, 'w'), ensure_ascii=False); print(i + 1, 'of', len(jobs), round((time.time() - start) / (i + 1), 1), 's each', flush=True)
    print('DONE', len(out), 'empty', sum(not x['de'] for x in out.values()), 'cut', sum(x['stop'] != 'stop' for x in out.values()))
finally:
    p.terminate(); json.dump(out, open(dst, 'w'), ensure_ascii=False)
